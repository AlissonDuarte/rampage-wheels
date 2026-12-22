// Package profile reúne as regras da tela de perfil: maestria dos carros e notas do
// radar. Os limiares são tabelas fixas (não ranking entre jogadores) e ficam aqui
// para ajustar num lugar só; os valores abaixo são iniciais, sem dados reais ainda.
package profile

import "regexp"

// ---- Maestria do carro: número de partidas online com o modelo ----

// MasteryStep: a partir de Matches partidas o carro está no nível Level (1 a 5).
type MasteryStep struct {
	Level   int
	Name    string
	Matches int64
}

var masterySteps = []MasteryStep{
	{1, "I", 1},
	{2, "II", 10},
	{3, "III", 30},
	{4, "IV", 75},
	{5, "V", 150},
}

// Mastery devolve o nível (0 se nunca jogou) e quantas partidas faltam para o
// próximo (nil no nível máximo).
func Mastery(matches int64) (level int, name string, next *int64) {
	for _, s := range masterySteps {
		if matches >= s.Matches {
			level, name = s.Level, s.Name
		}
	}
	if level < len(masterySteps) {
		n := masterySteps[level].Matches
		next = &n
	}
	return level, name, next
}

// MasteryTable é a tabela exposta na API (a tela mostra a barra de progresso).
func MasteryTable() []MasteryStep { return masterySteps }

// ---- Radar: nota por eixo a partir da MÉDIA POR PARTIDA ----

// Notas da maior para a menor.
var Grades = []string{"S", "A", "B", "C", "D", "E"}

// Cada linha: valor mínimo para S, A, B, C, D (abaixo de D é E).
type axis struct {
	ID         string
	Thresholds [5]float64
}

// Eixos na ordem do radar (sentido horário a partir do topo).
var axes = []axis{
	{"damage", [5]float64{4000, 2500, 1500, 800, 300}},    // dano causado por partida
	{"orbs", [5]float64{9, 6, 4, 2, 1}},                   // esferas coletadas por partida
	{"distance", [5]float64{4500, 3000, 2000, 1200, 500}}, // metros por partida
	{"heal", [5]float64{1500, 800, 400, 150, 50}},         // cura por partida
	{"kills", [5]float64{7, 5, 3.5, 2, 1}},                // abates por partida
	{"wins", [5]float64{65, 50, 35, 20, 10}},              // taxa de vitórias em %
}

// AxisIDs lista os eixos na ordem do radar.
func AxisIDs() []string {
	ids := make([]string, len(axes))
	for i, a := range axes {
		ids[i] = a.ID
	}
	return ids
}

// Thresholds expõe a tabela (para a API e para os testes).
func Thresholds(id string) ([5]float64, bool) {
	for _, a := range axes {
		if a.ID == id {
			return a.Thresholds, true
		}
	}
	return [5]float64{}, false
}

// Grade converte um valor médio na nota S..E do eixo. Eixo desconhecido: "".
func Grade(id string, value float64) string {
	t, ok := Thresholds(id)
	if !ok {
		return ""
	}
	for i, min := range t {
		if value >= min {
			return Grades[i]
		}
	}
	return Grades[len(Grades)-1]
}

// ---- Avatar ----

var avatarRe = regexp.MustCompile(`^[a-z0-9_]{1,32}$`)

// ValidAvatar aceita só ids simples em minúsculas (os pilotos do jogo); a borda
// vem do elo, nunca do cliente.
func ValidAvatar(id string) bool { return avatarRe.MatchString(id) }

var skinRe = regexp.MustCompile(`^[A-Za-z0-9_.-]{1,40}$`)

// ValidSkin valida o id de skin gravado no encerramento da partida.
func ValidSkin(id string) bool { return skinRe.MatchString(id) }

// MaxCarModel é o limite (exclusivo) aceito para o índice do modelo do carro.
const MaxCarModel = 64

// ---- Totais -> médias e radar ----

// Totals são os totais do jogador nas partidas online encerradas.
type Totals struct {
	Matches, Wins, Kills, Damage, Healed, Orbs, DistanceM int64
}

// AxisGrade é um eixo do radar. Grade e Value ficam nulos sem partidas.
type AxisGrade struct {
	ID    string   `json:"id"`
	Grade *string  `json:"grade"`
	Value *float64 `json:"value"` // média por partida (vitórias: % de vitórias)
}

// Radar calcula a nota de cada eixo. Sem partidas todas as notas são nulas (a tela mostra "—").
func Radar(t Totals) []AxisGrade {
	out := make([]AxisGrade, 0, len(axes))
	for _, a := range axes {
		g := AxisGrade{ID: a.ID}
		if t.Matches > 0 {
			n := float64(t.Matches)
			var v float64
			switch a.ID {
			case "damage":
				v = float64(t.Damage) / n
			case "orbs":
				v = float64(t.Orbs) / n
			case "distance":
				v = float64(t.DistanceM) / n
			case "heal":
				v = float64(t.Healed) / n
			case "kills":
				v = float64(t.Kills) / n
			case "wins":
				v = float64(t.Wins) * 100 / n
			}
			v = float64(int64(v*10+0.5)) / 10
			grade := Grade(a.ID, v)
			g.Grade, g.Value = &grade, &v
		}
		out = append(out, g)
	}
	return out
}
