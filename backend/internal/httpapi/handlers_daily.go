package httpapi

import (
	"errors"
	"net/http"
	"time"

	"github.com/go-chi/chi/v5"

	"github.com/clashofcars/backend/internal/daily"
	"github.com/clashofcars/backend/internal/store"
)

type dailyLoginReward struct {
	Day int `json:"day"`
	daily.Reward
}

type dailyMission struct {
	ID       string       `json:"id"`
	Title    string       `json:"title"`
	Progress int64        `json:"progress"`
	Target   int64        `json:"target"`
	Reward   daily.Reward `json:"reward"`
	Claimed  bool         `json:"claimed"`
}

func (s *Server) handleGetDaily(w http.ResponseWriter, r *http.Request) {
	now := time.Now()
	st, err := s.store.GetDaily(r.Context(), userID(r), now)
	if err != nil {
		writeStoreError(w, err)
		return
	}
	rewards := make([]dailyLoginReward, len(daily.LoginRewards))
	for i, rw := range daily.LoginRewards {
		rewards[i] = dailyLoginReward{Day: i + 1, Reward: rw}
	}
	missions := make([]dailyMission, 0, len(daily.Missions))
	for _, m := range daily.Missions {
		p := st.Missions[m.ID]
		missions = append(missions, dailyMission{ID: m.ID, Title: m.Title, Progress: min(p.Progress, m.Target), Target: m.Target, Reward: m.Reward, Claimed: p.Claimed})
	}
	writeJSON(w, http.StatusOK, map[string]any{
		"date":      daily.Day(now),
		"resets_at": daily.ResetsAt(now).Format(time.RFC3339),
		"login":     map[string]any{"day": st.LoginDay, "claimed": st.LoginClaimed, "rewards": rewards},
		"missions":  missions,
	})
}

func (s *Server) handleClaimDailyLogin(w http.ResponseWriter, r *http.Request) {
	c, err := s.store.ClaimDailyLogin(r.Context(), userID(r), time.Now())
	writeClaim(w, c, err)
}

func (s *Server) handleClaimDailyMission(w http.ResponseWriter, r *http.Request) {
	c, err := s.store.ClaimDailyMission(r.Context(), userID(r), chi.URLParam(r, "id"), time.Now())
	writeClaim(w, c, err)
}

func (s *Server) handleReportDailyMissions(w http.ResponseWriter, r *http.Request) {
	var req struct {
		Matches int64 `json:"matches"`
		Kills   int64 `json:"kills"`
		Orbs    int64 `json:"orbs"`
	}
	if !decodeJSON(w, r, &req) {
		return
	}
	if req.Matches < 0 || req.Kills < 0 || req.Orbs < 0 {
		writeError(w, http.StatusBadRequest, "valores inválidos")
		return
	}
	now := time.Now()
	st, err := s.store.ReportDailyMissions(r.Context(), userID(r), now, req.Matches, req.Kills, req.Orbs)
	if err != nil {
		writeStoreError(w, err)
		return
	}
	missions := make([]dailyMission, 0, len(daily.Missions))
	for _, m := range daily.Missions {
		p := st.Missions[m.ID]
		missions = append(missions, dailyMission{ID: m.ID, Title: m.Title, Progress: min(p.Progress, m.Target), Target: m.Target, Reward: m.Reward, Claimed: p.Claimed})
	}
	writeJSON(w, http.StatusOK, map[string]any{
		"date":     daily.Day(now),
		"missions": missions,
	})
}

func writeClaim(w http.ResponseWriter, c store.DailyClaim, err error) {
	switch {
	case errors.Is(err, store.ErrAlreadyClaimed):
		writeError(w, http.StatusConflict, "já resgatado")
	case errors.Is(err, store.ErrNotClaimable):
		writeError(w, http.StatusConflict, "missão incompleta ou já resgatada")
	case err != nil:
		writeStoreError(w, err)
	default:
		writeJSON(w, http.StatusOK, c)
	}
}
