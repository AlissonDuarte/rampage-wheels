## Aperta os botoes do carro com os inputs que o dono manda, um input por passo de fisica (60 Hz),
## na mesma ordem em que o cliente os simulou na predicao. Mesma interface do bot: forca(acao).
##
## O cliente manda {"seq": S, "l": [[a, f, d, bits], ...]} a 20 Hz: a lista sao os passos ate o seq S
## (bits: 1 derrapar, 2 nitro, 4 voltar a base). Cada passo do carro consome o proximo seq. Se ele ainda
## nao chegou, repete o ultimo input (palpite) e o real, quando chegar atrasado, e descartado.
## Comando atrasado (Wi-Fi de celular): o carro espera em vez de palpitar, e a fila cria a folga sozinha. Palpite
## com volante analogico erra quase sempre, e cada erro vira correcao no aparelho (camera tremendo).
## A fila se ajusta sozinha: atrasado, o carro anda dois passos num tick. Adiantado a janela inteira (o aparelho
## engasgou e perdeu passos), o contador volta para o que o aparelho ja mandou: sem isso o seq do servidor ficava
## para sempre a frente, todo input chegava "atrasado" e a correcao do aparelho parava de valer.
extends Node

const FILA_MAX := 120 # passos guardados (2 s)
const JANELA := 30 # passos para decidir se o servidor passou a frente do aparelho
const SALTO_MAX := 7200 # passos (2 min): maior pulo de seq aceito depois de um buraco nas mensagens
const FOLGA_MAX := 6 # passos sobrando na fila por uma janela inteira: anda dois passos num tick
const ESPERA_INPUT := 12 # passos (0,2 s) que o carro espera o comando atrasado antes de palpitar

var tiro := false
var manual := false
var alvo_mira := Vector3.FORWARD
var nivel := "humano" # metricas.gd pergunta
var seq := 0 # ultimo passo simulado; volta no "ack" do snapshot
var sem_input := 0 # passos de fisica desde a ultima mensagem de input
var palpites := 0 # passos simulados sem o input de verdade (estatistica)
var pedido_poder := false # acionar o poder guardado; o servidor consome
var so_gatilho := false # assento de atirador: so tiro, mira e poder
var _botoes := {}
var _fila := {} # seq -> [a, f, d, bits]
var _maior := 0 # maior seq recebido
var _ultimo: Array = [0.0, 0.0, 0.0, 0]
var _voltar_atrasado := false
var _real := 0 # seq do input de verdade guardado em _ultimo (base do palpite)
var _antigo := false # cliente no formato de um input por mensagem: vale o mais novo, ack = seq dele
var _min_folga := 999 # menor folga (recebidos - simulados) na janela
var _max_folga := -999 # maior folga na janela: negativa = a frente do aparelho o tempo todo
var _janela := 0

func forca(acao: String) -> float:
	if acao == "atirar":
		return 1.0 if tiro else 0.0
	return _botoes.get(acao, 0.0)

## Nova conexao: o cliente recomeca a contagem em 1.
func recomecar() -> void:
	seq = 0
	_maior = 0
	_real = 0
	_antigo = false
	_min_folga = 999
	_max_folga = -999
	_janela = 0
	_fila.clear()
	_ultimo = [0.0, 0.0, 0.0, 0]
	_voltar_atrasado = false
	pedido_poder = false
	soltar()

func soltar() -> void:
	tiro = false
	manual = false
	_botoes.clear()
	_ultimo = [0.0, 0.0, 0.0, 0]

static func _num(v: Variant) -> bool:
	return (v is float or v is int) and is_finite(v)

## Valida e guarda um input. Devolve false se for malformado.
func aplicar(d: Variant) -> bool:
	if not d is Dictionary or not _num(d.get("seq")):
		return false
	var s := int(d.seq)
	var lista: Array = []
	if d.has("l"): # varios passos
		if not d.l is Array or d.l.is_empty() or d.l.size() > 30:
			return false
		lista = d.l
		_antigo = false
	else: # um input por mensagem (formato do primeiro prototipo)
		_antigo = true
		lista = [[d.get("a", 0.0), d.get("f", 0.0), d.get("d", 0.0),
			(1 if d.get("derrapar", false) == true else 0) | (2 if d.get("nitro", false) == true else 0) | (4 if d.get("voltar", false) == true else 0)]]
	var novos := []
	for e in lista:
		if not e is Array or e.size() != 4 or not (_num(e[0]) and _num(e[1]) and _num(e[2]) and _num(e[3])):
			return false
		novos.append([clampf(e[0], 0.0, 1.0), clampf(e[1], 0.0, 1.0), clampf(e[2], -1.0, 1.0), int(e[3]) & 15])
	if s < 1 or s > _maior + SALTO_MAX:
		return false
	if d.has("tiro") and not d.tiro is bool:
		return false
	if d.has("mira"):
		var m: Variant = d.mira
		if not m is Array or m.size() != 3 or not (_num(m[0]) and _num(m[1]) and _num(m[2])):
			return false
		var v := Vector3(m[0], m[1], m[2])
		if v.length_squared() < 0.01 or v.length_squared() > 4.0:
			return false
	if s <= _maior:
		return false
	var maior_antes := _maior # a lista repete passos ja recebidos (perda de pacote): botoes de um toque so valem uma vez
	# buraco maior que a fila (mensagens descartadas depois de uma travada longa): recomeca a contagem daqui,
	# em vez de recusar todos os inputs seguintes para sempre
	if not _antigo and not so_gatilho and s > _maior + FILA_MAX:
		seq = s - novos.size()
		_fila.clear()
	for i in novos.size(): # o palpite repete os bits 1 e 2 apenas: o poder vale uma vez, na chegada
		if novos[i][3] & 8 and s - novos.size() + 1 + i > maior_antes:
			pedido_poder = true
	tiro = d.get("tiro", false) == true
	manual = d.has("mira")
	if manual:
		alvo_mira = Vector3(d.mira[0], d.mira[1], d.mira[2]).normalized()
	sem_input = 0
	if _antigo:
		if s > _maior:
			_maior = s
			_ultimo = novos[0]
			_voltar_atrasado = _voltar_atrasado or bool(novos[0][3] & 4)
		return true
	if so_gatilho:
		_maior = s
		return true
	var primeiro := s - novos.size() + 1
	for i in novos.size():
		var k := primeiro + i
		if k <= seq: # atrasado: o passo ja foi simulado com palpite
			if novos[i][3] & 4 and k > maior_antes:
				_voltar_atrasado = true
			if k > _real: # mas serve de base para os proximos palpites
				_real = k
				_ultimo = novos[i]
			continue
		_fila[k] = novos[i]
	_maior = maxi(_maior, s)
	return true

## Quantos passos o carro anda neste tick: normalmente 1; 0 ou 2 para acertar a fila.
func passos_neste_tick() -> int:
	if _maior == 0 or _antigo:
		return 1
	var folga := _maior - seq
	if folga <= 0 and sem_input < ESPERA_INPUT:
		return 0
	_min_folga = mini(_min_folga, folga)
	_max_folga = maxi(_max_folga, folga)
	_janela += 1
	var n := 1
	if _janela >= JANELA:
		if _max_folga < -1 and sem_input < JANELA / 3: # as mensagens voltaram, mas todas "atrasadas"
			seq += _max_folga
		elif _min_folga > FOLGA_MAX:
			n = 2
		_janela = 0
		_min_folga = 999
		_max_folga = -999
	elif folga > FILA_MAX / 4: # muito atrasado (o cliente travou e mandou tudo de uma vez)
		n = 2
	return n

## Prepara os botoes do proximo passo e avanca o seq.
func proximo() -> void:
	if _maior == 0:
		_botoes.clear()
		return
	var e: Array
	if _antigo:
		seq = _maior
		e = _ultimo
		_ultimo = [e[0], e[1], e[2], e[3] & 3]
	else:
		seq += 1
		e = _fila.get(seq, [])
		if e.is_empty():
			e = [_ultimo[0], _ultimo[1], _ultimo[2], _ultimo[3] & 3] # palpite: os mesmos botoes, sem repetir "voltar"
			palpites += 1
		else:
			_real = seq
		_fila.erase(seq)
		_ultimo = e
	var bits: int = e[3]
	if _voltar_atrasado:
		bits |= 4
	_voltar_atrasado = false
	_botoes = {
		"acelerar": e[0], "frear": e[1], "direita": maxf(e[2], 0.0), "esquerda": maxf(-e[2], 0.0),
		"derrapar": 1.0 if bits & 1 else 0.0, "nitro": 1.0 if bits & 2 else 0.0, "voltar": 1.0 if bits & 4 else 0.0,
	}
