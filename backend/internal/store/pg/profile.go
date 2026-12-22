package pg

import (
	"context"

	"github.com/clashofcars/backend/internal/store"
)

// Partidas que contam para o perfil: online (fila e salas), encerradas, do jogador humano.
const profileFrom = `FROM match_participants mp JOIN matches m ON m.id = mp.match_id
	WHERE mp.user_id = $1 AND NOT mp.is_bot AND m.status = 'finished' AND mp.result IS NOT NULL`

func (s *Store) GetProfileAgg(ctx context.Context, userID string) (store.ProfileAgg, error) {
	var a store.ProfileAgg
	err := s.pool.QueryRow(ctx, `SELECT count(*), count(*) FILTER (WHERE mp.result = 'win'),
		COALESCE(sum(mp.kills),0), COALESCE(sum(mp.deaths),0), COALESCE(sum(mp.damage_dealt),0),
		COALESCE(sum(mp.damage_healed),0), COALESCE(sum(mp.orbs_collected),0), COALESCE(sum(mp.distance_m),0) `+profileFrom, userID).
		Scan(&a.Matches, &a.Wins, &a.Kills, &a.Deaths, &a.Damage, &a.Healed, &a.Orbs, &a.DistanceM)
	if err != nil {
		return a, mapErr(err)
	}
	// Partida que mexeu em troféus deixa uma linha 'trophies' no extrato (mesmo com variação 0).
	if err = s.pool.QueryRow(ctx, `SELECT count(*) FROM currency_transactions WHERE user_id=$1 AND currency='trophies' AND reason='match_reward'`, userID).Scan(&a.RankedMatches); err != nil {
		return a, err
	}
	if err = s.pool.QueryRow(ctx, `SELECT COALESCE((SELECT balance FROM wallets WHERE user_id=$1 AND currency='trophies'),0)`, userID).Scan(&a.Trophies); err != nil {
		return a, err
	}
	rows, err := s.pool.Query(ctx, `SELECT mp.car_model, count(*), count(*) FILTER (WHERE mp.result = 'win'),
		(array_agg(mp.skin ORDER BY m.finished_at DESC) FILTER (WHERE mp.skin IS NOT NULL))[1]
		`+profileFrom+` AND mp.car_model IS NOT NULL
		GROUP BY mp.car_model ORDER BY count(*) DESC, max(m.finished_at) DESC, mp.car_model LIMIT 3`, userID)
	if err != nil {
		return a, err
	}
	for rows.Next() {
		var c store.CarUse
		if err = rows.Scan(&c.Model, &c.Matches, &c.Wins, &c.Skin); err != nil {
			rows.Close()
			return a, err
		}
		a.TopCars = append(a.TopCars, c)
	}
	rows.Close()
	if err = rows.Err(); err != nil {
		return a, err
	}
	// Resultados em ordem cronológica (até 5000 mais recentes): últimas 5 e melhor sequência.
	rows, err = s.pool.Query(ctx, `SELECT mp.result `+profileFrom+` ORDER BY m.finished_at DESC, m.id DESC LIMIT 5000`, userID)
	if err != nil {
		return a, err
	}
	var results []string // mais recente primeiro
	for rows.Next() {
		var r string
		if err = rows.Scan(&r); err != nil {
			rows.Close()
			return a, err
		}
		results = append(results, r)
	}
	rows.Close()
	if err = rows.Err(); err != nil {
		return a, err
	}
	a.Recent = results[:min(5, len(results))]
	cur := 0
	for _, r := range results {
		if r == "win" {
			cur++
			a.BestWinStreak = max(a.BestWinStreak, cur)
		} else {
			cur = 0
		}
	}
	return a, nil
}

func (s *Store) ListHistory(ctx context.Context, userID string, limit, offset int) ([]store.HistoryEntry, error) {
	rows, err := s.pool.Query(ctx, `SELECT m.id::text, m.finished_at, m.mode, COALESCE(m.arena,''), m.custom, mp.result,
		COALESCE(mp.placement,0), mp.kills, mp.deaths, mp.damage_dealt, mp.damage_healed, mp.orbs_collected, mp.distance_m, mp.points,
		mp.car_model, mp.skin,
		(SELECT t.amount FROM currency_transactions t WHERE t.user_id = mp.user_id AND t.currency='trophies' AND t.ref_id = m.id LIMIT 1)
		`+profileFrom+` ORDER BY m.finished_at DESC, m.id DESC LIMIT $2 OFFSET $3`, userID, limit, offset)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := []store.HistoryEntry{}
	for rows.Next() {
		var h store.HistoryEntry
		if err = rows.Scan(&h.MatchID, &h.FinishedAt, &h.Mode, &h.Arena, &h.Custom, &h.Result, &h.Placement, &h.Kills, &h.Deaths,
			&h.Damage, &h.Healed, &h.Orbs, &h.DistanceM, &h.Points, &h.CarModel, &h.Skin, &h.TrophyDelta); err != nil {
			return nil, err
		}
		out = append(out, h)
	}
	return out, rows.Err()
}
