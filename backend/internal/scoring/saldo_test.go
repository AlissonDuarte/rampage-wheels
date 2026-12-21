package scoring

import "testing"

func TestSaldoIsKillsMinusDeaths(t *testing.T) {
	c := Defaults()
	if s := Saldo(Stats{Kills: 10, Deaths: 1}, c); s != 19 {
		t.Fatalf("saldo = %d, esperava 19 (10*2 - 1)", s)
	}
	if s := Saldo(Stats{Kills: 0, Deaths: 3}, c); s != -3 {
		t.Fatalf("saldo = %d, esperava -3", s)
	}
}

// Ranking por saldo (padrao +2/-1): 10 abates e 1 morte (saldo 19) vence;
// entre saldos iguais (4) decidem as mortes (menos vence) e depois o dano.
func TestRankingBySaldoThenDeathsThenDamage(t *testing.T) {
	p := []Participant{
		{ID: "z", CarIndex: 0, Stats: Stats{Kills: 10, Deaths: 1, DamageDealt: 5}}, // saldo 19
		{ID: "y", CarIndex: 1, Stats: Stats{Kills: 2, Deaths: 0, DamageDealt: 1}},  // saldo 4, 0 mortes
		{ID: "x", CarIndex: 2, Stats: Stats{Kills: 3, Deaths: 2, DamageDealt: 99}}, // saldo 4, 2 mortes
	}
	r, e := Calculate(p, Defaults())
	if e != nil {
		t.Fatal(e)
	}
	if r[0].Placement != 1 || r[1].Placement != 2 || r[2].Placement != 3 {
		t.Fatalf("ranking errado: %+v", r)
	}
}

func TestSaldoTieSharesPlacement(t *testing.T) {
	p := []Participant{
		{ID: "a", CarIndex: 0, Stats: Stats{Kills: 3, Deaths: 1, DamageDealt: 7}}, // saldo 5
		{ID: "b", CarIndex: 1, Stats: Stats{Kills: 3, Deaths: 1, DamageDealt: 7}}, // saldo 5, empate total
		{ID: "c", CarIndex: 2, Stats: Stats{Kills: 1, Deaths: 0, DamageDealt: 0}}, // saldo 2
	}
	r, e := Calculate(p, Defaults())
	if e != nil {
		t.Fatal(e)
	}
	if r[0].Placement != 1 || r[1].Placement != 1 || r[2].Placement != 3 {
		t.Fatalf("empate deveria compartilhar 1 e pular para 3: %+v", r)
	}
}

// A regra usa o saldo do carro (soma dos ocupantes): no duo as mortes e abates
// dos dois contam para a mesma colocacao.
func TestDuoSaldoIsSummedPerCar(t *testing.T) {
	p := []Participant{
		{ID: "mot", CarIndex: 0, Stats: Stats{Kills: 2, Deaths: 1}}, // dupla: 3 abates, 1 morte -> saldo 5
		{ID: "atr", CarIndex: 0, Stats: Stats{Kills: 1, Deaths: 0}},
		{ID: "solo", CarIndex: 1, Stats: Stats{Kills: 2, Deaths: 0}}, // saldo 4
	}
	r, e := Calculate(p, Defaults())
	if e != nil {
		t.Fatal(e)
	}
	if r[0].Placement != 1 || r[1].Placement != 1 || r[2].Placement != 2 {
		t.Fatalf("dupla deveria ficar em 1 e o solo em 2: %+v", r)
	}
}

// Pesos do saldo configuraveis: com KillPoints=1 e DeathPoints=5 a ordem muda.
func TestSaldoWeightsAreConfigurable(t *testing.T) {
	c := Defaults()
	c.KillPoints, c.DeathPoints = 1, 5
	p := []Participant{
		{ID: "a", CarIndex: 0, Stats: Stats{Kills: 3, Deaths: 1}}, // padrao 5, custom -2
		{ID: "b", CarIndex: 1, Stats: Stats{Kills: 2, Deaths: 0}}, // padrao 4, custom 2
	}
	r, e := Calculate(p, c)
	if e != nil {
		t.Fatal(e)
	}
	if r[1].Placement != 1 || r[0].Placement != 2 {
		t.Fatalf("com pesos 1/5 o carro b deveria vencer: %+v", r)
	}
	r2, _ := Calculate(p, Defaults())
	if r2[0].Placement != 1 {
		t.Fatalf("com pesos padrao o carro a deveria vencer: %+v", r2)
	}
}

func TestLoadConfigSaldoEnv(t *testing.T) {
	t.Setenv("SCORE_KILL_POINTS", "3")
	t.Setenv("SCORE_DEATH_POINTS", "2")
	c, e := LoadConfig()
	if e != nil || c.KillPoints != 3 || c.DeathPoints != 2 {
		t.Fatalf("env nao aplicado: %+v %v", c, e)
	}
	t.Setenv("SCORE_KILL_POINTS", "-1")
	if _, e := LoadConfig(); e == nil {
		t.Fatal("pontos negativos deveriam ser recusados")
	}
}
