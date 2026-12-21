package scoring

import "testing"

func TestRankingDuoBotsAndTies(t *testing.T) {
	p := []Participant{{ID: "a", CarIndex: 0, Stats: Stats{Kills: 2, Deaths: 1, DamageDealt: 10}}, {ID: "b", CarIndex: 0, Stats: Stats{Kills: 3, Deaths: 1, DamageDealt: 20}}, {ID: "c", CarIndex: 1, Stats: Stats{Kills: 5, Deaths: 2, DamageDealt: 30}}, {ID: "bot", CarIndex: 2, IsBot: true, Stats: Stats{Kills: 1}}}
	r, e := Calculate(p, Defaults())
	if e != nil {
		t.Fatal(e)
	}
	if r[0].Placement != 1 || r[1].Placement != 1 || r[2].Placement != 1 || r[3].Placement != 3 || r[3].Points != 0 {
		t.Fatalf("unexpected: %+v", r)
	}
}
func TestCapsAndMinimum(t *testing.T) {
	c := Defaults()
	p := []Participant{{ID: "a", Stats: Stats{DistanceM: c.Caps[2] * 2}}, {ID: "b", CarIndex: 1, Stats: Stats{Deaths: 100}}}
	r, e := Calculate(p, c)
	if e != nil {
		t.Fatal(e)
	}
	if r[0].Points != 600 || r[1].Points != 1 {
		t.Fatalf("unexpected: %+v", r)
	}
}
func TestTieBreakAndInvalid(t *testing.T) {
	p := []Participant{{ID: "a", Stats: Stats{Kills: 2, Deaths: 1, DamageDealt: 5}}, {ID: "b", CarIndex: 1, Stats: Stats{Kills: 2, Deaths: 0, DamageDealt: 1}}, {ID: "c", CarIndex: 2, Stats: Stats{Kills: 2, Deaths: 1, DamageDealt: 8}}}
	r, e := Calculate(p, Defaults())
	if e != nil || r[0].Placement != 3 || r[1].Placement != 1 || r[2].Placement != 2 {
		t.Fatalf("%+v %v", r, e)
	}
	p[0].Stats.Kills = -1
	if _, e = Calculate(p, Defaults()); e == nil {
		t.Fatal("negative stats accepted")
	}
}
