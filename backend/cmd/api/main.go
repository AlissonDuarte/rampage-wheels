package main

import (
	"context"
	"errors"
	"log/slog"
	"net/http"
	"os"
	"os/signal"
	"syscall"
	"time"

	"github.com/clashofcars/backend/internal/auth"
	"github.com/clashofcars/backend/internal/config"
	"github.com/clashofcars/backend/internal/httpapi"
	"github.com/clashofcars/backend/internal/logging"
	"github.com/clashofcars/backend/internal/matchmaking"
	"github.com/clashofcars/backend/internal/store/pg"
)

func main() {
	cfg, err := config.Load()
	if err != nil {
		slog.Error("configuração inválida", "err", err)
		os.Exit(1)
	}
	log := logging.New(cfg.LogLevel)
	slog.SetDefault(log)

	ctx, stop := signal.NotifyContext(context.Background(), syscall.SIGINT, syscall.SIGTERM)
	defer stop()

	// Conexão com o Postgres.
	st, err := pg.New(ctx, cfg.DatabaseURL)
	if err != nil {
		log.Error("falha ao conectar no Postgres", "err", err)
		os.Exit(1)
	}
	defer st.Close()

	// Migrações versionadas (golang-migrate + iofs).
	if err := st.Migrate(ctx); err != nil {
		log.Error("falha ao aplicar migrações", "err", err)
		os.Exit(1)
	}
	log.Info("migrações aplicadas")

	// Autenticação.
	tokens := auth.NewTokenManager(cfg.JWTSecret, cfg.JWTAccessTTL, cfg.JWTRefreshTTL)
	authSvc := auth.NewService(st, tokens, auth.StubAppleVerifier{})

	// Matchmaking.
	engine := matchmaking.New(cfg.MatchSize, cfg.MatchTimeout, cfg.FillWithBots)
	hub := httpapi.NewHub(authSvc, st, log)
	mm := matchmaking.NewService(engine, st, hub, log, cfg.MatchServerAddr, 500*time.Millisecond, cfg.MatchTimeout)
	mm.Start(ctx)

	server := httpapi.NewServer(st, authSvc, mm, hub, cfg, log)

	srv := &http.Server{
		Addr:              cfg.HTTPAddr,
		Handler:           server.Router(),
		ReadHeaderTimeout: 10 * time.Second,
	}

	go func() {
		log.Info("servidor iniciado", "addr", cfg.HTTPAddr, "match_size", cfg.MatchSize, "fill_with_bots", cfg.FillWithBots)
		if err := srv.ListenAndServe(); err != nil && !errors.Is(err, http.ErrServerClosed) {
			log.Error("servidor encerrou com erro", "err", err)
			stop()
		}
	}()

	<-ctx.Done()
	log.Info("encerrando...")
	shutdownCtx, cancel := context.WithTimeout(context.Background(), cfg.ShutdownTimeout)
	defer cancel()
	if err := srv.Shutdown(shutdownCtx); err != nil {
		log.Error("shutdown incompleto", "err", err)
	}
	log.Info("encerrado")
}
