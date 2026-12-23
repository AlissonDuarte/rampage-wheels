package pg

import (
	"context"
	"fmt"
	"github.com/clashofcars/backend/internal/domain"
	"github.com/clashofcars/backend/internal/profile"
	"github.com/clashofcars/backend/internal/rank"
	"github.com/clashofcars/backend/internal/scoring"
	"github.com/clashofcars/backend/internal/store"
	"github.com/jackc/pgx/v5"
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
	var status, mode string
	var custom bool
	err = tx.QueryRow(ctx, `SELECT status, custom, mode FROM matches WHERE id=$1 FOR UPDATE`, matchID).Scan(&status, &custom, &mode)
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
	// Troféus só mudam com gente em carros suficientes.
	humans := make([]domain.MatchParticipant, 0, len(all))
	for _, p := range all {
		humans = append(humans, domain.MatchParticipant{CarIndex: p.car, IsBot: p.bot})
	}
	ranked := !custom && domain.IsRanked(humans) // sala personalizada nunca vale troféus
	soloBonus := !custom && domain.MatchMode(mode) == domain.ModeSolo
	var finishedAt time.Time
	if err = tx.QueryRow(ctx, `UPDATE matches SET status='finished',finished_at=now() WHERE id=$1 RETURNING finished_at`, matchID).Scan(&finishedAt); err != nil {
		return false, err
	}
	// Dano por carro (no duo vale o do carro, não o do assento).
	carDamage := map[int]bool{}
	for _, p := range all {
		carDamage[p.car] = carDamage[p.car] || p.stats.DamageDealt > 0
	}
	for i, p := range all {
		r := result[i]
		st := p.stats
		resultName := "loss"
		if r.Placement == 1 {
			resultName = "win"
		}
		_, err = tx.Exec(ctx, `UPDATE match_participants SET kills=$2,deaths=$3,distance_m=$4,damage_dealt=$5,damage_healed=$6,orbs_collected=$7,placement=$8,points=$9,result=$10,car_model=$11,skin=$12 WHERE id=$1`, p.id, st.Kills, st.Deaths, st.DistanceM, st.DamageDealt, st.DamageHealed, st.OrbsCollected, r.Placement, r.Points, resultName, p.model, p.skin)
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
		reward := int64(r.Points)
		if soloBonus {
			reward = withSoloBonus(reward)
		}
		_, err = tx.Exec(ctx, `UPDATE profiles SET xp=xp+$2,level=1+((xp+$2)/1000)::int WHERE user_id=$1`, *p.user, reward)
		if err != nil {
			return false, err
		}
		// Missões antes das carteiras: mesma ordem de locks do resgate.
		if err = addMissionProgress(ctx, tx, *p.user, finishedAt, st.Kills, st.OrbsCollected); err != nil {
			return false, err
		}
		if err = credit(ctx, tx, *p.user, "coins", reward, matchID); err != nil {
			return false, err
		}
		if ranked {
			if err = applyRank(ctx, tx, *p.user, r.Placement, carDamage[p.car], soloBonus, matchID); err != nil {
				return false, err
			}
		}
	}
	return false, tx.Commit(ctx)
}

// withSoloBonus: a fila solo paga 20% a mais que a duo (arredonda ao inteiro mais próximo).
func withSoloBonus(v int64) int64 { return (v*6 + 2) / 5 }

// applyRank move os troféus conforme a colocação. O lock na carteira garante o
// piso quando duas partidas do mesmo jogador encerram juntas.
func applyRank(ctx context.Context, tx pgx.Tx, userID string, placement int, dealtDamage, soloBonus bool, matchID string) error {
	if _, err := tx.Exec(ctx, `INSERT INTO wallets(user_id,currency,balance) VALUES($1,'trophies',0) ON CONFLICT(user_id,currency) DO NOTHING`, userID); err != nil {
		return err
	}
	var have int64
	if err := tx.QueryRow(ctx, `SELECT balance FROM wallets WHERE user_id=$1 AND currency='trophies' FOR UPDATE`, userID).Scan(&have); err != nil {
		return err
	}
	// O ledger recebe o valor de fato aplicado (pode ser 0 ou negativo).
	delta := rank.Apply(have, placement) - have
	if !dealtDamage && delta > 0 {
		delta = 0 // carro que não causou dano não ganha troféu (perdas continuam)
	}
	if soloBonus && delta > 0 {
		delta = withSoloBonus(delta) // só os ganhos: as perdas são iguais nos dois modos
	}
	return credit(ctx, tx, userID, "trophies", delta, matchID)
}

func credit(ctx context.Context, tx pgx.Tx, userID, currency string, amount int64, matchID string) error {
	var bal int64
	err := tx.QueryRow(ctx, `INSERT INTO wallets(user_id,currency,balance) VALUES($1,$2,$3) ON CONFLICT(user_id,currency) DO UPDATE SET balance=wallets.balance+EXCLUDED.balance RETURNING balance`, userID, currency, amount).Scan(&bal)
	if err != nil {
		return err
	}
	_, err = tx.Exec(ctx, `INSERT INTO currency_transactions(user_id,currency,amount,reason,ref_type,ref_id,balance_after) VALUES($1,$2,$3,'match_reward','match',$4,$5)`, userID, currency, amount, matchID, bal)
	return err
}
