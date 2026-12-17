## Poder guardado por um carro (jogador ou bot). Cada Carro tem o seu.
## Controle o estado: registro do acionamento, tempo (duracao ou tempo armado), usos e cancelamento ao morrer.
## Tiro inversor e Cortina de fumaça usam este estado; os outros poderes ainda so registram e contam tempo.
extends RefCounted

signal mudou

const Poderes := preload("res://scripts/poderes.gd")

var id := "" # id do poder guardado; "" = nenhum
var ativo := false # efeito temporario em andamento (etapa 1: so conta o tempo)
var restante := 0.0 # segundos que faltam do efeito ativo
var duracao_total := 0.0 # duracao do efeito ativo (para a barra da HUD)
var usos := 0 # usos restantes dos poderes de uso (Pulo, Granadas, Troca de lugar)
var ativacoes := 0 # registro: quantas vezes o poder foi acionado
var acertos_armados := 0 # registro: poderes armados gastos por acerto (Tiro inversor)
var cancelamentos := 0 # registro: quantas vezes um poder guardado foi perdido ao morrer
var ultimo_acionado := "" # registro: id do ultimo poder acionado
var ultimo_motivo := "" # "usou", "acertou", "expirou", "morreu", "trocou de carro", "renasceu"

## Quanto o poder fica ativo ao ser usado: "armado" (Tiro inversor fica armado ate 10 s para acertar)
## vale no lugar da duracao do efeito na vitima (6 s).
static func _duracao_ativa(d: Dictionary) -> float:
	if d.has("armado"):
		return float(d.get("armado", 0.0))
	return float(d.get("duracao", 0.0))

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

## O poder id_esperado esta ativo agora? (ex.: "cortina_fumaca" => carro oculto; "tiro_inversor" => armado)
func ativo_id(id_esperado: String) -> bool:
	return ativo and id == id_esperado

## Guarda o poder sorteado. Um por vez: com poder guardado, ignora o novo e devolve false.
func guardar(novo: String) -> bool:
	if id != "" or not Poderes.PODERES.has(novo):
		return false
	var d: Dictionary = Poderes.PODERES[novo]
	id = novo
	ativo = false
	restante = 0.0
	duracao_total = _duracao_ativa(d)
	usos = int(d.get("usos", 0))
	mudou.emit()
	return true

## Aciona o poder guardado: registra, gasta um uso ou comeca a contar o tempo.
## "quem" vazio = jogador local unico; no duo, "motorista" ou "atirador" (Poderes.quem_aciona).
func usar(quem := "") -> bool:
	if id == "" or ativo:
		return false
	var d: Dictionary = dados()
	if quem != "" and quem != str(d.get("quem", "")):
		return false
	var dur := _duracao_ativa(d)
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
	# O carro le poder.ativo_id(id) para ligar o efeito (fumaca ou tiro armado). Os outros ainda nao tem efeito.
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
		_soltar()
		mudou.emit()

## O poder armado foi gasto porque acertou (Tiro inversor). Devolve true se estava armado.
func consumir_armado(id_esperado: String) -> bool:
	if not ativo_id(id_esperado):
		return false
	acertos_armados += 1
	ultimo_motivo = "acertou"
	_soltar()
	mudou.emit()
	return true

## Morreu: perde o poder guardado (ou ativo) e cancela o efeito.
func cancelar() -> void:
	if id == "" and not ativo and usos == 0:
		return
	if id != "":
		cancelamentos += 1
		ultimo_motivo = "morreu"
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
