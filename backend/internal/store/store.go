// Package store define a interface de persistência e os tipos auxiliares.
// A implementação concreta está em internal/store/pg (PostgreSQL).
package store

import (
	"context"
	"errors"
	"time"

	"github.com/clashofcars/backend/internal/domain"
	"github.com/clashofcars/backend/internal/scoring"
)

// ErrNotFound é retornado quando o recurso não existe.
var ErrNotFound = errNotFound{}

type errNotFound struct{}

func (errNotFound) Error() string { return "não encontrado" }

// RefreshToken representa uma sessão persistida (hash do token).
type RefreshToken struct {
	ID        string
	UserID    string
	TokenHash string
	DeviceID  string
	ExpiresAt time.Time
	RevokedAt *time.Time
	CreatedAt time.Time
}

// TicketUpdate atualiza o estado de um ticket no matchmaking.
type TicketUpdate struct {
	Status    domain.TicketStatus
	MatchID   *string
	MatchedAt *time.Time
}

// CarUse resume o uso de um modelo de carro (só partidas com o modelo gravado).
type CarUse struct {
	Model   int
	Skin    *string // skin da partida mais recente com esse modelo
	Matches int64
	Wins    int64
}

// ProfileAgg são os totais do jogador nas partidas online encerradas (fila e salas).
type ProfileAgg struct {
	Matches, Wins                   int64
	Kills, Deaths                   int64
	Damage, Healed, Orbs, DistanceM int64
	RankedMatches                   int64 // partidas que mexeram em troféus (0 = sem elo)
	Trophies                        int64
	TopCars                         []CarUse // até 3, mais usados primeiro
	Recent                          []string // "win"/"loss", mais recente primeiro (até 5)
	BestWinStreak                   int
}

// HistoryEntry é uma partida do histórico do jogador.
type HistoryEntry struct {
	MatchID     string
	FinishedAt  time.Time
	Mode        string
	Arena       string
	Custom      bool // partida de sala
	Result      string
	Placement   int
	Kills       int64
	Deaths      int64
	Damage      int64
	Healed      int64
	Orbs        int64
	DistanceM   int64
	Points      int64
	CarModel    *int
	Skin        *string
	TrophyDelta *int64 // nil quando a partida não valeu troféus
}

// FinalSeat identifica um assento existente pelo carro e papel.
type FinalSeat struct {
	CarIndex int    `json:"car_index"`
	Role     string `json:"role"`
	// Opcionais: modelo (0..63) e skin do carro do motorista, para a maestria do perfil.
	CarModel *int    `json:"car_model,omitempty"`
	Skin     *string `json:"skin,omitempty"`
	scoring.Stats
}

var ErrInvalidResult = errors.New("resultado inválido")

// DailyState é o que o jogador tem hoje de login e missões.
type DailyState struct {
	LoginDay     int
	LoginClaimed bool
	Missions     map[string]MissionState
}

type MissionState struct {
	Progress int64
	Claimed  bool
}

// DailyClaim é o resultado de um resgate, com os saldos já atualizados.
type DailyClaim struct {
	Currency domain.Currency `json:"currency"`
	Amount   int64           `json:"amount"`
	Wallets  []domain.Wallet `json:"wallets"`
}

var (
	ErrAlreadyClaimed = errors.New("já resgatado")
	ErrNotClaimable   = errors.New("missão incompleta ou já resgatada")
)

var ErrUsernameTaken = errors.New("nome de usuário já está em uso")

// ErrMatchClosed: a partida já foi cancelada (ou ainda não está pronta).
var ErrMatchClosed = errors.New("partida não está aberta")

// Erros das salas personalizadas.
var (
	ErrRoomFull      = errors.New("sala cheia")
	ErrRoomStarted   = errors.New("sala já iniciada")
	ErrNotHost       = errors.New("só o dono da sala pode fazer isso")
	ErrCodeTaken     = errors.New("código de sala já existe")
	ErrAlreadyInRoom = errors.New("jogador já está em outra sala")
)

type Store interface {
	FinishMatch(ctx context.Context, matchID string, seats []FinalSeat, cfg scoring.Config) (bool, error)
	Ping(ctx context.Context) error

	// ---- Usuários / Perfil ----
	GetOrCreateGuestUser(ctx context.Context, deviceID string) (domain.User, domain.Profile, bool, error)
	GetOrCreateProviderUser(ctx context.Context, provider domain.AuthProvider, externalID, deviceID string) (domain.User, domain.Profile, bool, error)
	FindUserByID(ctx context.Context, id string) (domain.User, error)
	FindUserByNickname(ctx context.Context, nickname string) (domain.User, error)
	UpdateLastLogin(ctx context.Context, userID string) error

	GetProfile(ctx context.Context, userID string) (domain.Profile, error)
	UpdateProfile(ctx context.Context, userID, nickname, avatar, country string) (domain.Profile, error)

	CreatePasswordUser(ctx context.Context, username, passwordHash string) (domain.User, domain.Profile, error)
	GetPasswordUser(ctx context.Context, username string) (domain.User, string, error)

	// ---- Sessões (refresh tokens) ----
	SaveRefreshToken(ctx context.Context, userID, tokenHash, deviceID string, expiresAt time.Time) error
	GetRefreshToken(ctx context.Context, tokenHash string) (RefreshToken, error)
	RevokeRefreshToken(ctx context.Context, tokenHash string) error

	// ---- Stats ----
	GetStats(ctx context.Context, userID string) (domain.PlayerStats, error)
	// Perfil: agregados das partidas online encerradas e histórico (mais recentes primeiro).
	GetProfileAgg(ctx context.Context, userID string) (ProfileAgg, error)
	ListHistory(ctx context.Context, userID string, limit, offset int) ([]HistoryEntry, error)

	// ---- Garagem ----
	ListCars(ctx context.Context) ([]domain.Car, error)
	ListPlayerCars(ctx context.Context, userID string) ([]domain.PlayerCar, error)
	EquipCar(ctx context.Context, userID, carID string) error

	// ---- Carteiras ----
	GetWallets(ctx context.Context, userID string) ([]domain.Wallet, error)
	Credit(ctx context.Context, userID string, currency domain.Currency, amount int64, reason string) (int64, error)

	// ---- Diárias ----
	GetDaily(ctx context.Context, userID string, now time.Time) (DailyState, error)
	ClaimDailyLogin(ctx context.Context, userID string, now time.Time) (DailyClaim, error)
	ClaimDailyMission(ctx context.Context, userID, missionID string, now time.Time) (DailyClaim, error)
	ReportDailyMissions(ctx context.Context, userID string, now time.Time, matches, kills, orbs int64) (DailyState, error)

	// ---- Amigos ----
	SendFriendRequest(ctx context.Context, senderID, receiverID string) (domain.FriendRequest, error)
	ListIncomingRequests(ctx context.Context, userID string) ([]domain.FriendRequest, error)
	AcceptFriendRequest(ctx context.Context, requestID, userID string) error
	RejectFriendRequest(ctx context.Context, requestID, userID string) error
	ListFriends(ctx context.Context, userID string) ([]domain.Profile, error)
	RemoveFriend(ctx context.Context, userID, friendID string) error

	// ---- Parties ----
	CreateParty(ctx context.Context, leaderID string, code string) (domain.Party, error)
	GetPartyByCode(ctx context.Context, code string) (domain.Party, error)
	GetPartyByID(ctx context.Context, id string) (domain.Party, error)
	GetPartyByUser(ctx context.Context, userID string) (domain.Party, []domain.PartyMember, error)
	GetPartyMembers(ctx context.Context, partyID string) ([]domain.PartyMember, error)
	JoinParty(ctx context.Context, partyID, userID string) error
	LeaveParty(ctx context.Context, partyID, userID string) error
	SetPartyReady(ctx context.Context, partyID, userID string, ready bool) error
	SetPartyStatus(ctx context.Context, partyID string, status domain.PartyStatus) error

	// ---- Matchmaking (tickets) ----
	CreateTicket(ctx context.Context, t domain.MatchmakingTicket) (domain.MatchmakingTicket, error)
	GetActiveTicket(ctx context.Context, userID string) (domain.MatchmakingTicket, error)
	GetLatestTicket(ctx context.Context, userID string) (domain.MatchmakingTicket, error)
	UpdateTicket(ctx context.Context, ticketID string, upd TicketUpdate) error
	ListQueuedTickets(ctx context.Context, mode domain.MatchMode) ([]domain.MatchmakingTicket, error)
	ExpireAllQueued(ctx context.Context) error

	// ---- Partidas ----
	CreateMatch(ctx context.Context, m domain.Match) (domain.Match, error)
	AddParticipants(ctx context.Context, matchID string, participants []domain.MatchParticipant) error
	SetMatchStatus(ctx context.Context, matchID string, status domain.MatchStatus) error
	SetMatchHandoff(ctx context.Context, matchID string, serverAddr string) error
	// AbortMatchIfActive marca a partida como cancelada apenas se ainda estiver
	// em ready/in_progress (não pontua). Idempotente: se já terminou, no-op.
	AbortMatchIfActive(ctx context.Context, matchID string) (bool, error)
	// AbortStaleMatches cancela partidas ativas (ready/in_progress) criadas
	// antes de olderThan, devolvendo quantas foram marcadas.
	AbortStaleMatches(ctx context.Context, olderThan time.Time) (int64, error)
	GetMatch(ctx context.Context, matchID string) (domain.Match, error)
	ListMatchHistory(ctx context.Context, userID string, limit int) ([]domain.Match, error)
	SwapParticipantRole(ctx context.Context, matchID, userID string, role domain.MatchRole) error

	// ---- Salas personalizadas ----
	// Salas de lobby vencidas (expires_at <= now) contam como inexistentes.
	// CreateRoom devolve ErrCodeTaken se o código já existe e ErrAlreadyInRoom
	// se o dono já está em outro lobby.
	CreateRoom(ctx context.Context, r domain.Room, now time.Time, ttl time.Duration) (domain.Room, error)
	// JoinRoom é idempotente para quem já está na sala. maxCars é o limite de
	// carros (solo: maxCars jogadores; duo: 2*maxCars).
	JoinRoom(ctx context.Context, code, userID string, maxCars int, now time.Time, ttl time.Duration) (domain.Room, error)
	// LeaveRoom passa o dono ao próximo jogador; sala vazia é apagada (closed).
	LeaveRoom(ctx context.Context, code, userID string, now time.Time, ttl time.Duration) (closed bool, err error)
	LeaveLobbies(ctx context.Context, userID string, now time.Time, ttl time.Duration) error
	GetRoom(ctx context.Context, code string, now time.Time) (domain.Room, error)
	GetRoomByUser(ctx context.Context, userID string, now time.Time) (domain.Room, error)
	// LockRoomForStart confere dono e estado, roda validate com a sala travada
	// e passa a sala para "starting" (só uma chamada vence).
	LockRoomForStart(ctx context.Context, code, userID string, now time.Time, validate func(domain.Room) error) (domain.Room, error)
	FinishRoomStart(ctx context.Context, code, matchID string) error
	ReopenRoom(ctx context.Context, code string, now time.Time, ttl time.Duration) error
	// SweepRooms apaga lobbies vencidos, partidas "starting" paradas e salas
	// iniciadas antes de startedBefore.
	SweepRooms(ctx context.Context, now, startedBefore time.Time) (int64, error)
}
