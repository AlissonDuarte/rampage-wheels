package pg

import (
	"context"
	"errors"
	"time"

	"github.com/jackc/pgx/v5"

	"github.com/clashofcars/backend/internal/domain"
	"github.com/clashofcars/backend/internal/store"
)

type queryer interface {
	Query(ctx context.Context, sql string, args ...any) (pgx.Rows, error)
	QueryRow(ctx context.Context, sql string, args ...any) pgx.Row
}

const roomCols = `id::text, code, host_id::text, mode, arena, fill_bots, bot_difficulty, min_cars, state,
	COALESCE(match_id::text,''), created_at, expires_at`

func scanRoom(row pgx.Row) (domain.Room, error) {
	var r domain.Room
	err := row.Scan(&r.ID, &r.Code, &r.HostID, &r.Mode, &r.Arena, &r.FillBots, &r.BotDifficulty, &r.MinCars,
		&r.State, &r.MatchID, &r.CreatedAt, &r.ExpiresAt)
	return r, mapErr(err)
}

func loadPlayers(ctx context.Context, q queryer, r *domain.Room) error {
	rows, err := q.Query(ctx,
		`SELECT rp.user_id::text, COALESCE(p.nickname,''), rp.joined_at
		 FROM room_players rp LEFT JOIN profiles p ON p.user_id = rp.user_id
		 WHERE rp.room_id = $1 ORDER BY rp.joined_at, rp.user_id`, r.ID)
	if err != nil {
		return err
	}
	defer rows.Close()
	r.Players = nil
	for rows.Next() {
		var p domain.RoomPlayer
		if err := rows.Scan(&p.UserID, &p.Name, &p.JoinedAt); err != nil {
			return err
		}
		r.Players = append(r.Players, p)
	}
	return rows.Err()
}

// lockRoom trava a linha da sala. Lobby vencido conta como inexistente.
func lockRoom(ctx context.Context, tx pgx.Tx, code string, now time.Time) (domain.Room, error) {
	r, err := scanRoom(tx.QueryRow(ctx, `SELECT `+roomCols+` FROM rooms WHERE code = $1 FOR UPDATE`, code))
	if err != nil {
		return domain.Room{}, err
	}
	if r.State == domain.RoomLobby && !r.ExpiresAt.After(now) {
		return domain.Room{}, store.ErrNotFound
	}
	return r, nil
}

// lockUser serializa as operações de entrada do mesmo jogador (criar ou entrar
// ao mesmo tempo em duas salas).
func lockUser(ctx context.Context, tx pgx.Tx, userID string) error {
	_, err := tx.Exec(ctx, `SELECT pg_advisory_xact_lock(hashtext($1))`, "room:"+userID)
	return err
}

func inOtherLobby(ctx context.Context, tx pgx.Tx, userID, exceptRoomID string, now time.Time) (bool, error) {
	var one int
	err := tx.QueryRow(ctx,
		`SELECT 1 FROM room_players rp JOIN rooms r ON r.id = rp.room_id
		 WHERE rp.user_id = $1 AND r.state = 'lobby' AND r.expires_at > $2 AND r.id::text <> $3 LIMIT 1`,
		userID, now, exceptRoomID).Scan(&one)
	if errors.Is(err, pgx.ErrNoRows) {
		return false, nil
	}
	return err == nil, err
}

func (s *Store) CreateRoom(ctx context.Context, r domain.Room, now time.Time, ttl time.Duration) (domain.Room, error) {
	tx, err := s.pool.Begin(ctx)
	if err != nil {
		return domain.Room{}, err
	}
	defer tx.Rollback(ctx)
	if err := lockUser(ctx, tx, r.HostID); err != nil {
		return domain.Room{}, err
	}
	if busy, err := inOtherLobby(ctx, tx, r.HostID, "", now); err != nil {
		return domain.Room{}, err
	} else if busy {
		return domain.Room{}, store.ErrAlreadyInRoom
	}
	// Libera o código de uma sala vencida que ainda não foi varrida.
	if _, err := tx.Exec(ctx, `DELETE FROM rooms WHERE code = $1 AND state = 'lobby' AND expires_at <= $2`, r.Code, now); err != nil {
		return domain.Room{}, err
	}
	var id string
	err = tx.QueryRow(ctx,
		`INSERT INTO rooms (code, host_id, mode, arena, fill_bots, bot_difficulty, min_cars, created_at, updated_at, expires_at)
		 VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$8,$9) RETURNING id::text`,
		r.Code, r.HostID, string(r.Mode), r.Arena, r.FillBots, string(r.BotDifficulty), r.MinCars, now, now.Add(ttl)).Scan(&id)
	if err != nil {
		if isUniqueViolation(err) {
			return domain.Room{}, store.ErrCodeTaken
		}
		return domain.Room{}, err
	}
	if _, err := tx.Exec(ctx, `INSERT INTO room_players (room_id, user_id) VALUES ($1,$2)`, id, r.HostID); err != nil {
		return domain.Room{}, err
	}
	out, err := scanRoom(tx.QueryRow(ctx, `SELECT `+roomCols+` FROM rooms WHERE id = $1`, id))
	if err != nil {
		return domain.Room{}, err
	}
	if err := loadPlayers(ctx, tx, &out); err != nil {
		return domain.Room{}, err
	}
	return out, tx.Commit(ctx)
}

func (s *Store) JoinRoom(ctx context.Context, code, userID string, maxCars int, now time.Time, ttl time.Duration) (domain.Room, error) {
	tx, err := s.pool.Begin(ctx)
	if err != nil {
		return domain.Room{}, err
	}
	defer tx.Rollback(ctx)
	if err := lockUser(ctx, tx, userID); err != nil {
		return domain.Room{}, err
	}
	r, err := lockRoom(ctx, tx, code, now)
	if err != nil {
		return domain.Room{}, err
	}
	if err := loadPlayers(ctx, tx, &r); err != nil {
		return domain.Room{}, err
	}
	for _, p := range r.Players {
		if p.UserID == userID { // já está: não muda nada
			return r, nil
		}
	}
	if r.State != domain.RoomLobby {
		return domain.Room{}, store.ErrRoomStarted
	}
	limit := maxCars
	if r.Mode == domain.ModeDuo {
		limit = 2 * maxCars
	}
	if len(r.Players) >= limit {
		return domain.Room{}, store.ErrRoomFull
	}
	if busy, err := inOtherLobby(ctx, tx, userID, r.ID, now); err != nil {
		return domain.Room{}, err
	} else if busy {
		return domain.Room{}, store.ErrAlreadyInRoom
	}
	if _, err := tx.Exec(ctx, `INSERT INTO room_players (room_id, user_id) VALUES ($1,$2)`, r.ID, userID); err != nil {
		return domain.Room{}, err
	}
	if _, err := tx.Exec(ctx, `UPDATE rooms SET expires_at = $2, updated_at = $3 WHERE id = $1`, r.ID, now.Add(ttl), now); err != nil {
		return domain.Room{}, err
	}
	r.ExpiresAt = now.Add(ttl)
	if err := loadPlayers(ctx, tx, &r); err != nil {
		return domain.Room{}, err
	}
	return r, tx.Commit(ctx)
}

func (s *Store) LeaveRoom(ctx context.Context, code, userID string, now time.Time, ttl time.Duration) (bool, error) {
	tx, err := s.pool.Begin(ctx)
	if err != nil {
		return false, err
	}
	defer tx.Rollback(ctx)
	r, err := lockRoom(ctx, tx, code, now)
	if err != nil {
		return false, err
	}
	if r.State != domain.RoomLobby {
		return false, store.ErrRoomStarted
	}
	tag, err := tx.Exec(ctx, `DELETE FROM room_players WHERE room_id = $1 AND user_id = $2`, r.ID, userID)
	if err != nil {
		return false, err
	}
	if tag.RowsAffected() == 0 {
		return false, store.ErrNotFound
	}
	if err := loadPlayers(ctx, tx, &r); err != nil {
		return false, err
	}
	if len(r.Players) == 0 {
		if _, err := tx.Exec(ctx, `DELETE FROM rooms WHERE id = $1`, r.ID); err != nil {
			return false, err
		}
		return true, tx.Commit(ctx)
	}
	host := r.HostID
	if host == userID {
		host = r.Players[0].UserID
	}
	if _, err := tx.Exec(ctx, `UPDATE rooms SET host_id = $2, expires_at = $3, updated_at = $4 WHERE id = $1`,
		r.ID, host, now.Add(ttl), now); err != nil {
		return false, err
	}
	return false, tx.Commit(ctx)
}

func (s *Store) LeaveLobbies(ctx context.Context, userID string, now time.Time, ttl time.Duration) error {
	rows, err := s.pool.Query(ctx,
		`SELECT r.code FROM room_players rp JOIN rooms r ON r.id = rp.room_id
		 WHERE rp.user_id = $1 AND r.state = 'lobby'`, userID)
	if err != nil {
		return err
	}
	var codes []string
	for rows.Next() {
		var c string
		if err := rows.Scan(&c); err != nil {
			rows.Close()
			return err
		}
		codes = append(codes, c)
	}
	rows.Close()
	if err := rows.Err(); err != nil {
		return err
	}
	for _, c := range codes {
		// uma transação por sala: nunca prende duas salas ao mesmo tempo
		if _, err := s.LeaveRoom(ctx, c, userID, now, ttl); err != nil &&
			!errors.Is(err, store.ErrNotFound) && !errors.Is(err, store.ErrRoomStarted) {
			return err
		}
	}
	return nil
}

func (s *Store) GetRoom(ctx context.Context, code string, now time.Time) (domain.Room, error) {
	r, err := scanRoom(s.pool.QueryRow(ctx, `SELECT `+roomCols+` FROM rooms WHERE code = $1`, code))
	if err != nil {
		return domain.Room{}, err
	}
	if r.State == domain.RoomLobby && !r.ExpiresAt.After(now) {
		return domain.Room{}, store.ErrNotFound
	}
	return r, loadPlayers(ctx, s.pool, &r)
}

func (s *Store) GetRoomByUser(ctx context.Context, userID string, now time.Time) (domain.Room, error) {
	r, err := scanRoom(s.pool.QueryRow(ctx,
		`SELECT `+prefixed("r", roomCols)+` FROM rooms r JOIN room_players rp ON rp.room_id = r.id
		 WHERE rp.user_id = $1 AND r.state = 'lobby' AND r.expires_at > $2 ORDER BY r.created_at DESC LIMIT 1`, userID, now))
	if err != nil {
		return domain.Room{}, err
	}
	return r, loadPlayers(ctx, s.pool, &r)
}

// prefixed põe o alias da tabela nas colunas de roomCols (sem ambiguidade com
// room_players).
func prefixed(alias, _ string) string {
	return alias + `.id::text, ` + alias + `.code, ` + alias + `.host_id::text, ` + alias + `.mode, ` + alias + `.arena, ` +
		alias + `.fill_bots, ` + alias + `.bot_difficulty, ` + alias + `.min_cars, ` + alias + `.state, COALESCE(` +
		alias + `.match_id::text,''), ` + alias + `.created_at, ` + alias + `.expires_at`
}

func (s *Store) LockRoomForStart(ctx context.Context, code, userID string, now time.Time, validate func(domain.Room) error) (domain.Room, error) {
	tx, err := s.pool.Begin(ctx)
	if err != nil {
		return domain.Room{}, err
	}
	defer tx.Rollback(ctx)
	r, err := lockRoom(ctx, tx, code, now)
	if err != nil {
		return domain.Room{}, err
	}
	if err := loadPlayers(ctx, tx, &r); err != nil {
		return domain.Room{}, err
	}
	member := false
	for _, p := range r.Players {
		member = member || p.UserID == userID
	}
	if !member {
		return domain.Room{}, store.ErrNotFound
	}
	if r.HostID != userID {
		return domain.Room{}, store.ErrNotHost
	}
	if r.State != domain.RoomLobby {
		return domain.Room{}, store.ErrRoomStarted
	}
	if validate != nil {
		if err := validate(r); err != nil {
			return domain.Room{}, err
		}
	}
	if _, err := tx.Exec(ctx, `UPDATE rooms SET state = 'starting', updated_at = $2 WHERE id = $1`, r.ID, now); err != nil {
		return domain.Room{}, err
	}
	r.State = domain.RoomStarting
	return r, tx.Commit(ctx)
}

func (s *Store) FinishRoomStart(ctx context.Context, code, matchID string) error {
	_, err := s.pool.Exec(ctx,
		`UPDATE rooms SET state = 'started', match_id = $2, updated_at = now() WHERE code = $1 AND state = 'starting'`, code, matchID)
	return err
}

func (s *Store) ReopenRoom(ctx context.Context, code string, now time.Time, ttl time.Duration) error {
	_, err := s.pool.Exec(ctx,
		`UPDATE rooms SET state = 'lobby', expires_at = $2, updated_at = $3 WHERE code = $1 AND state = 'starting'`,
		code, now.Add(ttl), now)
	return err
}

func (s *Store) SweepRooms(ctx context.Context, now, startedBefore time.Time) (int64, error) {
	tag, err := s.pool.Exec(ctx,
		`DELETE FROM rooms WHERE (state = 'lobby' AND expires_at <= $1)
		   OR (state = 'starting' AND updated_at < $1 - interval '5 minutes')
		   OR (state = 'started' AND updated_at < $2)`, now, startedBefore)
	if err != nil {
		return 0, err
	}
	return tag.RowsAffected(), nil
}
