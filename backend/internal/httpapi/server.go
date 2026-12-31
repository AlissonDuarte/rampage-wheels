// Package httpapi expõe a API HTTP REST e o WebSocket.
package httpapi

import (
	"context"
	"encoding/json"
	"errors"
	"log/slog"
	"net/http"
	"strings"
	"time"

	"github.com/go-chi/chi/v5"
	"github.com/go-chi/chi/v5/middleware"
	"github.com/go-chi/cors"

	"github.com/clashofcars/backend/internal/auth"
	"github.com/clashofcars/backend/internal/config"
	"github.com/clashofcars/backend/internal/domain"
	"github.com/clashofcars/backend/internal/matchmaking"
	"github.com/clashofcars/backend/internal/matchrelay"
	"github.com/clashofcars/backend/internal/r2"
	"github.com/clashofcars/backend/internal/ratelimit"
	"github.com/clashofcars/backend/internal/rooms"
	"github.com/clashofcars/backend/internal/store"
)

type ctxKey int

const ctxUserIDKey ctxKey = iota
const ctxProviderKey ctxKey = iota + 1

type Server struct {
	store   store.Store
	auth    *auth.Service
	mm      *matchmaking.Service
	hub     *Hub
	relay   *matchrelay.Relay
	cfg     config.Config
	log     *slog.Logger
	limiter *ratelimit.Limiter
	rooms   *rooms.Service

	roomJoinByUser *ratelimit.Limiter
	roomJoinByIP   *ratelimit.Limiter

	r2              *r2.Presigner
	telemetryByUser *ratelimit.Limiter
	telemetryByIP   *ratelimit.Limiter
}

func NewServer(st store.Store, a *auth.Service, mm *matchmaking.Service, hub *Hub, cfg config.Config, log *slog.Logger) *Server {
	// Config montada à mão (testes) sem os limites de sala: usa os padrões.
	if cfg.RoomJoinUserRPS <= 0 || cfg.RoomJoinUserBurst <= 0 {
		cfg.RoomJoinUserRPS, cfg.RoomJoinUserBurst = 0.2, 8
	}
	if cfg.RoomJoinIPRPS <= 0 || cfg.RoomJoinIPBurst <= 0 {
		cfg.RoomJoinIPRPS, cfg.RoomJoinIPBurst = 0.5, 20
	}
	if cfg.R2MaxUploadBytes <= 0 {
		cfg.R2MaxUploadBytes = 2097152
	}
	if cfg.R2PresignTTLSeconds <= 0 {
		cfg.R2PresignTTLSeconds = 300
	}
	var presigner *r2.Presigner
	if cfg.R2Enabled() {
		presigner = r2.NewPresigner(cfg.R2AccountID, cfg.R2Bucket, cfg.R2AccessKeyID, cfg.R2SecretAccessKey, cfg.R2Prefix)
	}
	return &Server{
		store:           st,
		auth:            a,
		mm:              mm,
		hub:             hub,
		relay:           matchrelay.New(),
		cfg:             cfg,
		log:             log,
		limiter:         ratelimit.New(cfg.RateLimitRPS, cfg.RateLimitBurst),
		roomJoinByUser:  ratelimit.New(cfg.RoomJoinUserRPS, cfg.RoomJoinUserBurst),
		roomJoinByIP:    ratelimit.New(cfg.RoomJoinIPRPS, cfg.RoomJoinIPBurst),
		r2:              presigner,
		telemetryByUser: ratelimit.New(1.0/15.0, 4),
		telemetryByIP:   ratelimit.New(0.5, 10),
		rooms:           rooms.New(st, mm, rooms.Config{MaxCars: cfg.MatchSize, Arenas: cfg.RoomArenas, TTL: cfg.RoomLobbyTTL}, log),
	}
}

func (s *Server) Router() http.Handler {
	r := chi.NewRouter()
	r.Use(middleware.RequestID)
	r.Use(middleware.RealIP)
	r.Use(cors.Handler(cors.Options{
		AllowedOrigins:   s.cfg.CORSAllowedOrigins,
		AllowedMethods:   []string{"GET", "POST", "PATCH", "DELETE", "OPTIONS"},
		AllowedHeaders:   []string{"Accept", "Authorization", "Content-Type"},
		AllowCredentials: true,
		MaxAge:           300,
	}))
	r.Use(s.logMiddleware)
	r.Use(middleware.Recoverer)
	r.Use(s.limiter.Middleware)

	r.Get("/healthz", s.handleHealthz)
	r.Get("/readyz", s.handleReadyz)

	r.Route("/v1", func(r chi.Router) {
		r.Post("/auth/guest", s.handleGuestLogin)
		// Limite próprio, bem mais baixo, contra tentativa de adivinhar senha.
		r.Group(func(r chi.Router) {
			r.Use(ratelimit.New(0.2, 10).Middleware)
			r.Post("/auth/register", s.handlePasswordAuth(s.auth.Register, http.StatusCreated))
			r.Post("/auth/login", s.handlePasswordAuth(s.auth.LoginPassword, http.StatusOK))
		})
		r.Post("/auth/apple", s.handleAppleLogin)
		r.Post("/auth/refresh", s.handleRefresh)
		r.Post("/service/matches/{id}/finish", s.handleFinishMatch)

		// WebSocket com autenticação via query param (token).
		r.Get("/ws", s.hub.ServeWS)

		// WebSocket da partida (fase 1: relay), também com token via query.
		r.Get("/match/ws", s.handleMatchWS)

		r.Group(func(r chi.Router) {
			r.Use(s.authMiddleware)
			r.Post("/auth/logout", s.handleLogout)

			r.Get("/profile", s.handleGetProfile)
			r.Patch("/profile", s.handleUpdateProfile)
			r.Get("/profile/history", s.handleProfileHistory)
			r.Post("/profile/avatar", s.handleSetAvatar)

			r.Get("/stats", s.handleGetStats)
			r.Get("/wallet", s.handleGetWallet)
			r.Get("/rank", s.handleGetRank)

			r.Get("/daily", s.handleGetDaily)
			r.Post("/daily/login/claim", s.handleClaimDailyLogin)
			r.Post("/daily/missions/{id}/claim", s.handleClaimDailyMission)
			r.With(ratelimit.New(0.2, 6).Middleware).Post("/daily/missions/report", s.handleReportDailyMissions)

			r.Get("/cars", s.handleListCars)
			r.Get("/garage", s.handleListGarage)
			r.Post("/garage/equip", s.handleEquipCar)

			r.Get("/friends", s.handleListFriends)
			r.Get("/friends/requests", s.handleListRequests)
			r.Post("/friends/requests", s.handleSendFriendRequest)
			r.Post("/friends/requests/{id}/accept", s.handleAcceptRequest)
			r.Post("/friends/requests/{id}/reject", s.handleRejectRequest)
			r.Delete("/friends/{id}", s.handleRemoveFriend)

			r.Get("/party", s.handleGetParty)
			// Jogo online (grupo, salas e fila): só com conta registrada.
			r.Group(func(r chi.Router) {
				r.Use(s.requireAccount)
				r.Post("/party", s.handleCreateParty)
				r.Post("/party/join", s.handleJoinParty)
				r.Post("/party/leave", s.handleLeaveParty)
				r.Post("/party/ready", s.handlePartyReady)

				r.Post("/rooms", s.handleCreateRoom)
				r.Post("/rooms/join", s.handleJoinRoom)
				r.Get("/rooms/current", s.handleCurrentRoom)
				r.Get("/rooms/{code}", s.handleGetRoom)
				r.Post("/rooms/{code}/leave", s.handleLeaveRoom)
				r.Post("/rooms/{code}/start", s.handleStartRoom)

				r.Post("/matchmaking/join", s.handleMatchmakingJoin)
				r.Post("/matchmaking/cancel", s.handleMatchmakingCancel)
				r.Get("/matchmaking/status", s.handleMatchmakingStatus)
			})

			r.Get("/matches", s.handleListMatches)
			r.Get("/matches/{id}", s.handleGetMatch)

			r.Post("/telemetry/upload-url", s.handleTelemetryUploadURL)
		})
	})

	return r
}

// ---- auth middleware ----

func (s *Server) authMiddleware(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		h := r.Header.Get("Authorization")
		token := strings.TrimSpace(strings.TrimPrefix(h, "Bearer "))
		if token == "" || token == h {
			writeError(w, http.StatusUnauthorized, "token ausente")
			return
		}
		claims, err := s.auth.Authenticate(token)
		if err != nil {
			writeError(w, http.StatusUnauthorized, "token inválido ou expirado")
			return
		}
		ctx := context.WithValue(r.Context(), ctxUserIDKey, claims.UserID)
		ctx = context.WithValue(ctx, ctxProviderKey, claims.Provider)
		next.ServeHTTP(w, r.WithContext(ctx))
	})
}

// msgContaNecessaria é o aviso para quem tenta jogar online sem conta.
const msgContaNecessaria = "Entre ou crie uma conta para jogar online."

// isGuestProvider diz se o provedor do token é o de convidado (sem conta).
func isGuestProvider(provider string) bool {
	return provider == string(domain.ProviderGuest)
}

// writeAccountRequired responde 403 com código estável para o cliente abrir a tela de conta.
func writeAccountRequired(w http.ResponseWriter) {
	writeJSON(w, http.StatusForbidden, map[string]string{"error": msgContaNecessaria, "code": "conta_necessaria"})
}

// requireAccount recusa token de convidado: fila, salas e grupo são só para quem tem conta.
func (s *Server) requireAccount(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		p, _ := r.Context().Value(ctxProviderKey).(string)
		if isGuestProvider(p) {
			writeAccountRequired(w)
			return
		}
		next.ServeHTTP(w, r)
	})
}

// ---- logging middleware ----

func (s *Server) logMiddleware(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		start := time.Now()
		ww := middleware.NewWrapResponseWriter(w, r.ProtoMajor)
		next.ServeHTTP(ww, r)
		s.log.Info("http",
			"method", r.Method,
			"path", r.URL.Path,
			"status", ww.Status(),
			"bytes", ww.BytesWritten(),
			"dur", time.Since(start).String(),
		)
	})
}

// ---- response helpers ----

func writeJSON(w http.ResponseWriter, status int, v any) {
	w.Header().Set("Content-Type", "application/json")
	w.WriteHeader(status)
	_ = json.NewEncoder(w).Encode(v)
}

func writeError(w http.ResponseWriter, status int, msg string) {
	writeJSON(w, status, map[string]string{"error": msg})
}

func writeStoreError(w http.ResponseWriter, err error) {
	switch {
	case errors.Is(err, store.ErrNotFound):
		writeError(w, http.StatusNotFound, "não encontrado")
	case errors.Is(err, matchmaking.ErrAlreadyQueued):
		writeError(w, http.StatusConflict, "jogador já está na fila")
	default:
		writeError(w, http.StatusInternalServerError, "erro interno")
	}
}

func decodeJSON(w http.ResponseWriter, r *http.Request, dst any) bool {
	r.Body = http.MaxBytesReader(w, r.Body, 1<<20) // 1 MB
	if err := json.NewDecoder(r.Body).Decode(dst); err != nil {
		writeError(w, http.StatusBadRequest, "corpo inválido: "+err.Error())
		return false
	}
	return true
}

func userID(r *http.Request) string {
	v, _ := r.Context().Value(ctxUserIDKey).(string)
	return v
}
