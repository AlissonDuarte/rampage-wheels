package config
import ("testing"; "time")
func TestMatchDefaults(t *testing.T) {
 t.Setenv("DATABASE_URL", "postgres://example")
 t.Setenv("JWT_SECRET", "test-secret")
 for _, key := range []string{"MATCH_SIZE", "MATCH_TIMEOUT", "FILL_WITH_BOTS", "KILL_TARGET", "MATCH_DURATION"} { t.Setenv(key, "") }
 c, err := Load(); if err != nil { t.Fatal(err) }
 if c.MatchSize != 5 || c.MatchTimeout != 30*time.Second || !c.FillWithBots || c.KillTarget != 20 || c.MatchDuration != 8*time.Minute { t.Fatalf("unexpected match defaults: %+v", c) }
}
