package matchalloc

// Modo anfitrião (Config.Slots > 1): em vez de um processo Godot por partida,
// processos anfitriões (anfitriao.tscn) rodam até Slots partidas cada um, cada
// partida no seu próprio mundo de física e na sua própria porta. O contrato com
// o chamador é o mesmo de Allocate: endereço público na volta e OnExit quando a
// partida termina. Protocolo (uma linha por mensagem):
//
//	stdin:  {"cmd":"partida","config":{...}}   (mesmo JSON do --config)
//	        {"cmd":"drenar"}                    (sai quando a última acabar)
//	stdout: ANFITRIAO_PRONTO {"vagas":N}
//	        SERVIDOR_PRONTO {"porta":P,"match_id":"..."}
//	        PARTIDA_SAIU {"match_id":"...","codigo":C}

import (
	"bufio"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"os"
	"os/exec"
	"strconv"
	"strings"
	"sync"
	"time"
)

const (
	hostReadyPrefix = "ANFITRIAO_PRONTO "
	matchExitPrefix = "PARTIDA_SAIU "
	codeHostDied    = -1
)

type host struct {
	cmd      *exec.Cmd
	stdin    io.WriteCloser
	writeMu  sync.Mutex
	ready    chan struct{} // ANFITRIAO_PRONTO
	exited   chan struct{} // processo terminou
	exitErr  error         // válido depois de exited
	matches  map[string]*hosted
	draining bool // protegido por Allocator.mu
}

// hosted é uma partida dentro de um anfitrião.
type hosted struct {
	port  int
	ready chan struct{} // SERVIDOR_PRONTO
	done  chan struct{} // PARTIDA_SAIU ou anfitrião morto
	code  int           // válido depois de done
	once  sync.Once
}

func (h *host) send(line []byte) error {
	h.writeMu.Lock()
	defer h.writeMu.Unlock()
	_, err := h.stdin.Write(line)
	return err
}

func (a *Allocator) defaultHostCmd() *exec.Cmd {
	cmd := exec.Command(a.cfg.Bin,
		"--headless", "--path", a.cfg.Project, a.cfg.HostScene, "--", "--vagas="+strconv.Itoa(a.cfg.Slots))
	cmd.Dir = a.cfg.Project
	cmd.Env = childEnv(os.Environ())
	cmd.Stderr = os.Stderr
	return cmd
}

func (a *Allocator) allocateHosted(ctx context.Context, m Match) (string, error) {
	port, err := a.pickPort()
	if err != nil {
		return "", err
	}
	raw, err := a.configJSON(port, m)
	if err != nil {
		a.releasePort(port)
		return "", err
	}
	hm := &hosted{port: port, ready: make(chan struct{}), done: make(chan struct{})}
	h, err := a.reserveSlot(ctx, m.ID, hm)
	if err != nil {
		a.releasePort(port)
		return "", err
	}
	// Daqui em diante a porta só volta quando o anfitrião disser PARTIDA_SAIU
	// (ou morrer): mesmo se desistirmos de esperar, a partida pode subir lá.
	line := append(append([]byte(`{"cmd":"partida","config":`), raw...), "}\n"...)
	if err := h.send(line); err != nil {
		a.finishHosted(h, m.ID, codeHostDied)
		return "", fmt.Errorf("enviar partida ao anfitrião: %w", err)
	}
	a.log.Info("partida enviada ao anfitrião", "match", m.ID, "porta", port, "pid", h.cmd.Process.Pid)

	timer := time.NewTimer(a.cfg.StartTimeout)
	defer timer.Stop()
	select {
	case <-hm.ready:
	case <-hm.done:
		select {
		case <-hm.ready: // pronta e já encerrada: o monitor avisa
		default:
			return "", fmt.Errorf("partida saiu antes de ficar pronta (código %d)", hm.code)
		}
	case <-timer.C:
		return "", fmt.Errorf("partida não ficou pronta em %s", a.cfg.StartTimeout)
	case <-ctx.Done():
		return "", ctx.Err()
	}

	a.wg.Add(1)
	go func() {
		defer a.wg.Done()
		a.monitorHosted(m.ID, h, hm)
	}()
	return a.cfg.PublicBase + "/" + strconv.Itoa(port), nil
}

// reserveSlot põe a partida num anfitrião com vaga, subindo um novo se todos
// estiverem cheios. A vaga fica reservada já na escolha (sem corrida).
func (a *Allocator) reserveSlot(ctx context.Context, id string, hm *hosted) (*host, error) {
	a.mu.Lock()
	if a.closed {
		a.mu.Unlock()
		return nil, ErrClosed
	}
	for _, h := range a.hosts {
		if _, dup := h.matches[id]; dup {
			a.mu.Unlock()
			return nil, fmt.Errorf("partida %s já está alocada", id)
		}
	}
	for _, h := range a.hosts {
		if !h.draining && len(h.matches) < a.cfg.Slots {
			h.matches[id] = hm
			a.mu.Unlock()
			return h, nil
		}
	}
	a.mu.Unlock()
	return a.startHost(ctx, id, hm)
}

// startHost sobe um anfitrião, espera ANFITRIAO_PRONTO e já reserva nele a
// primeira partida.
func (a *Allocator) startHost(ctx context.Context, id string, hm *hosted) (*host, error) {
	cmd := a.hostCmd()
	cmd.WaitDelay = 5 * time.Second
	stdin, err := cmd.StdinPipe()
	if err != nil {
		return nil, err
	}
	stdout, err := cmd.StdoutPipe()
	if err != nil {
		return nil, err
	}
	h := &host{cmd: cmd, stdin: stdin, ready: make(chan struct{}), exited: make(chan struct{}), matches: map[string]*hosted{}}
	if err := cmd.Start(); err != nil {
		return nil, fmt.Errorf("iniciar anfitrião de partidas: %w", err)
	}
	a.wg.Add(1)
	go func() {
		defer a.wg.Done()
		a.readHost(h, stdout)
	}()
	a.log.Info("anfitrião de partidas iniciado", "pid", cmd.Process.Pid, "vagas", a.cfg.Slots)

	timer := time.NewTimer(a.cfg.StartTimeout)
	defer timer.Stop()
	var startErr error
	select {
	case <-h.ready:
	case <-h.exited:
		startErr = fmt.Errorf("anfitrião saiu antes de ficar pronto: %v", h.exitErr)
	case <-timer.C:
		startErr = fmt.Errorf("anfitrião não ficou pronto em %s", a.cfg.StartTimeout)
	case <-ctx.Done():
		startErr = ctx.Err()
	}
	a.mu.Lock()
	if startErr == nil && a.closed {
		startErr = ErrClosed
	}
	if startErr != nil {
		a.mu.Unlock()
		_ = cmd.Process.Kill()
		<-h.exited
		return nil, startErr
	}
	h.matches[id] = hm
	a.hosts = append(a.hosts, h)
	a.mu.Unlock()
	return h, nil
}

// readHost repassa o stdout do anfitrião para o log e entrega os eventos às
// partidas. Quando o processo acaba, encerra todas as que ficaram.
func (a *Allocator) readHost(h *host, stdout io.Reader) {
	sc := bufio.NewScanner(stdout)
	sc.Buffer(make([]byte, 64*1024), 1<<20)
	var readyOnce sync.Once
	for sc.Scan() {
		line := sc.Text()
		_, _ = fmt.Fprintln(os.Stdout, line)
		switch {
		case strings.HasPrefix(line, hostReadyPrefix):
			readyOnce.Do(func() { close(h.ready) })
		case strings.HasPrefix(line, readyPrefix):
			var ev struct {
				MatchID string `json:"match_id"`
			}
			if json.Unmarshal([]byte(line[len(readyPrefix):]), &ev) == nil {
				a.mu.Lock()
				hm := h.matches[ev.MatchID]
				a.mu.Unlock()
				if hm != nil {
					select {
					case <-hm.ready:
					default:
						close(hm.ready)
					}
				}
			}
		case strings.HasPrefix(line, matchExitPrefix):
			var ev struct {
				MatchID string `json:"match_id"`
				Code    int    `json:"codigo"`
			}
			if json.Unmarshal([]byte(line[len(matchExitPrefix):]), &ev) == nil {
				a.finishHosted(h, ev.MatchID, ev.Code)
			}
		}
	}
	_, _ = io.Copy(io.Discard, stdout)
	h.exitErr = h.cmd.Wait()
	close(h.exited)

	a.mu.Lock()
	for i, o := range a.hosts {
		if o == h {
			a.hosts = append(a.hosts[:i], a.hosts[i+1:]...)
			break
		}
	}
	ids := make([]string, 0, len(h.matches))
	for id := range h.matches {
		ids = append(ids, id)
	}
	a.mu.Unlock()
	for _, id := range ids {
		a.finishHosted(h, id, codeHostDied)
	}
	a.log.Info("anfitrião de partidas encerrado", "pid", h.cmd.Process.Pid, "exit", h.exitErr, "partidas_perdidas", len(ids))
}

// finishHosted libera a vaga e a porta da partida. Um anfitrião que esvaziou
// é drenado se houver outro aceitando partidas (fica um só de reserva).
func (a *Allocator) finishHosted(h *host, id string, code int) {
	a.mu.Lock()
	hm := h.matches[id]
	if hm == nil {
		a.mu.Unlock()
		return
	}
	delete(h.matches, id)
	delete(a.used, hm.port)
	drain := false
	if len(h.matches) == 0 && !h.draining && code != codeHostDied {
		for _, o := range a.hosts {
			if o != h && !o.draining {
				drain = true
				h.draining = true
				break
			}
		}
	}
	a.mu.Unlock()
	hm.once.Do(func() {
		hm.code = code
		close(hm.done)
	})
	if drain {
		a.log.Info("drenando anfitrião vazio", "pid", h.cmd.Process.Pid)
		_ = h.send([]byte(`{"cmd":"drenar"}` + "\n"))
	}
}

func (a *Allocator) monitorHosted(matchID string, h *host, hm *hosted) {
	timer := time.NewTimer(time.Duration(a.maxSeconds()+60) * time.Second)
	defer timer.Stop()
	var exitErr error
	select {
	case <-hm.done:
		switch hm.code {
		case 0:
		case codeHostDied:
			exitErr = fmt.Errorf("anfitrião encerrado: %v", h.exitErr)
		default:
			exitErr = fmt.Errorf("partida saiu com código %d", hm.code)
		}
	case <-timer.C:
		// Não dá para matar só esta partida sem derrubar as outras do
		// anfitrião: avisa o chamador; a porta volta quando ela sair.
		exitErr = errors.New("partida não encerrou dentro de max_s")
		a.log.Warn("partida no anfitrião passou do teto", "match", matchID, "porta", hm.port, "pid", h.cmd.Process.Pid)
	}
	a.log.Info("partida encerrada no anfitrião", "match", matchID, "porta", hm.port, "exit", exitErr)
	if a.onExit != nil {
		a.onExit(matchID, exitErr)
	}
}
