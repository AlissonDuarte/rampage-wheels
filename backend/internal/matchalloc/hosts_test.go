package matchalloc

import (
	"bufio"
	"context"
	"encoding/json"
	"fmt"
	"os"
	"os/exec"
	"strings"
	"sync"
	"testing"
	"time"
)

// TestHelperHost é o anfitrião falso: lê partidas do stdin como o
// anfitriao.gd e responde conforme GO_HOST_MODE. Cada partida dura
// GO_HOST_MATCH_MS e sai com código 0.
func TestHelperHost(t *testing.T) {
	if os.Getenv("GO_WANT_HELPER_HOST") != "1" {
		return
	}
	mode := os.Getenv("GO_HOST_MODE")
	if mode == "mute" {
		time.Sleep(time.Minute)
		os.Exit(0)
	}
	dur, _ := time.ParseDuration(os.Getenv("GO_HOST_MATCH_MS") + "ms")
	var mu sync.Mutex
	out := func(s string) { mu.Lock(); fmt.Println(s); mu.Unlock() }
	out(`ANFITRIAO_PRONTO {"vagas":2}`)
	var wg sync.WaitGroup
	sc := bufio.NewScanner(os.Stdin)
	sc.Buffer(make([]byte, 64*1024), 1<<20)
	for sc.Scan() {
		var req struct {
			Cmd    string `json:"cmd"`
			Config struct {
				Porta   int    `json:"porta"`
				MatchID string `json:"match_id"`
			} `json:"config"`
		}
		if json.Unmarshal(sc.Bytes(), &req) != nil {
			os.Exit(7)
		}
		if req.Cmd == "drenar" {
			break
		}
		id, porta := req.Config.MatchID, req.Config.Porta
		if mode == "refuse" {
			out(fmt.Sprintf(`PARTIDA_SAIU {"match_id":%q,"codigo":2}`, id))
			continue
		}
		out(fmt.Sprintf(`SERVIDOR_PRONTO {"porta":%d,"match_id":%q}`, porta, id))
		if mode == "die" {
			time.Sleep(dur)
			os.Exit(1)
		}
		wg.Add(1)
		go func() {
			defer wg.Done()
			time.Sleep(dur)
			out(fmt.Sprintf(`PARTIDA_SAIU {"match_id":%q,"codigo":0}`, id))
		}()
	}
	wg.Wait()
	os.Exit(0)
}

func hostAllocator(t *testing.T, mode string, matchMs, ports int, onExit OnExit) *Allocator {
	t.Helper()
	a := New(Config{
		Bin:          "godot-falso",
		Project:      "jogo-falso",
		PortMin:      9100,
		PortMax:      9100 + ports - 1,
		PublicBase:   "wss://x.example/match",
		Slots:        2,
		StartTimeout: 5 * time.Second,
	}, onExit, nil)
	a.hostCmd = func() *exec.Cmd {
		cmd := exec.Command(os.Args[0], "-test.run=TestHelperHost")
		cmd.Env = append(os.Environ(), "GO_WANT_HELPER_HOST=1", "GO_HOST_MODE="+mode, fmt.Sprintf("GO_HOST_MATCH_MS=%d", matchMs))
		return cmd
	}
	t.Cleanup(a.Shutdown)
	return a
}

func (a *Allocator) hostCount() int {
	a.mu.Lock()
	defer a.mu.Unlock()
	return len(a.hosts)
}

func eventually(t *testing.T, what string, cond func() bool) {
	t.Helper()
	for end := time.Now().Add(5 * time.Second); time.Now().Before(end); time.Sleep(20 * time.Millisecond) {
		if cond() {
			return
		}
	}
	t.Fatal(what)
}

func TestHostedMatchesShareProcess(t *testing.T) {
	exits := make(chan error, 8)
	a := hostAllocator(t, "ok", 600, 3, func(_ string, err error) { exits <- err })
	ctx := context.Background()
	addrs := map[string]bool{}
	for _, id := range []string{"m1", "m2"} {
		addr, err := a.Allocate(ctx, oneSeat(id))
		if err != nil {
			t.Fatalf("%s: %v", id, err)
		}
		addrs[addr] = true
	}
	if len(addrs) != 2 {
		t.Fatalf("cada partida precisa da sua porta: %v", addrs)
	}
	if n := a.hostCount(); n != 1 {
		t.Fatalf("duas partidas deveriam caber num anfitrião, há %d", n)
	}
	if _, err := a.Allocate(ctx, oneSeat("m1")); err == nil || !strings.Contains(err.Error(), "já está alocada") {
		t.Fatalf("match_id repetido deveria falhar: %v", err)
	}
	if _, err := a.Allocate(ctx, oneSeat("m3")); err != nil {
		t.Fatal(err)
	}
	if n := a.hostCount(); n != 2 {
		t.Fatalf("a terceira partida deveria abrir outro anfitrião, há %d", n)
	}
	for i := 0; i < 3; i++ {
		if err := waitExit(t, exits); err != nil {
			t.Fatalf("partida limpa deveria sair sem erro: %v", err)
		}
	}
	// os dois esvaziaram: um é drenado e o outro fica de reserva
	eventually(t, "deveria sobrar um anfitrião de reserva", func() bool { return a.hostCount() == 1 })
	if _, err := a.Allocate(ctx, oneSeat("m4")); err != nil {
		t.Fatalf("portas e vagas deveriam ter voltado: %v", err)
	}
	if n := a.hostCount(); n != 1 {
		t.Fatalf("a reserva deveria receber a partida nova, há %d anfitriões", n)
	}
}

func TestHostedRefusedReleasesPort(t *testing.T) {
	a := hostAllocator(t, "refuse", 0, 1, nil)
	for i := 0; i < 2; i++ {
		_, err := a.Allocate(context.Background(), oneSeat(fmt.Sprintf("r%d", i)))
		if err == nil || !strings.Contains(err.Error(), "código 2") {
			t.Fatalf("esperava recusa com código 2, obteve %v", err)
		}
	}
}

func TestHostedHostDeathEndsMatches(t *testing.T) {
	exits := make(chan error, 4)
	a := hostAllocator(t, "die", 300, 2, func(_ string, err error) { exits <- err })
	if _, err := a.Allocate(context.Background(), oneSeat("d1")); err != nil {
		t.Fatal(err)
	}
	err := waitExit(t, exits)
	if err == nil || !strings.Contains(err.Error(), "anfitrião encerrado") {
		t.Fatalf("esperava erro de anfitrião morto, obteve %v", err)
	}
	eventually(t, "anfitrião morto deveria sair da lista", func() bool { return a.hostCount() == 0 })
	eventually(t, "porta deveria voltar", func() bool {
		a.mu.Lock()
		defer a.mu.Unlock()
		return len(a.used) == 0
	})
}

func TestHostedHostNeverReady(t *testing.T) {
	a := hostAllocator(t, "mute", 0, 1, nil)
	a.cfg.StartTimeout = 300 * time.Millisecond
	if _, err := a.Allocate(context.Background(), oneSeat("x")); err == nil {
		t.Fatal("anfitrião mudo deveria falhar")
	}
	if a.hostCount() != 0 || len(a.used) != 0 {
		t.Fatal("anfitrião e porta deveriam ser liberados")
	}
}

func TestGodotCmdEditorAndExported(t *testing.T) {
	ed := New(Config{Bin: "/usr/local/bin/godot", Project: "/game", Slots: 2}, nil, nil)
	got := strings.Join(ed.defaultHostCmd().Args[1:], " ")
	if want := "--headless --path /game res://servidor/anfitriao.tscn -- --vagas=2"; got != want {
		t.Fatalf("editor:\n got %q\nwant %q", got, want)
	}
	if ed.Exported() {
		t.Fatal("pasta do projeto não é build exportado")
	}
	ex := New(Config{Bin: "/game/servidor.x86_64", Project: "/game/servidor.pck", Slots: 2}, nil, nil)
	if !ex.Exported() {
		t.Fatal(".pck deveria ligar o modo exportado")
	}
	c := ex.defaultLaunch(9100, "/tmp/m.json")
	got = strings.Join(c.Args[1:], " ")
	if want := "--headless -- --cena=partida --config=/tmp/m.json"; got != want || c.Dir != "/game" {
		t.Fatalf("exportado:\n got %q (dir %q)\nwant %q (dir /game)", got, c.Dir, want)
	}
	got = strings.Join(ex.defaultHostCmd().Args[1:], " ")
	if want := "--headless -- --cena=anfitriao --vagas=2"; got != want {
		t.Fatalf("anfitrião exportado:\n got %q\nwant %q", got, want)
	}
}
