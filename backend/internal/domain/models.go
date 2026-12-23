// Package domain define os tipos de domínio compartilhados entre as camadas.
package domain

import "time"

// ---- Autenticação ----

type AuthProvider string

const (
	ProviderGuest    AuthProvider = "guest"
	ProviderApple    AuthProvider = "apple"
	ProviderPassword AuthProvider = "password"
)

type User struct {
	ID          string       `json:"id"`
	Provider    AuthProvider `json:"provider"`
	ExternalID  string       `json:"-"` // device_id (guest) ou subject (apple)
	BannedUntil *time.Time   `json:"banned_until,omitempty"`
	BanReason   string       `json:"ban_reason,omitempty"`
	CreatedAt   time.Time    `json:"created_at"`
	LastLoginAt time.Time    `json:"last_login_at"`
}

type Profile struct {
	UserID    string    `json:"user_id"`
	Nickname  string    `json:"nickname"`
	Level     int       `json:"level"`
	XP        int64     `json:"xp"`
	Avatar    string    `json:"avatar"` // capacete/avatar
	Country   string    `json:"country"`
	CreatedAt time.Time `json:"created_at"`
}

// ---- Estatísticas ----

type PlayerStats struct {
	UserID        string           `json:"user_id"`
	Matches       int              `json:"matches"`
	Wins          int              `json:"wins"`
	Kills         int              `json:"kills"`
	Deaths        int              `json:"deaths"`
	Damage        int64            `json:"damage"`
	DistanceM     int64            `json:"distance_m"`
	DamageHealed  int64            `json:"damage_healed"`
	OrbsCollected int64            `json:"orbs_collected"`
	TimePerCar    map[string]int64 `json:"time_per_car"`  // carID -> segundos
	TimePerRole   map[string]int64 `json:"time_per_role"` // driver/gunner -> segundos
}

// ---- Garagem / Carros ----

type Car struct {
	ID          string         `json:"id"`
	Name        string         `json:"name"`
	Description string         `json:"description"`
	Stats       map[string]any `json:"stats"`
	SortOrder   int            `json:"sort_order"`
}

type PlayerCar struct {
	CarID      string    `json:"car_id"`
	UnlockedAt time.Time `json:"unlocked_at"`
	Equipped   bool      `json:"equipped"`
}

// ---- Moedas ----

type Currency string

const (
	CurrencyCoins    Currency = "coins"
	CurrencyTrophies Currency = "trophies"
	CurrencyGems     Currency = "gems"
)

type Wallet struct {
	UserID   string   `json:"user_id"`
	Currency Currency `json:"currency"`
	Balance  int64    `json:"balance"`
}

// ---- Amigos ----

type FriendRequestStatus string

const (
	FriendRequestPending   FriendRequestStatus = "pending"
	FriendRequestAccepted  FriendRequestStatus = "accepted"
	FriendRequestRejected  FriendRequestStatus = "rejected"
	FriendRequestCancelled FriendRequestStatus = "cancelled"
)

type FriendRequest struct {
	ID         string              `json:"id"`
	SenderID   string              `json:"sender_id"`
	ReceiverID string              `json:"receiver_id"`
	Status     FriendRequestStatus `json:"status"`
	CreatedAt  time.Time           `json:"created_at"`
}

// ---- Party ----

type PartyStatus string

const (
	PartyOpen   PartyStatus = "open"
	PartyReady  PartyStatus = "ready"
	PartyClosed PartyStatus = "closed"
)

type Party struct {
	ID        string      `json:"id"`
	Code      string      `json:"code"`
	LeaderID  string      `json:"leader_id"`
	Status    PartyStatus `json:"status"`
	MaxSize   int         `json:"max_size"`
	CreatedAt time.Time   `json:"created_at"`
}

type PartyMember struct {
	UserID string `json:"user_id"`
	Role   string `json:"role"` // leader | member
	Ready  bool   `json:"ready"`
}

// ---- Matchmaking ----

type MatchMode string

const (
	ModeSolo MatchMode = "solo"
	ModeDuo  MatchMode = "duo"
)

type MatchRole string

const (
	RoleDriver MatchRole = "driver"
	RoleGunner MatchRole = "gunner"
)

type TicketStatus string

const (
	TicketQueued    TicketStatus = "queued"
	TicketMatched   TicketStatus = "matched"
	TicketCancelled TicketStatus = "cancelled"
	TicketExpired   TicketStatus = "expired"
)

type MatchmakingTicket struct {
	ID            string       `json:"id"`
	UserID        string       `json:"user_id"`
	Mode          MatchMode    `json:"mode"`
	PartyID       *string      `json:"party_id,omitempty"`
	PreferredRole *MatchRole   `json:"preferred_role,omitempty"`
	Status        TicketStatus `json:"status"`
	MatchID       *string      `json:"match_id,omitempty"`
	CreatedAt     time.Time    `json:"created_at"`
	MatchedAt     *time.Time   `json:"matched_at,omitempty"`
	ExpiresAt     *time.Time   `json:"expires_at,omitempty"`
	// Arena só vem na resposta de entrar na fila (o ticket não a guarda); a
	// arena da partida está em Match.Arena.
	Arena string `json:"arena,omitempty"`
}

// ---- Partida ----

type MatchStatus string

const (
	MatchWaiting    MatchStatus = "waiting"
	MatchReady      MatchStatus = "ready"
	MatchInProgress MatchStatus = "in_progress"
	MatchFinished   MatchStatus = "finished"
	MatchCancelled  MatchStatus = "cancelled"
)

type MatchParticipant struct {
	UserID   string         `json:"user_id,omitempty"`
	IsBot    bool           `json:"is_bot"`
	CarIndex int            `json:"car_index"`
	Role     MatchRole      `json:"role"`
	Result   string         `json:"result,omitempty"`
	Stats    map[string]any `json:"stats,omitempty"`
	// Token é o token por assento (nunca exposto em JSON): o cliente usa para
	// se autenticar no servidor de partida headless. Bots não têm token.
	Token string `json:"-"`
}

type Match struct {
	ID          string      `json:"id"`
	Mode        MatchMode   `json:"mode"`
	Status      MatchStatus `json:"status"`
	MatchSize   int         `json:"match_size"`
	ServerAddr  string      `json:"server_addr,omitempty"`
	ServerToken string      `json:"server_token,omitempty"`
	// Arena e BotDifficulty vêm da sala personalizada; vazios = padrão do jogo.
	Arena         string             `json:"arena,omitempty"`
	BotDifficulty string             `json:"bot_difficulty,omitempty"`
	CreatedAt     time.Time          `json:"created_at"`
	StartedAt     *time.Time         `json:"started_at,omitempty"`
	FinishedAt    *time.Time         `json:"finished_at,omitempty"`
	Participants  []MatchParticipant `json:"participants"`
	// Ranked: a partida vale troféus (derivado dos participantes; nunca em sala).
	Ranked bool `json:"ranked"`
	// Custom: partida de sala personalizada (não vale rank).
	Custom bool `json:"custom"`
}

// ---- Seasons / Battle Pass ----

type Season struct {
	ID      string    `json:"id"`
	Name    string    `json:"name"`
	StartAt time.Time `json:"start_at"`
	EndAt   time.Time `json:"end_at"`
	Active  bool      `json:"active"`
}
