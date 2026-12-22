package auth

// Login por usuário e senha. Provisório: será removido quando entrarem Google e
// Apple (este arquivo, store/pg/password.go, handlers_password.go e a tabela
// password_credentials).

import (
	"context"
	"errors"
	"regexp"
	"strings"

	"golang.org/x/crypto/bcrypt"

	"github.com/clashofcars/backend/internal/domain"
	"github.com/clashofcars/backend/internal/store"
)

var (
	ErrBadUsername    = errors.New("usuário deve ter de 3 a 20 letras, números ou _")
	ErrBadPassword    = errors.New("senha deve ter de 8 a 72 caracteres")
	ErrBadCredentials = errors.New("usuário ou senha incorretos")
)

var usernameRe = regexp.MustCompile(`^[A-Za-z0-9_]{3,20}$`)

// dummyHash iguala o tempo de resposta quando o usuário não existe.
var dummyHash, _ = bcrypt.GenerateFromPassword([]byte("usuario-inexistente"), bcrypt.DefaultCost)

func (s *Service) Register(ctx context.Context, username, password, deviceID string) (*Session, error) {
	if !usernameRe.MatchString(username) {
		return nil, ErrBadUsername
	}
	// 72 bytes é o máximo do bcrypt.
	if len(password) < 8 || len(password) > 72 {
		return nil, ErrBadPassword
	}
	hash, err := bcrypt.GenerateFromPassword([]byte(password), bcrypt.DefaultCost)
	if err != nil {
		return nil, err
	}
	user, profile, err := s.store.CreatePasswordUser(ctx, username, string(hash))
	if err != nil {
		return nil, err
	}
	return s.session(ctx, user, profile, deviceID, true)
}

func (s *Service) LoginPassword(ctx context.Context, username, password, deviceID string) (*Session, error) {
	user, hash, err := s.store.GetPasswordUser(ctx, strings.ToLower(username))
	if errors.Is(err, store.ErrNotFound) {
		_ = bcrypt.CompareHashAndPassword(dummyHash, []byte(password))
		return nil, ErrBadCredentials
	}
	if err != nil {
		return nil, err
	}
	if bcrypt.CompareHashAndPassword([]byte(hash), []byte(password)) != nil {
		return nil, ErrBadCredentials
	}
	if banned, reason := userIsBanned(user); banned {
		return nil, &ErrBanned{Reason: reason}
	}
	if err := s.store.UpdateLastLogin(ctx, user.ID); err != nil {
		return nil, err
	}
	profile, err := s.store.GetProfile(ctx, user.ID)
	if err != nil {
		return nil, err
	}
	return s.session(ctx, user, profile, deviceID, false)
}

func (s *Service) session(ctx context.Context, user domain.User, profile domain.Profile, deviceID string, isNew bool) (*Session, error) {
	pair, err := s.issuePair(ctx, user, deviceID)
	if err != nil {
		return nil, err
	}
	return &Session{User: user, Profile: profile, Tokens: *pair, IsNew: isNew}, nil
}
