package matchmaking

import (
	"context"
	"errors"
	"testing"
	"time"

	"github.com/clashofcars/backend/internal/arena"
	"github.com/clashofcars/backend/internal/domain"
)

func TestEngineStampsArenaOnFormedMatch(t *testing.T) {
	base := time.Now()
	for _, c := range []struct {
		name string
		e    *Engine
		size int
		want string
	}{
		{"padrão é o deserto", New(5, time.Minute, false), 5, arena.Deserto},
		{"neo shangai com 6 carros", New(6, time.Minute, false).ForArena(arena.NeoShangai), 6, arena.NeoShangai},
		{"neo shangai com 10 carros", New(10, time.Minute, false).ForArena(arena.NeoShangai), 10, arena.NeoShangai},
	} {
		for i := 0; i < c.size; i++ {
			mustEnqueue(t, c.e, newSoloTicket(string(rune('a'+i)), string(rune('A'+i)), base))
		}
		formed := c.e.Tick()
		if len(formed) != 1 || len(formed[0].Cars) != c.size || formed[0].Arena != c.want {
			t.Fatalf("%s: %+v", c.name, formed)
		}
	}
}

func TestNeoShangaiQueueWaitsForItsOwnTarget(t *testing.T) {
	e := New(6, time.Minute, false).ForArena(arena.NeoShangai)
	base := time.Now()
	for i := 0; i < 5; i++ {
		mustEnqueue(t, e, newSoloTicket(string(rune('a'+i)), string(rune('A'+i)), base))
	}
	if formed := e.Tick(); len(formed) != 0 {
		t.Fatalf("5 jogadores não fecham uma partida de 6: %+v", formed)
	}
}

func TestServiceJoinRejectsUnknownOrUnreleasedArena(t *testing.T) {
	// sem a fila de neo_shangai ligada
	s := NewService(New(5, time.Minute, false), nil, nil, nil, "", time.Second, time.Minute, nil)
	for _, id := range []string{arena.NeoShangai, "lua", "Neo_Shangai"} {
		_, err := s.Join(context.Background(), "u1", domain.ModeSolo, "", nil, id)
		if !errors.Is(err, ErrArenaUnavailable) {
			t.Fatalf("arena %q: esperava ErrArenaUnavailable, veio %v", id, err)
		}
	}
	s.AddArena(New(8, time.Minute, false).ForArena(arena.NeoShangai))
	if len(s.engines) != 2 || s.engines[arena.NeoShangai] == nil || s.engines[arena.Deserto] == nil {
		t.Fatalf("filas: %v", s.engines)
	}
}
