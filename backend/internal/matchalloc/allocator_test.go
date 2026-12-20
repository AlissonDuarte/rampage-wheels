package matchalloc

import (
	"context"
	"encoding/json"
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
	case "exit1":
		os.Exit(1)
	case "hang":
		select {} // bloqueia até o alocador matar
	default: // exit0: valida o arquivo de config e sai limpo
		if !validConfigFile() {
			os.Exit(2)
		}
		os.Exit(0)
	}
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
	if _, err := a.Allocate(context.Background(), "m", nil); err != ErrDisabled {
		t.Fatalf("esperava ErrDisabled, obteve %v", err)
	}
}

func TestWriteConfig(t *testing.T) {
	a := New(Config{}, nil, nil)
	path, err := a.writeConfig(9101, "match-1", []Seat{
		{Car: 0, Role: "driver", Token: "tok1"},
		{Car: 1, Role: "gunner", Token: "tok2"},
	})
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

	addr, err := a.Allocate(context.Background(), "m1", []Seat{{Car: 0, Role: "driver", Token: "t"}})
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
	addr2, err := a.Allocate(context.Background(), "m2", []Seat{{Car: 0, Role: "driver", Token: "t"}})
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

	if _, err := a.Allocate(context.Background(), "m1", []Seat{{Car: 0, Role: "driver", Token: "t"}}); err != nil {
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

	if _, err := a.Allocate(context.Background(), "m1", []Seat{{Car: 0, Role: "driver", Token: "t"}}); err != nil {
		t.Fatal(err)
	}
	time.Sleep(200 * time.Millisecond) // deixa o filho subir
	a.Shutdown()
	if err := waitExit(t, exited); err == nil {
		t.Fatal("esperava erro (processo morto)")
	}
}
