package pg

import (
	"context"
	"encoding/json"

	"github.com/clashofcars/backend/internal/domain"
	"github.com/clashofcars/backend/internal/store"
)

func unmarshalJSON(b []byte, dst any) error {
	if len(b) == 0 {
		return nil
	}
	return json.Unmarshal(b, dst)
}

// ---- Garagem ----

func (s *Store) ListCars(ctx context.Context) ([]domain.Car, error) {
	rows, err := s.pool.Query(ctx,
		`SELECT id, name, description, stats, sort_order FROM cars ORDER BY sort_order`)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	var cars []domain.Car
	for rows.Next() {
		var c domain.Car
		var statsJSON []byte
		if err := rows.Scan(&c.ID, &c.Name, &c.Description, &statsJSON, &c.SortOrder); err != nil {
			return nil, err
		}
		c.Stats = map[string]any{}
		_ = unmarshalJSON(statsJSON, &c.Stats)
		cars = append(cars, c)
	}
	return cars, rows.Err()
}

func (s *Store) ListPlayerCars(ctx context.Context, userID string) ([]domain.PlayerCar, error) {
	rows, err := s.pool.Query(ctx,
		`SELECT car_id, unlocked_at, equipped FROM player_cars WHERE user_id = $1 ORDER BY unlocked_at`, userID)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	var out []domain.PlayerCar
	for rows.Next() {
		var pc domain.PlayerCar
		if err := rows.Scan(&pc.CarID, &pc.UnlockedAt, &pc.Equipped); err != nil {
			return nil, err
		}
		out = append(out, pc)
	}
	return out, rows.Err()
}

// EquipCar equipa um carro do catálogo. Placeholder: equipar desbloqueia
// automaticamente (não há fluxo de compra nesta entrega).
func (s *Store) EquipCar(ctx context.Context, userID, carID string) error {
	tx, err := s.pool.Begin(ctx)
	if err != nil {
		return err
	}
	defer tx.Rollback(ctx)

	var exists bool
	err = tx.QueryRow(ctx, `SELECT EXISTS(SELECT 1 FROM cars WHERE id = $1)`, carID).Scan(&exists)
	if err != nil {
		return err
	}
	if !exists {
		return store.ErrNotFound
	}

	if _, err := tx.Exec(ctx,
		`INSERT INTO player_cars (user_id, car_id, equipped) VALUES ($1,$2,true)
		 ON CONFLICT (user_id, car_id) DO UPDATE SET equipped = true`, userID, carID); err != nil {
		return err
	}
	if _, err := tx.Exec(ctx,
		`UPDATE player_cars SET equipped = false WHERE user_id = $1 AND car_id <> $2`, userID, carID); err != nil {
		return err
	}
	return tx.Commit(ctx)
}

// ---- Carteiras ----

func (s *Store) GetWallets(ctx context.Context, userID string) ([]domain.Wallet, error) {
	rows, err := s.pool.Query(ctx,
		`SELECT currency, balance FROM wallets WHERE user_id = $1 ORDER BY currency`, userID)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	var out []domain.Wallet
	for rows.Next() {
		var w domain.Wallet
		if err := rows.Scan(&w.Currency, &w.Balance); err != nil {
			return nil, err
		}
		w.UserID = userID
		out = append(out, w)
	}
	return out, rows.Err()
}

// Credit credita moeda na carteira e registra o ledger, atomicamente.
func (s *Store) Credit(ctx context.Context, userID string, currency domain.Currency, amount int64, reason string) (int64, error) {
	tx, err := s.pool.Begin(ctx)
	if err != nil {
		return 0, err
	}
	defer tx.Rollback(ctx)

	var balance int64
	err = tx.QueryRow(ctx,
		`INSERT INTO wallets (user_id, currency, balance) VALUES ($1,$2,$3)
		 ON CONFLICT (user_id, currency) DO UPDATE SET balance = wallets.balance + EXCLUDED.balance
		 RETURNING balance`, userID, string(currency), amount).Scan(&balance)
	if err != nil {
		return 0, err
	}
	if _, err := tx.Exec(ctx,
		`INSERT INTO currency_transactions (user_id, currency, amount, reason, balance_after)
		 VALUES ($1,$2,$3,$4,$5)`, userID, string(currency), amount, reason, balance); err != nil {
		return 0, err
	}
	return balance, tx.Commit(ctx)
}
