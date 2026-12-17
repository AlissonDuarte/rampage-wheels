package pg

import (
	"context"
	"errors"

	"github.com/clashofcars/backend/internal/domain"
	"github.com/clashofcars/backend/internal/store"
)

func (s *Store) SendFriendRequest(ctx context.Context, senderID, receiverID string) (domain.FriendRequest, error) {
	if senderID == receiverID {
		return domain.FriendRequest{}, errors.New("não é possível adicionar a si mesmo")
	}
	var fr domain.FriendRequest
	err := s.pool.QueryRow(ctx,
		`INSERT INTO friend_requests (sender_id, receiver_id) VALUES ($1,$2)
		 ON CONFLICT (sender_id, receiver_id)
		 DO UPDATE SET status = 'pending', created_at = now(), responded_at = NULL
		 RETURNING id::text, sender_id::text, receiver_id::text, status, created_at`,
		senderID, receiverID).
		Scan(&fr.ID, &fr.SenderID, &fr.ReceiverID, &fr.Status, &fr.CreatedAt)
	if err != nil {
		return domain.FriendRequest{}, err
	}
	return fr, nil
}

func (s *Store) ListIncomingRequests(ctx context.Context, userID string) ([]domain.FriendRequest, error) {
	rows, err := s.pool.Query(ctx,
		`SELECT id::text, sender_id::text, receiver_id::text, status, created_at
		 FROM friend_requests WHERE receiver_id = $1 AND status = 'pending' ORDER BY created_at DESC`, userID)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	var out []domain.FriendRequest
	for rows.Next() {
		var fr domain.FriendRequest
		if err := rows.Scan(&fr.ID, &fr.SenderID, &fr.ReceiverID, &fr.Status, &fr.CreatedAt); err != nil {
			return nil, err
		}
		out = append(out, fr)
	}
	return out, rows.Err()
}

func (s *Store) AcceptFriendRequest(ctx context.Context, requestID, userID string) error {
	tx, err := s.pool.Begin(ctx)
	if err != nil {
		return err
	}
	defer tx.Rollback(ctx)

	var senderID, receiverID, status string
	err = tx.QueryRow(ctx,
		`SELECT sender_id::text, receiver_id::text, status FROM friend_requests WHERE id = $1 FOR UPDATE`, requestID).
		Scan(&senderID, &receiverID, &status)
	if err != nil {
		return mapErr(err)
	}
	if status != string(domain.FriendRequestPending) {
		return errors.New("pedido não está mais pendente")
	}
	if receiverID != userID {
		return store.ErrNotFound
	}

	if _, err := tx.Exec(ctx,
		`UPDATE friend_requests SET status = 'accepted', responded_at = now() WHERE id = $1`, requestID); err != nil {
		return err
	}
	if _, err := tx.Exec(ctx,
		`INSERT INTO friends (user_id, friend_id) VALUES ($1,$2),($2,$1) ON CONFLICT DO NOTHING`,
		senderID, receiverID); err != nil {
		return err
	}
	return tx.Commit(ctx)
}

func (s *Store) RejectFriendRequest(ctx context.Context, requestID, userID string) error {
	tag, err := s.pool.Exec(ctx,
		`UPDATE friend_requests SET status = 'rejected', responded_at = now()
		 WHERE id = $1 AND receiver_id = $2 AND status = 'pending'`, requestID, userID)
	if err != nil {
		return err
	}
	if tag.RowsAffected() == 0 {
		return store.ErrNotFound
	}
	return nil
}

func (s *Store) ListFriends(ctx context.Context, userID string) ([]domain.Profile, error) {
	rows, err := s.pool.Query(ctx,
		`SELECT p.user_id::text, p.nickname, p.level, p.xp, p.avatar, p.country, p.created_at
		 FROM friends f JOIN profiles p ON p.user_id = f.friend_id
		 WHERE f.user_id = $1 ORDER BY p.nickname`, userID)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	var out []domain.Profile
	for rows.Next() {
		var p domain.Profile
		if err := rows.Scan(&p.UserID, &p.Nickname, &p.Level, &p.XP, &p.Avatar, &p.Country, &p.CreatedAt); err != nil {
			return nil, err
		}
		out = append(out, p)
	}
	return out, rows.Err()
}

func (s *Store) RemoveFriend(ctx context.Context, userID, friendID string) error {
	tag, err := s.pool.Exec(ctx,
		`DELETE FROM friends WHERE (user_id = $1 AND friend_id = $2) OR (user_id = $2 AND friend_id = $1)`,
		userID, friendID)
	if err != nil {
		return err
	}
	if tag.RowsAffected() == 0 {
		return store.ErrNotFound
	}
	return nil
}
