package domain

import "time"

// RoomState é o estado de uma sala personalizada.
type RoomState string

const (
	RoomLobby    RoomState = "lobby"
	RoomStarting RoomState = "starting" // criando a partida; ninguém entra ou sai
	RoomStarted  RoomState = "started"
)

// BotDifficulty é a dificuldade dos bots de uma sala.
type BotDifficulty string

const (
	BotEasy   BotDifficulty = "easy"
	BotNormal BotDifficulty = "normal"
	BotHard   BotDifficulty = "hard"
)

// Valid informa se a dificuldade é uma das três aceitas.
func (d BotDifficulty) Valid() bool {
	return d == BotEasy || d == BotNormal || d == BotHard
}

// Room é uma sala personalizada. Só estas opções vêm do dono; fim da partida,
// duração, pontuação e recompensas são fixos do servidor.
type Room struct {
	ID            string
	Code          string
	HostID        string
	Mode          MatchMode
	Arena         string
	FillBots      bool
	BotDifficulty BotDifficulty
	MinCars       int
	State         RoomState
	MatchID       string
	CreatedAt     time.Time
	ExpiresAt     time.Time
	Players       []RoomPlayer // por ordem de entrada
}

type RoomPlayer struct {
	UserID   string
	Name     string
	JoinedAt time.Time
}

// HasPlayer informa se o usuário está na sala.
func (r Room) HasPlayer(userID string) bool {
	for _, p := range r.Players {
		if p.UserID == userID {
			return true
		}
	}
	return false
}
