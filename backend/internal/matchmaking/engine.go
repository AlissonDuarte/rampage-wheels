// Package matchmaking implementa a lógica de filas e formação de partidas
// (solo e duo), incluindo pareamento de solitários, integridade de party e
// preenchimento com bots. O engine é puro (sem I/O) e testável; a persistência
// e as notificações ficam no Service.
package matchmaking

import (
	"errors"
	"math/rand/v2"
	"sync"
	"time"

	"github.com/clashofcars/backend/internal/arena"
	"github.com/clashofcars/backend/internal/domain"
)

var ErrAlreadyQueued = errors.New("jogador já está na fila")

type Role = domain.MatchRole
type Mode = domain.MatchMode

// Player é um assento real em um carro.
type Player struct {
	UserID string
	Role   Role
}

// Ticket é a unidade que entra na fila. Em duo, uma party de 2 entra como um
// único ticket com 2 jogadores; um solitário de duo entra com 1 jogador.
type Ticket struct {
	ID         string
	UserID     string // dono do ticket (para cancelamento)
	Mode       Mode
	PartyID    string
	Players    []Player
	EnqueuedAt time.Time
	ExpiresAt  time.Time
}

// Car é um carro na partida. Em solo, só Driver (Gunner é nil). Em duo, cada
// assento pode ser um jogador real ou nil (bot).
type Car struct {
	Driver    *Player
	Gunner    *Player
	TicketIDs []string
	ReadyAt   time.Time
	ExpiresAt time.Time
}

// FormedMatch é uma partida formada pelo engine, pronta para persistir.
type FormedMatch struct {
	Mode      Mode
	Cars      []Car
	BotFilled bool
	// Só nas partidas de sala personalizada (vazios na fila).
	Custom        bool
	Arena         string
	BotDifficulty string
}

// TicketIDs retorna todos os tickets envolvidos na partida.
func (m FormedMatch) TicketIDs() []string {
	var out []string
	for _, c := range m.Cars {
		out = append(out, c.TicketIDs...)
	}
	return out
}

// UserIDs retorna os IDs reais (sem bots) na ordem dos carros.
func (m FormedMatch) UserIDs() []string {
	var out []string
	for _, c := range m.Cars {
		if c.Driver != nil {
			out = append(out, c.Driver.UserID)
		}
		if c.Gunner != nil {
			out = append(out, c.Gunner.UserID)
		}
	}
	return out
}

type Engine struct {
	mu           sync.Mutex
	matchSize    int
	timeout      time.Duration
	fillWithBots bool
	now          func() time.Time
	arena        string // arena das partidas que esta fila forma

	solo    []*Ticket
	duoFull []*Car
	duoSolo []*Ticket
	expired []string
}

func New(matchSize int, timeout time.Duration, fillWithBots bool) *Engine {
	return &Engine{
		matchSize:    matchSize,
		timeout:      timeout,
		fillWithBots: fillWithBots,
		now:          time.Now,
		arena:        arena.Default,
	}
}

// ForArena põe a fila numa arena: toda partida formada sai com este id e
// matchSize é o alvo de carros dela. Chame antes de usar a fila.
func (e *Engine) ForArena(id string) *Engine {
	e.arena = id
	return e
}

// Arena é a arena das partidas formadas por esta fila.
func (e *Engine) Arena() string { return e.arena }

// SetClock permite injetar um relógio nos testes.
func (e *Engine) SetClock(fn func() time.Time) { e.now = fn }

// Enqueue adiciona um ticket à fila adequada.
func (e *Engine) Enqueue(t *Ticket) error {
	e.mu.Lock()
	defer e.mu.Unlock()
	if e.contains(t.UserID) {
		return ErrAlreadyQueued
	}
	switch t.Mode {
	case domain.ModeSolo:
		e.solo = append(e.solo, t)
	case domain.ModeDuo:
		if len(t.Players) >= 2 {
			e.duoFull = append(e.duoFull, carFromParty(t))
		} else {
			e.duoSolo = append(e.duoSolo, t)
		}
	default:
		return errors.New("modo inválido")
	}
	return nil
}

// Cancel remove os tickets do usuário e retorna os IDs removidos.
func (e *Engine) Cancel(userID string) []string {
	e.mu.Lock()
	defer e.mu.Unlock()
	var ids []string
	e.solo = removeTicket(e.solo, userID, &ids)
	e.duoSolo = removeTicket(e.duoSolo, userID, &ids)
	// Parties: remove o carro inteiro se algum membro cancelar.
	var kept []*Car
	for _, c := range e.duoFull {
		if carHasUser(c, userID) {
			ids = append(ids, c.TicketIDs...)
		} else {
			kept = append(kept, c)
		}
	}
	e.duoFull = kept
	return ids
}

func (e *Engine) contains(userID string) bool {
	for _, t := range e.solo {
		if t.UserID == userID {
			return true
		}
	}
	for _, t := range e.duoSolo {
		if t.UserID == userID {
			return true
		}
	}
	for _, c := range e.duoFull {
		if carHasUser(c, userID) {
			return true
		}
	}
	return false
}

// Tick expira tickets, pareia solitários e forma partidas.
func (e *Engine) Tick() []FormedMatch {
	e.mu.Lock()
	defer e.mu.Unlock()

	now := e.now()

	// Expiração (fila por tempo demais) só quando NÃO há preenchimento com
	// bots: com bots ativado, o timeout dispara o preenchimento em vez de
	// expirar o ticket.
	if !e.fillWithBots {
		e.solo = e.expireSolo(e.solo, now)
		e.duoSolo = e.expireSolo(e.duoSolo, now)
		e.duoFull = e.expireCars(e.duoFull, now)
	}

	var formed []FormedMatch

	// Solo: agrupa em partidas de matchSize.
	for len(e.solo) >= e.matchSize {
		batch := e.solo[:e.matchSize]
		e.solo = e.solo[e.matchSize:]
		formed = append(formed, soloMatch(batch))
	}

	// Duo: pareia solitários dois a dois em carros.
	for len(e.duoSolo) >= 2 {
		a := e.duoSolo[0]
		b := e.duoSolo[1]
		e.duoSolo = e.duoSolo[2:]
		if rand.IntN(2) == 1 { // quem dirige e quem atira é sorteado
			a, b = b, a
		}
		e.duoFull = append(e.duoFull, pairSolos(a, b))
	}

	// Duo: forma partidas de matchSize carros.
	for len(e.duoFull) >= e.matchSize {
		batch := e.duoFull[:e.matchSize]
		e.duoFull = e.duoFull[e.matchSize:]
		formed = append(formed, duoMatch(batch))
	}

	if e.fillWithBots {
		formed = append(formed, e.botFill(now)...)
	}

	for i := range formed {
		formed[i].Arena = e.arena
	}
	return formed
}

func (e *Engine) botFill(now time.Time) []FormedMatch {
	var formed []FormedMatch

	// Duo: um solitário órfão (ímpar) espera um bot após o timeout.
	if len(e.duoSolo) > 0 && now.Sub(e.duoSolo[0].EnqueuedAt) >= e.timeout {
		t := e.duoSolo[0]
		e.duoSolo = e.duoSolo[1:]
		e.duoFull = append(e.duoFull, &Car{
			Driver:    &Player{UserID: t.UserID, Role: domain.RoleDriver},
			TicketIDs: t.ticketIDs(),
			ReadyAt:   t.EnqueuedAt,
			ExpiresAt: t.ExpiresAt,
		})
	}

	// Duo: carros prontos + bots após o timeout do mais antigo.
	if len(e.duoFull) > 0 && now.Sub(minReadyAt(e.duoFull)) >= e.timeout {
		take := min(len(e.duoFull), e.matchSize)
		cars := append([]*Car{}, e.duoFull[:take]...)
		e.duoFull = e.duoFull[take:]
		for len(cars) < e.matchSize {
			cars = append(cars, &Car{}) // carro-bot (motorista + atirador bots)
		}
		formed = append(formed, FormedMatch{Mode: domain.ModeDuo, Cars: deref(cars), BotFilled: true})
	}

	// Solo: jogadores + bots após o timeout do mais antigo.
	if len(e.solo) > 0 && now.Sub(e.solo[0].EnqueuedAt) >= e.timeout {
		take := min(len(e.solo), e.matchSize)
		cars := make([]Car, 0, e.matchSize)
		for _, t := range e.solo[:take] {
			cars = append(cars, Car{
				Driver:    &Player{UserID: t.UserID, Role: domain.RoleDriver},
				TicketIDs: t.ticketIDs(),
				ReadyAt:   t.EnqueuedAt,
				ExpiresAt: t.ExpiresAt,
			})
		}
		e.solo = e.solo[take:]
		for len(cars) < e.matchSize {
			cars = append(cars, Car{}) // carro-bot (solo: motorista bot)
		}
		formed = append(formed, FormedMatch{Mode: domain.ModeSolo, Cars: cars, BotFilled: true})
	}

	return formed
}

// ---- helpers ----

func carFromParty(t *Ticket) *Car {
	c := &Car{TicketIDs: t.ticketIDs(), ReadyAt: t.EnqueuedAt, ExpiresAt: t.ExpiresAt}
	for _, p := range t.Players {
		pp := p
		if p.Role == domain.RoleGunner {
			c.Gunner = &pp
		} else {
			c.Driver = &pp
		}
	}
	return c
}

func pairSolos(a, b *Ticket) *Car {
	readyAt := a.EnqueuedAt
	if b.EnqueuedAt.After(readyAt) {
		readyAt = b.EnqueuedAt
	}
	expiresAt := a.ExpiresAt
	if b.ExpiresAt.After(expiresAt) {
		expiresAt = b.ExpiresAt
	}
	return &Car{
		Driver:    &Player{UserID: a.UserID, Role: domain.RoleDriver},
		Gunner:    &Player{UserID: b.UserID, Role: domain.RoleGunner},
		TicketIDs: []string{a.ID, b.ID},
		ReadyAt:   readyAt,
		ExpiresAt: expiresAt,
	}
}

func soloMatch(batch []*Ticket) FormedMatch {
	cars := make([]Car, 0, len(batch))
	for _, t := range batch {
		cars = append(cars, Car{
			Driver:    &Player{UserID: t.UserID, Role: domain.RoleDriver},
			TicketIDs: t.ticketIDs(),
			ReadyAt:   t.EnqueuedAt,
			ExpiresAt: t.ExpiresAt,
		})
	}
	return FormedMatch{Mode: domain.ModeSolo, Cars: cars}
}

func duoMatch(batch []*Car) FormedMatch {
	return FormedMatch{Mode: domain.ModeDuo, Cars: deref(batch)}
}

func (t *Ticket) ticketIDs() []string { return []string{t.ID} }

func deref(cars []*Car) []Car {
	out := make([]Car, len(cars))
	for i, c := range cars {
		out[i] = *c
	}
	return out
}

func minReadyAt(cars []*Car) time.Time {
	if len(cars) == 0 {
		return time.Time{}
	}
	m := cars[0].ReadyAt
	for _, c := range cars[1:] {
		if c.ReadyAt.Before(m) {
			m = c.ReadyAt
		}
	}
	return m
}

func carHasUser(c *Car, userID string) bool {
	return (c.Driver != nil && c.Driver.UserID == userID) || (c.Gunner != nil && c.Gunner.UserID == userID)
}

func (e *Engine) expireSolo(list []*Ticket, now time.Time) []*Ticket {
	out := list[:0]
	for _, t := range list {
		if !t.ExpiresAt.IsZero() && now.After(t.ExpiresAt) {
			e.expired = append(e.expired, t.ID)
			continue
		}
		out = append(out, t)
	}
	return out
}

func (e *Engine) expireCars(list []*Car, now time.Time) []*Car {
	out := list[:0]
	for _, c := range list {
		if !c.ExpiresAt.IsZero() && now.After(c.ExpiresAt) {
			e.expired = append(e.expired, c.TicketIDs...)
			continue
		}
		out = append(out, c)
	}
	return out
}

// DrainExpired devolve e limpa os tickets expirados desde a última chamada.
func (e *Engine) DrainExpired() []string {
	e.mu.Lock()
	defer e.mu.Unlock()
	out := e.expired
	e.expired = nil
	return out
}

func removeTicket(list []*Ticket, userID string, ids *[]string) []*Ticket {
	out := list[:0]
	for _, t := range list {
		if t.UserID == userID {
			*ids = append(*ids, t.ID)
			continue
		}
		out = append(out, t)
	}
	return out
}

func min(a, b int) int {
	if a < b {
		return a
	}
	return b
}
