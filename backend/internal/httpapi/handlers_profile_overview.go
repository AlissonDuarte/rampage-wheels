package httpapi

import (
	"net/http"
	"strconv"
	"time"

	"github.com/clashofcars/backend/internal/arena"
	"github.com/clashofcars/backend/internal/domain"
	"github.com/clashofcars/backend/internal/profile"
	"github.com/clashofcars/backend/internal/rank"
	"github.com/clashofcars/backend/internal/store"
)

const xpPerLevel = 1000 // mesmo divisor de level = 1 + xp/1000 no encerramento da partida

type profileRank struct {
	HasElo   bool    `json:"has_elo"`
	Trophies int64   `json:"trophies"`
	Tier     *string `json:"tier"`
	Name     *string `json:"name"`
	Division *int    `json:"division"`
}

type profileTotals struct {
	Matches       int64    `json:"matches"`
	Wins          int64    `json:"wins"`
	Losses        int64    `json:"losses"`
	WinRate       *float64 `json:"win_rate"` // 0..1; nulo sem partidas
	Kills         int64    `json:"kills"`
	Deaths        int64    `json:"deaths"`
	KD            *float64 `json:"kd"` // abates/mortes; nulo sem mortes
	Damage        int64    `json:"damage"`
	DamageHealed  int64    `json:"damage_healed"`
	Orbs          int64    `json:"orbs"`
	DistanceM     int64    `json:"distance_m"`
	BestWinStreak int      `json:"best_win_streak"`
}

type profileAverages struct {
	Damage       float64 `json:"damage"`
	DamageHealed float64 `json:"damage_healed"`
	Orbs         float64 `json:"orbs"`
	DistanceM    float64 `json:"distance_m"`
	Kills        float64 `json:"kills"`
}

type profileCar struct {
	Model         int     `json:"model"`
	Skin          *string `json:"skin"`
	Matches       int64   `json:"matches"`
	Wins          int64   `json:"wins"`
	Mastery       int     `json:"mastery"` // 1 a 5
	MasteryName   string  `json:"mastery_name"`
	NextMasteryAt *int64  `json:"next_mastery_at"` // partidas para o próximo nível; nulo no máximo
}

type profileView struct {
	domain.Profile
	XPInLevel    int64               `json:"xp_in_level"`
	XPPerLevel   int64               `json:"xp_per_level"`
	AvatarBorder string              `json:"avatar_border"` // id do tier do elo, ou "none"
	Rank         profileRank         `json:"rank"`
	Totals       profileTotals       `json:"totals"`
	Averages     *profileAverages    `json:"averages"` // nulo sem partidas
	TopCars      []profileCar        `json:"top_cars"`
	Radar        []profile.AxisGrade `json:"radar"`
	Recent       []string            `json:"recent"`
}

func round(v float64, places int) float64 {
	p := 1.0
	for range places {
		p *= 10
	}
	return float64(int64(v*p+0.5)) / p
}

func (s *Server) handleGetProfile(w http.ResponseWriter, r *http.Request) {
	uid := userID(r)
	p, err := s.store.GetProfile(r.Context(), uid)
	if err != nil {
		writeStoreError(w, err)
		return
	}
	agg, err := s.store.GetProfileAgg(r.Context(), uid)
	if err != nil {
		writeStoreError(w, err)
		return
	}
	writeJSON(w, http.StatusOK, buildProfileView(p, agg))
}

func buildProfileView(p domain.Profile, a store.ProfileAgg) profileView {
	v := profileView{Profile: p, XPInLevel: p.XP % xpPerLevel, XPPerLevel: xpPerLevel, AvatarBorder: "none",
		TopCars: []profileCar{}, Recent: a.Recent}
	if v.Recent == nil {
		v.Recent = []string{}
	}
	v.Rank.Trophies = a.Trophies
	if a.RankedMatches > 0 {
		st := rank.For(a.Trophies)
		v.Rank.HasElo = true
		v.Rank.Tier, v.Rank.Name, v.Rank.Division = &st.Tier, &st.Name, &st.Division
		v.AvatarBorder = st.Tier
	}
	t := profileTotals{Matches: a.Matches, Wins: a.Wins, Losses: a.Matches - a.Wins, Kills: a.Kills, Deaths: a.Deaths,
		Damage: a.Damage, DamageHealed: a.Healed, Orbs: a.Orbs, DistanceM: a.DistanceM, BestWinStreak: a.BestWinStreak}
	if a.Matches > 0 {
		wr := round(float64(a.Wins)/float64(a.Matches), 3)
		t.WinRate = &wr
		n := float64(a.Matches)
		v.Averages = &profileAverages{Damage: round(float64(a.Damage)/n, 1), DamageHealed: round(float64(a.Healed)/n, 1),
			Orbs: round(float64(a.Orbs)/n, 1), DistanceM: round(float64(a.DistanceM)/n, 1), Kills: round(float64(a.Kills)/n, 1)}
	}
	if a.Deaths > 0 {
		kd := round(float64(a.Kills)/float64(a.Deaths), 2)
		t.KD = &kd
	}
	v.Totals = t
	for _, c := range a.TopCars {
		lvl, name, next := profile.Mastery(c.Matches)
		v.TopCars = append(v.TopCars, profileCar{Model: c.Model, Skin: c.Skin, Matches: c.Matches, Wins: c.Wins,
			Mastery: lvl, MasteryName: name, NextMasteryAt: next})
	}
	v.Radar = profile.Radar(profile.Totals{Matches: a.Matches, Wins: a.Wins, Kills: a.Kills, Damage: a.Damage,
		Healed: a.Healed, Orbs: a.Orbs, DistanceM: a.DistanceM})
	return v
}

type historyItem struct {
	MatchID     string    `json:"match_id"`
	FinishedAt  time.Time `json:"finished_at"`
	Mode        string    `json:"mode"`
	Arena       string    `json:"arena"`
	Room        bool      `json:"room"` // partida de sala personalizada
	Result      string    `json:"result"`
	Placement   int       `json:"placement"`
	Kills       int64     `json:"kills"`
	Deaths      int64     `json:"deaths"`
	Damage      int64     `json:"damage"`
	DamageHeal  int64     `json:"damage_healed"`
	Orbs        int64     `json:"orbs"`
	DistanceM   int64     `json:"distance_m"`
	Points      int64     `json:"points"`
	CarModel    *int      `json:"car_model"`
	Skin        *string   `json:"skin"`
	TrophyDelta *int64    `json:"trophy_delta"` // nulo quando a partida não valeu troféus
}

const (
	historyDefaultLimit = 20
	historyMaxLimit     = 50
)

func (s *Server) handleProfileHistory(w http.ResponseWriter, r *http.Request) {
	limit, offset := historyDefaultLimit, 0
	if v := r.URL.Query().Get("limit"); v != "" {
		n, err := strconv.Atoi(v)
		if err != nil || n < 1 || n > historyMaxLimit {
			writeError(w, http.StatusBadRequest, "limit deve ser de 1 a 50")
			return
		}
		limit = n
	}
	if v := r.URL.Query().Get("offset"); v != "" {
		n, err := strconv.Atoi(v)
		if err != nil || n < 0 || n > 100000 {
			writeError(w, http.StatusBadRequest, "offset inválido")
			return
		}
		offset = n
	}
	rows, err := s.store.ListHistory(r.Context(), userID(r), limit, offset)
	if err != nil {
		writeStoreError(w, err)
		return
	}
	items := make([]historyItem, 0, len(rows))
	for _, h := range rows {
		items = append(items, historyItem{MatchID: h.MatchID, FinishedAt: h.FinishedAt, Mode: h.Mode, Arena: arena.Normalize(h.Arena), Room: h.Custom,
			Result: h.Result, Placement: h.Placement, Kills: h.Kills, Deaths: h.Deaths, Damage: h.Damage, DamageHeal: h.Healed,
			Orbs: h.Orbs, DistanceM: h.DistanceM, Points: h.Points, CarModel: h.CarModel, Skin: h.Skin, TrophyDelta: h.TrophyDelta})
	}
	writeJSON(w, http.StatusOK, map[string]any{"matches": items, "limit": limit, "offset": offset})
}

func (s *Server) handleSetAvatar(w http.ResponseWriter, r *http.Request) {
	var req struct {
		Avatar string `json:"avatar"`
	}
	if !decodeStrict(w, r, &req) {
		return
	}
	if !profile.ValidAvatar(req.Avatar) {
		writeError(w, http.StatusBadRequest, "avatar inválido: use o id de um piloto do jogo (letras minúsculas, números e _)")
		return
	}
	cur, err := s.store.GetProfile(r.Context(), userID(r))
	if err != nil {
		writeStoreError(w, err)
		return
	}
	p, err := s.store.UpdateProfile(r.Context(), userID(r), cur.Nickname, req.Avatar, cur.Country)
	if err != nil {
		writeStoreError(w, err)
		return
	}
	writeJSON(w, http.StatusOK, p)
}
