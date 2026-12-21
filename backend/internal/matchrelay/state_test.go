package matchrelay

import (
	"encoding/json"
	"strings"
	"testing"
)

func TestNormalizeStateSkin(t *testing.T) {
	casos := []struct {
		nome     string
		entrada  string
		esperado string // "" = deve descartar
	}{
		{"sem skin: passa intacto", `{"x":1,"m":2}`, `{"x":1,"m":2}`},
		{"skin valida: passa intacta", `{"skin":"neon_roxo"}`, `{"skin":"neon_roxo"}`},
		{"skin padrao valida", `{"skin":"padrao","m":0}`, `{"skin":"padrao","m":0}`},
		{"maiuscula: vira padrao", `{"skin":"Neon"}`, `{"skin":"padrao"}`},
		{"tipo errado: vira padrao", `{"skin":123}`, `{"skin":"padrao"}`},
		{"null: vira padrao", `{"skin":null}`, `{"skin":"padrao"}`},
		{"caminho: vira padrao", `{"skin":"../../x"}`, `{"skin":"padrao"}`},
		{"vazia: vira padrao", `{"skin":""}`, `{"skin":"padrao"}`},
		{"com espaco: vira padrao", `{"skin":"neon roxo"}`, `{"skin":"padrao"}`},
		{"acima de 32 caracteres: vira padrao", `{"skin":"` + strings.Repeat("a", 33) + `"}`, `{"skin":"padrao"}`},
		{"exatamente 32 caracteres: passa", `{"skin":"` + strings.Repeat("a", 32) + `"}`, `{"skin":"` + strings.Repeat("a", 32) + `"}`},
		{"array: descarta", `[1,2]`, ""},
		{"string: descarta", `"oi"`, ""},
		{"null: descarta", `null`, ""},
		{"lixo: descarta", `{"skin":`, ""},
	}
	for _, c := range casos {
		t.Run(c.nome, func(t *testing.T) {
			saida, ok := NormalizeState(json.RawMessage(c.entrada))
			if c.esperado == "" {
				if ok {
					t.Fatalf("deveria descartar, devolveu %s", saida)
				}
				return
			}
			if !ok {
				t.Fatalf("deveria aceitar %s", c.entrada)
			}
			// comparação semântica: a ordem das chaves pode mudar ao regravar
			var got, want map[string]any
			if err := json.Unmarshal(saida, &got); err != nil {
				t.Fatalf("saída inválida: %v", err)
			}
			if err := json.Unmarshal([]byte(c.esperado), &want); err != nil {
				t.Fatalf("esperado inválido: %v", err)
			}
			if len(got) != len(want) {
				t.Fatalf("campos: got %v, want %v", got, want)
			}
			for k, v := range want {
				if got[k] != v {
					t.Fatalf("campo %q: got %v, want %v", k, got[k], v)
				}
			}
		})
	}
}

func TestNormalizeStateKeepsOriginalBytesWithoutSkin(t *testing.T) {
	entrada := json.RawMessage(`{"z":1,"a":2}`) // ordem de chaves original, sem regravar
	saida, ok := NormalizeState(entrada)
	if !ok || string(saida) != string(entrada) {
		t.Fatalf("sem skin os bytes deveriam ser os mesmos: %s", saida)
	}
}

func TestRelayStateDeliversNormalizedSkin(t *testing.T) {
	r := New()
	roster := []Peer{{Car: 0, Role: "driver"}, {Car: 1, Role: "driver"}}
	a := &fakeSink{}
	b := &fakeSink{}
	seatA, _ := r.Join("m1", "A", 0, "driver", roster, a)
	_, _ = r.Join("m1", "B", 1, "driver", roster, b)

	dados, ok := NormalizeState(json.RawMessage(`{"skin":"NAO VALIDA","m":3}`))
	if !ok {
		t.Fatalf("deveria aceitar")
	}
	r.RelayState("m1", seatA, dados)
	_, st := stateOf(t, b.sent[0])
	var d map[string]any
	if err := json.Unmarshal(st.D, &d); err != nil {
		t.Fatalf("d inválido: %v", err)
	}
	if d["skin"] != "padrao" || d["m"] != float64(3) {
		t.Fatalf("d entregue = %v", d)
	}
}
