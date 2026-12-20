package matchrelay

import (
	"testing"
	"time"
)

func TestMsgLimiterAllowsWithinRate(t *testing.T) {
	now := time.Unix(0, 0)
	l := NewMsgLimiter(func() time.Time { return now }, 30, 60, 60)

	// Burst inicial: 60 mensagens passam.
	for i := 0; i < 60; i++ {
		ok, abusive := l.Allow()
		if !ok || abusive {
			t.Fatalf("mensagem %d deveria passar (ok=%v abusive=%v)", i, ok, abusive)
		}
	}
	// Sem tempo decorrido, a próxima é descartada (mas ainda não é abuso).
	ok, abusive := l.Allow()
	if ok || abusive {
		t.Fatalf("esperava descarte sem abuso (ok=%v abusive=%v)", ok, abusive)
	}
}

func TestMsgLimiterRefillsOverTime(t *testing.T) {
	now := time.Unix(0, 0)
	l := NewMsgLimiter(func() time.Time { return now }, 30, 60, 60)
	for i := 0; i < 60; i++ {
		l.Allow() // esgota o burst
	}
	// 1 segundo a 30/s devolve 30 tokens.
	now = now.Add(time.Second)
	for i := 0; i < 30; i++ {
		ok, _ := l.Allow()
		if !ok {
			t.Fatalf("mensagem %d deveria passar após 1s", i)
		}
	}
	ok, _ := l.Allow()
	if ok {
		t.Fatalf("além dos 30 tokens recarregados não deveria passar")
	}
}

func TestMsgLimiterSignalsAbuse(t *testing.T) {
	now := time.Unix(0, 0)
	l := NewMsgLimiter(func() time.Time { return now }, 30, 60, 60)
	for i := 0; i < 60; i++ {
		l.Allow() // burst
	}
	// Sustentar 60 descartes seguidos (sem tempo passar) sinaliza abuso.
	abusive := false
	for i := 0; i < 60; i++ {
		_, ab := l.Allow()
		if ab {
			abusive = true
			break
		}
	}
	if !abusive {
		t.Fatalf("esperava sinal de abuso após descartes sustentados")
	}
}

func TestMsgLimiterResetsAbuseOnAllow(t *testing.T) {
	now := time.Unix(0, 0)
	l := NewMsgLimiter(func() time.Time { return now }, 30, 60, 60)
	for i := 0; i < 60; i++ {
		l.Allow() // burst -> tokens=0
	}
	// 10 descartes acumulam abuse=10.
	for i := 0; i < 10; i++ {
		if ok, ab := l.Allow(); ok || ab {
			t.Fatalf("drop %d inesperado ok=%v ab=%v", i, ok, ab)
		}
	}
	// Recarga de 1s (30 tokens): um Allow passa e zera o contador de abuso.
	now = now.Add(time.Second)
	if ok, _ := l.Allow(); !ok {
		t.Fatalf("deveria passar após recarga")
	}
	// Consome os 29 tokens restantes.
	for i := 0; i < 29; i++ {
		if ok, _ := l.Allow(); !ok {
			t.Fatalf("token %d deveria passar", i)
		}
	}
	// Sem o reset, o abuso teria disparado com 50 descartes (10 + 50). Com o
	// reset, só dispara com 60 descartes seguidos.
	abusiveAt50 := false
	for i := 0; i < 50; i++ {
		if _, ab := l.Allow(); ab {
			abusiveAt50 = true
			break
		}
	}
	if abusiveAt50 {
		t.Fatalf("contador de abuso não foi zerado no allow")
	}
	for i := 0; i < 10; i++ {
		if _, ab := l.Allow(); ab {
			return // abuso sinalizado aos 60 descartes, como esperado
		}
	}
	t.Fatalf("abuso deveria ser sinalizado aos 60 descartes seguidos")
}
