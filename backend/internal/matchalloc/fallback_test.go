package matchalloc

import (
	"context"
	"strings"
	"testing"
)

// Limite de recurso: com a faixa de portas esgotada, a partida nao sobe e o
// erro chega ao chamador (o matchmaking entao entrega server_addr vazio e o
// jogo usa o relay do backend).
func TestPortsExhaustedReturnsErrorForFallback(t *testing.T) {
	a := testConfig(func(string, error) {}) // faixa com uma porta so: 9100
	a.launchCmd = helperLaunch("hang")      // primeira partida fica rodando

	if _, err := a.Allocate(context.Background(), oneSeat("m1")); err != nil {
		t.Fatalf("primeira partida deveria subir: %v", err)
	}
	addr, err := a.Allocate(context.Background(), oneSeat("m2"))
	if err == nil {
		t.Fatalf("segunda partida deveria falhar sem porta livre, obteve %q", addr)
	}
	if !strings.Contains(err.Error(), "sem portas livres") {
		t.Fatalf("erro inesperado: %v", err)
	}
	if addr != "" {
		t.Fatalf("sem servidor nao deve haver endereco, obteve %q", addr)
	}
	a.Shutdown()
}
