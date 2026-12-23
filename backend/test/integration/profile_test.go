package integration

import (
	"context"
	"net/http"
	"testing"

	"github.com/jackc/pgx/v5"
)

type profileResp struct {
	Nickname     string `json:"nickname"`
	Level        int    `json:"level"`
	XPInLevel    int64  `json:"xp_in_level"`
	Avatar       string `json:"avatar"`
	AvatarBorder string `json:"avatar_border"`
	Rank         struct {
		HasElo   bool    `json:"has_elo"`
		Trophies int64   `json:"trophies"`
		Tier     *string `json:"tier"`
		Division *int    `json:"division"`
	} `json:"rank"`
	Totals struct {
		Matches, Wins, Losses, Kills, Deaths, Damage, Orbs int64
		DistanceM                                          int64    `json:"distance_m"`
		WinRate                                            *float64 `json:"win_rate"`
		KD                                                 *float64 `json:"kd"`
		BestWinStreak                                      int      `json:"best_win_streak"`
		DamageHealed                                       int64    `json:"damage_healed"`
	} `json:"totals"`
	Averages *struct {
		Damage    float64 `json:"damage"`
		Kills     float64 `json:"kills"`
		DistanceM float64 `json:"distance_m"`
	} `json:"averages"`
	TopCars []struct {
		Model         int     `json:"model"`
		Skin          *string `json:"skin"`
		Matches       int64   `json:"matches"`
		Wins          int64   `json:"wins"`
		Mastery       int     `json:"mastery"`
		MasteryName   string  `json:"mastery_name"`
		NextMasteryAt *int64  `json:"next_mastery_at"`
	} `json:"top_cars"`
	Radar []struct {
		ID    string   `json:"id"`
		Grade *string  `json:"grade"`
		Value *float64 `json:"value"`
	} `json:"radar"`
	Recent []string `json:"recent"`
}

type historyResp struct {
	Matches []struct {
		MatchID     string  `json:"match_id"`
		Room        bool    `json:"room"`
		Result      string  `json:"result"`
		Placement   int     `json:"placement"`
		Kills       int64   `json:"kills"`
		CarModel    *int    `json:"car_model"`
		Skin        *string `json:"skin"`
		TrophyDelta *int64  `json:"trophy_delta"`
	} `json:"matches"`
	Limit  int `json:"limit"`
	Offset int `json:"offset"`
}

func TestProfileEmpty(t *testing.T) {
	u := createUser(t, "perfil-vazio")
	var p profileResp
	if code := doJSON(t, "GET", "/v1/profile", u.Tokens.AccessToken, nil, &p); code != 200 {
		t.Fatalf("perfil %d", code)
	}
	if p.Nickname == "" || p.Level != 1 || p.AvatarBorder != "none" || p.Rank.HasElo || p.Rank.Tier != nil || p.Rank.Trophies != 0 {
		t.Fatalf("perfil vazio: %+v", p)
	}
	if p.Totals.Matches != 0 || p.Totals.WinRate != nil || p.Totals.KD != nil || p.Averages != nil {
		t.Fatalf("totais vazios: %+v", p.Totals)
	}
	if p.TopCars == nil || len(p.TopCars) != 0 || p.Recent == nil || len(p.Recent) != 0 {
		t.Fatalf("listas deveriam ser [] e não nulas: %+v %+v", p.TopCars, p.Recent)
	}
	if len(p.Radar) != 6 {
		t.Fatalf("radar: %d eixos", len(p.Radar))
	}
	for _, a := range p.Radar {
		if a.Grade != nil || a.Value != nil {
			t.Fatalf("nota sem partida: %+v", a)
		}
	}
	var h historyResp
	if code := doJSON(t, "GET", "/v1/profile/history", u.Tokens.AccessToken, nil, &h); code != 200 || h.Matches == nil || len(h.Matches) != 0 || h.Limit != 20 {
		t.Fatalf("histórico vazio: %d %+v", code, h)
	}
	if code := doJSON(t, "GET", "/v1/profile", "", nil, nil); code != 401 {
		t.Fatalf("sem token %d", code)
	}
	if code := doJSON(t, "GET", "/v1/profile/history", "", nil, nil); code != 401 {
		t.Fatalf("histórico sem token %d", code)
	}
}

func seatCar(res map[string]any, model any, skin string) map[string]any {
	s := res["participants"].([]map[string]any)[0]
	s["car_model"] = model
	if skin != "" {
		s["skin"] = skin
	}
	return res
}

func TestProfileAggregatesHistoryAndMastery(t *testing.T) {
	st := openStore(t)
	u := createUser(t, "perfil-agg")
	tok := u.Tokens.AccessToken
	b, c := createUser(t, "perfil-agg-b").User.ID, createUser(t, "perfil-agg-c").User.ID
	ctx := context.Background()
	conn, err := pgx.Connect(ctx, testApp.dsn)
	if err != nil {
		t.Fatal(err)
	}
	defer conn.Close(ctx)

	// 1) ranqueada (3 humanos), vitória, modelo 2 com skin "tanuki" (modelo enviado como 2.0, como o Godot)
	m1 := botMatch(t, st, u.User.ID, b, c)
	if code, _ := finish(t, m1, seatCar(botResult(7), 2.0, "tanuki")); code != 200 {
		t.Fatalf("finish 1: %d", code)
	}
	// 2) contra bots (não ranqueada), derrota, mesmo modelo, outra skin
	m2 := botMatch(t, st, u.User.ID)
	res := botResult(0)
	res["participants"].([]map[string]any)[0]["deaths"] = 9
	if code, _ := finish(t, m2, seatCar(res, 2, "padrao")); code != 200 {
		t.Fatalf("finish 2: %d", code)
	}
	// 3) sala (custom), vitória, modelo 1, sem skin
	m3 := botMatch(t, st, u.User.ID, b, c)
	if _, err := conn.Exec(ctx, `UPDATE matches SET custom=true WHERE id=$1`, m3); err != nil {
		t.Fatal(err)
	}
	if code, _ := finish(t, m3, seatCar(botResult(7), 1, "")); code != 200 {
		t.Fatalf("finish 3: %d", code)
	}
	// 4) partida sem modelo gravado (servidor de partida antigo): conta nas estatísticas, não na maestria
	m4 := botMatch(t, st, u.User.ID, b, c)
	res4 := botResult(0)
	res4["participants"].([]map[string]any)[0]["deaths"] = 9
	if code, _ := finish(t, m4, res4); code != 200 {
		t.Fatalf("finish 4: %d", code)
	}

	var p profileResp
	if code := doJSON(t, "GET", "/v1/profile", tok, nil, &p); code != 200 {
		t.Fatalf("perfil %d", code)
	}
	if p.Totals.Matches != 4 || p.Totals.Wins != 2 || p.Totals.Losses != 2 || p.Totals.WinRate == nil || *p.Totals.WinRate != 0.5 {
		t.Fatalf("totais: %+v", p.Totals)
	}
	if p.Totals.Kills != 14 || p.Totals.DistanceM != 3600 || p.Totals.BestWinStreak != 1 {
		t.Fatalf("totais (2): %+v", p.Totals)
	}
	if p.Averages == nil || p.Averages.Kills != 3.5 || p.Averages.DistanceM != 900 {
		t.Fatalf("médias: %+v", p.Averages)
	}
	// elo: só a partida 1 foi ranqueada (a sala e a contra bots não); 30 + 20% do solo = 36, Sucata I
	if !p.Rank.HasElo || p.Rank.Trophies != 36 || p.Rank.Tier == nil || *p.Rank.Tier != "sucata" || p.AvatarBorder != "sucata" {
		t.Fatalf("elo: %+v borda=%s", p.Rank, p.AvatarBorder)
	}
	if len(p.TopCars) != 2 || p.TopCars[0].Model != 2 || p.TopCars[0].Matches != 2 || p.TopCars[0].Wins != 1 ||
		p.TopCars[0].Mastery != 1 || p.TopCars[0].MasteryName != "I" || p.TopCars[0].NextMasteryAt == nil || *p.TopCars[0].NextMasteryAt != 10 ||
		p.TopCars[0].Skin == nil || *p.TopCars[0].Skin != "padrao" || // skin da partida mais recente com o modelo
		p.TopCars[1].Model != 1 || p.TopCars[1].Matches != 1 || p.TopCars[1].Skin != nil {
		t.Fatalf("carros: %+v", p.TopCars)
	}
	// mais recente primeiro: m4 derrota, m3 vitória, m2 derrota, m1 vitória
	if len(p.Recent) != 4 || p.Recent[0] != "loss" || p.Recent[1] != "win" || p.Recent[2] != "loss" || p.Recent[3] != "win" {
		t.Fatalf("recentes: %v", p.Recent)
	}
	grades := map[string]string{}
	for _, a := range p.Radar {
		if a.Grade == nil {
			t.Fatalf("eixo sem nota: %+v", a)
		}
		grades[a.ID] = *a.Grade
	}
	// médias: abates 3,5 (B), vitórias 50% (A), distância 900 (D), esferas 1 (D), cura 0 (E), dano 300 (D)
	if grades["kills"] != "B" || grades["wins"] != "A" || grades["distance"] != "D" || grades["orbs"] != "D" || grades["heal"] != "E" || grades["damage"] != "D" {
		t.Fatalf("notas: %v", grades)
	}

	var h historyResp
	if code := doJSON(t, "GET", "/v1/profile/history?limit=3&offset=1", tok, nil, &h); code != 200 || len(h.Matches) != 3 || h.Limit != 3 || h.Offset != 1 {
		t.Fatalf("histórico: %d %+v", code, h)
	}
	if h.Matches[0].MatchID != m3 || !h.Matches[0].Room || h.Matches[0].Result != "win" || h.Matches[0].CarModel == nil || *h.Matches[0].CarModel != 1 || h.Matches[0].TrophyDelta != nil {
		t.Fatalf("m3: %+v", h.Matches[0])
	}
	if h.Matches[1].MatchID != m2 || h.Matches[1].Room || h.Matches[1].Result != "loss" || h.Matches[1].Placement != 5 {
		t.Fatalf("m2: %+v", h.Matches[1])
	}
	if h.Matches[2].MatchID != m1 || h.Matches[2].TrophyDelta == nil || *h.Matches[2].TrophyDelta != 36 || h.Matches[2].Skin == nil || *h.Matches[2].Skin != "tanuki" {
		t.Fatalf("m1: %+v", h.Matches[2])
	}
	for _, bad := range []string{"limit=0", "limit=51", "limit=x", "offset=-1", "offset=y"} {
		if code := doJSON(t, "GET", "/v1/profile/history?"+bad, tok, nil, nil); code != 400 {
			t.Fatalf("%s: %d", bad, code)
		}
	}
	// privacidade: o histórico é só do dono do token (outro jogador da mesma partida vê o seu)
	var hb historyResp
	other := createUser(t, "perfil-agg-b")
	doJSON(t, "GET", "/v1/profile/history", other.Tokens.AccessToken, nil, &hb)
	for _, m := range hb.Matches {
		if m.MatchID == m2 {
			t.Fatalf("histórico de outro jogador vazou a partida contra bots")
		}
	}
}

func TestFinishRejectsBadCarFields(t *testing.T) {
	st := openStore(t)
	u := createUser(t, "perfil-car-invalido")
	for _, c := range []struct {
		name  string
		model any
		skin  string
	}{{"modelo alto", 64, ""}, {"modelo negativo", -1, ""}, {"modelo fracionado", 1.5, ""}, {"skin com espaço", 1, "a b"}, {"skin longa", 1, "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"}} {
		id := botMatch(t, st, u.User.ID)
		if code, _ := finish(t, id, seatCar(botResult(1), c.model, c.skin)); code != 400 {
			t.Errorf("%s: %d (esperado 400)", c.name, code)
		}
		// a partida continua aberta e aceita o resultado correto depois
		if code, _ := finish(t, id, seatCar(botResult(1), 3, "ok_skin")); code != 200 {
			t.Errorf("%s: reenvio correto %d", c.name, code)
		}
	}
}

func TestSetAvatar(t *testing.T) {
	u := createUser(t, "perfil-avatar")
	tok := u.Tokens.AccessToken
	var p struct {
		Avatar string `json:"avatar"`
	}
	if code := doJSON(t, "POST", "/v1/profile/avatar", tok, map[string]string{"avatar": "piloto_2"}, &p); code != http.StatusOK || p.Avatar != "piloto_2" {
		t.Fatalf("avatar: %d %+v", code, p)
	}
	var full profileResp
	doJSON(t, "GET", "/v1/profile", tok, nil, &full)
	if full.Avatar != "piloto_2" || full.AvatarBorder != "none" {
		t.Fatalf("perfil: %+v", full)
	}
	for _, body := range []any{
		map[string]string{"avatar": ""}, map[string]string{"avatar": "Piloto"}, map[string]string{"avatar": "../etc"},
		map[string]string{"avatar": "piloto_2", "border": "lenda"}, // a borda vem do elo, o cliente não escolhe
		map[string]any{"avatar": 3},
	} {
		if code := doJSON(t, "POST", "/v1/profile/avatar", tok, body, nil); code != 400 {
			t.Errorf("%v: %d (esperado 400)", body, code)
		}
	}
	if code := doJSON(t, "POST", "/v1/profile/avatar", "", map[string]string{"avatar": "piloto_2"}, nil); code != 401 {
		t.Fatalf("sem token %d", code)
	}
	// apelido e país não mudam ao trocar o avatar
	var after struct{ Nickname string }
	doJSON(t, "GET", "/v1/profile", tok, nil, &after)
	if after.Nickname != full.Nickname {
		t.Fatalf("apelido mudou: %s", after.Nickname)
	}
}
