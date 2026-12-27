// Package matchalloc sobe e monitora um processo do servidor de partida
// headless (Godot) por partida. Não simula nada: apenas gerencia o ciclo de vida
// do processo — escolhe uma porta livre, escreve o arquivo de configuração,
// lança o processo, espera ele ficar pronto, observa a saída e libera os
// recursos. A autoridade de encerrar a partida fica com o chamador (callback
// OnExit) e com o próprio servidor, via /finish.
package matchalloc

import (
	"bytes"
	"cmp"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"log/slog"
	"os"
	"os/exec"
	"path"
	"path/filepath"
	"strconv"
	"strings"
	"sync"
	"time"

	"github.com/clashofcars/backend/internal/arena"
)

// Constantes do contrato de lançamento do servidor headless. Os três tempos são
// os mesmos que o processo usa para se auto-encerrar.
const (
	DefaultScene        = "res://servidor/partida.tscn"
	DefaultHostScene    = "res://servidor/anfitriao.tscn"
	DefaultBind         = "127.0.0.1"
	DefaultStartTimeout = 45 * time.Second
	WaitSeconds         = 60  // espera_s: sem ninguém conectar, sai
	EmptySeconds        = 30  // vazio_s: sem jogadores, sai
	MaxSeconds          = 900 // max_s: teto mínimo da partida
	endMarginSeconds    = 120 // folga de max_s sobre a duração da partida
	configFileMode      = 0o600
	readyPrefix         = "SERVIDOR_PRONTO "
)

var (
	// ErrDisabled indica que o alocador está desligado (binário/projeto ausentes).
	ErrDisabled = errors.New("alocador de partidas desligado")
	// ErrClosed indica que o alocador já foi encerrado.
	ErrClosed = errors.New("alocador de partidas encerrado")
)

// Variáveis do backend que o processo do jogo não precisa (e não deve) ver.
var secretEnv = []string{"DATABASE_URL", "TEST_DATABASE_URL", "JWT_SECRET", "POSTGRES_", "APPLE_"}

// Seat é um assento humano entregue ao servidor headless no arquivo de config.
type Seat struct {
	Car   int    `json:"car"`
	Role  string `json:"role"`
	Token string `json:"token"`
}

// Participant é uma linha da partida (humano ou bot). O /finish precisa de
// exatamente um item para cada uma.
type Participant struct {
	Car  int    `json:"car"`
	Role string `json:"role"`
	Bot  bool   `json:"bot"`
	// Name é o apelido do jogador humano (vazio e omitido nos bots); o servidor
	// de partida o usa no placar e cai em "Jogador N" quando não vem.
	Name string `json:"nome,omitempty"`
}

// Rules são as regras da partida que o servidor de jogo aplica.
// Saldo = pontos_abate*abates - pontos_morte*mortes; a partida acaba quando
// alguem chega a alvo_pontos ou quando passa duracao_s (o que vier primeiro).
type Rules struct {
	TargetScore int   `json:"alvo_pontos"`
	KillPoints  int64 `json:"pontos_abate"`
	DeathPoints int64 `json:"pontos_morte"`
	DurationS   int   `json:"duracao_s"`
}

// Match descreve a partida a alocar.
type Match struct {
	ID           string
	Mode         string
	Seats        []Seat
	Participants []Participant
	// BotLevel é o nível que o servidor de jogo lê em "nivel_bots"
	// (facil, medio, dificil ou ultra); vazio = padrão do servidor de partida.
	BotLevel string
	// Arena é o id da arena ("deserto" ou "neo_shangai"); vazia = "deserto".
	Arena string
}

// Config reúne as variáveis de ambiente do alocador (já validadas pelo config).
type Config struct {
	Bin          string // MATCH_SERVER_BIN (binário godot)
	Project      string // MATCH_SERVER_PROJECT (diretório do projeto Godot, ou o .pck do build exportado)
	Scene        string // cena do servidor (res://servidor/partida.tscn)
	Bind         string // MATCH_SERVER_BIND (0.0.0.0 dentro do Docker)
	APIURL       string // MATCH_SERVER_API_URL: onde o processo chama o /finish
	PortMin      int    // MATCH_SERVER_PORT_MIN
	PortMax      int    // MATCH_SERVER_PORT_MAX
	PublicBase   string // ex.: wss://api.rampwheel.online/match (sem a porta)
	StartTimeout time.Duration
	Rules        Rules
	// Slots (MATCH_SERVER_SLOTS) é quantas partidas cada processo Godot roda
	// ao mesmo tempo. 1 = um processo por partida (partida.tscn); mais que 1 =
	// processos anfitriões (anfitriao.tscn) que recebem as partidas pelo stdin.
	Slots     int
	HostScene string // cena do anfitrião (res://servidor/anfitriao.tscn)
}

// OnExit é chamado quando um processo que chegou a ficar pronto termina
// (qualquer código, inclusive limpo). O chamador decide o que fazer: o típico é
// marcar a partida como encerrada sem pontuar se o /finish não chegou.
type OnExit func(matchID string, exitErr error)

type entry struct {
	cmd     *exec.Cmd
	port    int
	cfgPath string
	exited  chan struct{} // fechado quando o processo termina
	exitErr error         // válido depois de exited
}

// Allocator mantém os processos de partida em memória.
type Allocator struct {
	cfg    Config
	onExit OnExit
	log    *slog.Logger

	// launchCmd constrói o comando do processo; trocável em testes.
	launchCmd func(port int, cfgPath string) *exec.Cmd

	// hostCmd constrói o comando de um anfitrião; trocável em testes.
	hostCmd func() *exec.Cmd

	mu      sync.Mutex
	running map[string]*entry // matchID -> processo
	used    map[int]bool      // portas ocupadas
	hosts   []*host           // modo anfitrião (Slots > 1)
	closed  bool
	wg      sync.WaitGroup
}

func New(cfg Config, onExit OnExit, log *slog.Logger) *Allocator {
	if cfg.Scene == "" {
		cfg.Scene = DefaultScene
	}
	if cfg.Bind == "" {
		cfg.Bind = DefaultBind
	}
	if cfg.StartTimeout <= 0 {
		cfg.StartTimeout = DefaultStartTimeout
	}
	if cfg.HostScene == "" {
		cfg.HostScene = DefaultHostScene
	}
	if cfg.Slots < 1 {
		cfg.Slots = 1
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
	a.hostCmd = a.defaultHostCmd
	return a
}

// Enabled informa se o alocador está ativo (binário e projeto configurados).
func (a *Allocator) Enabled() bool {
	return a.cfg.Bin != "" && a.cfg.Project != ""
}

// Allocate lança um processo para a partida, espera a linha SERVIDOR_PRONTO e
// devolve o endereço público. Quando desligado devolve ErrDisabled. Se o
// processo não ficar pronto a tempo ele é morto, a porta é liberada, OnExit NÃO
// é chamado e o erro volta para o chamador decidir o plano B.
func (a *Allocator) Allocate(ctx context.Context, m Match) (string, error) {
	if !a.Enabled() {
		return "", ErrDisabled
	}
	if a.cfg.Slots > 1 {
		return a.allocateHosted(ctx, m)
	}

	port, err := a.pickPort()
	if err != nil {
		return "", err
	}

	cfgPath, err := a.writeConfig(port, m)
	if err != nil {
		a.releasePort(port)
		return "", err
	}
	// O arquivo tem os tokens: não precisa existir depois que o processo o leu.
	defer os.Remove(cfgPath)

	ready := newReadyWriter(os.Stdout)
	cmd := a.launchCmd(port, cfgPath)
	cmd.Stdout = ready
	cmd.WaitDelay = 5 * time.Second
	e := &entry{cmd: cmd, port: port, cfgPath: cfgPath, exited: make(chan struct{})}

	a.mu.Lock()
	if a.closed {
		a.mu.Unlock()
		a.releasePort(port)
		return "", ErrClosed
	}
	if err := cmd.Start(); err != nil {
		a.mu.Unlock()
		a.releasePort(port)
		return "", fmt.Errorf("iniciar servidor de partida: %w", err)
	}
	a.running[m.ID] = e
	a.wg.Add(1)
	a.mu.Unlock()

	go func() {
		e.exitErr = cmd.Wait()
		close(e.exited)
	}()
	a.log.Info("servidor de partida iniciado", "match", m.ID, "porta", port, "pid", cmd.Process.Pid)

	timer := time.NewTimer(a.cfg.StartTimeout)
	defer timer.Stop()
	var startErr error
	select {
	case <-ready.ready:
	case <-e.exited:
		// pronto e saída podem chegar juntos: o select escolhe qualquer um.
		select {
		case <-ready.ready:
		default:
			startErr = fmt.Errorf("servidor de partida saiu antes de ficar pronto: %v", e.exitErr)
		}
	case <-timer.C:
		startErr = fmt.Errorf("servidor de partida não ficou pronto em %s", a.cfg.StartTimeout)
	case <-ctx.Done():
		startErr = ctx.Err()
	}
	if startErr != nil {
		_ = cmd.Process.Kill()
		<-e.exited
		a.forget(m.ID, e)
		a.wg.Done()
		return "", startErr
	}

	go func() {
		defer a.wg.Done()
		a.monitor(m.ID, e)
	}()

	return a.cfg.PublicBase + "/" + strconv.Itoa(port), nil
}

// Shutdown mata todos os processos e espera os monitores terminarem (o OnExit
// de cada um dispara, encerrando as partidas órfãs sem pontuar).
func (a *Allocator) Shutdown() {
	a.mu.Lock()
	a.closed = true
	for _, e := range a.running {
		_ = e.cmd.Process.Kill()
	}
	for _, h := range a.hosts {
		_ = h.cmd.Process.Kill()
	}
	a.mu.Unlock()
	a.wg.Wait()
}

func (a *Allocator) defaultLaunch(_ int, cfgPath string) *exec.Cmd {
	return a.godotCmd(a.cfg.Scene, "--config="+cfgPath)
}

// Exported informa se o servidor é o build exportado (preset "Servidor Linux"):
// MATCH_SERVER_PROJECT aponta para o .pck, que fica ao lado do binário com o
// mesmo nome. O template de release não aceita cena nem --path na linha de
// comando: a cena vai em --cena (servidor/inicio.gd).
func (a *Allocator) Exported() bool {
	return strings.HasSuffix(a.cfg.Project, ".pck")
}

// godotCmd monta o comando de uma cena do servidor, no editor ou no build exportado.
func (a *Allocator) godotCmd(scene string, userArgs ...string) *exec.Cmd {
	var args []string
	dir := a.cfg.Project
	if a.Exported() {
		cena := strings.TrimSuffix(path.Base(scene), ".tscn")
		args = append([]string{"--headless", "--", "--cena=" + cena}, userArgs...)
		dir = filepath.Dir(a.cfg.Project)
	} else {
		args = append([]string{"--headless", "--path", a.cfg.Project, scene, "--"}, userArgs...)
	}
	cmd := exec.Command(a.cfg.Bin, args...)
	cmd.Dir = dir
	cmd.Env = childEnv(os.Environ())
	cmd.Stderr = os.Stderr
	return cmd
}

// childEnv repassa o ambiente sem os segredos que o jogo não usa. O
// MATCH_SERVER_TOKEN fica: é com ele que o servidor chama o /finish.
func childEnv(env []string) []string {
	out := make([]string, 0, len(env))
next:
	for _, kv := range env {
		name, _, _ := strings.Cut(kv, "=")
		for _, s := range secretEnv {
			if name == s || (strings.HasSuffix(s, "_") && strings.HasPrefix(name, s)) {
				continue next
			}
		}
		out = append(out, kv)
	}
	return out
}

func (a *Allocator) monitor(matchID string, e *entry) {
	// teto de segurança: o processo deveria ter saído sozinho em max_s.
	timer := time.NewTimer(time.Duration(a.maxSeconds()+60) * time.Second)
	defer timer.Stop()
	select {
	case <-e.exited:
	case <-timer.C:
		a.log.Warn("matando servidor de partida que não encerrou", "match", matchID, "porta", e.port)
		_ = e.cmd.Process.Kill()
		<-e.exited
	}

	a.forget(matchID, e)
	a.log.Info("servidor de partida encerrado", "match", matchID, "porta", e.port, "exit", e.exitErr)
	if a.onExit != nil {
		a.onExit(matchID, e.exitErr)
	}
}

func (a *Allocator) forget(matchID string, e *entry) {
	a.mu.Lock()
	delete(a.running, matchID)
	delete(a.used, e.port)
	a.mu.Unlock()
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

func (a *Allocator) maxSeconds() int {
	return max(MaxSeconds, a.cfg.Rules.DurationS+endMarginSeconds)
}

func (a *Allocator) writeConfig(port int, m Match) (string, error) {
	raw, err := a.configJSON(port, m)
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

// configJSON é a configuração da partida, a mesma no arquivo do processo
// sozinho e na linha que o anfitrião lê do stdin.
func (a *Allocator) configJSON(port int, m Match) ([]byte, error) {
	finishURL := ""
	if a.cfg.APIURL != "" {
		finishURL = strings.TrimRight(a.cfg.APIURL, "/") + "/v1/service/matches/" + m.ID + "/finish"
	}
	cfg := struct {
		Porta         int           `json:"porta"`
		Bind          string        `json:"bind"`
		MatchID       string        `json:"match_id"`
		Mode          string        `json:"mode"`
		Arena         string        `json:"arena"`
		Assentos      []Seat        `json:"assentos"`
		Participantes []Participant `json:"participantes"`
		Regras        Rules         `json:"regras"`
		FinishURL     string        `json:"finish_url"`
		EsperaS       int           `json:"espera_s"`
		VazioS        int           `json:"vazio_s"`
		MaxS          int           `json:"max_s"`
		NivelBots     string        `json:"nivel_bots,omitempty"`
	}{
		Porta:         port,
		Bind:          a.cfg.Bind,
		MatchID:       m.ID,
		Mode:          m.Mode,
		Arena:         cmp.Or(m.Arena, arena.Default),
		Assentos:      m.Seats,
		Participantes: m.Participants,
		Regras:        a.cfg.Rules,
		FinishURL:     finishURL,
		EsperaS:       WaitSeconds,
		VazioS:        EmptySeconds,
		MaxS:          a.maxSeconds(),
		NivelBots:     m.BotLevel,
	}
	return json.Marshal(cfg)
}

// readyWriter repassa o stdout do processo e avisa quando passa a linha
// SERVIDOR_PRONTO. O exec escreve nele de uma única goroutine.
type readyWriter struct {
	out   io.Writer
	line  []byte
	done  bool
	ready chan struct{}
}

func newReadyWriter(out io.Writer) *readyWriter {
	return &readyWriter{out: out, ready: make(chan struct{})}
}

func (w *readyWriter) Write(p []byte) (int, error) {
	// falha ao repassar o log não pode derrubar o processo da partida.
	_, _ = w.out.Write(p)
	if w.done {
		return len(p), nil
	}
	w.line = append(w.line, p...)
	for {
		i := bytes.IndexByte(w.line, '\n')
		if i < 0 {
			break
		}
		if bytes.HasPrefix(w.line[:i], []byte(readyPrefix)) {
			w.done = true
			w.line = nil
			close(w.ready)
			return len(p), nil
		}
		w.line = w.line[i+1:]
	}
	if len(w.line) > 4096 { // linha sem fim: não é a que interessa
		w.line = w.line[len(w.line)-len(readyPrefix):]
	}
	return len(p), nil
}
