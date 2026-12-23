// Package rooms implementa as salas personalizadas com código de convite.
// O dono escolhe só cinco opções (modo, arena, bots, dificuldade, mínimo de
// carros); fim da partida, duração, pontuação e recompensas continuam fixos do
// servidor. A partida sai pelo mesmo caminho da fila (matchmaking.Service).
package rooms

import (
	"context"
	"crypto/rand"
	"errors"
	"log/slog"
	"slices"
	"strings"
	"time"

	"github.com/clashofcars/backend/internal/arena"
	"github.com/clashofcars/backend/internal/domain"
	"github.com/clashofcars/backend/internal/matchmaking"
	"github.com/clashofcars/backend/internal/store"
)

const (
	CodeLen    = 6
	DefaultTTL = 30 * time.Minute
	// Sem I, L, O, 0 e 1: não se confundem lendo ou ditando.
	alphabet = "ABCDEFGHJKMNPQRSTUVWXYZ23456789"
	// bytes >= limit são descartados para o sorteio não favorecer letras.
	limit = 256 - 256%len(alphabet)
)

// DefaultArenas é a lista fixa de arenas que existem no jogo.
var DefaultArenas = arena.All

// MinCarsDefault pede o mínimo de carros padrão da arena escolhida (2 no
// Deserto, 6 na Neo Shangai). É o que vale quando o cliente não manda min_cars.
const MinCarsDefault = -1

// Error leva o status HTTP e a mensagem em português para o cliente.
type Error struct {
	Status int
	Msg    string
}

func (e *Error) Error() string { return e.Msg }

func fail(status int, msg string) *Error { return &Error{status, msg} }

var (
	errNotFound   = fail(404, "Sala não encontrada. O código é inválido ou expirou.")
	errFull       = fail(409, "A sala está cheia.")
	errStarted    = fail(409, "A partida desta sala já foi iniciada.")
	errNotHost    = fail(403, "Só o dono da sala pode iniciar a partida.")
	errInRoom     = fail(409, "Você já está em outra sala. Saia dela primeiro.")
	errQueued     = fail(409, "Você está na fila de partida. Cancele a fila antes de usar uma sala.")
	errBusyCode   = fail(503, "Não foi possível criar a sala agora. Tente de novo.")
	errStartFails = fail(500, "Não foi possível iniciar a partida. Tente de novo.")
)

// Options são as únicas escolhas do dono.
type Options struct {
	Mode          domain.MatchMode
	Arena         string
	FillBots      bool
	BotDifficulty domain.BotDifficulty
	MinCars       int
}

type Config struct {
	MaxCars int           // MATCH_SIZE (limite de carros do Deserto)
	Arenas  []string      // arenas liberadas; o servidor valida
	TTL     time.Duration // lobby inativo expira
}

// Starter cria a partida de uma sala (matchmaking.Service).
type Starter interface {
	StartRoomMatch(ctx context.Context, m matchmaking.FormedMatch) (string, error)
}

type Service struct {
	store   store.Store
	starter Starter
	cfg     Config
	log     *slog.Logger
	now     func() time.Time
}

func New(st store.Store, starter Starter, cfg Config, log *slog.Logger) *Service {
	if cfg.TTL <= 0 {
		cfg.TTL = DefaultTTL
	}
	list := make([]string, 0, len(cfg.Arenas))
	for _, a := range cfg.Arenas {
		if id, ok := arena.Parse(a); ok && !slices.Contains(list, id) {
			list = append(list, id)
		}
	}
	if len(list) == 0 {
		list = DefaultArenas
	}
	cfg.Arenas = list
	if cfg.MaxCars < 1 {
		cfg.MaxCars = 5
	}
	if log == nil {
		log = slog.Default()
	}
	return &Service{store: st, starter: starter, cfg: cfg, log: log, now: time.Now}
}

// MaxCars é o limite de carros do Deserto (MATCH_SIZE).
func (s *Service) MaxCars() int { return s.cfg.MaxCars }

// MaxCarsFor é o limite de carros da sala na arena (10 na Neo Shangai).
func (s *Service) MaxCarsFor(arenaID string) int {
	_, hi := arena.CarLimits(arenaID, s.cfg.MaxCars)
	return hi
}

// minAllowed: o mínimo é 2 carros no Deserto (ou o máximo, se o servidor só
// comporta 1) e 6 na Neo Shangai.
func (s *Service) minAllowed(arenaID string) int {
	lo, _ := arena.CarLimits(arenaID, s.cfg.MaxCars)
	return lo
}

// NewCode sorteia um código com aleatório seguro, sem viés.
func NewCode() (string, error) {
	out := make([]byte, 0, CodeLen)
	buf := make([]byte, 16)
	for len(out) < CodeLen {
		if _, err := rand.Read(buf); err != nil {
			return "", err
		}
		for _, b := range buf {
			if int(b) < limit && len(out) < CodeLen {
				out = append(out, alphabet[int(b)%len(alphabet)])
			}
		}
	}
	return string(out), nil
}

// NormalizeCode põe em maiúsculas e tira espaços e hífens; ok=false se não tem
// a forma de um código (assim nem chega ao banco).
func NormalizeCode(raw string) (string, bool) {
	c := strings.ToUpper(strings.NewReplacer(" ", "", "-", "").Replace(strings.TrimSpace(raw)))
	if len(c) != CodeLen {
		return "", false
	}
	for _, r := range c {
		if !strings.ContainsRune(alphabet, r) {
			return "", false
		}
	}
	return c, true
}

// Validate confere as opções e preenche os padrões. Só as cinco opções existem.
func (s *Service) Validate(o Options) (Options, error) {
	if o.Mode == "" {
		o.Mode = domain.ModeSolo
	}
	if o.Mode != domain.ModeSolo && o.Mode != domain.ModeDuo {
		return o, fail(400, "Modo inválido. Use solo ou duo.")
	}
	id, ok := arena.Parse(o.Arena)
	if strings.TrimSpace(o.Arena) == "" { // sem arena: o Deserto (ou a primeira liberada, se ele estiver fora)
		id, ok = arena.Default, true
		if !slices.Contains(s.cfg.Arenas, id) {
			id = s.cfg.Arenas[0]
		}
	}
	if !ok || !slices.Contains(s.cfg.Arenas, id) {
		return o, fail(400, "Arena inválida. Use "+strings.Join(s.cfg.Arenas, " ou ")+".")
	}
	o.Arena = id
	if o.BotDifficulty == "" {
		o.BotDifficulty = domain.BotNormal
	}
	if !o.BotDifficulty.Valid() {
		return o, fail(400, "Dificuldade dos bots inválida. Use easy, normal ou hard.")
	}
	lo, hi := s.minAllowed(o.Arena), s.MaxCarsFor(o.Arena)
	if o.MinCars == MinCarsDefault {
		o.MinCars = lo
	}
	if o.MinCars < lo || o.MinCars > hi {
		return o, fail(400, "Mínimo de carros inválido: use um valor de "+itoa(lo)+" a "+itoa(hi)+".")
	}
	return o, nil
}

func itoa(n int) string {
	if n == 0 {
		return "0"
	}
	var b []byte
	for ; n > 0; n /= 10 {
		b = append([]byte{byte('0' + n%10)}, b...)
	}
	return string(b)
}

// Create abre uma sala e põe o dono nela.
func (s *Service) Create(ctx context.Context, userID string, o Options) (domain.Room, error) {
	o, err := s.Validate(o)
	if err != nil {
		return domain.Room{}, err
	}
	if _, err := s.store.GetActiveTicket(ctx, userID); err == nil {
		return domain.Room{}, errQueued
	}
	// quem cria uma sala sai de qualquer outra em que esteja
	if err := s.store.LeaveLobbies(ctx, userID, s.now(), s.cfg.TTL); err != nil {
		return domain.Room{}, s.internal(err)
	}
	for range 8 {
		code, err := NewCode()
		if err != nil {
			return domain.Room{}, s.internal(err)
		}
		room, err := s.store.CreateRoom(ctx, domain.Room{
			Code: code, HostID: userID, Mode: o.Mode, Arena: o.Arena, FillBots: o.FillBots,
			BotDifficulty: o.BotDifficulty, MinCars: o.MinCars,
		}, s.now(), s.cfg.TTL)
		switch {
		case err == nil:
			return room, nil
		case errors.Is(err, store.ErrCodeTaken):
			continue
		case errors.Is(err, store.ErrAlreadyInRoom):
			return domain.Room{}, errInRoom
		default:
			return domain.Room{}, s.internal(err)
		}
	}
	return domain.Room{}, errBusyCode
}

// Join entra numa sala pelo código.
func (s *Service) Join(ctx context.Context, userID, rawCode string) (domain.Room, error) {
	code, ok := NormalizeCode(rawCode)
	if !ok {
		return domain.Room{}, errNotFound
	}
	if _, err := s.store.GetActiveTicket(ctx, userID); err == nil {
		return domain.Room{}, errQueued
	}
	// entrar numa sala tira o jogador das outras (a mesma sala não conta)
	if cur, err := s.store.GetRoomByUser(ctx, userID, s.now()); err == nil && cur.Code != code {
		if err := s.store.LeaveLobbies(ctx, userID, s.now(), s.cfg.TTL); err != nil {
			return domain.Room{}, s.internal(err)
		}
	}
	// o limite de carros depende da arena da sala (que nunca muda depois de criada)
	cur, err := s.store.GetRoom(ctx, code, s.now())
	if err != nil {
		return domain.Room{}, s.mapErr(err)
	}
	room, err := s.store.JoinRoom(ctx, code, userID, s.MaxCarsFor(cur.Arena), s.now(), s.cfg.TTL)
	return room, s.mapErr(err)
}

// Get devolve a sala só para quem está nela (o código não vaza quem joga).
func (s *Service) Get(ctx context.Context, userID, rawCode string) (domain.Room, error) {
	code, ok := NormalizeCode(rawCode)
	if !ok {
		return domain.Room{}, errNotFound
	}
	room, err := s.store.GetRoom(ctx, code, s.now())
	if err != nil {
		return domain.Room{}, s.mapErr(err)
	}
	if !room.HasPlayer(userID) {
		return domain.Room{}, errNotFound
	}
	return room, nil
}

// Current devolve a sala de lobby em que o jogador está (para retomar).
func (s *Service) Current(ctx context.Context, userID string) (domain.Room, error) {
	room, err := s.store.GetRoomByUser(ctx, userID, s.now())
	return room, s.mapErr(err)
}

// Leave sai da sala; closed indica que ela ficou vazia e fechou.
func (s *Service) Leave(ctx context.Context, userID, rawCode string) (closed bool, err error) {
	code, ok := NormalizeCode(rawCode)
	if !ok {
		return false, errNotFound
	}
	closed, err = s.store.LeaveRoom(ctx, code, userID, s.now(), s.cfg.TTL)
	return closed, s.mapErr(err)
}

// LeaveLobbies tira o jogador de qualquer sala de lobby (ao entrar na fila).
func (s *Service) LeaveLobbies(ctx context.Context, userID string) {
	if err := s.store.LeaveLobbies(ctx, userID, s.now(), s.cfg.TTL); err != nil {
		s.log.Warn("falha ao sair das salas", "user", userID, "err", err)
	}
}

// Start inicia a partida (só o dono). Só uma chamada vence; as outras recebem
// "já iniciada". Devolve a sala e o id da partida criada.
func (s *Service) Start(ctx context.Context, userID, rawCode string) (domain.Room, string, error) {
	code, ok := NormalizeCode(rawCode)
	if !ok {
		return domain.Room{}, "", errNotFound
	}
	var fm matchmaking.FormedMatch
	room, err := s.store.LockRoomForStart(ctx, code, userID, s.now(), func(r domain.Room) error {
		var err error
		fm, err = BuildLineup(r, s.MaxCarsFor(r.Arena))
		return err
	})
	if err != nil {
		return domain.Room{}, "", s.mapErr(err)
	}
	matchID, err := s.starter.StartRoomMatch(ctx, fm)
	if err != nil {
		s.log.Error("falha ao criar a partida da sala", "room", code, "err", err)
		if rerr := s.store.ReopenRoom(context.WithoutCancel(ctx), code, s.now(), s.cfg.TTL); rerr != nil {
			s.log.Error("falha ao reabrir a sala", "room", code, "err", rerr)
		}
		return domain.Room{}, "", errStartFails
	}
	if err := s.store.FinishRoomStart(context.WithoutCancel(ctx), code, matchID); err != nil {
		s.log.Error("falha ao marcar a sala como iniciada", "room", code, "match", matchID, "err", err)
	}
	room.State, room.MatchID = domain.RoomStarted, matchID
	return room, matchID, nil
}

func (s *Service) internal(err error) error {
	s.log.Error("erro nas salas", "err", err)
	return fail(500, "Erro interno. Tente de novo.")
}

func (s *Service) mapErr(err error) error {
	switch {
	case err == nil:
		return nil
	case errors.Is(err, store.ErrNotFound):
		return errNotFound
	case errors.Is(err, store.ErrRoomFull):
		return errFull
	case errors.Is(err, store.ErrRoomStarted):
		return errStarted
	case errors.Is(err, store.ErrNotHost):
		return errNotHost
	case errors.Is(err, store.ErrAlreadyInRoom):
		return errInRoom
	}
	var e *Error
	if errors.As(err, &e) {
		return e
	}
	return s.internal(err)
}

// BuildLineup monta os carros da partida; maxCars é o limite da arena da sala
// (MaxCarsFor). total = max(mínimo, carros com gente). Com bots, os carros e assentos que faltam viram bots; sem bots, só
// inicia com jogadores suficientes. Duo: duplas pela ordem de entrada (o
// primeiro é o motorista).
func BuildLineup(r domain.Room, maxCars int) (matchmaking.FormedMatch, error) {
	n := len(r.Players)
	fm := matchmaking.FormedMatch{Mode: r.Mode, Arena: arena.Normalize(r.Arena), Custom: true}
	humanCars := n
	if r.Mode == domain.ModeDuo {
		humanCars = (n + 1) / 2
	}
	if humanCars > maxCars {
		return fm, errFull
	}
	total := max(r.MinCars, humanCars)
	if total > maxCars {
		total = maxCars
	}
	if !r.FillBots {
		if r.Mode == domain.ModeDuo && n%2 == 1 {
			return fm, fail(422, "No modo duo sem bots, a sala precisa de um número par de jogadores.")
		}
		if humanCars < total {
			return fm, fail(422, "Precisa de mais jogadores para iniciar: mínimo de "+itoa(total)+" carros.")
		}
	}
	for i := 0; i < total; i++ {
		var car matchmaking.Car
		if r.Mode == domain.ModeDuo {
			if 2*i < n {
				car.Driver = &matchmaking.Player{UserID: r.Players[2*i].UserID, Role: domain.RoleDriver}
			}
			if 2*i+1 < n {
				car.Gunner = &matchmaking.Player{UserID: r.Players[2*i+1].UserID, Role: domain.RoleGunner}
			}
		} else if i < n {
			car.Driver = &matchmaking.Player{UserID: r.Players[i].UserID, Role: domain.RoleDriver}
		}
		fm.Cars = append(fm.Cars, car)
	}
	if r.FillBots {
		fm.BotDifficulty = string(r.BotDifficulty)
		fm.BotFilled = total > humanCars || (r.Mode == domain.ModeDuo && n%2 == 1)
	}
	return fm, nil
}
