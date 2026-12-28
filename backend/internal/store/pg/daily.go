package pg

import (
	"context"
	"errors"
	"time"

	"github.com/jackc/pgx/v5"

	"github.com/clashofcars/backend/internal/daily"
	"github.com/clashofcars/backend/internal/domain"
	"github.com/clashofcars/backend/internal/store"
)

func (s *Store) GetDaily(ctx context.Context, userID string, now time.Time) (store.DailyState, error) {
	out := store.DailyState{Missions: map[string]store.MissionState{}}
	var last string
	var lastDay int
	err := s.pool.QueryRow(ctx, `SELECT last_claim_date::text,last_day FROM daily_logins WHERE user_id=$1`, userID).Scan(&last, &lastDay)
	if err != nil && !errors.Is(err, pgx.ErrNoRows) {
		return out, err
	}
	out.LoginDay, out.LoginClaimed = daily.Login(last, lastDay, now)

	rows, err := s.pool.Query(ctx, `SELECT mission_id,progress,claimed_at IS NOT NULL FROM daily_missions WHERE user_id=$1 AND day=$2::date`, userID, daily.Day(now))
	if err != nil {
		return out, err
	}
	defer rows.Close()
	for rows.Next() {
		var id string
		var m store.MissionState
		if err := rows.Scan(&id, &m.Progress, &m.Claimed); err != nil {
			return out, err
		}
		out.Missions[id] = m
	}
	return out, rows.Err()
}

// ClaimDailyLogin paga o bônus do dia. O lock na linha do jogador serializa
// chamadas simultâneas: só a primeira paga.
func (s *Store) ClaimDailyLogin(ctx context.Context, userID string, now time.Time) (store.DailyClaim, error) {
	var none store.DailyClaim
	tx, err := s.pool.Begin(ctx)
	if err != nil {
		return none, err
	}
	defer tx.Rollback(ctx)

	// Linha inicial com data antiga (nunca é "ontem"), para haver o que travar.
	if _, err = tx.Exec(ctx, `INSERT INTO daily_logins(user_id,last_claim_date,last_day) VALUES($1,'1970-01-01',7) ON CONFLICT(user_id) DO NOTHING`, userID); err != nil {
		return none, err
	}
	var last string
	var lastDay int
	if err = tx.QueryRow(ctx, `SELECT last_claim_date::text,last_day FROM daily_logins WHERE user_id=$1 FOR UPDATE`, userID).Scan(&last, &lastDay); err != nil {
		return none, err
	}
	day, claimed := daily.Login(last, lastDay, now)
	if claimed {
		return none, store.ErrAlreadyClaimed
	}
	if _, err = tx.Exec(ctx, `UPDATE daily_logins SET last_claim_date=$2::date,last_day=$3 WHERE user_id=$1`, userID, daily.Day(now), day); err != nil {
		return none, err
	}
	return payDaily(ctx, tx, userID, daily.LoginRewards[day-1], "daily_login")
}

// ClaimDailyMission paga uma missão completa de hoje, uma única vez.
func (s *Store) ClaimDailyMission(ctx context.Context, userID, missionID string, now time.Time) (store.DailyClaim, error) {
	var none store.DailyClaim
	m, ok := daily.Find(missionID)
	if !ok {
		return none, store.ErrNotFound
	}
	tx, err := s.pool.Begin(ctx)
	if err != nil {
		return none, err
	}
	defer tx.Rollback(ctx)

	tag, err := tx.Exec(ctx, `UPDATE daily_missions SET claimed_at=$5 WHERE user_id=$1 AND day=$2::date AND mission_id=$3 AND progress>=$4 AND claimed_at IS NULL`,
		userID, daily.Day(now), m.ID, m.Target, now)
	if err != nil {
		return none, err
	}
	if tag.RowsAffected() == 0 {
		return none, store.ErrNotClaimable
	}
	return payDaily(ctx, tx, userID, m.Reward, "daily_mission:"+m.ID)
}

// payDaily credita a carteira, grava o ledger, lê os saldos e faz o commit.
func payDaily(ctx context.Context, tx pgx.Tx, userID string, r daily.Reward, reason string) (store.DailyClaim, error) {
	out := store.DailyClaim{Currency: r.Currency, Amount: r.Amount}
	var bal int64
	err := tx.QueryRow(ctx, `INSERT INTO wallets(user_id,currency,balance) VALUES($1,$2,$3) ON CONFLICT(user_id,currency) DO UPDATE SET balance=wallets.balance+EXCLUDED.balance RETURNING balance`, userID, string(r.Currency), r.Amount).Scan(&bal)
	if err != nil {
		return out, err
	}
	if _, err = tx.Exec(ctx, `INSERT INTO currency_transactions(user_id,currency,amount,reason,balance_after) VALUES($1,$2,$3,$4,$5)`, userID, string(r.Currency), r.Amount, reason, bal); err != nil {
		return out, err
	}
	rows, err := tx.Query(ctx, `SELECT currency,balance FROM wallets WHERE user_id=$1 ORDER BY currency`, userID)
	if err != nil {
		return out, err
	}
	out.Wallets, err = pgx.CollectRows(rows, func(row pgx.CollectableRow) (domain.Wallet, error) {
		w := domain.Wallet{UserID: userID}
		return w, row.Scan(&w.Currency, &w.Balance)
	})
	if err != nil {
		return out, err
	}
	return out, tx.Commit(ctx)
}

// addMissionProgress soma o desempenho de um jogador nas missões do dia em que
// a partida terminou. Roda dentro da transação do FinishMatch.
func addMissionProgress(ctx context.Context, tx pgx.Tx, userID string, finishedAt time.Time, kills, orbs int64) error {
	for _, p := range []struct {
		id string
		n  int64
	}{{daily.MissionPlay, 1}, {daily.MissionKills, kills}, {daily.MissionOrbs, orbs}} {
		if _, err := tx.Exec(ctx, `INSERT INTO daily_missions(user_id,day,mission_id,progress) VALUES($1,$2::date,$3,$4) ON CONFLICT(user_id,day,mission_id) DO UPDATE SET progress=daily_missions.progress+EXCLUDED.progress`,
			userID, daily.Day(finishedAt), p.id, p.n); err != nil {
			return err
		}
	}
	return nil
}

// ReportDailyMissions aceita o aviso do cliente (salas EOS P2P ou partidas com bots)
// para progredir as missões diárias, com limite diário fixado no alvo de cada missão.
func (s *Store) ReportDailyMissions(ctx context.Context, userID string, now time.Time, matches, kills, orbs int64) (store.DailyState, error) {
	var none store.DailyState
	clamp := func(v, maxV int64) int64 {
		if v < 0 {
			return 0
		}
		if v > maxV {
			return maxV
		}
		return v
	}
	deltas := map[string]int64{
		daily.MissionPlay:  clamp(matches, 1),
		daily.MissionKills: clamp(kills, 30),
		daily.MissionOrbs:  clamp(orbs, 30),
	}
	tx, err := s.pool.Begin(ctx)
	if err != nil {
		return none, err
	}
	defer tx.Rollback(ctx)
	day := daily.Day(now)
	for _, m := range daily.Missions {
		n := deltas[m.ID]
		if n <= 0 {
			continue
		}
		if _, err = tx.Exec(ctx,
			`INSERT INTO daily_missions(user_id,day,mission_id,progress) VALUES($1,$2::date,$3,LEAST($4::bigint,$5::bigint))
			 ON CONFLICT(user_id,day,mission_id) DO UPDATE
			 SET progress=LEAST(daily_missions.progress+EXCLUDED.progress,$5::bigint)`,
			userID, day, m.ID, n, m.Target); err != nil {
			return none, err
		}
	}
	if err = tx.Commit(ctx); err != nil {
		return none, err
	}
	return s.GetDaily(ctx, userID, now)
}
