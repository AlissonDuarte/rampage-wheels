package auth

import (
	"context"
	"errors"
	"time"

	"github.com/clashofcars/backend/internal/domain"
	"github.com/clashofcars/backend/internal/store"
)

// AppleIdentityVerifier valida um identity token do Sign in with Apple.
// Ponto de extensão: a implementação real (chaves JWKS + nonce) fica fora
// desta entrega; o stub retorna ErrAppleNotImplemented.
type AppleIdentityVerifier interface {
	Verify(ctx context.Context, identityToken, nonce string) (subject string, email string, err error)
}

type StubAppleVerifier struct{}

func (StubAppleVerifier) Verify(_ context.Context, _, _ string) (string, string, error) {
	return "", "", ErrAppleNotImplemented
}

type Service struct {
	store  store.Store
	tokens *TokenManager
	apple  AppleIdentityVerifier

	// GuestEnabled permite renovar sessões de convidado.
	GuestEnabled bool
}

func NewService(s store.Store, tokens *TokenManager, apple AppleIdentityVerifier) *Service {
	if apple == nil {
		apple = StubAppleVerifier{}
	}
	return &Service{store: s, tokens: tokens, apple: apple}
}

type TokenPair struct {
	AccessToken  string `json:"access_token"`
	RefreshToken string `json:"refresh_token"`
	TokenType    string `json:"token_type"`
	ExpiresIn    int    `json:"expires_in"`
}

type Session struct {
	User       domain.User    `json:"user"`
	Profile    domain.Profile `json:"profile"`
	Tokens     TokenPair      `json:"tokens"`
	IsNew      bool           `json:"is_new"`
}

// LoginGuest cria (ou reencontra) a conta de convidado pelo device id.
func (s *Service) LoginGuest(ctx context.Context, deviceID string) (*Session, error) {
	user, profile, created, err := s.store.GetOrCreateGuestUser(ctx, deviceID)
	if err != nil {
		return nil, err
	}
	if banned, reason := userIsBanned(user); banned {
		return nil, &ErrBanned{Reason: reason}
	}
	pair, err := s.issuePair(ctx, user, deviceID)
	if err != nil {
		return nil, err
	}
	return &Session{User: user, Profile: profile, Tokens: *pair, IsNew: created}, nil
}

// LoginApple é o ponto de extensão para Sign in with Apple (não verificado).
func (s *Service) LoginApple(ctx context.Context, identityToken, nonce, deviceID string) (*Session, error) {
	subject, _, err := s.apple.Verify(ctx, identityToken, nonce)
	if err != nil {
		return nil, err
	}
	user, profile, created, err := s.store.GetOrCreateProviderUser(ctx, domain.ProviderApple, subject, deviceID)
	if err != nil {
		return nil, err
	}
	pair, err := s.issuePair(ctx, user, deviceID)
	if err != nil {
		return nil, err
	}
	return &Session{User: user, Profile: profile, Tokens: *pair, IsNew: created}, nil
}

// Refresh rotaciona um refresh token: revoga o antigo e emite um novo par.
func (s *Service) Refresh(ctx context.Context, refreshToken string) (*TokenPair, error) {
	hash := HashRefreshToken(refreshToken)
	rt, err := s.store.GetRefreshToken(ctx, hash)
	if err != nil {
		return nil, ErrInvalidToken
	}
	if rt.RevokedAt != nil || time.Now().After(rt.ExpiresAt) {
		return nil, ErrInvalidToken
	}
	if err := s.store.RevokeRefreshToken(ctx, hash); err != nil {
		return nil, err
	}
	user, err := s.store.FindUserByID(ctx, rt.UserID)
	if err != nil {
		return nil, err
	}
	if banned, reason := userIsBanned(user); banned {
		return nil, &ErrBanned{Reason: reason}
	}
	if user.Provider == domain.ProviderGuest && !s.GuestEnabled {
		return nil, ErrInvalidToken
	}
	return s.issuePair(ctx, user, rt.DeviceID)
}

// Logout revoga o refresh token informado.
func (s *Service) Logout(ctx context.Context, refreshToken string) error {
	return s.store.RevokeRefreshToken(ctx, HashRefreshToken(refreshToken))
}

// Authenticate valida um access token e devolve as claims.
func (s *Service) Authenticate(tokenStr string) (*Claims, error) {
	return s.tokens.ParseAccessToken(tokenStr)
}

func (s *Service) issuePair(ctx context.Context, user domain.User, deviceID string) (*TokenPair, error) {
	access, err := s.tokens.IssueAccessToken(user.ID, string(user.Provider), deviceID)
	if err != nil {
		return nil, err
	}
	plain, hash, err := s.tokens.NewRefreshToken()
	if err != nil {
		return nil, err
	}
	expiresAt := time.Now().Add(s.tokens.RefreshTTL())
	if err := s.store.SaveRefreshToken(ctx, user.ID, hash, deviceID, expiresAt); err != nil {
		return nil, err
	}
	return &TokenPair{
		AccessToken:  access,
		RefreshToken: plain,
		TokenType:    "Bearer",
		ExpiresIn:    int(s.tokens.accessTTL.Seconds()),
	}, nil
}

func userIsBanned(u domain.User) (bool, string) {
	if u.BannedUntil != nil && u.BannedUntil.After(time.Now()) {
		return true, u.BanReason
	}
	return false, ""
}

type ErrBanned struct {
	Reason string
}

func (e *ErrBanned) Error() string { return "usuário banido: " + e.Reason }

// IsTokenError informa se o erro corresponde a credenciais inválidas.
func IsTokenError(err error) bool {
	return errors.Is(err, ErrInvalidToken)
}
