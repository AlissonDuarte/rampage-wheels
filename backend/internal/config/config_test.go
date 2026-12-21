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
