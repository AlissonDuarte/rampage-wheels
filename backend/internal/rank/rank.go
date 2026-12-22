// Package rank define o rank por troféus: ganho/perda por colocação e tiers.
package rank

// deltas: índice 0 = 1º lugar.
var deltas = [5]int64{30, 15, 5, -10, -20}

// protected: abaixo disto (tier Sucata) não se perde troféu.
const protected = 300

// Apply devolve o novo saldo depois de uma partida na colocação placement (1..).
func Apply(trophies int64, placement int) int64 {
	d := deltas[min(max(placement, 1), len(deltas))-1]
	if d < 0 && trophies < protected {
		return trophies
	}
	return max(trophies+d, 0)
}

type Tier struct {
	ID        string `json:"id"`
	Name      string `json:"name"`
	Min       int64  `json:"min"`
	Divisions int    `json:"divisions"`
}

var Tiers = []Tier{
	{"sucata", "Sucata", 0, 3},
	{"ferrugem", "Ferrugem", 300, 3},
	{"cromo", "Cromo", 600, 3},
	{"turbo", "Turbo", 900, 3},
	{"nitro", "Nitro", 1200, 3},
	{"inferno", "Inferno", 1500, 3},
	{"lenda", "Lenda", 1800, 0},
	{"rei_da_poeira", "Rei da Poeira", 2200, 0},
}

const divisionSize = 100

type Status struct {
	Trophies int64  `json:"trophies"`
	Tier     string `json:"tier"`
	Name     string `json:"name"`
	Division int    `json:"division"` // 1..3 (3 é a mais alta); 0 sem divisão
	Floor    int64  `json:"floor"`
	NextAt   *int64 `json:"next_at"`
	Tiers    []Tier `json:"tiers"`
}

func For(trophies int64) Status {
	i := len(Tiers) - 1
	for i > 0 && trophies < Tiers[i].Min {
		i--
	}
	t := Tiers[i]
	s := Status{Trophies: trophies, Tier: t.ID, Name: t.Name, Floor: t.Min, Tiers: Tiers}
	if t.Divisions > 0 {
		n := min(max(trophies-t.Min, 0)/divisionSize, int64(t.Divisions-1))
		s.Division = int(n) + 1
		s.Floor = t.Min + n*divisionSize
		next := s.Floor + divisionSize
		s.NextAt = &next
	} else if i+1 < len(Tiers) {
		next := Tiers[i+1].Min
		s.NextAt = &next
	}
	return s
}
