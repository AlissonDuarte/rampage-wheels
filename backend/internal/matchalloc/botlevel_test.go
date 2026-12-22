package matchalloc

import (
	"os"
	"strings"
	"testing"
)

func TestConfigBotLevel(t *testing.T) {
	a := New(Config{}, nil, nil)
	for level, want := range map[string]bool{"ultra": true, "": false} {
		path, err := a.writeConfig(9100, Match{ID: "m", BotLevel: level})
		if err != nil {
			t.Fatal(err)
		}
		raw, err := os.ReadFile(path)
		os.Remove(path)
		if err != nil {
			t.Fatal(err)
		}
		if got := strings.Contains(string(raw), `"nivel_bots":"ultra"`); got != want || !want && strings.Contains(string(raw), "nivel_bots") {
			t.Fatalf("%q: %s", level, raw)
		}
	}
}
