## Esferas de poder: coleta por qualquer carro (jogador ou bot) e respawn no mesmo lugar.
## Os visuais das 25 esferas continuam sendo criados em arena.gd (_baloes_magicos); aqui so
## ligamos/desligamos o no de cada uma e fazemos a conta de distancia — sem particulas novas.
extends Node

const Poderes := preload("res://scripts/poderes.gd")

const ESPERA := 25.0 # segundos (GDD) para a esfera voltar ao mesmo lugar
const RAIO_EXTRA := 1.9 # folga entre o centro do carro e o centro da esfera, alem do raio dela

var combate: Node3D
var esferas: Array = [] # {no, base, categoria, cor, raio, ativa, resta}
var rng := RandomNumberGenerator.new()
var coletas := 0
var ignorados := 0
var ultima_coleta := {} # {carro, esfera, poder, categoria}
var ultimo_ignorado := {} # {carro, esfera, poder, categoria}
var _contato := {} # "carro:esfera" -> true (registra o ignorado so na entrada)

func _ready() -> void:
	rng.randomize()
	if combate == null or combate.arena == null or not combate.arena.has_method("esferas_de_poder"):
		return
	for e in combate.arena.esferas_de_poder():
		esferas.append({"no": e.no, "base": e.base, "categoria": str(e.categoria), "cor": e.cor, "raio": float(e.raio), "ativa": true, "resta": 0.0})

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
		var alcance: float = float(orb.raio) + RAIO_EXTRA
		for car in carros:
			var d: float = (car.centro() as Vector3).distance_to(onde)
			var chave := "%d:%d" % [car.get_instance_id(), no.get_instance_id()]
			if d > alcance:
				_contato.erase(chave)
				continue
			var pc: Variant = car.poder
			if not pc.vazio():
				# Um poder por vez: ignora a esfera (ela continua la para outro carro) e registra.
				if not _contato.has(chave):
					_contato[chave] = true
					ignorados += 1
					ultimo_ignorado = {"carro": car, "esfera": no, "poder": pc.id, "categoria": orb.categoria}
					if car == combate.carro and combate.get("poderes"):
						combate.poderes.tocar("ignorada", car) # so o jogador ouve
					print("[esferas] %s ignorou a esfera %s: ja guarda %s" % [_nome(car), orb.categoria, str(pc.id)])
				continue
			var sorteado := Poderes.sortear(str(orb.categoria), rng)
			if not pc.guardar(sorteado):
				continue
			orb.ativa = false
			orb.resta = ESPERA
			no.visible = false
			coletas += 1
			ultima_coleta = {"carro": car, "esfera": no, "poder": sorteado, "categoria": orb.categoria}
			if combate.get("poderes"):
				combate.poderes.tocar("coleta_" + str(orb.categoria), car)
			_esquecer(orb)
			print("[esferas] %s coletou %s (%s)" % [_nome(car), sorteado, str(orb.categoria)])
			break
