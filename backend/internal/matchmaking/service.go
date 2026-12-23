package matchmaking

import (
	"context"
	"crypto/rand"
	"encoding/hex"
	"errors"
	"log/slog"
	"sync"
	"time"

	"github.com/clashofcars/backend/internal/arena"
	"github.com/clashofcars/backend/internal/domain"
	"github.com/clashofcars/backend/internal/matchalloc"
	"github.com/clashofcars/backend/internal/store"
)

type EventType string

const (
	EventQueueJoined    EventType = "queue_joined"
	EventMatched        EventType = "matched"
	EventRoomReady      EventType = "room_ready"
	EventRoleChoice     EventType = "role_choice"
	EventStarted        EventType = "started"
	EventQueueCancelled EventType = "queue_cancelled"
	EventError          EventType = "error"
)

type Event struct {
	Type EventType `json:"type"`
	Data any       `json:"data"`
}

// Notifier entrega eventos WebSocket aos usuários.
type Notifier interface {
	NotifyUsers(userIDs []string, ev Event)
}

// ErrArenaUnavailable: a arena existe, mas não tem fila ligada neste servidor.
var ErrArenaUnavailable = errors.New("arena indisponível na fila")

type Service struct {
	engines         map[string]*Engine // uma fila por arena
	store           store.Store
	notify          Notifier
	log             *slog.Logger
	matchServerAddr string
	alloc           *matchalloc.Allocator
	tickInterval    time.Duration
	timeout         time.Duration
	handoffs        sync.WaitGroup
}

func NewService(engine *Engine, st store.Store, notify Notifier, log *slog.Logger, matchServerAddr string, tickInterval, timeout time.Duration, alloc *matchalloc.Allocator) *Service {
	return &Service{
		engines:         map[string]*Engine{engine.Arena(): engine},
		store:           st,
		notify:          notify,
		log:             log,
		matchServerAddr: matchServerAddr,
		alloc:           alloc,
		tickInterval:    tickInterval,
		timeout:         timeout,
	}
}

// AddArena liga a fila de outra arena (cada arena tem a sua, com o próprio alvo
// de carros). Chame antes de Start.
func (s *Service) AddArena(e *Engine) { s.engines[e.Arena()] = e }

// Start marca tickets órfãos como expirados e inicia o loop de matchmaking.
func (s *Service) Start(ctx context.Context) {
	if err := s.store.ExpireAllQueued(ctx); err != nil {
		s.log.Warn("falha ao expirar tickets órfãos", "err", err)
	}
	go s.loop(ctx)
}

func (s *Service) loop(ctx context.Context) {
	ticker := time.NewTicker(s.tickInterval)
	defer ticker.Stop()
	for {
		select {
		case <-ctx.Done():
			return
		case <-ticker.C:
			s.step(ctx)
		}
	}
}

func (s *Service) step(ctx context.Context) {
	for _, e := range s.engines {
		formed := e.Tick()
		for _, tid := range e.DrainExpired() {
			_ = s.store.UpdateTicket(ctx, tid, store.TicketUpdate{Status: domain.TicketExpired})
		}
		for _, m := range formed {
			if _, err := s.persistMatch(ctx, m); err != nil {
				s.log.Error("falha ao persistir partida formada", "err", err, "mode", m.Mode, "arena", m.Arena)
			}
		}
	}
}

// Wait espera as partidas que ainda estão subindo o servidor.
func (s *Service) Wait() { s.handoffs.Wait() }

// Join cria o ticket, persiste e entra na fila da arena (vazia = Deserto).
// Quem manda a arena é só uma preferência do cliente: cada arena tem a sua fila
// e só joga junto quem pediu a mesma.
func (s *Service) Join(ctx context.Context, userID string, mode domain.MatchMode, partyID string, prefRole *domain.MatchRole, arenaID string) (domain.MatchmakingTicket, error) {
	arenaID, ok := arena.Parse(arenaID)
	if !ok {
		return domain.MatchmakingTicket{}, ErrArenaUnavailable
	}
	engine := s.engines[arenaID]
	if engine == nil {
		return domain.MatchmakingTicket{}, ErrArenaUnavailable
	}
	if _, err := s.store.GetActiveTicket(ctx, userID); err == nil {
		return domain.MatchmakingTicket{}, ErrAlreadyQueued
	}

	now := time.Now()
	expiresAt := now.Add(s.timeout)

	players, err := s.buildPlayers(ctx, userID, mode, partyID)
	if err != nil {
		return domain.MatchmakingTicket{}, err
	}

	t := domain.MatchmakingTicket{
		UserID:        userID,
		Mode:          mode,
		PreferredRole: prefRole,
		Status:        domain.TicketQueued,
		CreatedAt:     now,
		ExpiresAt:     &expiresAt,
	}
	if partyID != "" {
		t.PartyID = &partyID
	}

	saved, err := s.store.CreateTicket(ctx, t)
	if err != nil {
		return domain.MatchmakingTicket{}, err
	}

	engTicket := &Ticket{
		ID:         saved.ID,
		UserID:     userID,
		Mode:       mode,
		PartyID:    partyID,
		Players:    players,
		EnqueuedAt: now,
		ExpiresAt:  expiresAt,
	}
	if err := engine.Enqueue(engTicket); err != nil {
		_ = s.store.UpdateTicket(ctx, saved.ID, store.TicketUpdate{Status: domain.TicketCancelled})
		return domain.MatchmakingTicket{}, err
	}

	userIDs := playerUserIDs(players)
	s.notify.NotifyUsers(userIDs, Event{Type: EventQueueJoined, Data: map[string]any{
		"ticket_id": saved.ID,
		"mode":      mode,
		"arena":     arenaID,
	}})

	saved.Arena = arenaID
	return saved, nil
}

// Cancel remove da fila e marca os tickets como cancelados.
func (s *Service) Cancel(ctx context.Context, userID string) error {
	var ids []string
	for _, e := range s.engines {
		ids = append(ids, e.Cancel(userID)...)
	}
	if len(ids) == 0 {
		// Pode haver ticket no banco sem contraparte no engine (ex.: restart).
		if t, err := s.store.GetActiveTicket(ctx, userID); err == nil {
			ids = append(ids, t.ID)
		}
	}
	for _, id := range ids {
		_ = s.store.UpdateTicket(ctx, id, store.TicketUpdate{Status: domain.TicketCancelled})
	}
	s.notify.NotifyUsers([]string{userID}, Event{Type: EventQueueCancelled, Data: map[string]any{}})
	return nil
}

func (s *Service) buildPlayers(ctx context.Context, userID string, mode domain.MatchMode, partyID string) ([]Player, error) {
	if mode == domain.ModeDuo && partyID != "" {
		party, err := s.store.GetPartyByID(ctx, partyID)
		if err != nil {
			return nil, errors.New("party não encontrada")
		}
		if party.LeaderID != userID {
			return nil, errors.New("somente o líder da party pode iniciar o duo")
		}
		members, err := s.store.GetPartyMembers(ctx, partyID)
		if err != nil {
			return nil, err
		}
		if len(members) != 2 {
			return nil, errors.New("duo fechado exige exatamente 2 jogadores")
		}
		players := make([]Player, 0, 2)
		for _, m := range members {
			role := domain.RoleGunner
			if m.UserID == userID {
				role = domain.RoleDriver
			}
			players = append(players, Player{UserID: m.UserID, Role: role})
		}
		return players, nil
	}
	return []Player{{UserID: userID, Role: domain.RoleDriver}}, nil
}

// StartRoomMatch cria a partida de uma sala personalizada pelo mesmo caminho da
// fila (tokens, alocador/relay, finalização e pontuação), sem passar por ela.
// Devolve o id; com o alocador ligado a partida fica "waiting" até o servidor
// de jogo ficar pronto.
func (s *Service) StartRoomMatch(ctx context.Context, m FormedMatch) (string, error) {
	return s.persistMatch(ctx, m)
}

func (s *Service) persistMatch(ctx context.Context, m FormedMatch) (string, error) {
	match, err := s.store.CreateMatch(ctx, domain.Match{Mode: m.Mode, MatchSize: len(m.Cars), Arena: m.Arena, BotDifficulty: m.BotDifficulty, Custom: m.Custom})
	if err != nil {
		return "", err
	}

	participants := make([]domain.MatchParticipant, 0, len(m.Cars)*2)
	var seats []humanSeat

	for i, car := range m.Cars {
		if car.Driver != nil {
			token, err := newHandoffToken()
			if err != nil {
				return "", err
			}
			participants = append(participants, domain.MatchParticipant{
				UserID: car.Driver.UserID, IsBot: false, CarIndex: i, Role: domain.RoleDriver, Token: token,
			})
			seats = append(seats, humanSeat{car.Driver.UserID, i, domain.RoleDriver, token})
		} else {
			participants = append(participants, domain.MatchParticipant{
				IsBot: true, CarIndex: i, Role: domain.RoleDriver,
			})
		}
		if m.Mode == domain.ModeDuo {
			if car.Gunner != nil {
				token, err := newHandoffToken()
				if err != nil {
					return "", err
				}
				participants = append(participants, domain.MatchParticipant{
					UserID: car.Gunner.UserID, IsBot: false, CarIndex: i, Role: domain.RoleGunner, Token: token,
				})
				seats = append(seats, humanSeat{car.Gunner.UserID, i, domain.RoleGunner, token})
			} else {
				participants = append(participants, domain.MatchParticipant{
					IsBot: true, CarIndex: i, Role: domain.RoleGunner,
				})
			}
		}
	}

	if err := s.store.AddParticipants(ctx, match.ID, participants); err != nil {
		return "", err
	}

	if s.alloc != nil && s.alloc.Enabled() {
		// Subir o servidor leva alguns segundos (carregar a arena): não pode
		// travar o loop de matchmaking.
		s.handoffs.Add(1)
		go func() {
			defer s.handoffs.Done()
			hctx, cancel := context.WithTimeout(context.WithoutCancel(ctx), 2*time.Minute)
			defer cancel()
			if err := s.handoff(hctx, match.ID, m, participants, seats); err != nil {
				s.log.Error("falha ao entregar partida", "match", match.ID, "err", err)
			}
		}()
		return match.ID, nil
	}
	return match.ID, s.handoff(ctx, match.ID, m, participants, seats)
}

type humanSeat struct {
	userID   string
	carIndex int
	role     domain.MatchRole
	token    string
}

// specParticipants monta a lista do servidor de partida; cada humano leva o
// apelido da conta (bots não têm). Falha ao ler o perfil deixa o nome vazio:
// o placar usa "Jogador N" e a partida não é afetada.
func (s *Service) specParticipants(ctx context.Context, participants []domain.MatchParticipant) []matchalloc.Participant {
	out := make([]matchalloc.Participant, 0, len(participants))
	for _, p := range participants {
		item := matchalloc.Participant{Car: p.CarIndex, Role: string(p.Role), Bot: p.IsBot}
		if !p.IsBot && p.UserID != "" {
			if prof, err := s.store.GetProfile(ctx, p.UserID); err != nil {
				s.log.Warn("sem apelido para o placar", "user", p.UserID, "err", err)
			} else {
				item.Name = prof.Nickname
			}
		}
		out = append(out, item)
	}
	return out
}

// handoff sobe o servidor da partida (se houver alocador) e só então avisa os
// jogadores, para que ninguém receba um endereço que ainda não atende.
func (s *Service) handoff(ctx context.Context, matchID string, m FormedMatch, participants []domain.MatchParticipant, seats []humanSeat) error {
	addr := s.matchServerAddr
	if s.alloc != nil && s.alloc.Enabled() {
		spec := matchalloc.Match{ID: matchID, Mode: string(m.Mode), Arena: m.Arena, BotLevel: botLevel(m.BotDifficulty)}
		for _, st := range seats {
			spec.Seats = append(spec.Seats, matchalloc.Seat{Car: st.carIndex, Role: string(st.role), Token: st.token})
		}
		spec.Participants = s.specParticipants(ctx, participants)
		if !m.Custom && domain.IsRanked(participants) {
			spec.BotLevel = "ultra"
		}
		realAddr, err := s.alloc.Allocate(ctx, spec)
		if err != nil {
			// Sem servidor (falha ou sem porta livre): endereço vazio faz o
			// jogo usar o relay do backend.
			s.log.Error("alocador falhou ao subir a partida", "match", matchID, "err", err)
			addr = ""
		} else {
			addr = realAddr
		}
	}

	now := time.Now()
	for _, tid := range m.TicketIDs() {
		if err := s.store.UpdateTicket(ctx, tid, store.TicketUpdate{
			Status:    domain.TicketMatched,
			MatchID:   &matchID,
			MatchedAt: &now,
		}); err != nil {
			s.log.Warn("falha ao marcar ticket", "ticket", tid, "err", err)
		}
	}
	if err := s.store.SetMatchHandoff(ctx, matchID, addr); err != nil {
		return err
	}

	// Notifica cada jogador com seu carro e papel.
	for _, st := range seats {
		s.notify.NotifyUsers([]string{st.userID}, Event{Type: EventMatched, Data: map[string]any{
			"match_id":  matchID,
			"car_index": st.carIndex,
			"role":      st.role,
			"mode":      m.Mode,
			"arena":     arena.Normalize(m.Arena),
		}})
	}

	// Sala pronta: cada jogador recebe o próprio token de assento.
	for _, st := range seats {
		s.notify.NotifyUsers([]string{st.userID}, Event{Type: EventRoomReady, Data: map[string]any{
			"match_id":     matchID,
			"server_addr":  addr,
			"server_token": st.token,
			"arena":        arena.Normalize(m.Arena),
		}})
	}

	userIDs := m.UserIDs()
	s.notify.NotifyUsers(userIDs, Event{Type: EventStarted, Data: map[string]any{"match_id": matchID, "arena": arena.Normalize(m.Arena)}})

	return nil
}

// botLevel traduz a dificuldade da sala (easy, normal, hard) para o nome que o
// servidor de jogo lê em "nivel_bots".
func botLevel(d string) string {
	switch d {
	case "easy":
		return "facil"
	case "normal":
		return "medio"
	case "hard":
		return "dificil"
	}
	return ""
}

func playerUserIDs(players []Player) []string {
	out := make([]string, 0, len(players))
	for _, p := range players {
		out = append(out, p.UserID)
	}
	return out
}

func newHandoffToken() (string, error) {
	b := make([]byte, 16)
	if _, err := rand.Read(b); err != nil {
		return "", err
	}
	return hex.EncodeToString(b), nil
}
