// Package daily define as regras de missões diárias e bônus de login.
package daily

import (
	"time"

	"github.com/clashofcars/backend/internal/domain"
)

// Brasília é UTC-3 fixo (sem horário de verão desde 2019); dispensa tzdata na imagem.
var brasilia = time.FixedZone("BRT", -3*60*60)

const dateLayout = "2006-01-02"

// Day devolve a data de jogo (AAAA-MM-DD) do instante t.
func Day(t time.Time) string { return t.In(brasilia).Format(dateLayout) }

// ResetsAt é a próxima meia-noite de Brasília depois de t.
func ResetsAt(t time.Time) time.Time {
	y, m, d := t.In(brasilia).Date()
	return time.Date(y, m, d+1, 0, 0, 0, 0, brasilia)
}

type Reward struct {
	Currency domain.Currency `json:"currency"`
	Amount   int64           `json:"amount"`
}

// LoginRewards: índice 0 = dia 1 da sequência.
var LoginRewards = [7]Reward{
	{domain.CurrencyCoins, 50}, {domain.CurrencyCoins, 75}, {domain.CurrencyCoins, 100},
	{domain.CurrencyCoins, 150}, {domain.CurrencyCoins, 200}, {domain.CurrencyCoins, 250},
	{domain.CurrencyGems, 5},
}

const (
	MissionPlay  = "play"
	MissionKills = "kills"
	MissionOrbs  = "orbs"
)

type Mission struct {
	ID     string
	Title  string
	Target int64
	Reward Reward
}

var Missions = []Mission{
	{MissionPlay, "Jogue 2 partidas", 2, Reward{domain.CurrencyCoins, 100}},
	{MissionKills, "Faça 5 abates", 5, Reward{domain.CurrencyCoins, 150}},
	{MissionOrbs, "Colete 5 esferas", 5, Reward{domain.CurrencyCoins, 100}},
}

func Find(id string) (Mission, bool) {
	for _, m := range Missions {
		if m.ID == id {
			return m, true
		}
	}
	return Mission{}, false
}

// Login calcula o dia da sequência (1..7) e se o de hoje já foi resgatado, a
// partir do último resgate. lastDate vazio = nunca resgatou.
func Login(lastDate string, lastDay int, now time.Time) (day int, claimed bool) {
	switch {
	case lastDate == "":
		return 1, false
	case lastDate >= Day(now):
		return lastDay, true
	case lastDate == Day(now.Add(-24*time.Hour)):
		return lastDay%len(LoginRewards) + 1, false
	}
	return 1, false
}
