// Package matchalloc sobe e monitora um processo do servidor de partida
// headless (Godot) por partida. Não simula nada: apenas gerencia o ciclo de vida
// do processo — escolhe uma porta livre, escreve o arquivo de configuração,
// lança o processo, observa a saída e libera os recursos. A autoridade de
// encerrar a partida fica com o chamador (callback OnExit).
package matchalloc

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"log/slog"
	"os"
	"os/exec"
	"strconv"
	"sync"
	"time"
)

// Constantes do contrato de lançamento do servidor headless (Fase 2). Os três
// tempos são os mesmos que o processo usa para se auto-encerrar.
const (
	DefaultScene   = "res://servidor/partida.tscn"
	WaitSeconds    = 60  // espera_s: sem ninguém conectar, sai
	EmptySeconds   = 30  // vazio_s: sem jogadores, sai
	MaxSeconds     = 900 // max_s: teto da partida
	hardTimeout    = time.Duration(MaxSeconds+60) * time.Second
	configFileMode = 0o600
)

// ErrDisabled indica que o alocador está desligado (binário/projeto ausentes).
var ErrDisabled = errors.New("alocador de partidas desligado")

// Seat é um assento humano entregue ao servidor headless no arquivo de config.
type Seat struct {
	Car   int    `json:"car"`
	Role  string `json:"role"`
	Token string `json:"token"`
}

// Config reúne as variáveis de ambiente do alocador (já validadas pelo config).
type Config struct {
	Bin        string // MATCH_SERVER_BIN (binário godot)
	Project    string // MATCH_SERVER_PROJECT (diretório do projeto Godot)
	Scene      string // cena do servidor (res://servidor/partida.tscn)
	PortMin    int    // MATCH_SERVER_PORT_MIN
	PortMax    int    // MATCH_SERVER_PORT_MAX
	PublicBase string // ex.: wss://api.rampwheel.online/match (sem a porta)
}

// OnExit é chamado quando o processo termina (qualquer código, inclusive limpo).
// O chamador decide o que fazer: na fase 2 nada de /finish, então o típico é
// marcar a partida como encerrada sem pontuar (idempotente).
type OnExit func(matchID string, exitErr error)

type entry struct {
	cmd     *exec.Cmd
	port    int
	cfgPath string
}

// Allocator mantém os processos de partida em memória.
type Allocator struct {
	cfg    Config
	onExit OnExit
	log    *slog.Logger

	// launchCmd constrói o comando do processo; trocável em testes.
	launchCmd func(port int, cfgPath string) *exec.Cmd

	mu      sync.Mutex
	running map[string]*entry // matchID -> processo
	used    map[int]bool      // portas ocupadas
	wg      sync.WaitGroup
}

func New(cfg Config, onExit OnExit, log *slog.Logger) *Allocator {
	if cfg.Scene == "" {
		cfg.Scene = DefaultScene
	}
	if log == nil {
		log = slog.Default()
	}
	a := &Allocator{
		cfg:     cfg,
		onExit:  onExit,
		log:     log,
		running: make(map[string]*entry),
		used:    make(map[int]bool),
	}
	a.launchCmd = a.defaultLaunch
	return a
}

// Enabled informa se o alocador está ativo (binário e projeto configurados).
func (a *Allocator) Enabled() bool {
	return a.cfg.Bin != "" && a.cfg.Project != ""
}

// Allocate lança um processo para a partida e devolve o endereço público.
// Quando desligado devolve ErrDisabled. O processo é monitorado em background:
// ao sair (ou no teto de segurança) a porta é liberada e OnExit é chamado.
func (a *Allocator) Allocate(ctx context.Context, matchID string, seats []Seat) (string, error) {
	if !a.Enabled() {
		return "", ErrDisabled
	}

	port, err := a.pickPort()
	if err != nil {
		return "", err
	}

	cfgPath, err := a.writeConfig(port, matchID, seats)
	if err != nil {
		a.releasePort(port)
		return "", err
	}

	cmd := a.launchCmd(port, cfgPath)
	if err := cmd.Start(); err != nil {
		_ = os.Remove(cfgPath)
		a.releasePort(port)
		return "", fmt.Errorf("iniciar servidor de partida: %w", err)
	}

	e := &entry{cmd: cmd, port: port, cfgPath: cfgPath}
	a.mu.Lock()
	a.running[matchID] = e
	a.mu.Unlock()

	a.log.Info("servidor de partida iniciado", "match", matchID, "porta", port, "pid", cmd.Process.Pid)
	a.wg.Add(1)
	go func() {
		defer a.wg.Done()
		a.monitor(matchID, e)
	}()

	return a.cfg.PublicBase + "/" + strconv.Itoa(port), nil
}

// Shutdown mata todos os processos e espera os monitores terminarem (o OnExit
// de cada um dispara, encerrando as partidas órfãs sem pontuar).
func (a *Allocator) Shutdown() {
	a.mu.Lock()
	entries := make([]*entry, 0, len(a.running))
	for _, e := range a.running {
		entries = append(entries, e)
	}
	a.mu.Unlock()

	for _, e := range entries {
		if e.cmd.Process != nil {
			_ = e.cmd.Process.Kill()
		}
	}
	a.wg.Wait()
}

func (a *Allocator) defaultLaunch(port int, cfgPath string) *exec.Cmd {
	cmd := exec.Command(a.cfg.Bin,
		"--headless", "--path", a.cfg.Project, a.cfg.Scene, "--", "--config="+cfgPath)
	cmd.Dir = a.cfg.Project
	cmd.Stdout = os.Stdout
	cmd.Stderr = os.Stderr
	return cmd
}

func (a *Allocator) monitor(matchID string, e *entry) {
	wait := make(chan error, 1)
	go func() { wait <- e.cmd.Wait() }()

	var exitErr error
	select {
	case exitErr = <-wait:
		// o processo saiu sozinho (qualquer código).
	case <-time.After(hardTimeout):
		// teto de segurança: o servidor não se encerrou a tempo.
		a.log.Warn("matando servidor de partida que não encerrou", "match", matchID, "porta", e.port)
		_ = e.cmd.Process.Kill()
		exitErr = <-wait
	}

	a.mu.Lock()
	delete(a.running, matchID)
	delete(a.used, e.port)
	a.mu.Unlock()
	_ = os.Remove(e.cfgPath)

	a.log.Info("servidor de partida encerrado", "match", matchID, "porta", e.port, "exit", exitErr)
	if a.onExit != nil {
		a.onExit(matchID, exitErr)
	}
}

func (a *Allocator) pickPort() (int, error) {
	a.mu.Lock()
	defer a.mu.Unlock()
	for p := a.cfg.PortMin; p <= a.cfg.PortMax; p++ {
		if !a.used[p] {
			a.used[p] = true
			return p, nil
		}
	}
	return 0, fmt.Errorf("sem portas livres no intervalo %d-%d", a.cfg.PortMin, a.cfg.PortMax)
}

func (a *Allocator) releasePort(port int) {
	a.mu.Lock()
	delete(a.used, port)
	a.mu.Unlock()
}

func (a *Allocator) writeConfig(port int, matchID string, seats []Seat) (string, error) {
	cfg := struct {
		Porta    int    `json:"porta"`
		Bind     string `json:"bind"`
		MatchID  string `json:"match_id"`
		Assentos []Seat `json:"assentos"`
		EsperaS  int    `json:"espera_s"`
		VazioS   int    `json:"vazio_s"`
		MaxS     int    `json:"max_s"`
	}{
		Porta:    port,
		Bind:     "127.0.0.1",
		MatchID:  matchID,
		Assentos: seats,
		EsperaS:  WaitSeconds,
		VazioS:   EmptySeconds,
		MaxS:     MaxSeconds,
	}
	raw, err := json.Marshal(cfg)
	if err != nil {
		return "", err
	}
	f, err := os.CreateTemp("", "match-*.json")
	if err != nil {
		return "", err
	}
	path := f.Name()
	if _, err := f.Write(raw); err != nil {
		_ = f.Close()
		_ = os.Remove(path)
		return "", err
	}
	if err := f.Close(); err != nil {
		_ = os.Remove(path)
		return "", err
	}
	if err := os.Chmod(path, configFileMode); err != nil {
		_ = os.Remove(path)
		return "", err
	}
	return path, nil
}
