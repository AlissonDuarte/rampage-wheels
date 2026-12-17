## Poder guardado por um carro (jogador ou bot). Cada Carro tem o seu.
## Etapa 1: esqueleto: registro do acionamento, duracao/tempo restante, usos e cancelamento ao morrer.
## Os efeitos reais de cada poder entram na etapa 2 (ganchos em usar/atualizar/cancelar).
extends RefCounted

signal mudou

const Poderes := preload("res://scripts/poderes.gd")

var id := "" # id do poder guardado; "" = nenhum
var ativo := false # efeito temporario em andamento (etapa 1: so conta o tempo)
var restante := 0.0 # segundos que faltam do efeito ativo
var duracao_total := 0.0 # duracao do efeito ativo (para a barra da HUD)
var usos := 0 # usos restantes dos poderes de uso (Pulo, Granadas, Troca de lugar)
var ativacoes := 0 # registro: quantas vezes o poder foi acionado
var cancelamentos := 0 # registro: quantas vezes um poder guardado foi perdido ao morrer
var ultimo_acionado := "" # registro: id do ultimo poder acionado
var ultimo_motivo := "" # "usou", "expirou", "morreu", "trocou de carro", "renasceu"

func vazio() -> bool:
	return id == ""

func dados() -> Dictionary:
	return Poderes.PODERES.get(id, {}) if id != "" else {}

func categoria() -> String:
	return str(dados().get("categoria", ""))

func nome() -> String:
	return str(dados().get("nome", ""))

func icone() -> String:
	return str(dados().get("icone", id))

func quem() -> String:
	return str(dados().get("quem", ""))

func eh_imediato() -> bool:
	var d := dados()
	return not d.is_empty() and float(d.get("duracao", 0.0)) <= 0.0 and int(d.get("usos", 0)) <= 0

## Guarda o poder sorteado. Um por vez: com poder guardado, ignora o novo e devolve false.
func guardar(novo: String) -> bool:
	if id != "" or not Poderes.PODERES.has(novo):
		return false
	var d: Dictionary = Poderes.PODERES[novo]
	id = novo
	ativo = false
	restante = 0.0
	duracao_total = float(d.get("duracao", 0.0))
	usos = int(d.get("usos", 0))
	mudou.emit()
	return true

## Aciona o poder guardado. Etapa 1: registra, gasta um uso ou comeca a contar o tempo.
## "quem" vazio = jogador local unico; no duo, "motorista" ou "atirador" (Poderes.quem_aciona).
func usar(quem := "") -> bool:
	if id == "" or ativo:
		return false
	var d: Dictionary = dados()
	if quem != "" and quem != str(d.get("quem", "")):
		return false
	var dur := float(d.get("duracao", 0.0))
	ativacoes += 1
	ultimo_acionado = id
	ultimo_motivo = "usou"
	if dur > 0.0:
		ativo = true
		duracao_total = dur
		restante = dur
	elif usos > 0:
		usos -= 1
		if usos <= 0:
			_soltar()
	else:
		_soltar() # "na hora": o registro fica em ativacoes/ultimo_acionado
	# Etapa 2: aplicar o efeito aqui (usando os dados de `d`).
	mudou.emit()
	return true

func atualizar(delta: float) -> void:
	if not ativo:
		return
	restante -= delta
	if restante <= 0.0:
		restante = 0.0
		ativo = false
		duracao_total = 0.0
		ultimo_motivo = "expirou"
		# Etapa 2: remover o efeito temporario aqui.
		_soltar()
		mudou.emit()

## Morreu: perde o poder guardado (ou ativo) e cancela o efeito.
func cancelar() -> void:
	if id == "" and not ativo and usos == 0:
		return
	if id != "":
		cancelamentos += 1
		ultimo_motivo = "morreu"
	# Etapa 2: cancelar o efeito ativo aqui.
	_soltar()
	mudou.emit()

## Limpa sem contar como morte (troca de modelo ou renascimento).
func limpar() -> void:
	if id == "" and not ativo and usos == 0 and restante == 0.0:
		return
	_soltar()
	mudou.emit()

func _soltar() -> void:
	id = ""
	ativo = false
	restante = 0.0
	duracao_total = 0.0
	usos = 0
