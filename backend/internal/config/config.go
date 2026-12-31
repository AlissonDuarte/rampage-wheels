// Package config carrega e valida a configuração do serviço a partir de
// variáveis de ambiente. Nenhum segredo pode vir hard-coded: JWT_SECRET e
// DATABASE_URL obrigatoriamente vêm de env (ou de um arquivo .env local,
// fora do versionamento).
package config

import (
	"fmt"
	"net"
	"os"
	"strconv"
	"strings"
	"time"

	"github.com/clashofcars/backend/internal/arena"
)

type Config struct {
	HTTPAddr string

	DatabaseURL string

	JWTSecret     string
	JWTAccessTTL  time.Duration
	JWTRefreshTTL time.Duration

	CORSAllowedOrigins []string

	RateLimitRPS   float64
	RateLimitBurst int

	// Matchmaking
	MatchSize int
	// NeoShangaiMatchSize é o alvo de carros da fila online na Neo Shangai
	// (6 a 10); o Deserto segue o MATCH_SIZE.
	NeoShangaiMatchSize int
	MatchTimeout        time.Duration
	FillWithBots        bool
	// Regras da partida (usadas pelo servidor de partida; entregues no handoff).
	// MatchTargetScore: a partida acaba quando alguém chega a este saldo
	// (abates x KillPoints - mortes x DeathPoints; padrão 20 pts = +2/-1).
	MatchTargetScore int
	MatchDuration    time.Duration // limite de tempo; padrão 12 min (720 s)
	// Stub do servidor de partida: endereço entregue ao cliente junto com o
	// token quando a sala fica pronta.
	MatchServerAddr string
	// Token de serviço para o endpoint de encerramento de partida (nunca é
	// entregue ao cliente). Vazio = endpoint desabilitado.
	MatchServerToken string

	// AuthGuestEnabled libera a conta de convidado (só para testes).
	AuthGuestEnabled bool
	// Alocador do servidor de partida headless (Fase 2). Bin/Project vazios =
	// alocador desligado e o fluxo do stub continua.
	MatchServerBin        string
	MatchServerProject    string
	MatchServerScene      string
	MatchServerPortMin    int
	MatchServerPortMax    int
	MatchServerPublicBase string
	MatchServerUDPHost    string
	MatchServerBind       string
	MatchServerAPIURL     string
	MatchServerStart      time.Duration
	// Salas personalizadas: expiração do lobby e arenas liberadas (ids do
	// catálogo em internal/arena).
	RoomLobbyTTL time.Duration
	RoomArenas   []string
	// Limite de "entrar com código" (anti força bruta), por usuário e por IP.
	RoomJoinUserRPS   float64
	RoomJoinUserBurst int
	RoomJoinIPRPS     float64
	RoomJoinIPBurst   int
	// Sweeper de partidas órfãs (ativas sem processo vivo).
	MatchSweepInterval time.Duration
	MatchStaleAfter    time.Duration

	// Ponto de extensão para Sign in with Apple (não verificado ainda).
	AppleClientID string
	AppleTeamID   string
	AppleKeyID    string

	// Cloudflare R2 (telemetria de desempenho mobile). Se qualquer uma das 4
	// credenciais obrigatórias estiver vazia, o endpoint fica desabilitado.
	R2AccountID         string
	R2Bucket            string
	R2AccessKeyID       string
	R2SecretAccessKey   string
	R2Prefix            string
	R2MaxUploadBytes    int
	R2PresignTTLSeconds int

	LogLevel string

	ShutdownTimeout time.Duration
}

func Load() (Config, error) {
	c := Config{
		HTTPAddr:              env("HTTP_ADDR", ":8080"),
		DatabaseURL:           os.Getenv("DATABASE_URL"),
		JWTSecret:             os.Getenv("JWT_SECRET"),
		JWTAccessTTL:          envDuration("JWT_ACCESS_TTL", 15*time.Minute),
		JWTRefreshTTL:         envDuration("JWT_REFRESH_TTL", 30*24*time.Hour),
		CORSAllowedOrigins:    splitCSV(os.Getenv("CORS_ALLOWED_ORIGINS")),
		RateLimitRPS:          envFloat("RATE_LIMIT_RPS", 10),
		RateLimitBurst:        envInt("RATE_LIMIT_BURST", 30),
		MatchSize:             envInt("MATCH_SIZE", 5),
		NeoShangaiMatchSize:   envInt("NEO_SHANGAI_MATCH_SIZE", 8),
		MatchTimeout:          envDuration("MATCH_TIMEOUT", 30*time.Second),
		FillWithBots:          envBool("FILL_WITH_BOTS", true),
		AuthGuestEnabled:      envBool("AUTH_GUEST_ENABLED", false),
		MatchTargetScore:      envInt("MATCH_TARGET_SCORE", 20),
		MatchDuration:         envDuration("MATCH_DURATION", 12*time.Minute),
		MatchServerAddr:       env("MATCH_SERVER_ADDR", "ws://match.local:9100"),
		MatchServerToken:      os.Getenv("MATCH_SERVER_TOKEN"),
		MatchServerBin:        os.Getenv("MATCH_SERVER_BIN"),
		MatchServerProject:    os.Getenv("MATCH_SERVER_PROJECT"),
		MatchServerScene:      env("MATCH_SERVER_SCENE", "res://servidor/partida.tscn"),
		MatchServerPortMin:    envInt("MATCH_SERVER_PORT_MIN", 9100),
		MatchServerPortMax:    envInt("MATCH_SERVER_PORT_MAX", 9105),
		MatchServerPublicBase: env("MATCH_SERVER_PUBLIC_BASE", "wss://api.rampwheel.online/match"),
		MatchServerUDPHost:    strings.TrimSpace(os.Getenv("MATCH_SERVER_UDP_HOST")),
		MatchServerBind:       env("MATCH_SERVER_BIND", "127.0.0.1"),
		MatchServerAPIURL:     os.Getenv("MATCH_SERVER_API_URL"),
		MatchServerStart:      envDuration("MATCH_SERVER_START_TIMEOUT", 45*time.Second),
		RoomLobbyTTL:          envDuration("ROOM_LOBBY_TTL", 30*time.Minute),
		RoomArenas:            envList("ROOM_ARENAS", arena.All),
		RoomJoinUserRPS:       envFloat("ROOM_JOIN_USER_RPS", 0.2),
		RoomJoinUserBurst:     envInt("ROOM_JOIN_USER_BURST", 8),
		RoomJoinIPRPS:         envFloat("ROOM_JOIN_IP_RPS", 0.5),
		RoomJoinIPBurst:       envInt("ROOM_JOIN_IP_BURST", 20),
		MatchSweepInterval:    envDuration("MATCH_SWEEP_INTERVAL", time.Minute),
		MatchStaleAfter:       envDuration("MATCH_STALE_AFTER", 30*time.Minute),
		AppleClientID:         os.Getenv("APPLE_CLIENT_ID"),
		AppleTeamID:           os.Getenv("APPLE_TEAM_ID"),
		AppleKeyID:            os.Getenv("APPLE_KEY_ID"),
		R2AccountID:           strings.TrimSpace(os.Getenv("R2_ACCOUNT_ID")),
		R2Bucket:              strings.TrimSpace(os.Getenv("R2_BUCKET")),
		R2AccessKeyID:         strings.TrimSpace(os.Getenv("R2_ACCESS_KEY_ID")),
		R2SecretAccessKey:     strings.TrimSpace(os.Getenv("R2_SECRET_ACCESS_KEY")),
		R2Prefix:              env("R2_PREFIX", "perf"),
		R2MaxUploadBytes:      envInt("R2_MAX_UPLOAD_BYTES", 2097152),
		R2PresignTTLSeconds:   envInt("R2_PRESIGN_TTL_SECONDS", 300),
		LogLevel:              env("LOG_LEVEL", "info"),
		ShutdownTimeout:       envDuration("SHUTDOWN_TIMEOUT", 10*time.Second),
	}

	arenas, err := normalizeArenas(c.RoomArenas)
	if err != nil {
		return Config{}, err
	}
	c.RoomArenas = arenas
	if err := c.validate(); err != nil {
		return Config{}, err
	}
	if c.MatchServerAPIURL == "" { // o servidor de partida roda ao lado da API
		_, port, err := net.SplitHostPort(c.HTTPAddr)
		if err != nil {
			return Config{}, fmt.Errorf("HTTP_ADDR inválido: %w", err)
		}
		c.MatchServerAPIURL = "http://127.0.0.1:" + port
	}
	return c, nil
}

func (c Config) validate() error {
	if strings.TrimSpace(c.DatabaseURL) == "" {
		return fmt.Errorf("DATABASE_URL é obrigatória")
	}
	if strings.TrimSpace(c.JWTSecret) == "" {
		return fmt.Errorf("JWT_SECRET é obrigatória (não defina um segredo no código)")
	}
	if c.MatchServerToken != "" && c.MatchServerToken == c.JWTSecret {
		return fmt.Errorf("MATCH_SERVER_TOKEN deve ser diferente de JWT_SECRET")
	}
	if c.MatchSize < 1 {
		return fmt.Errorf("MATCH_SIZE deve ser >= 1")
	}
	if c.NeoShangaiMatchSize < arena.NeoShangaiMinCars || c.NeoShangaiMatchSize > arena.NeoShangaiMaxCars {
		return fmt.Errorf("NEO_SHANGAI_MATCH_SIZE deve estar entre %d e %d", arena.NeoShangaiMinCars, arena.NeoShangaiMaxCars)
	}
	if c.MatchTargetScore < 1 || c.MatchTargetScore > 1000 {
		return fmt.Errorf("MATCH_TARGET_SCORE deve estar entre 1 e 1000")
	}
	if c.MatchDuration < time.Minute || c.MatchDuration > 60*time.Minute {
		return fmt.Errorf("MATCH_DURATION deve estar entre 1m e 60m")
	}
	if (c.MatchServerBin == "") != (c.MatchServerProject == "") {
		return fmt.Errorf("MATCH_SERVER_BIN e MATCH_SERVER_PROJECT devem ser definidos juntos")
	}
	if c.MatchServerBin != "" && c.MatchServerToken == "" {
		return fmt.Errorf("MATCH_SERVER_TOKEN é obrigatória com o servidor de partida ligado (sem ela o /finish fica desligado)")
	}
	if c.RoomLobbyTTL < time.Minute || c.RoomLobbyTTL > 24*time.Hour {
		return fmt.Errorf("ROOM_LOBBY_TTL deve estar entre 1m e 24h")
	}
	if c.RoomJoinUserRPS <= 0 || c.RoomJoinUserBurst < 1 || c.RoomJoinIPRPS <= 0 || c.RoomJoinIPBurst < 1 {
		return fmt.Errorf("ROOM_JOIN_*_RPS e ROOM_JOIN_*_BURST devem ser positivos")
	}
	if c.MatchServerPortMin < 1 || c.MatchServerPortMax > 65535 {
		return fmt.Errorf("MATCH_SERVER_PORT_MIN/MAX fora do intervalo 1-65535")
	}
	if c.MatchServerPortMin > c.MatchServerPortMax {
		return fmt.Errorf("MATCH_SERVER_PORT_MIN deve ser <= MATCH_SERVER_PORT_MAX")
	}
	if c.R2MaxUploadBytes < 1 {
		return fmt.Errorf("R2_MAX_UPLOAD_BYTES deve ser >= 1")
	}
	if c.R2PresignTTLSeconds < 1 {
		return fmt.Errorf("R2_PRESIGN_TTL_SECONDS deve ser >= 1")
	}
	return nil
}

// R2Enabled informa se todas as credenciais obrigatórias do R2 foram configuradas.
func (c Config) R2Enabled() bool {
	return c.R2AccountID != "" && c.R2Bucket != "" && c.R2AccessKeyID != "" && c.R2SecretAccessKey != ""
}

func env(k, def string) string {
	if v := os.Getenv(k); v != "" {
		return v
	}
	return def
}

// normalizeArenas põe a lista de ROOM_ARENAS nos ids do catálogo (o id antigo
// "parque_do_deserto" vira "deserto"), sem repetidos; id desconhecido é erro.
func normalizeArenas(list []string) ([]string, error) {
	out := make([]string, 0, len(list))
	seen := map[string]bool{}
	for _, raw := range list {
		id, ok := arena.Parse(raw)
		if !ok || strings.TrimSpace(raw) == "" {
			return nil, fmt.Errorf("ROOM_ARENAS tem uma arena que não existe: %q (válidas: %s)", raw, strings.Join(arena.All, ", "))
		}
		if !seen[id] {
			seen[id] = true
			out = append(out, id)
		}
	}
	return out, nil
}

func envList(k string, def []string) []string {
	if l := splitCSV(os.Getenv(k)); len(l) > 0 {
		return l
	}
	return def
}

func envInt(k string, def int) int {
	if v := os.Getenv(k); v != "" {
		if n, err := strconv.Atoi(v); err == nil {
			return n
		}
	}
	return def
}

func envFloat(k string, def float64) float64 {
	if v := os.Getenv(k); v != "" {
		if n, err := strconv.ParseFloat(v, 64); err == nil {
			return n
		}
	}
	return def
}

func envBool(k string, def bool) bool {
	if v := os.Getenv(k); v != "" {
		if b, err := strconv.ParseBool(v); err == nil {
			return b
		}
	}
	return def
}

func envDuration(k string, def time.Duration) time.Duration {
	if v := os.Getenv(k); v != "" {
		if d, err := time.ParseDuration(v); err == nil {
			return d
		}
	}
	return def
}

func splitCSV(s string) []string {
	if strings.TrimSpace(s) == "" {
		return nil
	}
	parts := strings.Split(s, ",")
	out := make([]string, 0, len(parts))
	for _, p := range parts {
		if v := strings.TrimSpace(p); v != "" {
			out = append(out, v)
		}
	}
	return out
}
