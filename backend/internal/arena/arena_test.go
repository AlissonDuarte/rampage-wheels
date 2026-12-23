package arena

import "testing"

func TestParse(t *testing.T) {
	for in, want := range map[string]string{
		"": Deserto, "deserto": Deserto, " deserto ": Deserto, "parque_do_deserto": Deserto,
		"neo_shangai": NeoShangai,
	} {
		if got, ok := Parse(in); !ok || got != want {
			t.Fatalf("Parse(%q) = %q, %v; queria %q", in, got, ok, want)
		}
	}
	for _, in := range []string{"lua", "Neo_Shangai", "NEO_SHANGAI", "neo-shangai", "deserto2", "../x"} {
		if got, ok := Parse(in); ok {
			t.Fatalf("Parse(%q) deveria ser inválido, obteve %q", in, got)
		}
	}
}

func TestNormalize(t *testing.T) {
	for in, want := range map[string]string{"": Deserto, "parque_do_deserto": Deserto, "neo_shangai": NeoShangai, "outra": "outra"} {
		if got := Normalize(in); got != want {
			t.Fatalf("Normalize(%q) = %q, queria %q", in, got, want)
		}
	}
}

func TestCarLimits(t *testing.T) {
	if lo, hi := CarLimits(NeoShangai, 5); lo != 6 || hi != 10 {
		t.Fatalf("neo_shangai: %d-%d", lo, hi)
	}
	if lo, hi := CarLimits(Deserto, 5); lo != 2 || hi != 5 {
		t.Fatalf("deserto: %d-%d", lo, hi)
	}
	if lo, hi := CarLimits("", 5); lo != 2 || hi != 5 {
		t.Fatalf("sem arena deve valer o deserto: %d-%d", lo, hi)
	}
	if lo, hi := CarLimits("parque_do_deserto", 1); lo != 1 || hi != 1 {
		t.Fatalf("servidor de 1 carro: %d-%d", lo, hi)
	}
}
