// Package matchrelay implementa o relay da partida (fase 1): repassa o estado
// opaco entre os participantes humanos de uma partida sem interpretá-lo, mantém
// a lista de pares conectados e o contador de sequência por partida. Não há
// autoridade aqui — o servidor apenas distribui mensagens.
package matchrelay

import (
	"encoding/json"
	"regexp"
	"sort"
	"sync"
)

// MaxStateDataBytes é o tamanho máximo do campo `data` opaco de uma mensagem
// `state`, em bytes (contando o JSON).
const MaxStateDataBytes = 512

// SkinPadrao é o id de skin usado quando o cliente não manda um válido.
const SkinPadrao = "padrao"

// skinRe aceita só ids curtos em minúsculas (ex.: "neon_roxo"). O catálogo por
// modelo fica no cliente e no servidor de partida: skin desconhecida nesses
// lugares cai em SkinPadrao; aqui só se valida o formato.
var skinRe = regexp.MustCompile(`^[a-z0-9_]{1,32}$`)

// NormalizeState valida o `data` de uma mensagem `state` sem interpretar o resto
// (o relay continua opaco). O campo `skin` (string) é validado pelo formato: se
// vier inválido (tipo errado ou fora do formato) vira SkinPadrao; se faltar, a
// mensagem passa intacta e quem recebe usa o padrão. Devolve false se `data` não
// for um objeto JSON (a mensagem é descartada).
func NormalizeState(data json.RawMessage) (json.RawMessage, bool) {
	var campos map[string]json.RawMessage
	if err := json.Unmarshal(data, &campos); err != nil || campos == nil {
		return nil, false
	}
	bruto, ok := campos["skin"]
	if !ok {
		return data, true // sem skin: bytes originais, sem regravar o JSON
	}
	var skin string
	if err := json.Unmarshal(bruto, &skin); err == nil && skinRe.MatchString(skin) {
		return data, true
	}
	campos["skin"] = json.RawMessage(`"` + SkinPadrao + `"`)
	regravado, err := json.Marshal(campos)
	if err != nil {
		return nil, false
	}
	return regravado, true
}

// Peer é um assento da partida (motorista ou atirador de um carro, ou um bot).
type Peer struct {
	Car  int    `json:"car"`
	Role string `json:"role"`
	Bot  bool   `json:"bot"`
}

// Sink é o destino de entrega de uma conexão. Send não pode bloquear (descarta
// se a fila estiver cheia) e Close encerra a conexão de forma idempotente.
type Sink interface {
	Send(payload []byte)
	Close()
}

// Seat identifica uma conexão registrada em uma sala.
type Seat struct {
	userID string
	car    int
	role   string
	sink   Sink
}

type room struct {
	seq   uint64
	conns map[string]*Seat // userID -> seat
}

// Relay mantém as salas de todas as partidas em memória.
type Relay struct {
	mu    sync.Mutex
	rooms map[string]*room
}

func New() *Relay {
	return &Relay{rooms: make(map[string]*room)}
}

// Join registra (ou substitui) a conexão de um usuário em uma partida. Fecha a
// conexão anterior do mesmo usuário, devolve a mensagem de welcome e o Seat.
// roster é a lista completa de assentos (humanos e bots) da partida, usada para
// montar o `peers` do welcome (inclui todos os bots e os humanos já conectados).
func (r *Relay) Join(matchID, userID string, car int, role string, roster []Peer, sink Sink) (*Seat, []byte) {
	return r.JoinArena(matchID, userID, car, role, roster, sink, "")
}

// JoinArena é o Join que também informa a arena da partida: o id vai no welcome
// (campo "arena") para o cliente carregar o mapa certo.
func (r *Relay) JoinArena(matchID, userID string, car int, role string, roster []Peer, sink Sink, arenaID string) (*Seat, []byte) {
	r.mu.Lock()
	defer r.mu.Unlock()
	rm := r.rooms[matchID]
	if rm == nil {
		rm = &room{conns: make(map[string]*Seat)}
		r.rooms[matchID] = rm
	}
	if old, ok := rm.conns[userID]; ok {
		old.sink.Close() // reconexão: fecha a conexão anterior (a Leave dela vira no-op)
		delete(rm.conns, userID)
	}
	seat := &Seat{userID: userID, car: car, role: role, sink: sink}
	rm.conns[userID] = seat
	welcome := buildWelcome(seat, rm, roster, arenaID)
	broadcastExcept(rm, userID, peerEvent("peer_joined", seat.car, seat.role))
	return seat, welcome
}

// Leave remove a conexão (se ainda for a atual) e, se a sala esvaziar, a apaga.
func (r *Relay) Leave(matchID string, seat *Seat) {
	r.mu.Lock()
	defer r.mu.Unlock()
	rm := r.rooms[matchID]
	if rm == nil {
		return
	}
	cur, ok := rm.conns[seat.userID]
	if !ok || cur != seat {
		return // conexão já substituída por uma reconexão
	}
	delete(rm.conns, seat.userID)
	broadcastExcept(rm, seat.userID, peerEvent("peer_left", seat.car, seat.role))
	if len(rm.conns) == 0 {
		delete(r.rooms, matchID)
	}
}

// RelayState repassa o estado opaco do remetente aos demais conectados da
// mesma partida, com o car_index do remetente e um contador de sequência.
func (r *Relay) RelayState(matchID string, seat *Seat, data json.RawMessage) {
	r.mu.Lock()
	defer r.mu.Unlock()
	rm := r.rooms[matchID]
	if rm == nil {
		return
	}
	cur, ok := rm.conns[seat.userID]
	if !ok || cur != seat {
		return
	}
	rm.seq++
	payload := envelope("state", stateData{Car: seat.car, Seq: rm.seq, D: data})
	for uid, s := range rm.conns {
		if uid == seat.userID {
			continue
		}
		s.sink.Send(payload)
	}
}

func buildWelcome(seat *Seat, rm *room, roster []Peer, arenaID string) []byte {
	peers := make([]Peer, 0, len(roster)+len(rm.conns))
	for _, p := range roster {
		if p.Bot {
			peers = append(peers, p)
		}
	}
	for uid, s := range rm.conns {
		if uid == seat.userID {
			continue
		}
		peers = append(peers, Peer{Car: s.car, Role: s.role, Bot: false})
	}
	sort.Slice(peers, func(i, j int) bool {
		if peers[i].Car != peers[j].Car {
			return peers[i].Car < peers[j].Car
		}
		return peers[i].Role < peers[j].Role
	})
	return envelope("welcome", welcomeData{Car: seat.car, Role: seat.role, Peers: peers, Arena: arenaID})
}

func broadcastExcept(rm *room, userID string, payload []byte) {
	for uid, s := range rm.conns {
		if uid == userID {
			continue
		}
		s.sink.Send(payload)
	}
}

func peerEvent(typ string, car int, role string) []byte {
	return envelope(typ, peerEventData{Car: car, Role: role})
}

func envelope(typ string, data any) []byte {
	b, _ := json.Marshal(map[string]any{"type": typ, "data": data})
	return b
}

type welcomeData struct {
	Car   int    `json:"car"`
	Role  string `json:"role"`
	Peers []Peer `json:"peers"`
	Arena string `json:"arena,omitempty"`
}

type peerEventData struct {
	Car  int    `json:"car"`
	Role string `json:"role"`
}

type stateData struct {
	Car int             `json:"car"`
	Seq uint64          `json:"seq"`
	D   json.RawMessage `json:"d"`
}
