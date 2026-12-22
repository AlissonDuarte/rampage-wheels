package pg

import (
	"context"
	"strings"

	"github.com/clashofcars/backend/internal/domain"
	"github.com/clashofcars/backend/internal/store"
)

// CreatePasswordUser cria a conta completa (perfil, stats, carteiras, carro) e
// a credencial numa transação. O apelido inicial é o nome de usuário.
func (s *Store) CreatePasswordUser(ctx context.Context, username, passwordHash string) (domain.User, domain.Profile, error) {
	var u domain.User
	var p domain.Profile
	tx, err := s.pool.Begin(ctx)
	if err != nil {
		return u, p, err
	}
	defer tx.Rollback(ctx)

	var id string
	err = tx.QueryRow(ctx, `INSERT INTO users (provider, external_id) VALUES ($1,$2) RETURNING id::text`,
		string(domain.ProviderPassword), strings.ToLower(username)).Scan(&id)
	if err == nil {
		_, err = tx.Exec(ctx, `INSERT INTO profiles (user_id, nickname) VALUES ($1,$2)`, id, username)
	}
	if isUniqueViolation(err) {
		return u, p, store.ErrUsernameTaken
	}
	if err != nil {
		return u, p, err
	}
	if _, err = tx.Exec(ctx, `INSERT INTO password_credentials (user_id, password_hash) VALUES ($1,$2)`, id, passwordHash); err != nil {
		return u, p, err
	}
	if err = initPlayer(ctx, tx, id); err != nil {
		return u, p, err
	}
	if err = tx.Commit(ctx); err != nil {
		return u, p, err
	}
	if u, err = s.FindUserByID(ctx, id); err != nil {
		return u, p, err
	}
	p, err = s.GetProfile(ctx, id)
	return u, p, err
}

// GetPasswordUser busca a conta e o hash pelo nome de usuário em minúsculas.
func (s *Store) GetPasswordUser(ctx context.Context, username string) (domain.User, string, error) {
	u, err := s.findUserByExternal(ctx, domain.ProviderPassword, username)
	if err != nil {
		return u, "", err
	}
	var hash string
	err = s.pool.QueryRow(ctx, `SELECT password_hash FROM password_credentials WHERE user_id=$1`, u.ID).Scan(&hash)
	return u, hash, mapErr(err)
}
