package config

import (
	"testing"
	"time"
)

func TestMatchDefaults(t *testing.T) {
	t.Setenv("DATABASE_URL", "postgres://example")
	t.Setenv("JWT_SECRET", "test-secret")
	for _, key := range []string{"MATCH_SIZE", "MATCH_TIMEOUT", "FILL_WITH_BOTS", "MATCH_TARGET_SCORE", "MATCH_DURATION"} {
		t.Setenv(key, "")
	}
	c, err := Load()
	if err != nil {
		t.Fatal(err)
	}
	if c.MatchSize != 5 || c.MatchTimeout != 30*time.Second || !c.FillWithBots {
		t.Fatalf("unexpected match defaults: %+v", c)
	}
	if c.MatchTargetScore != 20 || c.MatchDuration != 12*time.Minute {
		t.Fatalf("regra padrao errada (20 pts / 12 min): %d / %s", c.MatchTargetScore, c.MatchDuration)
	}
}

func TestMatchRulesValidation(t *testing.T) {
	t.Setenv("DATABASE_URL", "postgres://example")
	t.Setenv("JWT_SECRET", "test-secret")
	t.Setenv("MATCH_TARGET_SCORE", "0")
	if _, err := Load(); err == nil {
		t.Fatal("alvo 0 deveria ser recusado")
	}
	t.Setenv("MATCH_TARGET_SCORE", "20")
	t.Setenv("MATCH_DURATION", "30s")
	if _, err := Load(); err == nil {
		t.Fatal("duracao de 30s deveria ser recusada")
	}
	t.Setenv("MATCH_DURATION", "720s")
	c, err := Load()
	if err != nil || c.MatchDuration != 720*time.Second {
		t.Fatalf("720s deveria ser aceito: %v", err)
	}
}

func TestArenaSettings(t *testing.T) {
	t.Setenv("DATABASE_URL", "postgres://example")
	t.Setenv("JWT_SECRET", "test-secret")
	t.Setenv("ROOM_ARENAS", "")
	t.Setenv("NEO_SHANGAI_MATCH_SIZE", "")
	c, err := Load()
	if err != nil {
		t.Fatal(err)
	}
	if len(c.RoomArenas) != 3 || c.RoomArenas[0] != "deserto" || c.RoomArenas[1] != "neo_shangai" || c.RoomArenas[2] != "fabrica_colapsada" || c.NeoShangaiMatchSize != 8 {
		t.Fatalf("padrão: %v / %d", c.RoomArenas, c.NeoShangaiMatchSize)
	}

	// id antigo vira deserto e repetidos somem
	t.Setenv("ROOM_ARENAS", "parque_do_deserto, deserto")
	c, err = Load()
	if err != nil || len(c.RoomArenas) != 1 || c.RoomArenas[0] != "deserto" {
		t.Fatalf("alias antigo: %v %v", c.RoomArenas, err)
	}
	t.Setenv("ROOM_ARENAS", "deserto,lua")
	if _, err := Load(); err == nil {
		t.Fatal("arena desconhecida deveria ser recusada")
	}

	t.Setenv("ROOM_ARENAS", "")
	for v, ok := range map[string]bool{"5": false, "6": true, "10": true, "11": false} {
		t.Setenv("NEO_SHANGAI_MATCH_SIZE", v)
		_, err := Load()
		if (err == nil) != ok {
			t.Fatalf("NEO_SHANGAI_MATCH_SIZE=%s: %v", v, err)
		}
	}
}

func TestR2Settings(t *testing.T) {
	t.Setenv("DATABASE_URL", "postgres://example")
	t.Setenv("JWT_SECRET", "test-secret")
	for _, k := range []string{"R2_ACCOUNT_ID", "R2_BUCKET", "R2_ACCESS_KEY_ID", "R2_SECRET_ACCESS_KEY", "R2_PREFIX", "R2_MAX_UPLOAD_BYTES", "R2_PRESIGN_TTL_SECONDS"} {
		t.Setenv(k, "")
	}
	c, err := Load()
	if err != nil {
		t.Fatalf("sem R2 deveria subir normalmente: %v", err)
	}
	if c.R2Enabled() {
		t.Fatal("R2 deveria estar desabilitado sem credenciais")
	}
	if c.R2Prefix != "perf" || c.R2MaxUploadBytes != 2097152 || c.R2PresignTTLSeconds != 300 {
		t.Fatalf("padrões R2 inesperados: %+v", c)
	}

	t.Setenv("R2_ACCOUNT_ID", "acct")
	t.Setenv("R2_BUCKET", "bkt")
	t.Setenv("R2_ACCESS_KEY_ID", "ak")
	t.Setenv("R2_SECRET_ACCESS_KEY", "sk")
	c, err = Load()
	if err != nil || !c.R2Enabled() {
		t.Fatalf("R2 deveria estar habilitado: err=%v enabled=%v", err, c.R2Enabled())
	}
}
