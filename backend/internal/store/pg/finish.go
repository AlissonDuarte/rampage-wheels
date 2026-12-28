package pg

import (
	"context"
	"fmt"
	"github.com/clashofcars/backend/internal/profile"
	"github.com/clashofcars/backend/internal/scoring"
	"github.com/clashofcars/backend/internal/store"
	"time"
)

type finalRow struct {
	id    string
	user  *string
	car   int
	role  string
	bot   bool
	model *int
	skin  *string
	guest bool // sem conta registrada: não recebe recompensa nem estatística
	stats scoring.Stats
}

func (s *Store) FinishMatch(ctx context.Context, matchID string, seats []store.FinalSeat, cfg scoring.Config) (bool, error) {
	tx, err := s.pool.Begin(ctx)
	if err != nil {
		return false, err
	}
	defer tx.Rollback(ctx)
	var status string
	err = tx.QueryRow(ctx, `SELECT status FROM matches WHERE id=$1 FOR UPDATE`, matchID).Scan(&status)
	if err != nil {
		return false, mapErr(err)
	}
	if status == "finished" {
		return true, nil
	}
	if status != "ready" && status != "in_progress" {
		return false, store.ErrMatchClosed
	}
	rows, err := tx.Query(ctx, `SELECT mp.id::text,mp.user_id::text,mp.car_index,mp.role,mp.is_bot,COALESCE(u.provider='guest',false) FROM match_participants mp LEFT JOIN users u ON u.id=mp.user_id WHERE mp.match_id=$1`, matchID)
	if err != nil {
		return false, err
	}
	var all []finalRow
	for rows.Next() {
		var p finalRow
		if err = rows.Scan(&p.id, &p.user, &p.car, &p.role, &p.bot, &p.guest); err != nil {
			rows.Close()
			return false, err
		}
		all = append(all, p)
	}
	err = rows.Err()
	rows.Close()
	if err != nil {
		return false, err
	}
	if len(all) == 0 || len(all) != len(seats) {
		return false, store.ErrInvalidResult
	}
	bySeat := map[string]scoring.Stats{}
	carBySeat := map[string]store.FinalSeat{}
	for _, p := range seats {
		k := fmt.Sprintf("%d:%s", p.CarIndex, p.Role)
		if _, ok := bySeat[k]; ok {
			return false, store.ErrInvalidResult
		}
		if !scoring.Plausible(p.Stats, cfg) {
			return false, store.ErrInvalidResult
		}
		if p.CarModel != nil && (*p.CarModel < 0 || *p.CarModel >= profile.MaxCarModel) {
			return false, store.ErrInvalidResult
		}
		if p.Skin != nil && !profile.ValidSkin(*p.Skin) {
			return false, store.ErrInvalidResult
		}
		bySeat[k] = p.Stats
		carBySeat[k] = p
	}
	calc := make([]scoring.Participant, 0, len(all))
	for i := range all {
		p := &all[i]
		k := fmt.Sprintf("%d:%s", p.car, p.role)
		v, ok := bySeat[k]
		if !ok {
			return false, store.ErrInvalidResult
		}
		delete(bySeat, k)
		p.stats = v
		if seat := carBySeat[k]; !p.bot {
			p.model, p.skin = seat.CarModel, seat.Skin
		}
		calc = append(calc, scoring.Participant{ID: p.id, CarIndex: p.car, IsBot: p.bot, Stats: v})
		if !p.bot && p.user == nil {
			return false, store.ErrInvalidResult
		}
	}
	result, err := scoring.Calculate(calc, cfg)
	if err != nil {
		return false, store.ErrInvalidResult
	}
	var finishedAt time.Time
	if err = tx.QueryRow(ctx, `UPDATE matches SET status='finished',finished_at=now() WHERE id=$1 RETURNING finished_at`, matchID).Scan(&finishedAt); err != nil {
		return false, err
	}
	for i, p := range all {
		r := result[i]
		st := p.stats
		resultName := "loss"
		if r.Placement == 1 {
			resultName = "win"
		}
		// Partidas nao concedem XP, moedas, gemas nem trofeus (ganhos apenas via check-in diario e missoes).
		_, err = tx.Exec(ctx, `UPDATE match_participants SET kills=$2,deaths=$3,distance_m=$4,damage_dealt=$5,damage_healed=$6,orbs_collected=$7,placement=$8,points=0,result=$9,car_model=$10,skin=$11 WHERE id=$1`, p.id, st.Kills, st.Deaths, st.DistanceM, st.DamageDealt, st.DamageHealed, st.OrbsCollected, r.Placement, resultName, p.model, p.skin)
		if err != nil {
			return false, err
		}
		if p.bot || p.guest {
			continue // bots e convidados ficam só no registro da partida
		}
		wins := 0
		if r.Placement == 1 {
			wins = 1
		}
		_, err = tx.Exec(ctx, `UPDATE player_stats SET matches=matches+1,wins=wins+$2,kills=kills+$3,deaths=deaths+$4,distance_m=distance_m+$5,damage=damage+$6,damage_healed=damage_healed+$7,orbs_collected=orbs_collected+$8 WHERE user_id=$1`, *p.user, wins, st.Kills, st.Deaths, st.DistanceM, st.DamageDealt, st.DamageHealed, st.OrbsCollected)
		if err != nil {
			return false, err
		}
		// Apenas progresso das missoes diarias (sem XP, moedas, gemas ou trofeus por partida).
		if err = addMissionProgress(ctx, tx, *p.user, finishedAt, st.Kills, st.OrbsCollected); err != nil {
			return false, err
		}
	}
	return false, tx.Commit(ctx)
}
