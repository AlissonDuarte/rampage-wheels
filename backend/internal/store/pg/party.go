package pg

import (
	"context"
	"errors"

	"github.com/clashofcars/backend/internal/domain"
	"github.com/clashofcars/backend/internal/store"
)

func (s *Store) CreateParty(ctx context.Context, leaderID, code string) (domain.Party, error) {
	tx, err := s.pool.Begin(ctx)
	if err != nil {
		return domain.Party{}, err
	}
	defer tx.Rollback(ctx)

	var p domain.Party
	err = tx.QueryRow(ctx,
		`INSERT INTO parties (leader_id, code) VALUES ($1,$2)
		 RETURNING id::text, code, leader_id::text, status, max_size, created_at`,
		leaderID, code).
		Scan(&p.ID, &p.Code, &p.LeaderID, &p.Status, &p.MaxSize, &p.CreatedAt)
	if err != nil {
		return domain.Party{}, err
	}
	if _, err := tx.Exec(ctx,
		`INSERT INTO party_members (party_id, user_id, role) VALUES ($1,$2,'leader')`, p.ID, leaderID); err != nil {
		return domain.Party{}, err
	}
	return p, tx.Commit(ctx)
}

func (s *Store) GetPartyByCode(ctx context.Context, code string) (domain.Party, error) {
	return s.scanParty(s.pool.QueryRow(ctx,
		`SELECT id::text, code, leader_id::text, status, max_size, created_at
		 FROM parties WHERE code = $1 AND status <> 'closed'`, code))
}

func (s *Store) GetPartyByID(ctx context.Context, id string) (domain.Party, error) {
	return s.scanParty(s.pool.QueryRow(ctx,
		`SELECT id::text, code, leader_id::text, status, max_size, created_at
		 FROM parties WHERE id = $1`, id))
}

func (s *Store) scanParty(row interface{ Scan(...any) error }) (domain.Party, error) {
	var p domain.Party
	err := row.Scan(&p.ID, &p.Code, &p.LeaderID, &p.Status, &p.MaxSize, &p.CreatedAt)
	return p, mapErr(err)
}

func (s *Store) GetPartyByUser(ctx context.Context, userID string) (domain.Party, []domain.PartyMember, error) {
	var partyID string
	err := s.pool.QueryRow(ctx,
		`SELECT p.id::text FROM party_members m
		 JOIN parties p ON p.id = m.party_id
		 WHERE m.user_id = $1 AND p.status <> 'closed'`, userID).Scan(&partyID)
	if err != nil {
		return domain.Party{}, nil, mapErr(err)
	}
	p, err := s.GetPartyByID(ctx, partyID)
	if err != nil {
		return domain.Party{}, nil, err
	}
	members, err := s.GetPartyMembers(ctx, partyID)
	return p, members, err
}

func (s *Store) GetPartyMembers(ctx context.Context, partyID string) ([]domain.PartyMember, error) {
	rows, err := s.pool.Query(ctx,
		`SELECT user_id::text, role, ready FROM party_members WHERE party_id = $1 ORDER BY joined_at`, partyID)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	var out []domain.PartyMember
	for rows.Next() {
		var m domain.PartyMember
		if err := rows.Scan(&m.UserID, &m.Role, &m.Ready); err != nil {
			return nil, err
		}
		out = append(out, m)
	}
	return out, rows.Err()
}

func (s *Store) JoinParty(ctx context.Context, partyID, userID string) error {
	tx, err := s.pool.Begin(ctx)
	if err != nil {
		return err
	}
	defer tx.Rollback(ctx)

	var status string
	var maxSize int
	err = tx.QueryRow(ctx,
		`SELECT status, max_size FROM parties WHERE id = $1 FOR UPDATE`, partyID).Scan(&status, &maxSize)
	if err != nil {
		return mapErr(err)
	}
	if status != string(domain.PartyOpen) {
		return errors.New("party não está aberta para entrada")
	}
	var count int
	if err := tx.QueryRow(ctx,
		`SELECT COUNT(*) FROM party_members WHERE party_id = $1`, partyID).Scan(&count); err != nil {
		return err
	}
	if count >= maxSize {
		return errors.New("party está cheia")
	}
	_, err = tx.Exec(ctx,
		`INSERT INTO party_members (party_id, user_id, role) VALUES ($1,$2,'member')
		 ON CONFLICT DO NOTHING`, partyID, userID)
	if err != nil {
		return err
	}
	return tx.Commit(ctx)
}

func (s *Store) LeaveParty(ctx context.Context, partyID, userID string) error {
	tx, err := s.pool.Begin(ctx)
	if err != nil {
		return err
	}
	defer tx.Rollback(ctx)

	var role string
	err = tx.QueryRow(ctx,
		`SELECT role FROM party_members WHERE party_id = $1 AND user_id = $2 FOR UPDATE`, partyID, userID).Scan(&role)
	if err != nil {
		return mapErr(err)
	}
	if _, err := tx.Exec(ctx,
		`DELETE FROM party_members WHERE party_id = $1 AND user_id = $2`, partyID, userID); err != nil {
		return err
	}

	if role == "leader" {
		// Líder sai: fecha a party e remove os demais (duo fechado).
		if _, err := tx.Exec(ctx, `DELETE FROM party_members WHERE party_id = $1`, partyID); err != nil {
			return err
		}
		if _, err := tx.Exec(ctx,
			`UPDATE parties SET status = 'closed', closed_at = now() WHERE id = $1`, partyID); err != nil {
			return err
		}
	} else {
		var remaining int
		if err := tx.QueryRow(ctx,
			`SELECT COUNT(*) FROM party_members WHERE party_id = $1`, partyID).Scan(&remaining); err != nil {
			return err
		}
		if remaining == 0 {
			if _, err := tx.Exec(ctx,
				`UPDATE parties SET status = 'closed', closed_at = now() WHERE id = $1`, partyID); err != nil {
				return err
			}
		}
	}
	return tx.Commit(ctx)
}

func (s *Store) SetPartyReady(ctx context.Context, partyID, userID string, ready bool) error {
	tag, err := s.pool.Exec(ctx,
		`UPDATE party_members SET ready = $3 WHERE party_id = $1 AND user_id = $2`, partyID, userID, ready)
	if err != nil {
		return err
	}
	if tag.RowsAffected() == 0 {
		return store.ErrNotFound
	}
	return nil
}

func (s *Store) SetPartyStatus(ctx context.Context, partyID string, status domain.PartyStatus) error {
	_, err := s.pool.Exec(ctx, `UPDATE parties SET status = $2 WHERE id = $1`, partyID, string(status))
	return err
}
