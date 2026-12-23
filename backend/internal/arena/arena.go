// Package arena é o catálogo das arenas do jogo e dos limites de carros de cada
// uma. É a única fonte da verdade: salas, fila, config do servidor de partida e
// respostas ao cliente usam estes ids.
package arena

import "strings"

const (
	// Deserto é a Arena 1 (a de sempre) e o padrão quando o cliente não manda arena.
	Deserto = "deserto"
	// NeoShangai é a Arena 2.
	NeoShangai = "neo_shangai"
	// FabricaColapsada é a Arena 3; mesmos limites de carros do Deserto.
	FabricaColapsada = "fabrica_colapsada"

	// Default é a arena usada quando nada é pedido (clientes antigos).
	Default = Deserto

	// legacyDeserto é o id que os clientes e as linhas antigas do banco usam
	// para a Arena 1; vale como apelido de "deserto".
	legacyDeserto = "parque_do_deserto"

	// Neo Shangai comporta de 6 a 10 carros.
	NeoShangaiMinCars = 6
	NeoShangaiMaxCars = 10
)

// All lista as arenas válidas, na ordem em que o cliente as mostra.
var All = []string{Deserto, NeoShangai, FabricaColapsada}

// Parse valida um id vindo do cliente (ou da config). Vazio vira o padrão e o
// id antigo "parque_do_deserto" vira "deserto". ok=false para qualquer outro.
func Parse(id string) (string, bool) {
	switch strings.TrimSpace(id) {
	case "", Deserto, legacyDeserto:
		return Deserto, true
	case NeoShangai:
		return NeoShangai, true
	case FabricaColapsada:
		return FabricaColapsada, true
	}
	return "", false
}

// Normalize devolve o id canônico para mostrar ao cliente: vazio (partidas
// antigas, sem arena gravada) e o id antigo viram "deserto"; um id que não
// conhecemos passa como está.
func Normalize(id string) string {
	if c, ok := Parse(id); ok {
		return c
	}
	return id
}

// CarLimits devolve o menor e o maior número de carros de uma partida na arena.
// matchSize é o MATCH_SIZE do servidor, que continua valendo no Deserto.
func CarLimits(id string, matchSize int) (minCars, maxCars int) {
	if c, _ := Parse(id); c == NeoShangai {
		return NeoShangaiMinCars, NeoShangaiMaxCars
	}
	if matchSize < 1 {
		matchSize = 5
	}
	return min(2, matchSize), matchSize
}
