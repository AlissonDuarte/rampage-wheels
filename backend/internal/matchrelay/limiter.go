package matchrelay

import "time"

// Constantes do limitador de mensagens por conexão.
const (
	// MsgRatePerSec é a taxa aceita por conexão (mensagens/s).
	MsgRatePerSec = 30.0
	// MsgBurst tolera rajadas curtas sem descartar.
	MsgBurst = 60.0
	// MsgMaxAbuse é o número de descartes seguidos que caracteriza abuso.
	MsgMaxAbuse = 60
)

// MsgLimiter limita a taxa de mensagens por conexão (token bucket). Mensagens
// acima da taxa são descartadas; quando o excesso é sustentado além de maxAbuse
// descartes seguidos, sinaliza abuso (para derrubar a conexão).
type MsgLimiter struct {
	now      func() time.Time
	rate     float64
	burst    float64
	maxAbuse int
	tokens   float64
	last     time.Time
	abuse    int
}

func NewMsgLimiter(now func() time.Time, rate, burst float64, maxAbuse int) *MsgLimiter {
	return &MsgLimiter{
		now:      now,
		rate:     rate,
		burst:    burst,
		maxAbuse: maxAbuse,
		tokens:   burst,
		last:     now(),
	}
}

// Allow decide se uma mensagem é aceita. Retorna (ok, abusive): ok=false indica
// descarte; abusive=true indica que a conexão deve ser derrubada.
func (l *MsgLimiter) Allow() (ok bool, abusive bool) {
	now := l.now()
	elapsed := now.Sub(l.last).Seconds()
	if elapsed < 0 {
		elapsed = 0
	}
	l.last = now
	l.tokens += elapsed * l.rate
	if l.tokens > l.burst {
		l.tokens = l.burst
	}
	if l.tokens >= 1 {
		l.tokens--
		l.abuse = 0
		return true, false
	}
	l.abuse++
	return false, l.abuse >= l.maxAbuse
}
