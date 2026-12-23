package pg

import (
	"context"
	"errors"
	"time"

	arenas "github.com/clashofcars/backend/internal/arena"
	"github.com/clashofcars/backend/internal/domain"
	"github.com/clashofcars/backend/internal/store"
)

// ---- Tickets ----

func (s *Store) CreateTicket(ctx context.Context, t domain.MatchmakingTicket) (domain.MatchmakingTicket, error) {
	var partyID any
	if t.PartyID != nil {
		partyID = *t.PartyID
	}
	var prefRole any
	if t.PreferredRole != nil {
		prefRole = string(*t.PreferredRole)
	}
	var expiresAt any
	if t.ExpiresAt != nil {
		expiresAt = *t.ExpiresAt
	}
	err := s.pool.QueryRow(ctx,
		`INSERT INTO matchmaking_tickets (user_id, mode, party_id, preferred_role, status, expires_at)
		 VALUES ($1,$2,$3,$4,'queued',$5)
		 RETURNING id::text, user_id::text, mode, party_id::text, preferred_role, status, created_at, expires_at`,
		t.UserID, string(t.Mode), partyID, prefRole, expiresAt).
		Scan(&t.ID, &t.UserID, &t.Mode, &partyID, &prefRole, &t.Status, &t.CreatedAt, &expiresAt)
	if err != nil {
		return domain.MatchmakingTicket{}, err
	}
	if partyID != nil {
		if s, ok := partyID.(string); ok {
			t.PartyID = &s
		}
	}
	if prefRole != nil {
		if s, ok := prefRole.(string); ok {
			r := domain.MatchRole(s)
			t.PreferredRole = &r
		}
	}
	return t, nil
}

func (s *Store) GetActiveTicket(ctx context.Context, userID string) (domain.MatchmakingTicket, error) {
	var t domain.MatchmakingTicket
	var partyID, prefRole, matchID *string
	var matchedAt, expiresAt *time.Time
	err := s.pool.QueryRow(ctx,
		`SELECT id::text, user_id::text, mode, party_id::text, preferred_role, status, match_id::text, created_at, matched_at, expires_at
		 FROM matchmaking_tickets
		 WHERE user_id = $1 AND status = 'queued'
		 ORDER BY created_at DESC LIMIT 1`, userID).
		Scan(&t.ID, &t.UserID, &t.Mode, &partyID, &prefRole, &t.Status, &matchID, &t.CreatedAt, &matchedAt, &expiresAt)
	if err != nil {
		return domain.MatchmakingTicket{}, mapErr(err)
	}
	return fillTicket(t, partyID, prefRole, matchID, matchedAt, expiresAt), nil
}

// GetLatestTicket retorna o ticket mais recente do usuário, qualquer status.
func (s *Store) GetLatestTicket(ctx context.Context, userID string) (domain.MatchmakingTicket, error) {
	var t domain.MatchmakingTicket
	var partyID, prefRole, matchID *string
	var matchedAt, expiresAt *time.Time
	err := s.pool.QueryRow(ctx,
		`SELECT id::text, user_id::text, mode, party_id::text, preferred_role, status, match_id::text, created_at, matched_at, expires_at
		 FROM matchmaking_tickets
		 WHERE user_id = $1
		 ORDER BY created_at DESC LIMIT 1`, userID).
		Scan(&t.ID, &t.UserID, &t.Mode, &partyID, &prefRole, &t.Status, &matchID, &t.CreatedAt, &matchedAt, &expiresAt)
	if err != nil {
		return domain.MatchmakingTicket{}, mapErr(err)
	}
	return fillTicket(t, partyID, prefRole, matchID, matchedAt, expiresAt), nil
}

func fillTicket(t domain.MatchmakingTicket, partyID, prefRole, matchID *string, matchedAt, expiresAt *time.Time) domain.MatchmakingTicket {
	if partyID != nil {
		t.PartyID = partyID
	}
	if prefRole != nil {
		r := domain.MatchRole(*prefRole)
		t.PreferredRole = &r
	}
	if matchID != nil {
		t.MatchID = matchID
	}
	t.MatchedAt = matchedAt
	t.ExpiresAt = expiresAt
	return t
}

func (s *Store) UpdateTicket(ctx context.Context, ticketID string, upd store.TicketUpdate) error {
	_, err := s.pool.Exec(ctx,
		`UPDATE matchmaking_tickets SET status = $2, match_id = $3, matched_at = $4 WHERE id = $1`,
		ticketID, string(upd.Status), upd.MatchID, upd.MatchedAt)
	return err
}

// ExpireAllQueued marca como expirados todos os tickets ainda em fila (usado
// no start para limpar filas órfãs de um processo anterior).
func (s *Store) ExpireAllQueued(ctx context.Context) error {
	_, err := s.pool.Exec(ctx,
		`UPDATE matchmaking_tickets SET status = 'expired' WHERE status = 'queued'`)
	return err
}

func (s *Store) ListQueuedTickets(ctx context.Context, mode domain.MatchMode) ([]domain.MatchmakingTicket, error) {
	rows, err := s.pool.Query(ctx,
		`SELECT id::text, user_id::text, mode, party_id::text, preferred_role, status, created_at
		 FROM matchmaking_tickets WHERE status = 'queued' AND mode = $1 ORDER BY created_at`, string(mode))
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	var out []domain.MatchmakingTicket
	for rows.Next() {
		var t domain.MatchmakingTicket
		var partyID, prefRole *string
		if err := rows.Scan(&t.ID, &t.UserID, &t.Mode, &partyID, &prefRole, &t.Status, &t.CreatedAt); err != nil {
			return nil, err
		}
		if partyID != nil {
			t.PartyID = partyID
		}
		if prefRole != nil {
			r := domain.MatchRole(*prefRole)
			t.PreferredRole = &r
		}
		out = append(out, t)
	}
	return out, rows.Err()
}

// ---- Partidas ----

func (s *Store) CreateMatch(ctx context.Context, m domain.Match) (domain.Match, error) {
	err := s.pool.QueryRow(ctx,
		`INSERT INTO matches (mode, status, match_size, arena, bot_difficulty, custom)
		 VALUES ($1,'waiting',$2,NULLIF($3,''),NULLIF($4,''),$5)
		 RETURNING id::text, created_at`,
		string(m.Mode), m.MatchSize, m.Arena, m.BotDifficulty, m.Custom).Scan(&m.ID, &m.CreatedAt)
	if err != nil {
		return domain.Match{}, err
	}
	m.Status = domain.MatchWaiting
	return m, nil
}

func (s *Store) AddParticipants(ctx context.Context, matchID string, participants []domain.MatchParticipant) error {
	if len(participants) == 0 {
		return nil
	}
	tx, err := s.pool.Begin(ctx)
	if err != nil {
		return err
	}
	defer tx.Rollback(ctx)
	for _, p := range participants {
		var userID any
		if p.UserID != "" {
			userID = p.UserID
		}
		var result any
		if p.Result != "" {
			result = p.Result
		}
		var token any
		if p.Token != "" {
			token = p.Token
		}
		if _, err := tx.Exec(ctx,
			`INSERT INTO match_participants (match_id, car_index, user_id, is_bot, role, result, stats, token)
			 VALUES ($1,$2,$3,$4,$5,$6,$7,$8)`,
			matchID, p.CarIndex, userID, p.IsBot, string(p.Role), result, "{}", token); err != nil {
			return err
		}
	}
	return tx.Commit(ctx)
}

func (s *Store) SetMatchStatus(ctx context.Context, matchID string, status domain.MatchStatus) error {
	_, err := s.pool.Exec(ctx, `UPDATE matches SET status = $2 WHERE id = $1`, matchID, string(status))
	return err
}

func (s *Store) SetMatchHandoff(ctx context.Context, matchID, serverAddr string) error {
	_, err := s.pool.Exec(ctx,
		`UPDATE matches SET status = 'ready', server_addr = $2 WHERE id = $1`,
		matchID, serverAddr)
	return err
}

func (s *Store) AbortMatchIfActive(ctx context.Context, matchID string) (bool, error) {
	tag, err := s.pool.Exec(ctx,
		`UPDATE matches SET status = 'cancelled' WHERE id = $1 AND status IN ('ready','in_progress')`,
		matchID)
	if err != nil {
		return false, err
	}
	return tag.RowsAffected() > 0, nil
}

func (s *Store) AbortStaleMatches(ctx context.Context, olderThan time.Time) (int64, error) {
	tag, err := s.pool.Exec(ctx,
		`UPDATE matches SET status = 'cancelled' WHERE status IN ('ready','in_progress') AND created_at < $1`,
		olderThan)
	if err != nil {
		return 0, err
	}
	return tag.RowsAffected(), nil
}

func (s *Store) GetMatch(ctx context.Context, matchID string) (domain.Match, error) {
	var m domain.Match
	var serverAddr, serverToken, arena, botDifficulty *string
	var startedAt, finishedAt *time.Time
	err := s.pool.QueryRow(ctx,
		`SELECT id::text, mode, status, match_size, server_addr, server_token, created_at, started_at, finished_at, arena, bot_difficulty, custom
		 FROM matches WHERE id = $1`, matchID).
		Scan(&m.ID, &m.Mode, &m.Status, &m.MatchSize, &serverAddr, &serverToken, &m.CreatedAt, &startedAt, &finishedAt, &arena, &botDifficulty, &m.Custom)
	if err != nil {
		return domain.Match{}, mapErr(err)
	}
	if serverAddr != nil {
		m.ServerAddr = *serverAddr
	}
	if serverToken != nil {
		m.ServerToken = *serverToken
	}
	if arena != nil {
		m.Arena = *arena
	}
	m.Arena = arenas.Normalize(m.Arena) // sem arena gravada (partidas antigas) = deserto
	if botDifficulty != nil {
		m.BotDifficulty = *botDifficulty
	}
	m.StartedAt = startedAt
	m.FinishedAt = finishedAt

	rows, err := s.pool.Query(ctx,
		`SELECT car_index, user_id::text, is_bot, role, result, token FROM match_participants
		 WHERE match_id = $1 ORDER BY car_index, role`, matchID)
	if err != nil {
		return domain.Match{}, err
	}
	defer rows.Close()
	for rows.Next() {
		var p domain.MatchParticipant
		var userID, result, token *string
		if err := rows.Scan(&p.CarIndex, &userID, &p.IsBot, &p.Role, &result, &token); err != nil {
			return domain.Match{}, err
		}
		if userID != nil {
			p.UserID = *userID
		}
		if result != nil {
			p.Result = *result
		}
		if token != nil {
			p.Token = *token
		}
		m.Participants = append(m.Participants, p)
	}
	m.Ranked = !m.Custom && domain.IsRanked(m.Participants)
	return m, rows.Err()
}

// SwapParticipantRole troca o papel do usuário no carro (duo): o outro
// ocupante real do carro assume o papel oposto. Bots são ignorados.
func (s *Store) SwapParticipantRole(ctx context.Context, matchID, userID string, role domain.MatchRole) error {
	if role != domain.RoleDriver && role != domain.RoleGunner {
		return errors.New("papel inválido")
	}
	other := domain.RoleGunner
	if role == domain.RoleGunner {
		other = domain.RoleDriver
	}
	tx, err := s.pool.Begin(ctx)
	if err != nil {
		return err
	}
	defer tx.Rollback(ctx)

	var carIndex int
	err = tx.QueryRow(ctx,
		`SELECT car_index FROM match_participants
		 WHERE match_id = $1 AND user_id = $2 AND is_bot = false`, matchID, userID).Scan(&carIndex)
	if err != nil {
		return mapErr(err)
	}
	if _, err := tx.Exec(ctx,
		`UPDATE match_participants SET role = $3 WHERE match_id = $1 AND user_id = $2 AND is_bot = false`,
		matchID, userID, string(role)); err != nil {
		return err
	}
	if _, err := tx.Exec(ctx,
		`UPDATE match_participants SET role = $4
		 WHERE match_id = $1 AND car_index = $2 AND is_bot = false AND user_id <> $3`,
		matchID, carIndex, userID, string(other)); err != nil {
		return err
	}
	return tx.Commit(ctx)
}

func (s *Store) ListMatchHistory(ctx context.Context, userID string, limit int) ([]domain.Match, error) {
	if limit <= 0 || limit > 100 {
		limit = 20
	}
	rows, err := s.pool.Query(ctx,
		`SELECT DISTINCT m.id::text
		 FROM matches m
		 JOIN match_participants mp ON mp.match_id = m.id
		 WHERE mp.user_id = $1 AND m.status IN ('ready','in_progress','finished')
		 ORDER BY m.created_at DESC LIMIT $2`, userID, limit)
	if err != nil {
		return nil, err
	}
	var ids []string
	for rows.Next() {
		var id string
		if err := rows.Scan(&id); err != nil {
			rows.Close()
			return nil, err
		}
		ids = append(ids, id)
	}
	rows.Close()
	if err := rows.Err(); err != nil {
		return nil, err
	}

	var out []domain.Match
	for _, id := range ids {
		m, err := s.GetMatch(ctx, id)
		if err != nil {
			return nil, err
		}
		out = append(out, m)
	}
	return out, nil
}
