package store

import (
	"encoding/json"
	"testing"
)

func TestFinalSeatAceitaDecimalIntegral(t *testing.T) {
	var s FinalSeat
	err := json.Unmarshal([]byte(`{"car_index":2,"role":"driver","kills":2.0,"deaths":1,"distance_m":100,"damage_dealt":437,"damage_healed":0,"orbs_collected":3.0}`), &s)
	if err != nil {
		t.Fatal(err)
	}
	if s.CarIndex != 2 || s.Role != "driver" || s.Kills != 2 || s.Deaths != 1 || s.DamageDealt != 437 || s.OrbsCollected != 3 {
		t.Fatalf("lido errado: %+v", s)
	}
}

func TestFinalSeatRecusaFracaoETexto(t *testing.T) {
	for _, in := range []string{`{"kills":2.5}`, `{"kills":1e400}`} {
		var s FinalSeat
		if err := json.Unmarshal([]byte(in), &s); err == nil {
			t.Fatalf("%s deveria falhar", in)
		}
	}
}
