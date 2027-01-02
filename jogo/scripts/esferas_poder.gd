## Esferas de poder: coleta por qualquer carro (jogador ou bot) e respawn no mesmo lugar.
## Os visuais das esferas sao criados pela arena ativa (arena_base.gd, _balao_poder); aqui so
## ligamos/desligamos o no de cada uma e fazemos a conta de distancia — sem particulas novas.
extends Node

const Poderes := preload("res://scripts/poderes.gd")
const EfeitoColeta := preload("res://scripts/efeito_coleta.gd")

signal coletada(carro: Node3D, indice: int, poder: String)

const ESPERA := 25.0 # segundos (GDD) para a esfera voltar ao mesmo lugar
const ESPERA_VERMELHO := 15.0 # esferas vermelhas (belicas/municao) voltam mais cedo (BALANCEAMENTO_BUGGY.md)
const FOLGA_COLETA := 2.0 # passar perto ja coleta: folga no plano, alem do raio da esfera e do corpo do carro
const ALTURA_COLETA := 3.2 # diferenca maxima de altura (nao pega esfera de outro nivel da arena)

var combate: Node3D
var efeito_coleta: Node3D
var esferas: Array = [] # {no, base, categoria, cor, raio, ativa, resta}
var rng := RandomNumberGenerator.new()
var coletas := 0
var ignorados := 0
var ultima_coleta := {} # {carro, esfera, poder, categoria}
var ultimo_ignorado := {} # {carro, esfera, poder, categoria}
var _contato := {} # "carro:esfera" -> true (registra o ignorado so na entrada)

func _ready() -> void:
	rng.randomize()
	efeito_coleta = EfeitoColeta.new()
	add_child(efeito_coleta)
	if combate == null or combate.arena == null or not combate.arena.has_method("esferas_de_poder"):
		return
	for e in combate.arena.esferas_de_poder():
		esferas.append({"no": e.no, "base": e.base, "categoria": str(e.categoria), "cor": e.cor, "raio": float(e.raio), "ativa": true, "resta": 0.0})

func _hud_aviso(metodo: String, cor: Color = Color.WHITE) -> void:
	var cena := get_tree().current_scene
	if cena == null:
		return
	for nome in ["Painel", "Controles"]:
		var n := cena.find_child(nome, true, false)
		if n and n.has_method(metodo):
			if metodo == "animar_coleta":
				n.call(metodo, cor)
			else:
				n.call(metodo)

func ativas() -> int:
	var n := 0
	for orb in esferas:
		if orb.ativa:
			n += 1
	return n

func _nome(car: Node) -> String:
	if car.get("piloto") != null:
		return "bot %d" % (combate.inimigos.find(car) + 1)
	return "jogador"

func _esquecer(orb: Dictionary) -> void:
	var sufixo := ":%d" % (orb.no as Node).get_instance_id()
	for k in _contato.keys():
		if str(k).ends_with(sufixo):
			_contato.erase(k)

func _physics_process(delta: float) -> void:
	if combate == null:
		return
	var carros: Array = []
	for a in combate.todos():
		if a.get("poder") != null and not a.morto:
			carros.append(a)
	for orb in esferas:
		if not orb.ativa:
			orb.resta -= delta
			if orb.resta <= 0.0:
				# Volta no mesmo no e na mesma posicao base (o balanco e o da arena).
				orb.resta = 0.0
				orb.ativa = true
				(orb.no as Node3D).visible = true
				_esquecer(orb)
			continue
		var no: Node3D = orb.no
		var onde := no.global_position
		for car in carros:
			var d: Vector3 = (car.centro() as Vector3) - onde
			var chave := "%d:%d" % [car.get_instance_id(), no.get_instance_id()]
			var alcance: float = float(orb.raio) + float(car.MODELOS[car.modelo].raio_corpo) + FOLGA_COLETA
			if Vector2(d.x, d.z).length() > alcance or absf(d.y) > ALTURA_COLETA:
				_contato.erase(chave)
				continue
			var pc: Variant = car.poder
			if not pc.pode_guardar():
				# Um poder por vez (mais um na reserva durante o efeito ativo): ignora a esfera (ela continua la para outro carro) e registra.
				if not _contato.has(chave):
					_contato[chave] = true
					ignorados += 1
					ultimo_ignorado = {"carro": car, "esfera": no, "poder": pc.id, "categoria": orb.categoria}
					var eh_bot: bool = car.get("piloto") != null
					if efeito_coleta:
						efeito_coleta.recusar(no, float(orb.raio), car, eh_bot)
					if not eh_bot:
						_hud_aviso("animar_recusa")
					print("[esferas] %s ignorou a esfera %s: ja guarda %s" % [_nome(car), orb.categoria, str(pc.id)])
				continue
			var piedade := false
			if str(orb.categoria) == Poderes.VERMELHO and car.get("MODELOS") != null:
				var dc: Dictionary = car.MODELOS[car.modelo]
				var total_max: float = float((int(dc.municao) + int(dc.reserva)) * int(dc.pentes))
				if total_max > 0.0:
					piedade = float(int(car.municao) + car.reserva_total()) / total_max <= Poderes.LIMIAR_PIEDADE_MUNICAO
			var sorteado := Poderes.sortear(str(orb.categoria), rng, piedade)
			if not pc.guardar(sorteado):
				continue
			orb.ativa = false
			orb.resta = ESPERA_VERMELHO if str(orb.categoria) == Poderes.VERMELHO else ESPERA
			no.visible = false
			coletas += 1
			coletada.emit(car, esferas.find(orb), sorteado)
			ultima_coleta = {"carro": car, "esfera": no, "poder": sorteado, "categoria": orb.categoria}
			var eh_bot_c: bool = car.get("piloto") != null
			if efeito_coleta:
				efeito_coleta.coletar(onde, float(orb.raio), str(orb.categoria), orb.cor, car, eh_bot_c)
			if not eh_bot_c:
				_hud_aviso("animar_coleta", orb.cor)
			_esquecer(orb)
			print("[esferas] %s coletou %s (%s)" % [_nome(car), sorteado, str(orb.categoria)])
			break
