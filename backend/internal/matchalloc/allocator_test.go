package matchalloc

import (
	"context"
	"encoding/json"
	"fmt"
	"io"
	"os"
	"os/exec"
	"runtime"
	"strings"
	"testing"
	"time"
)

// TestHelperProcess é re-executado como "servidor de partida falso" nos testes
// (padrão helper-process): o alocador lança o próprio binário de teste, que
// age como o processo Godot conforme GO_HELPER_MODE.
func TestHelperProcess(t *testing.T) {
	if os.Getenv("GO_WANT_HELPER_PROCESS") != "1" {
		return
	}
	mode := os.Getenv("GO_HELPER_MODE")
	switch mode {
	case "crash": // morre antes de ficar pronto
		os.Exit(3)
	case "mute": // nunca fica pronto
		time.Sleep(time.Minute)
		os.Exit(0)
	}
	if !validConfigFile() {
		os.Exit(2)
	}
	fmt.Println(`SERVIDOR_PRONTO {"porta":9100}`)
	switch mode {
	case "exit1":
		os.Exit(1)
	case "hang":
		time.Sleep(time.Minute) // até o alocador matar
	}
	os.Exit(0)
}

func validConfigFile() bool {
	cfgPath := ""
	for _, a := range os.Args {
		if strings.HasPrefix(a, "--config=") {
			cfgPath = strings.TrimPrefix(a, "--config=")
		}
	}
	if cfgPath == "" {
		return false
	}
	raw, err := os.ReadFile(cfgPath)
	if err != nil {
		return false
	}
	var cfg map[string]any
	return json.Unmarshal(raw, &cfg) == nil
}

// helperLaunch aponta o lançamento do alocador para o helper-process.
func helperLaunch(mode string) func(port int, cfgPath string) *exec.Cmd {
	return func(port int, cfgPath string) *exec.Cmd {
		cmd := exec.Command(os.Args[0], "-test.run=TestHelperProcess", "--", "--config="+cfgPath)
		cmd.Env = append(os.Environ(), "GO_WANT_HELPER_PROCESS=1", "GO_HELPER_MODE="+mode)
		return cmd
	}
}

func testConfig(onExit OnExit) *Allocator {
	return New(Config{
		Bin:        "godot-falso",
		Project:    "jogo-falso",
		PortMin:    9100,
		PortMax:    9100,
		PublicBase: "wss://x.example/match",
	}, onExit, nil)
}

func oneSeat(id string) Match {
	return Match{ID: id, Mode: "solo", Seats: []Seat{{Car: 0, Role: "driver", Token: "t"}}}
}

func waitExit(t *testing.T, exited chan error) error {
	t.Helper()
	select {
	case err := <-exited:
		return err
	case <-time.After(10 * time.Second):
		t.Fatal("OnExit não disparou a tempo")
		return nil
	}
}

func TestAllocatorDisabled(t *testing.T) {
	a := New(Config{}, nil, nil)
	if a.Enabled() {
		t.Fatal("deveria estar desligado")
	}
	if _, err := a.Allocate(context.Background(), Match{ID: "m"}); err != ErrDisabled {
		t.Fatalf("esperava ErrDisabled, obteve %v", err)
	}
}

func TestWriteConfig(t *testing.T) {
	a := New(Config{APIURL: "http://127.0.0.1:8080/", Rules: Rules{TargetScore: 20, KillPoints: 2, DeathPoints: 1, DurationS: 480}}, nil, nil)
	path, err := a.writeConfig(9101, Match{ID: "match-1", Mode: "duo", Seats: []Seat{
		{Car: 0, Role: "driver", Token: "tok1"},
		{Car: 1, Role: "gunner", Token: "tok2"},
	}, Participants: []Participant{{Car: 0, Role: "driver", Name: "Ana"}, {Car: 1, Role: "driver", Bot: true}}})
	if err != nil {
		t.Fatal(err)
	}
	defer os.Remove(path)

	raw, err := os.ReadFile(path)
	if err != nil {
		t.Fatal(err)
	}
	var cfg struct {
		Porta    int    `json:"porta"`
		Bind     string `json:"bind"`
		MatchID  string `json:"match_id"`
		Assentos []Seat `json:"assentos"`
		EsperaS  int    `json:"espera_s"`
		VazioS   int    `json:"vazio_s"`
		MaxS     int    `json:"max_s"`
	}
	if err := json.Unmarshal(raw, &cfg); err != nil {
		t.Fatal(err)
	}
	if cfg.Porta != 9101 || cfg.Bind != "127.0.0.1" || cfg.MatchID != "match-1" {
		t.Fatalf("config inesperado: %+v", cfg)
	}
	if len(cfg.Assentos) != 2 || cfg.Assentos[0].Token != "tok1" || cfg.Assentos[1].Role != "gunner" {
		t.Fatalf("assentos inesperados: %+v", cfg.Assentos)
	}
	if cfg.EsperaS != WaitSeconds || cfg.VazioS != EmptySeconds || cfg.MaxS != MaxSeconds {
		t.Fatalf("tempos inesperados: %+v", cfg)
	}
	var extra struct {
		Mode          string        `json:"mode"`
		Participantes []Participant `json:"participantes"`
		Regras        Rules         `json:"regras"`
		FinishURL     string        `json:"finish_url"`
	}
	if err := json.Unmarshal(raw, &extra); err != nil {
		t.Fatal(err)
	}
	if extra.Mode != "duo" || len(extra.Participantes) != 2 || !extra.Participantes[1].Bot {
		t.Fatalf("participantes inesperados: %+v", extra)
	}
	if extra.Participantes[0].Name != "Ana" || extra.Participantes[1].Name != "" {
		t.Fatalf("nome dos participantes inesperado: %+v", extra.Participantes)
	}
	if extra.Regras.TargetScore != 20 || extra.Regras.KillPoints != 2 || extra.Regras.DeathPoints != 1 || extra.Regras.DurationS != 480 {
		t.Fatalf("regras inesperadas: %+v", extra.Regras)
	}
	if extra.FinishURL != "http://127.0.0.1:8080/v1/service/matches/match-1/finish" {
		t.Fatalf("finish_url inesperada: %s", extra.FinishURL)
	}
	// permissões: só o dono (0600). O Windows ignora chmod, então só verificamos
	// em sistemas POSIX (onde a chave importa de fato).
	if runtime.GOOS != "windows" {
		info, err := os.Stat(path)
		if err != nil {
			t.Fatal(err)
		}
		if info.Mode().Perm() != 0o600 {
			t.Fatalf("perm esperada 0600, obteve %o", info.Mode().Perm())
		}
	}
}

func TestAllocateNormalExitReleasesPort(t *testing.T) {
	exited := make(chan error, 2)
	a := testConfig(func(matchID string, exitErr error) { exited <- exitErr })
	a.launchCmd = helperLaunch("exit0")

	addr, err := a.Allocate(context.Background(), oneSeat("m1"))
	if err != nil {
		t.Fatal(err)
	}
	if addr != "wss://x.example/match/9100" {
		t.Fatalf("addr=%s", addr)
	}
	if err := waitExit(t, exited); err != nil {
		t.Fatalf("esperava saída limpa, obteve %v", err)
	}

	// A porta foi liberada: a próxima partida reutiliza 9100.
	addr2, err := a.Allocate(context.Background(), oneSeat("m2"))
	if err != nil {
		t.Fatal(err)
	}
	if addr2 != "wss://x.example/match/9100" {
		t.Fatalf("porta não liberada, addr2=%s", addr2)
	}
	a.Shutdown()
}

func TestAllocateAbnormalExit(t *testing.T) {
	exited := make(chan error, 1)
	a := testConfig(func(matchID string, exitErr error) { exited <- exitErr })
	a.launchCmd = helperLaunch("exit1")

	if _, err := a.Allocate(context.Background(), oneSeat("m1")); err != nil {
		t.Fatal(err)
	}
	if err := waitExit(t, exited); err == nil {
		t.Fatal("esperava saída com erro (exit 1)")
	}
}

func TestShutdownKillsHangingProcess(t *testing.T) {
	exited := make(chan error, 1)
	a := testConfig(func(matchID string, exitErr error) { exited <- exitErr })
	a.launchCmd = helperLaunch("hang")

	if _, err := a.Allocate(context.Background(), oneSeat("m1")); err != nil {
		t.Fatal(err)
	}
	time.Sleep(200 * time.Millisecond) // deixa o filho subir
	a.Shutdown()
	if err := waitExit(t, exited); err == nil {
		t.Fatal("esperava erro (processo morto)")
	}
}

// Sem SERVIDOR_PRONTO não há endereço: erro, porta livre e OnExit calado.
func TestAllocateNotReady(t *testing.T) {
	for _, mode := range []string{"crash", "mute"} {
		exited := make(chan error, 1)
		a := testConfig(func(matchID string, exitErr error) { exited <- exitErr })
		a.cfg.StartTimeout = 3 * time.Second
		a.launchCmd = helperLaunch(mode)
		if addr, err := a.Allocate(context.Background(), oneSeat("m1")); err == nil {
			t.Fatalf("%s: esperava erro, obteve %s", mode, addr)
		}
		a.launchCmd = helperLaunch("exit0")
		if _, err := a.Allocate(context.Background(), oneSeat("m2")); err != nil {
			t.Fatalf("%s: porta não liberada: %v", mode, err)
		}
		waitExit(t, exited) // só o m2
		a.Shutdown()
		if len(exited) != 0 {
			t.Fatalf("%s: OnExit disparou para quem não ficou pronto", mode)
		}
	}
}

func TestAllocateAfterShutdown(t *testing.T) {
	a := testConfig(nil)
	a.launchCmd = helperLaunch("exit0")
	a.Shutdown()
	if _, err := a.Allocate(context.Background(), oneSeat("m1")); err != ErrClosed {
		t.Fatalf("esperava ErrClosed, obteve %v", err)
	}
}

func TestReadyWriterSplitLines(t *testing.T) {
	w := newReadyWriter(io.Discard)
	for _, chunk := range []string{"Godot Engine\nx SERVIDOR_PRONTO no meio\nSERVI", "DOR_PRONTO {}"} {
		_, _ = w.Write([]byte(chunk))
	}
	select {
	case <-w.ready:
		t.Fatal("pronto antes da linha terminar")
	default:
	}
	_, _ = w.Write([]byte("\r\n"))
	select {
	case <-w.ready:
	default:
		t.Fatal("linha de pronto não reconhecida")
	}
}

func TestChildEnvHidesSecrets(t *testing.T) {
	got := childEnv([]string{"PATH=/bin", "JWT_SECRET=a", "DATABASE_URL=b", "POSTGRES_PASSWORD=c", "APPLE_KEY_ID=d", "MATCH_SERVER_TOKEN=e"})
	if strings.Join(got, ",") != "PATH=/bin,MATCH_SERVER_TOKEN=e" {
		t.Fatalf("ambiente inesperado: %v", got)
	}
}

// Arena e nível dos bots (salas personalizadas) vão na configuração do
// servidor de jogo; "arena" sempre vai (padrão "deserto"), o nível só em sala.
func TestWriteConfigArenaAndBotLevel(t *testing.T) {
	read := func(m Match) map[string]any {
		a := New(Config{}, nil, nil)
		path, err := a.writeConfig(9101, m)
		if err != nil {
			t.Fatal(err)
		}
		defer os.Remove(path)
		raw, _ := os.ReadFile(path)
		var cfg map[string]any
		if err := json.Unmarshal(raw, &cfg); err != nil {
			t.Fatal(err)
		}
		return cfg
	}
	for _, want := range []string{"facil", "medio", "dificil"} {
		cfg := read(Match{ID: "m", Arena: "deserto", BotLevel: want})
		if cfg["arena"] != "deserto" || cfg["nivel_bots"] != want {
			t.Fatalf("%s: %v", want, cfg)
		}
	}
	cfg := read(Match{ID: "m", Arena: "neo_shangai"})
	if cfg["arena"] != "neo_shangai" {
		t.Fatalf("neo_shangai: %v", cfg)
	}
	// sem arena (cliente/partida antiga): sempre "deserto", nunca ausente
	cfg = read(Match{ID: "m"})
	if cfg["arena"] != "deserto" {
		t.Fatalf("arena padrão deve ser deserto: %v", cfg)
	}
	if _, ok := cfg["nivel_bots"]; ok {
		t.Fatalf("fila não deve levar nivel_bots: %v", cfg)
	}
}

func TestAllocateWithUDPHost(t *testing.T) {
	exited := make(chan error, 1)
	a := New(Config{
		Bin:        "godot-falso",
		Project:    "jogo-falso",
		PortMin:    9102,
		PortMax:    9102,
		PublicBase: "wss://api.rampwheel.online/match",
		UDPHost:    "api.rampwheel.online",
	}, func(_ string, err error) { exited <- err }, nil)
	a.launchCmd = helperLaunch("ok")

	addr, err := a.Allocate(context.Background(), oneSeat("m-udp"))
	if err != nil {
		t.Fatalf("Allocate falhou: %v", err)
	}
	want := "wss://api.rampwheel.online/match/9102?udp=api.rampwheel.online:9102"
	if addr != want {
		t.Fatalf("esperava %q, obteve %q", want, addr)
	}
	if err := waitExit(t, exited); err != nil {
		t.Fatalf("esperava saída limpa, obteve %v", err)
	}
}
