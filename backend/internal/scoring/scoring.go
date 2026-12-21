// Package scoring calcula classifica??o por carro e pontos por participante.
package scoring

import (
	"errors"
	"fmt"
	"math"
	"os"
	"sort"
	"strconv"
)

type Stats struct {
	Kills         int64 `json:"kills"`
	Deaths        int64 `json:"deaths"`
	DistanceM     int64 `json:"distance_m"`
	DamageDealt   int64 `json:"damage_dealt"`
	DamageHealed  int64 `json:"damage_healed"`
	OrbsCollected int64 `json:"orbs_collected"`
}
type Participant struct {
	ID       string
	CarIndex int
	IsBot    bool
	Stats    Stats
}
type Result struct {
	ID        string
	CarIndex  int
	Placement int
	Points    int64
	IsBot     bool
}
type Config struct {
	Weights     [6]float64
	Caps        [6]int64
	Multipliers [5]float64
	Minimum     int64
	// KillPoints e DeathPoints formam o saldo da partida (ranking e alvo de
	// 20 pontos): saldo = KillPoints*abates - DeathPoints*mortes.
	KillPoints  int64
	DeathPoints int64
}

// Defaults s?o sugest?es iniciais, n?o regras finais de economia.
func Defaults() Config {
	return Config{Weights: [6]float64{10, 4, .01, .02, .02, 2}, Caps: [6]int64{100, 100, 20000, 50000, 50000, 200}, Multipliers: [5]float64{3, 2, 1.5, .2, .1}, Minimum: 1,
		KillPoints: 2, DeathPoints: 1}
}

// Saldo e o placar da partida de um conjunto de estatisticas (pode ser negativo).
// Padrao da regra: +2 por abate, -1 por morte.
func Saldo(s Stats, c Config) int64 {
	return c.KillPoints*s.Kills - c.DeathPoints*s.Deaths
}

// LoadConfig rejeita valores inv?lidos em vez de assumir um padr?o silenciosamente.
func LoadConfig() (Config, error) {
	c := Defaults()
	names := []string{"KILLS", "DEATHS", "DISTANCE_M", "DAMAGE_DEALT", "DAMAGE_HEALED", "ORBS_COLLECTED"}
	for i, n := range names {
		if v, ok := os.LookupEnv("SCORE_WEIGHT_" + n); ok && v != "" {
			f, e := strconv.ParseFloat(v, 64)
			if e != nil || math.IsNaN(f) || math.IsInf(f, 0) || f < 0 || f > 1000000 {
				return c, fmt.Errorf("peso inv?lido: %s", n)
			}
			c.Weights[i] = f
		}
		if v, ok := os.LookupEnv("SCORE_CAP_" + n); ok && v != "" {
			x, e := strconv.ParseInt(v, 10, 64)
			if e != nil || x < 0 || x > 1000000000 {
				return c, fmt.Errorf("teto inv?lido: %s", n)
			}
			c.Caps[i] = x
		}
	}
	for i := range c.Multipliers {
		key := fmt.Sprintf("SCORE_MULTIPLIER_%d", i+1)
		if v := os.Getenv(key); v != "" {
			f, e := strconv.ParseFloat(v, 64)
			if e != nil || math.IsNaN(f) || math.IsInf(f, 0) || f < 0 || f > 1000 {
				return c, fmt.Errorf("multiplicador inv?lido: %s", key)
			}
			c.Multipliers[i] = f
		}
	}
	for _, p := range []struct {
		key string
		dst *int64
	}{{"SCORE_KILL_POINTS", &c.KillPoints}, {"SCORE_DEATH_POINTS", &c.DeathPoints}} {
		if v, ok := os.LookupEnv(p.key); ok && v != "" {
			x, e := strconv.ParseInt(v, 10, 64)
			if e != nil || x < 0 || x > 1000 {
				return c, fmt.Errorf("pontos de saldo inválidos: %s", p.key)
			}
			*p.dst = x
		}
	}
	if v := os.Getenv("SCORE_MINIMUM"); v != "" {
		x, e := strconv.ParseInt(v, 10, 64)
		if e != nil || x < 1 || x > 1000000000 {
			return c, errors.New("m?nimo inv?lido")
		}
		c.Minimum = x
	}
	return c, nil
}
func values(s Stats) [6]int64 {
	return [6]int64{s.Kills, s.Deaths, s.DistanceM, s.DamageDealt, s.DamageHealed, s.OrbsCollected}
}
func valid(s Stats) bool {
	for _, v := range values(s) {
		if v < 0 || v > 1000000000 {
			return false
		}
	}
	return true
}

// limitFactor separa o teto de pontuação (corta o excesso) do limite de
// sanidade do /finish (recusa o resultado inteiro).
const limitFactor = 5

// Plausible é a checagem anti-trapaça básica do resultado: nada negativo e nada
// acima de 5x o teto de pontuação.
func Plausible(s Stats, c Config) bool {
	for i, v := range values(s) {
		if v < 0 || v > c.Caps[i]*limitFactor {
			return false
		}
	}
	return true
}

type team struct {
	car                   int
	kills, deaths, damage int64
	place                 int
}

// saldo do carro (soma dos ocupantes): KillPoints*abates - DeathPoints*mortes.
func (t *team) saldo(c Config) int64 {
	return c.KillPoints*t.kills - c.DeathPoints*t.deaths
}

// Calculate agrega desempenho para classificar carros. Empates exatos compartilham
// coloca??o; o pr?ximo carro ocupa a posi??o correspondente (ranking de competi??o).
// Bots entram no ranking mas nunca recebem pontos.
func Calculate(ps []Participant, c Config) ([]Result, error) {
	teams := map[int]*team{}
	ids := map[string]bool{}
	for _, p := range ps {
		if p.CarIndex < 0 || !valid(p.Stats) || p.ID == "" || ids[p.ID] {
			return nil, errors.New("participante ou estat?sticas inv?lidos")
		}
		ids[p.ID] = true
		t := teams[p.CarIndex]
		if t == nil {
			t = &team{car: p.CarIndex}
			teams[p.CarIndex] = t
		}
		t.kills += p.Stats.Kills
		t.deaths += p.Stats.Deaths
		t.damage += p.Stats.DamageDealt
	}
	if len(teams) > 5 {
		return nil, errors.New("mais de cinco carros")
	}
	ts := make([]*team, 0, len(teams))
	for _, t := range teams {
		ts = append(ts, t)
	}
	sort.Slice(ts, func(i, j int) bool {
		a, b := ts[i], ts[j]
		if sa, sb := a.saldo(c), b.saldo(c); sa != sb {
			return sa > sb // maior saldo (abates x2, mortes x-1) vence
		}
		if a.deaths != b.deaths {
			return a.deaths < b.deaths
		}
		if a.damage != b.damage {
			return a.damage > b.damage
		}
		return a.car < b.car
	})
	for i, t := range ts {
		t.place = i + 1
		if i > 0 && t.saldo(c) == ts[i-1].saldo(c) && t.deaths == ts[i-1].deaths && t.damage == ts[i-1].damage {
			t.place = ts[i-1].place
		}
	}
	out := make([]Result, 0, len(ps))
	for _, p := range ps {
		pos := teams[p.CarIndex].place
		var points int64
		if !p.IsBot {
			var total float64
			for i, v := range values(p.Stats) {
				if v > c.Caps[i] {
					v = c.Caps[i]
				}
				term := float64(v) * c.Weights[i]
				if i == 1 {
					total -= term
				} else {
					total += term
				}
			}
			total = math.Max(0, total)
			points = int64(math.Floor(total * c.Multipliers[pos-1]))
			if points < c.Minimum {
				points = c.Minimum
			}
		}
		out = append(out, Result{ID: p.ID, CarIndex: p.CarIndex, Placement: pos, Points: points, IsBot: p.IsBot})
	}
	return out, nil
}
