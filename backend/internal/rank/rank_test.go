package rank

import "testing"

func TestApply(t *testing.T) {
	for _, c := range []struct {
		have      int64
		placement int
		want      int64
	}{
		{0, 1, 30}, {0, 2, 15}, {0, 3, 5},
		{0, 5, 0}, {299, 4, 299}, // Sucata não perde
		{300, 4, 290}, {305, 5, 285}, // acima do piso perde o valor cheio
		{1000, 5, 980}, {1000, 9, 980},
	} {
		if got := Apply(c.have, c.placement); got != c.want {
			t.Errorf("Apply(%d,%d)=%d, quer %d", c.have, c.placement, got, c.want)
		}
	}
}

func TestFor(t *testing.T) {
	for _, c := range []struct {
		have        int64
		tier        string
		div         int
		floor, next int64
	}{
		{0, "sucata", 1, 0, 100}, {299, "sucata", 3, 200, 300}, {300, "ferrugem", 1, 300, 400},
		{750, "cromo", 2, 700, 800}, {1799, "inferno", 3, 1700, 1800},
		{1800, "lenda", 0, 1800, 2200}, {2199, "lenda", 0, 1800, 2200}, {9000, "rei_da_poeira", 0, 2200, 0},
	} {
		s := For(c.have)
		var next int64
		if s.NextAt != nil {
			next = *s.NextAt
		}
		if s.Tier != c.tier || s.Division != c.div || s.Floor != c.floor || next != c.next {
			t.Errorf("For(%d)=%+v next=%d", c.have, s, next)
		}
	}
	if len(Tiers) != 8 {
		t.Fatal(len(Tiers))
	}
}
