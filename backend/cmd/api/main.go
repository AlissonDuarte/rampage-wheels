package main

import (
	"context"
	"errors"
	"log/slog"
	"net/http"
	"os"
	"os/signal"
	"slices"
	"syscall"
	"time"

	"github.com/clashofcars/backend/internal/arena"
	"github.com/clashofcars/backend/internal/auth"
	"github.com/clashofcars/backend/internal/config"
	"github.com/clashofcars/backend/internal/httpapi"
	"github.com/clashofcars/backend/internal/logging"
	"github.com/clashofcars/backend/internal/matchalloc"
	"github.com/clashofcars/backend/internal/matchmaking"
	"github.com/clashofcars/backend/internal/scoring"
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

	// Matchmaking + alocador do servidor de partida headless (Fase 2).
	engine := matchmaking.New(cfg.MatchSize, cfg.MatchTimeout, cfg.FillWithBots)
	hub := httpapi.NewHub(authSvc, st, log)
	scoreCfg, err := scoring.LoadConfig()
	if err != nil {
		slog.Error("configuração de pontuação inválida", "err", err)
		os.Exit(1)
	}
	alloc := matchalloc.New(matchalloc.Config{
		Bin:        cfg.MatchServerBin,
		Project:    cfg.MatchServerProject,
		Scene:      cfg.MatchServerScene,
		PortMin:    cfg.MatchServerPortMin,
		PortMax:    cfg.MatchServerPortMax,
		PublicBase: cfg.MatchServerPublicBase,
		UDPHost:    cfg.MatchServerUDPHost,
		Bind:       cfg.MatchServerBind,
		APIURL:     cfg.MatchServerAPIURL,

		StartTimeout: cfg.MatchServerStart,
		Rules: matchalloc.Rules{
			TargetScore: cfg.MatchTargetScore,
			KillPoints:  scoreCfg.KillPoints,
			DeathPoints: scoreCfg.DeathPoints,
			DurationS:   int(cfg.MatchDuration.Seconds()),
		},
	}, func(matchID string, exitErr error) {
		// O servidor headless saiu (qualquer código): se /finish não chegou,
		// encerra a partida sem pontuar (idempotente).
		abortCtx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
		defer cancel()
		aborted, err := st.AbortMatchIfActive(abortCtx, matchID)
		if err != nil {
			log.Error("falha ao encerrar partida órfã", "match", matchID, "err", err)
		} else if aborted {
			log.Info("partida encerrada sem pontuar (servidor saiu)", "match", matchID, "exit", exitErr)
		}
	}, log)
	mm := matchmaking.NewService(engine, st, hub, log, cfg.MatchServerAddr, 500*time.Millisecond, cfg.MatchTimeout, alloc)
	// Uma fila por arena: o Deserto e a Fábrica seguem o MATCH_SIZE; a Neo Shangai tem o seu alvo (6 a 10).
	if slices.Contains(cfg.RoomArenas, arena.FabricaColapsada) {
		mm.AddArena(matchmaking.New(cfg.MatchSize, cfg.MatchTimeout, cfg.FillWithBots).ForArena(arena.FabricaColapsada))
	}
	if slices.Contains(cfg.RoomArenas, arena.NeoShangai) {
		mm.AddArena(matchmaking.New(cfg.NeoShangaiMatchSize, cfg.MatchTimeout, cfg.FillWithBots).ForArena(arena.NeoShangai))
	}
	mm.Start(ctx)
	// Com servidor de partida, os assentos são fixados na alocação.
	hub.LockRoles = alloc.Enabled()

	// Sweeper de partidas órfãs: cancela partidas ativas que ficaram para trás
	// (ex.: processo morto sem /finish, ou backend reiniciado).
	go func() {
		ticker := time.NewTicker(cfg.MatchSweepInterval)
		defer ticker.Stop()
		for {
			select {
			case <-ctx.Done():
				return
			case <-ticker.C:
				olderThan := time.Now().Add(-cfg.MatchStaleAfter)
				if n, err := st.AbortStaleMatches(ctx, olderThan); err != nil {
					log.Error("sweep de partidas órfãs falhou", "err", err)
				} else if n > 0 {
					log.Info("partidas órfãs encerradas", "count", n)
				}
			}
		}
	}()

	// Salas personalizadas: apaga lobbies vencidos e salas antigas.
	go func() {
		ticker := time.NewTicker(cfg.MatchSweepInterval)
		defer ticker.Stop()
		for {
			select {
			case <-ctx.Done():
				return
			case <-ticker.C:
				now := time.Now()
				if n, err := st.SweepRooms(ctx, now, now.Add(-2*time.Hour)); err != nil {
					log.Error("sweep de salas falhou", "err", err)
				} else if n > 0 {
					log.Info("salas vencidas apagadas", "count", n)
				}
			}
		}
	}()

	server := httpapi.NewServer(st, authSvc, mm, hub, cfg, log)

	srv := &http.Server{
		Addr:              cfg.HTTPAddr,
		Handler:           server.Router(),
		ReadHeaderTimeout: 10 * time.Second,
	}

	go func() {
		log.Info("servidor iniciado", "addr", cfg.HTTPAddr, "match_size", cfg.MatchSize, "arenas", cfg.RoomArenas, "fill_with_bots", cfg.FillWithBots)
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
	// Mata os servidores de partida ainda vivos e espera o OnExit de cada um
	// encerrar a partida (sem pontuar).
	alloc.Shutdown()
	mm.Wait()
	log.Info("encerrado")
}
