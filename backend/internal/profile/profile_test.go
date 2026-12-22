package profile

import "testing"

func TestMasteryBoundaries(t *testing.T) {
	cases := []struct {
		matches int64
		level   int
		name    string
		next    int64 // 0 = nulo
	}{
		{0, 0, "", 1}, {1, 1, "I", 10}, {9, 1, "I", 10}, {10, 2, "II", 30}, {29, 2, "II", 30},
		{30, 3, "III", 75}, {74, 3, "III", 75}, {75, 4, "IV", 150}, {149, 4, "IV", 150},
		{150, 5, "V", 0}, {9999, 5, "V", 0},
	}
	for _, c := range cases {
		lvl, name, next := Mastery(c.matches)
		var n int64
		if next != nil {
			n = *next
		}
		if lvl != c.level || name != c.name || n != c.next {
			t.Errorf("Mastery(%d) = %d %q %v, quer %d %q %d", c.matches, lvl, name, next, c.level, c.name, c.next)
		}
	}
}

func TestGradeBoundariesAllAxes(t *testing.T) {
	for _, a := range axes {
		// Valores exatamente no limiar sobem de nota; um pouco abaixo ficam na anterior.
		for i, min := range a.Thresholds {
			if g := Grade(a.ID, min); g != Grades[i] {
				t.Errorf("%s: %v deveria ser %s, deu %s", a.ID, min, Grades[i], g)
			}
			below := Grades[i+1]
			if g := Grade(a.ID, min-0.01); g != below {
				t.Errorf("%s: %v deveria ser %s, deu %s", a.ID, min-0.01, below, g)
			}
		}
		if g := Grade(a.ID, 0); g != "E" {
			t.Errorf("%s: 0 deveria ser E, deu %s", a.ID, g)
		}
		// limiares estritamente decrescentes (S é o mais difícil)
		for i := 1; i < len(a.Thresholds); i++ {
			if a.Thresholds[i] >= a.Thresholds[i-1] {
				t.Errorf("%s: limiares fora de ordem", a.ID)
			}
		}
	}
	if Grade("inexistente", 10) != "" {
		t.Error("eixo desconhecido deveria dar vazio")
	}
}

func TestRadar(t *testing.T) {
	r := Radar(Totals{})
	if len(r) != 6 {
		t.Fatalf("eixos: %d", len(r))
	}
	for _, a := range r {
		if a.Grade != nil || a.Value != nil {
			t.Fatalf("sem partidas deveria ser nulo: %+v", a)
		}
	}
	// 2 partidas: dano 5000 (média 2500 = A), 1 vitória (50% = A), abates 14 (média 7 = S)
	r = Radar(Totals{Matches: 2, Wins: 1, Kills: 14, Damage: 5000})
	got := map[string]string{}
	for _, a := range r {
		got[a.ID] = *a.Grade
	}
	want := map[string]string{"damage": "A", "wins": "A", "kills": "S", "orbs": "E", "distance": "E", "heal": "E"}
	for k, v := range want {
		if got[k] != v {
			t.Errorf("%s = %s, quer %s", k, got[k], v)
		}
	}
	ids := AxisIDs()
	for i, a := range r {
		if a.ID != ids[i] {
			t.Errorf("ordem dos eixos: %s != %s", a.ID, ids[i])
		}
	}
}

func TestValidators(t *testing.T) {
	for _, ok := range []string{"piloto_1", "a", "capacete_laranja"} {
		if !ValidAvatar(ok) {
			t.Errorf("avatar %q deveria valer", ok)
		}
	}
	for _, bad := range []string{"", "Piloto", "a b", "../x", "piloto-1", "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"} {
		if ValidAvatar(bad) {
			t.Errorf("avatar %q não deveria valer", bad)
		}
	}
	if !ValidSkin("tanuki_v2.1-a") || ValidSkin("") || ValidSkin("a b") || ValidSkin("x/y") {
		t.Error("validação de skin")
	}
}
