package rooms

import (
	"context"
	"errors"
	"net/http"
	"strings"
	"testing"
	"time"

	"github.com/clashofcars/backend/internal/domain"
	"github.com/clashofcars/backend/internal/matchmaking"
	"github.com/clashofcars/backend/internal/store"
)

func TestNewCodeAlphabetAndUniqueness(t *testing.T) {
	seen := map[string]bool{}
	count := map[rune]int{}
	for i := 0; i < 20000; i++ {
		c, err := NewCode()
		if err != nil {
			t.Fatal(err)
		}
		if len(c) != CodeLen {
			t.Fatalf("tamanho %d: %q", len(c), c)
		}
		if strings.ContainsAny(c, "0O1IL") {
			t.Fatalf("caractere ambíguo em %q", c)
		}
		for _, r := range c {
			if !strings.ContainsRune(alphabet, r) {
				t.Fatalf("fora do alfabeto: %q", c)
			}
			count[r]++
		}
		seen[c] = true
	}
	if len(seen) < 19990 { // 31^6 combinações: colisão é rara
		t.Fatalf("códigos repetidos demais: %d únicos de 20000", len(seen))
	}
	// sem viés: cada letra perto de 1/31 (tolerância larga, só pega erro grosseiro)
	expect := 20000 * CodeLen / len(alphabet)
	for r, n := range count {
		if n < expect*8/10 || n > expect*12/10 {
			t.Fatalf("letra %c fora do esperado: %d (esperado ~%d)", r, n, expect)
		}
	}
}

func TestNormalizeCode(t *testing.T) {
	for in, want := range map[string]string{"abc234": "ABC234", " ab-c2 34 ": "ABC234", "ABCDEF": "ABCDEF"} {
		if got, ok := NormalizeCode(in); !ok || got != want {
			t.Fatalf("%q -> %q %v", in, got, ok)
		}
	}
	for _, in := range []string{"", "ABC23", "ABC2345", "ABC0EF", "ABCIEF", "ABC1EF", "ABCOEF", "ABCLEF", "ABC;EF", "ÁBC234"} {
		if _, ok := NormalizeCode(in); ok {
			t.Fatalf("%q deveria ser inválido", in)
		}
	}
}

func svc() *Service {
	return New(nil, nil, Config{MaxCars: 5, Arenas: []string{"parque_do_deserto"}}, nil)
}

func TestValidateOnlyAcceptsTheFiveOptions(t *testing.T) {
	s := svc()
	o, err := s.Validate(Options{MinCars: 2})
	if err != nil || o.Mode != domain.ModeSolo || o.Arena != "parque_do_deserto" || o.BotDifficulty != domain.BotNormal {
		t.Fatalf("padrões: %+v %v", o, err)
	}
	bad := []Options{
		{Mode: "squad", MinCars: 2},
		{Arena: "lua", MinCars: 2},
		{BotDifficulty: "insano", MinCars: 2},
		{MinCars: 1},
		{MinCars: 6},
		{MinCars: 0},
	}
	for _, b := range bad {
		err := func() error { _, e := s.Validate(b); return e }()
		var e *Error
		if !errors.As(err, &e) || e.Status != 400 || e.Msg == "" {
			t.Fatalf("%+v deveria dar 400 em português, deu %v", b, err)
		}
	}
	for n := 2; n <= 5; n++ {
		if _, err := s.Validate(Options{MinCars: n, Mode: domain.ModeDuo}); err != nil {
			t.Fatalf("min %d: %v", n, err)
		}
	}
}

func room(mode domain.MatchMode, fill bool, min, players int) domain.Room {
	r := domain.Room{Mode: mode, FillBots: fill, MinCars: min, Arena: "parque_do_deserto", BotDifficulty: domain.BotHard}
	for i := 0; i < players; i++ {
		r.Players = append(r.Players, domain.RoomPlayer{UserID: string(rune('a' + i))})
	}
	return r
}

func TestBuildLineup(t *testing.T) {
	type want struct {
		cars, humans int
		errStatus    int
		botFilled    bool
	}
	cases := []struct {
		name string
		r    domain.Room
		want want
	}{
		{"solo, bots completam até o mínimo", room(domain.ModeSolo, true, 4, 1), want{4, 1, 0, true}},
		{"solo, mais jogadores que o mínimo", room(domain.ModeSolo, true, 2, 3), want{3, 3, 0, false}},
		{"solo sem bots, jogadores suficientes", room(domain.ModeSolo, false, 3, 3), want{3, 3, 0, false}},
		{"solo sem bots, faltam jogadores", room(domain.ModeSolo, false, 3, 2), want{0, 0, 422, false}},
		{"solo, sala acima do máximo", room(domain.ModeSolo, true, 2, 6), want{0, 0, 409, false}},
		{"duo, dupla completa", room(domain.ModeDuo, false, 2, 4), want{2, 4, 0, false}},
		{"duo, ímpar com bots completa a dupla", room(domain.ModeDuo, true, 2, 3), want{2, 3, 0, true}},
		{"duo, ímpar sem bots bloqueia", room(domain.ModeDuo, false, 2, 3), want{0, 0, 422, false}},
		{"duo, bots completam carros", room(domain.ModeDuo, true, 5, 2), want{5, 2, 0, true}},
		{"duo sem bots, faltam carros", room(domain.ModeDuo, false, 3, 4), want{0, 0, 422, false}},
		{"duo, 10 jogadores", room(domain.ModeDuo, false, 2, 10), want{5, 10, 0, false}},
		{"duo, 11 jogadores", room(domain.ModeDuo, true, 2, 11), want{0, 0, 409, false}},
	}
	for _, c := range cases {
		fm, err := BuildLineup(c.r, 5)
		if c.want.errStatus != 0 {
			var e *Error
			if !errors.As(err, &e) || e.Status != c.want.errStatus {
				t.Fatalf("%s: esperava erro %d, veio %v", c.name, c.want.errStatus, err)
			}
			continue
		}
		if err != nil {
			t.Fatalf("%s: %v", c.name, err)
		}
		humans := 0
		for _, car := range fm.Cars {
			if car.Driver != nil {
				humans++
			}
			if car.Gunner != nil {
				humans++
			}
		}
		if len(fm.Cars) != c.want.cars || humans != c.want.humans || fm.BotFilled != c.want.botFilled {
			t.Fatalf("%s: carros=%d humanos=%d bots=%v (esperado %+v)", c.name, len(fm.Cars), humans, fm.BotFilled, c.want)
		}
		if fm.Arena != "parque_do_deserto" || fm.Mode != c.r.Mode {
			t.Fatalf("%s: arena/modo não repassados: %+v", c.name, fm)
		}
		if c.r.FillBots && fm.BotDifficulty != "hard" || !c.r.FillBots && fm.BotDifficulty != "" {
			t.Fatalf("%s: dificuldade %q", c.name, fm.BotDifficulty)
		}
	}
	// duo: pela ordem de entrada, o primeiro de cada dupla é o motorista
	fm, _ := BuildLineup(room(domain.ModeDuo, true, 2, 3), 5)
	if fm.Cars[0].Driver.UserID != "a" || fm.Cars[0].Gunner.UserID != "b" || fm.Cars[1].Driver.UserID != "c" || fm.Cars[1].Gunner != nil {
		t.Fatalf("duplas fora de ordem: %+v", fm.Cars)
	}
}

// fakeStore implementa só o que Start usa; chamar outra coisa dá pânico.
type fakeStore struct {
	store.Store
	room     domain.Room
	reopened bool
	finished string
}

func (f *fakeStore) LockRoomForStart(_ context.Context, _, userID string, _ time.Time, validate func(domain.Room) error) (domain.Room, error) {
	if f.room.HostID != userID {
		return domain.Room{}, store.ErrNotHost
	}
	if err := validate(f.room); err != nil {
		return domain.Room{}, err
	}
	return f.room, nil
}
func (f *fakeStore) FinishRoomStart(_ context.Context, _, matchID string) error {
	f.finished = matchID
	return nil
}
func (f *fakeStore) ReopenRoom(context.Context, string, time.Time, time.Duration) error {
	f.reopened = true
	return nil
}

type fakeStarter struct {
	got matchmaking.FormedMatch
	err error
}

func (f *fakeStarter) StartRoomMatch(_ context.Context, m matchmaking.FormedMatch) (string, error) {
	f.got = m
	return "match-1", f.err
}

func TestStartPassesOnlyRoomOptionsAndReopensOnFailure(t *testing.T) {
	r := room(domain.ModeDuo, true, 3, 2)
	r.HostID = "a"
	fs, st := &fakeStore{room: r}, &fakeStarter{}
	s := New(fs, st, Config{MaxCars: 5}, nil)

	_, id, err := s.Start(context.Background(), "a", "ABC234")
	if err != nil || id != "match-1" || fs.finished != "match-1" {
		t.Fatalf("start: %v %q %q", err, id, fs.finished)
	}
	if st.got.Arena != "parque_do_deserto" || st.got.BotDifficulty != "hard" || st.got.Mode != domain.ModeDuo || len(st.got.Cars) != 3 {
		t.Fatalf("payload da partida: %+v", st.got)
	}

	if _, _, err := s.Start(context.Background(), "b", "ABC234"); err == nil || !strings.Contains(err.Error(), "Só o dono") {
		t.Fatalf("não-dono deveria receber erro em português: %v", err)
	}

	st.err = errors.New("banco fora")
	fs.finished = ""
	_, _, err = s.Start(context.Background(), "a", "ABC234")
	var e *Error
	if !errors.As(err, &e) || e.Status != http.StatusInternalServerError || !fs.reopened || fs.finished != "" {
		t.Fatalf("falha deveria reabrir a sala: err=%v reopened=%v finished=%q", err, fs.reopened, fs.finished)
	}
}
