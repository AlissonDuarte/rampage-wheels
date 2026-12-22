package pg

import (
	"context"
	"crypto/rand"
	"encoding/hex"
	"errors"
	"time"

	"github.com/jackc/pgx/v5"

	"github.com/clashofcars/backend/internal/domain"
	"github.com/clashofcars/backend/internal/store"
)

const defaultCar = "buggy"

func randomSuffix(n int) string {
	b := make([]byte, n)
	_, _ = rand.Read(b)
	return hex.EncodeToString(b)[:n]
}

func newNickname() string { return "Piloto-" + randomSuffix(6) }

// GetOrCreateGuestUser encontra ou cria a conta de convidado e garante o
// registro inicial (perfil, stats, carteiras, carro padrão).
func (s *Store) GetOrCreateGuestUser(ctx context.Context, deviceID string) (domain.User, domain.Profile, bool, error) {
	return s.getOrCreateUser(ctx, domain.ProviderGuest, deviceID, deviceID)
}

func (s *Store) GetOrCreateProviderUser(ctx context.Context, provider domain.AuthProvider, externalID, deviceID string) (domain.User, domain.Profile, bool, error) {
	return s.getOrCreateUser(ctx, provider, externalID, deviceID)
}

func (s *Store) getOrCreateUser(ctx context.Context, provider domain.AuthProvider, externalID, deviceID string) (domain.User, domain.Profile, bool, error) {
	u, err := s.findUserByExternal(ctx, provider, externalID)
	if err == nil {
		_, _ = s.pool.Exec(ctx, `UPDATE users SET last_login_at = now() WHERE id = $1`, u.ID)
		p, perr := s.GetProfile(ctx, u.ID)
		return u, p, false, perr
	}
	if !errors.Is(err, store.ErrNotFound) {
		return domain.User{}, domain.Profile{}, false, err
	}

	// Cria conta nova em transação: user + profile + stats + wallets + carro padrão.
	tx, err := s.pool.Begin(ctx)
	if err != nil {
		return domain.User{}, domain.Profile{}, false, err
	}
	defer tx.Rollback(ctx)

	var userID string
	err = tx.QueryRow(ctx,
		`INSERT INTO users (provider, external_id) VALUES ($1, $2) RETURNING id::text`,
		string(provider), externalID).Scan(&userID)
	if err != nil {
		return domain.User{}, domain.Profile{}, false, err
	}

	nickname := newNickname()
	for attempt := 0; attempt < 5; attempt++ {
		_, err = tx.Exec(ctx,
			`INSERT INTO profiles (user_id, nickname) VALUES ($1, $2)`,
			userID, nickname)
		if err == nil {
			break
		}
		if !isUniqueViolation(err) {
			return domain.User{}, domain.Profile{}, false, err
		}
		nickname = newNickname() // colisão de apelido: tenta outro
	}
	if err != nil {
		return domain.User{}, domain.Profile{}, false, err
	}

	if err = initPlayer(ctx, tx, userID); err != nil {
		return domain.User{}, domain.Profile{}, false, err
	}
	if err = tx.Commit(ctx); err != nil {
		return domain.User{}, domain.Profile{}, false, err
	}

	u, err = s.findUserByExternal(ctx, provider, externalID)
	if err != nil {
		return domain.User{}, domain.Profile{}, false, err
	}
	p, err := s.GetProfile(ctx, u.ID)
	return u, p, true, err
}

// initPlayer cria os registros iniciais de um jogador novo.
func initPlayer(ctx context.Context, tx pgx.Tx, id string) error {
	var err error
	if _, err = tx.Exec(ctx, `INSERT INTO player_stats (user_id) VALUES ($1)`, id); err != nil {
		return err
	}
	if _, err = tx.Exec(ctx, `INSERT INTO wallets (user_id, currency, balance) VALUES ($1,'coins',0),($1,'trophies',0),($1,'gems',0)`, id); err != nil {
		return err
	}
	if _, err = tx.Exec(ctx, `INSERT INTO player_cars (user_id, car_id, equipped) VALUES ($1,$2,true)`, id, defaultCar); err != nil {
		return err
	}
	return nil
}

func (s *Store) findUserByExternal(ctx context.Context, provider domain.AuthProvider, externalID string) (domain.User, error) {
	return s.scanUser(s.pool.QueryRow(ctx,
		`SELECT id::text, provider, external_id, banned_until, ban_reason, created_at, last_login_at
		 FROM users WHERE provider = $1 AND external_id = $2`,
		string(provider), externalID))
}

func (s *Store) FindUserByID(ctx context.Context, id string) (domain.User, error) {
	return s.scanUser(s.pool.QueryRow(ctx,
		`SELECT id::text, provider, external_id, banned_until, ban_reason, created_at, last_login_at
		 FROM users WHERE id = $1`, id))
}

func (s *Store) FindUserByNickname(ctx context.Context, nickname string) (domain.User, error) {
	return s.scanUser(s.pool.QueryRow(ctx,
		`SELECT u.id::text, u.provider, u.external_id, u.banned_until, u.ban_reason, u.created_at, u.last_login_at
		 FROM users u JOIN profiles p ON p.user_id = u.id WHERE p.nickname = $1`, nickname))
}

func (s *Store) scanUser(row pgx.Row) (domain.User, error) {
	var u domain.User
	var bannedUntil *time.Time
	var banReason *string
	err := row.Scan(&u.ID, &u.Provider, &u.ExternalID, &bannedUntil, &banReason, &u.CreatedAt, &u.LastLoginAt)
	if err != nil {
		return domain.User{}, mapErr(err)
	}
	if bannedUntil != nil {
		u.BannedUntil = bannedUntil
	}
	if banReason != nil {
		u.BanReason = *banReason
	}
	return u, nil
}

func (s *Store) UpdateLastLogin(ctx context.Context, userID string) error {
	_, err := s.pool.Exec(ctx, `UPDATE users SET last_login_at = now() WHERE id = $1`, userID)
	return err
}

func (s *Store) GetProfile(ctx context.Context, userID string) (domain.Profile, error) {
	var p domain.Profile
	err := s.pool.QueryRow(ctx,
		`SELECT user_id::text, nickname, level, xp, avatar, country, created_at
		 FROM profiles WHERE user_id = $1`, userID).
		Scan(&p.UserID, &p.Nickname, &p.Level, &p.XP, &p.Avatar, &p.Country, &p.CreatedAt)
	return p, mapErr(err)
}

func (s *Store) UpdateProfile(ctx context.Context, userID, nickname, avatar, country string) (domain.Profile, error) {
	_, err := s.pool.Exec(ctx,
		`UPDATE profiles SET nickname = $2, avatar = $3, country = $4 WHERE user_id = $1`,
		userID, nickname, avatar, country)
	if err != nil {
		if isUniqueViolation(err) {
			return domain.Profile{}, errors.New("apelido já está em uso")
		}
		return domain.Profile{}, err
	}
	return s.GetProfile(ctx, userID)
}

// ---- Sessões ----

func (s *Store) SaveRefreshToken(ctx context.Context, userID, tokenHash, deviceID string, expiresAt time.Time) error {
	_, err := s.pool.Exec(ctx,
		`INSERT INTO refresh_tokens (user_id, token_hash, device_id, expires_at) VALUES ($1,$2,$3,$4)`,
		userID, tokenHash, deviceID, expiresAt)
	return err
}

func (s *Store) GetRefreshToken(ctx context.Context, tokenHash string) (store.RefreshToken, error) {
	var rt store.RefreshToken
	err := s.pool.QueryRow(ctx,
		`SELECT id::text, user_id::text, token_hash, device_id, expires_at, revoked_at, created_at
		 FROM refresh_tokens WHERE token_hash = $1`, tokenHash).
		Scan(&rt.ID, &rt.UserID, &rt.TokenHash, &rt.DeviceID, &rt.ExpiresAt, &rt.RevokedAt, &rt.CreatedAt)
	return rt, mapErr(err)
}

func (s *Store) RevokeRefreshToken(ctx context.Context, tokenHash string) error {
	_, err := s.pool.Exec(ctx,
		`UPDATE refresh_tokens SET revoked_at = now() WHERE token_hash = $1 AND revoked_at IS NULL`, tokenHash)
	return err
}

// ---- Stats ----

func (s *Store) GetStats(ctx context.Context, userID string) (domain.PlayerStats, error) {
	var st domain.PlayerStats
	var carJSON, roleJSON []byte
	err := s.pool.QueryRow(ctx,
		`SELECT user_id::text, matches, wins, kills, deaths, damage, distance_m, damage_healed, orbs_collected, time_per_car, time_per_role
		 FROM player_stats WHERE user_id = $1`, userID).
		Scan(&st.UserID, &st.Matches, &st.Wins, &st.Kills, &st.Deaths, &st.Damage, &st.DistanceM, &st.DamageHealed, &st.OrbsCollected, &carJSON, &roleJSON)
	if err != nil {
		return st, mapErr(err)
	}
	st.TimePerCar = map[string]int64{}
	st.TimePerRole = map[string]int64{}
	_ = unmarshalJSON(carJSON, &st.TimePerCar)
	_ = unmarshalJSON(roleJSON, &st.TimePerRole)
	return st, nil
}

func isUniqueViolation(err error) bool {
	var pgErr interface{ SQLState() string }
	return errors.As(err, &pgErr) && pgErr.SQLState() == "23505"
}
