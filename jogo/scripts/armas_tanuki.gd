## Armas do Tanuki (o carro nao tem tiro comum):
## 1) Minas terrestres: o gatilho solta uma atras do carro. Fica invisivel (sem brilho, fora do minimapa, os bots
##    nao a enxergam); aparece quando um inimigo chega a MINA_VER m e detona a MINA_DETONA m, depois de armada.
##    Se o inimigo passou entre as duas distancias e se afastou, ela some de novo e espera o proximo.
##    O dono e os aliados nunca detonam. Distancias do centro da mina ao centro do carro no chao.
##    So o jogador dono enxerga as proprias minas, sempre, transparentes; para os outros nada muda.
## 2) Pancada: batendo de verdade num inimigo, empurra o alvo e lanca uma granada pelo cano traseiro onde ele esta.
##    A granada acerta GRANADA_ACERTO das vezes; nas outras cai ao lado e nao machuca.
extends Node3D

const Poderes := preload("res://scripts/poderes.gd")
const MINA_GLB := preload("res://modelos/mina.glb")
# mina (valores iniciais pedidos pelo Game Director; ajuste aqui)
const MINA_VER := 3.0 # m: aparece
const MINA_DETONA := 2.0 # m: explode
const MINA_ALTURA := 2.5 # m de diferenca de altura acima da qual nao conta (ponte, salto)
const MINA_ARMA := 1.0 # s depois de solta ate poder detonar
const MINA_MAX := 4 # por dono no mapa; a mais antiga some
const MINA_DANO := 35.0
const MINA_LENTIDAO := 1.5 # s
const MINA_DONO_TRANSPARENCIA := 0.6 # 0 opaca, 1 invisivel: como o jogador ve as proprias minas escondidas
# pancada e granada
const PANCADA_MIN := 6.0 # m/s do Tanuki na direcao do alvo: abaixo disso e encostao, nao pancada
const EMPURRAO := 7.5 # m/s somados ao alvo
const GRANADA_DANO := 15.0
const GRANADA_VOO := 0.5 # s
const GRANADA_ESPERA := 3.0 # s entre duas granadas do mesmo Tanuki
const GRANADA_ACERTO := 0.9
const GRANADA_ARCO := 2.6 # m de altura no meio do voo
const GRANADA_ERRO := Vector2(2.5, 3.5) # m ao lado do alvo quando erra

var combate: Node3D
var minas: Array = [] # {no, dono, idade, visivel}
var granadas: Array = [] # {no, de, ate, t, alvo, acerta, dono}
var _espera := {} # Tanuki -> s ate a proxima granada
var contagem := {"minas": 0, "detonadas": 0, "granadas": 0, "granadas_certas": 0} # para testes e balanceamento
var _rng := RandomNumberGenerator.new()
var _consulta := PhysicsRayQueryParameters3D.new()

func _ready() -> void:
	_rng.randomize()

## Testes fixam o sorteio da granada.
func semear(semente: int) -> void:
	_rng.seed = semente

## Mesma equipe (quando houver equipes) ou o proprio carro: nao detona mina, nao leva granada.
static func aliado(a: Object, b: Object) -> bool:
	if a == b:
		return true
	if a == null or b == null:
		return false
	var ea: Variant = a.get("equipe")
	var eb: Variant = b.get("equipe")
	return ea != null and eb != null and str(ea) != "" and ea == eb

# ---------------------------------------------------------------- minas

func soltar_mina(dono: Node3D, perto: Vector3) -> void:
	var pos := _no_chao(perto)
	var no: Node3D = MINA_GLB.instantiate()
	no.name = "Mina"
	no.visible = false
	add_child(no)
	no.global_position = pos[0]
	var normal: Vector3 = pos[1]
	if normal.dot(Vector3.UP) > 0.5:
		var x := normal.cross(Vector3.FORWARD).normalized()
		no.global_basis = Basis(x, normal, x.cross(normal)).orthonormalized().rotated(normal, _rng.randf() * TAU)
	for mi in no.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m := {"no": no, "dono": dono, "idade": 0.0, "visivel": false}
	minas.append(m)
	_mostrar(m)
	contagem.minas += 1
	combate.som.tocar("impacto_metal", pos[0], 0.05)
	var do_dono := minas.filter(func(m: Dictionary) -> bool: return m.dono == dono)
	while do_dono.size() > MINA_MAX:
		var velha: Dictionary = do_dono.pop_front()
		_tirar(velha)

func minas_de(dono: Node3D) -> Array:
	return minas.filter(func(m: Dictionary) -> bool: return m.dono == dono)

## [ponto no chao, normal] logo abaixo de "perto" (rampa, ponte e tunel contam como chao).
func _no_chao(perto: Vector3) -> Array:
	_consulta.from = perto + Vector3.UP * 1.5
	_consulta.to = perto + Vector3.DOWN * 6.0
	var fora: Array[RID] = []
	for c in combate.todos():
		if c is CollisionObject3D:
			fora.append((c as CollisionObject3D).get_rid())
	_consulta.exclude = fora
	var bate := get_world_3d().direct_space_state.intersect_ray(_consulta) if is_inside_tree() else {}
	if bate:
		return [bate.position as Vector3, bate.normal as Vector3]
	var y: float = combate.arena.altura_em(perto.x, perto.z, perto.y) if combate.arena and combate.arena.has_method("altura_em") else perto.y
	return [Vector3(perto.x, y, perto.z), Vector3.UP]

func _tirar(m: Dictionary) -> void:
	if is_instance_valid(m.no):
		m.no.queue_free()
	minas.erase(m)

## Distancia que vale para a mina: do centro dela ao centro do carro no chao, so no plano; null se fora de alcance
## na altura (o carro esta numa ponte, pulando ou embaixo).
static func distancia(mina_pos: Vector3, carro: Node3D) -> float:
	var p: Vector3 = carro.global_position
	if absf(p.y - mina_pos.y) > MINA_ALTURA:
		return INF
	return Vector2(p.x - mina_pos.x, p.z - mina_pos.z).length()

func _minas_passo(delta: float) -> void:
	for k in range(minas.size() - 1, -1, -1):
		var m: Dictionary = minas[k]
		if not is_instance_valid(m.dono) or not is_instance_valid(m.no):
			_tirar(m)
			continue
		m.idade += delta
		var pos: Vector3 = m.no.global_position
		var perto := INF
		var vitimas: Array = []
		for c in combate.todos():
			if c == null or not is_instance_valid(c) or c.morto or aliado(m.dono, c) or Poderes.esta_fantasma(c):
				continue
			var d := distancia(pos, c)
			perto = minf(perto, d)
			if d <= MINA_DETONA:
				vitimas.append(c)
		if m.idade >= MINA_ARMA and not vitimas.is_empty():
			_detonar(m, vitimas)
			continue
		var ver := perto <= MINA_VER
		if ver != m.visivel:
			m.visivel = ver
			_mostrar(m)

## A mina e do jogador desta tela: ele a ve sempre, transparente ate um inimigo revela-la.
func do_jogador(m: Dictionary) -> bool:
	return combate != null and m.dono == combate.get("carro")

func _mostrar(m: Dictionary) -> void:
	var dono_ve := do_jogador(m)
	m.no.visible = m.visivel or dono_ve
	var alfa := MINA_DONO_TRANSPARENCIA if dono_ve and not m.visivel else 0.0
	for mi in m.no.find_children("*", "MeshInstance3D", true, false):
		(mi as GeometryInstance3D).transparency = alfa

func _detonar(m: Dictionary, vitimas: Array) -> void:
	var pos: Vector3 = m.no.global_position
	_tirar(m)
	contagem.detonadas += 1
	combate.explodir(pos + Vector3.UP * 0.3, 1.1)
	for c in vitimas:
		combate.causar(c, MINA_DANO, m.dono, combate.NITRO_POR_DANO, "mina")
		if c.has_method("atrasar") and not c.morto:
			c.atrasar(MINA_LENTIDAO)

# ---------------------------------------------------------------- pancada e granada

## Chamado por combate.batida quando um carro com "pancada" entra numa batida de verdade.
## Devolve true se foi o Tanuki quem bateu (empurrou e, se pode, lancou a granada).
func pancada(quem: Node3D, vitima: Node3D) -> bool:
	if quem.morto or vitima.morto or aliado(quem, vitima):
		return false
	var para := vitima.global_position - quem.global_position
	para.y = 0.0
	if para.length() < 0.01:
		return false
	para = para.normalized()
	var v: Vector3 = quem.velocity
	var v_antes: Variant = quem.get("vel_batida")
	if v_antes is Vector3 and (v_antes as Vector3).length() > v.length():
		v = v_antes
	if Vector3(v.x, 0.0, v.z).dot(para) < PANCADA_MIN:
		return false # quem bateu foi o outro, ou foi so um encostao
	if vitima.has_method("derrapar"):
		vitima.derrapar(para * EMPURRAO, _rng.randf_range(-1.2, 1.2), 0.45)
	if _espera.get(quem, 0.0) <= 0.0:
		_espera[quem] = GRANADA_ESPERA
		lancar_granada(quem, vitima)
	return true

func lancar_granada(quem: Node3D, vitima: Node3D, acerta := -1) -> void:
	var torre: Variant = quem.get("_torre")
	var de: Vector3 = (torre as Node3D).global_position if torre != null and is_instance_valid(torre) else quem.centro() + Vector3.UP
	var vai_acertar: bool = sorteio() if acerta < 0 else acerta == 1
	var ate: Vector3 = vitima.centro()
	if not vai_acertar:
		var lado := Vector3(-(ate - de).z, 0.0, (ate - de).x).normalized()
		if lado.length() < 0.1:
			lado = Vector3.RIGHT
		ate = vitima.global_position + lado * (1.0 if _rng.randf() < 0.5 else -1.0) * _rng.randf_range(GRANADA_ERRO.x, GRANADA_ERRO.y)
		ate = _no_chao(ate)[0]
	var no := _malha_granada()
	add_child(no)
	no.global_position = de
	contagem.granadas += 1
	granadas.append({"no": no, "de": de, "ate": ate, "t": 0.0, "alvo": vitima, "acerta": vai_acertar, "dono": quem})
	combate.som.tocar("isca_pop", de)

## A granada acerta? (GRANADA_ACERTO das vezes)
func sorteio() -> bool:
	return _rng.randf() < GRANADA_ACERTO

func _malha_granada() -> MeshInstance3D:
	var EP := preload("res://scripts/efeitos_poder.gd")
	EP._garantir_granada()
	var malha := MeshInstance3D.new()
	malha.mesh = EP._malha_granada
	if EP._mat_granada != null:
		malha.material_override = EP._mat_granada
	malha.scale = Vector3.ONE * EP.GRANADA_ESCALA
	malha.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return malha

func _granadas_passo(delta: float) -> void:
	for q in _espera.keys():
		_espera[q] = maxf(_espera[q] - delta, 0.0)
	for k in range(granadas.size() - 1, -1, -1):
		var g: Dictionary = granadas[k]
		g.t += delta
		var alvo_ok: bool = is_instance_valid(g.alvo) and not g.alvo.morto
		if g.acerta and alvo_ok: # a que acerta acompanha o alvo ate o fim
			g.ate = g.alvo.centro()
		var s: float = clampf(g.t / GRANADA_VOO, 0.0, 1.0)
		var p: Vector3 = (g.de as Vector3).lerp(g.ate, s) + Vector3.UP * GRANADA_ARCO * 4.0 * s * (1.0 - s)
		if is_instance_valid(g.no):
			g.no.global_position = p
			g.no.rotate_x(12.0 * delta)
		if s < 1.0:
			continue
		granadas.remove_at(k)
		if is_instance_valid(g.no):
			g.no.queue_free()
		combate.explodir(g.ate, 0.8)
		if g.acerta and alvo_ok and is_instance_valid(g.dono):
			contagem.granadas_certas += 1
			combate.causar(g.alvo, GRANADA_DANO, g.dono, combate.NITRO_POR_DANO, "granada")

func _physics_process(delta: float) -> void:
	if combate == null:
		return
	_minas_passo(delta)
	_granadas_passo(delta)

## Fim de partida, troca de mapa ou testes.
func limpar() -> void:
	for m in minas.duplicate():
		_tirar(m)
	for g in granadas:
		if is_instance_valid(g.no):
			g.no.queue_free()
	granadas.clear()
	_espera.clear()
