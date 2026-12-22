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

func TestFinalSeatModeloESkin(t *testing.T) {
	var s FinalSeat
	if err := json.Unmarshal([]byte(`{"car_index":0,"role":"driver","car_model":2.0,"skin":"tanuki"}`), &s); err != nil {
		t.Fatal(err)
	}
	if s.CarModel == nil || *s.CarModel != 2 || s.Skin == nil || *s.Skin != "tanuki" {
		t.Fatalf("modelo/skin: %+v", s)
	}
	var vazio FinalSeat
	if err := json.Unmarshal([]byte(`{"car_index":1,"role":"driver","skin":""}`), &vazio); err != nil || vazio.CarModel != nil || vazio.Skin != nil {
		t.Fatalf("sem modelo/skin deveria ser nulo: %+v %v", vazio, err)
	}
	var ruim FinalSeat
	if err := json.Unmarshal([]byte(`{"car_model":1.5}`), &ruim); err == nil {
		t.Fatal("modelo fracionado deveria falhar")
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
