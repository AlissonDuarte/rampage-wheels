## Armadilhas e armas do Tanuki:
## 0) Serra (arma do Tanuki): a que acerta crava na lataria, gira soltando faisca, da o dano aos poucos e atrasa a
##    vitima; a que erra fica no chao ate o fim da partida, quase transparente, e derruba quem passar por cima.
## 1) Minas terrestres (poder de esfera, qualquer carro): soltas atras do carro, ficam ate o fim da partida. Fica invisivel (sem brilho, fora do minimapa, os bots
##    nao a enxergam); aparece quando um inimigo chega a MINA_VER m e detona a MINA_DETONA m, depois de armada.
##    Se o inimigo passou entre as duas distancias e se afastou, ela some de novo e espera o proximo.
##    O dono e os aliados nunca detonam. Distancias do centro da mina ao centro do carro no chao.
##    So o jogador dono enxerga as proprias minas, sempre, transparentes; para os outros nada muda.
## 2) Pancada: batendo de verdade num inimigo, empurra o alvo e lanca uma granada pelo cano traseiro onde ele esta.
##    A granada acerta GRANADA_ACERTO das vezes; nas outras cai ao lado e nao machuca.
extends Node3D

const Poderes := preload("res://scripts/poderes.gd")
const MINA_GLB := preload("res://modelos/mina.glb")
const SERRA_GLB := preload("res://modelos/serra.glb")
const Mobile := preload("res://scripts/mobile.gd")
# serra
const SERRA_DANO := 40.0 # total, dividido ao longo de SERRA_TEMPO_DANO
const SERRA_TEMPO_DANO := 5.0 # s
const SERRA_PASSO := 0.5 # s entre duas mordidas de dano
const SERRA_GIRA := 4.0 # s girando e soltando faisca
const SERRA_LENTIDAO := 2.0 # s
const SERRA_RAIO := 0.65 # m
const SERRA_DENTRO := 0.35 # fracao do disco enterrada na lataria
const SERRA_ALCANCE := 42.0 # m em linha reta; depois cai
const SERRA_QUEDA := 40.0 # m/s2 depois do alcance
const SERRA_CHAO_DANO := SERRA_DANO * 0.5
const SERRA_CHAO_DESCANSO := 1.5 # s ate o mesmo carro poder ser pego de novo
const SERRA_CHAO_MIN := 3.0 # m/s: parado em cima nao machuca
const SERRA_TRANSPARENCIA := 0.55 # no chao
const MEIA_LARGURA := 1.15 # caixa da lataria usada para o acerto
# mina (valores iniciais pedidos pelo Game Director; ajuste aqui)
const MINA_VER := 3.0 # m: aparece
const MINA_DETONA := 2.0 # m: explode
const MINA_ALTURA := 2.5 # m de diferenca de altura acima da qual nao conta (ponte, salto)
const MINA_ARMA := 1.0 # s depois de solta ate poder detonar
const MINA_MAX := 5 # por dono no mapa; a mais antiga some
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
var serras: Array = [] # {no, disco, estado, dono, vel, andou, vitima, local, t, mordidas, faisca}
enum {VOANDO, PRESA, NO_CHAO}
var _descanso := {} # carro -> s ate poder ser pego de novo por uma serra no chao
var _espera := {} # Tanuki -> s ate a proxima granada
var contagem := {"minas": 0, "detonadas": 0, "granadas": 0, "granadas_certas": 0,
	"serras": 0, "serras_certas": 0, "serras_chao": 0} # para testes e balanceamento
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

# ---------------------------------------------------------------- serras

func lancar_serra(dono: Node3D, de: Vector3, direcao: Vector3, velocidade: float) -> void:
	var s := nova_serra(dono)
	s.no.global_position = de
	s.vel = direcao.normalized() * velocidade
	_virar(s, s.vel)
	contagem.serras += 1
	combate.metricas.tiro(dono)
	combate.som.tocar("impacto_metal", de, 0.08)

## Cria a serra (disco dentro de um suporte que a orienta); usada aqui e pelo cliente online.
func nova_serra(dono: Node3D) -> Dictionary:
	var no := Node3D.new()
	var disco: Node3D = SERRA_GLB.instantiate()
	no.add_child(disco)
	for mi in disco.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		(mi as MeshInstance3D).visibility_range_end = 95.0 if Mobile.ativo() else 160.0
	add_child(no)
	var s := {"no": no, "disco": disco, "estado": VOANDO, "dono": dono, "vel": Vector3.ZERO, "andou": 0.0,
		"vitima": null, "local": Transform3D.IDENTITY, "t": 0.0, "mordidas": 0, "faisca": null}
	serras.append(s)
	return s

## Disco em pe (o eixo dele e o Y do modelo), com o plano na direcao "rumo".
func _virar(s: Dictionary, rumo: Vector3) -> void:
	s.no.global_basis = _em_pe(rumo)

static func _em_pe(rumo: Vector3) -> Basis:
	var x := rumo.normalized()
	var eixo := x.cross(Vector3.UP)
	if eixo.length() < 0.1:
		eixo = Vector3.RIGHT
	eixo = eixo.normalized()
	return Basis(x, eixo, x.cross(eixo)).orthonormalized()

static func _comprimento(c: Node3D) -> float:
	return c.MODELOS[c.modelo].comprimento if c.get("modelo") != null else 4.4

static func _lataria(c: Node3D) -> Node3D:
	var v: Variant = c.get("_visual")
	return v if v is Node3D else c

## Crava na lataria da vitima, na face mais perto do ponto de impacto.
func prender(s: Dictionary, vitima: Node3D, ponto: Vector3) -> void:
	var base := _lataria(vitima)
	var meio := _comprimento(vitima) * 0.5
	var p: Vector3 = base.global_transform.affine_inverse() * ponto
	var n := Vector3.ZERO
	if absf(p.x) / MEIA_LARGURA >= absf(p.z) / meio:
		n.x = signf(p.x) if p.x != 0.0 else 1.0
		p.x = n.x * MEIA_LARGURA
		p.z = clampf(p.z, 0.4 - meio, meio - 0.4)
	else:
		n.z = signf(p.z) if p.z != 0.0 else 1.0
		p.z = n.z * meio * 0.93
		p.x = clampf(p.x, -0.8, 0.8)
	p.y = clampf(p.y, 0.6, 1.45)
	s.local = Transform3D(_em_pe(n), p + n * SERRA_RAIO * (1.0 - 2.0 * SERRA_DENTRO))
	mostrar_presa(s, vitima)

## Estado "presa" (tambem usado pelo cliente online, com o "local" vindo do servidor).
func mostrar_presa(s: Dictionary, vitima: Node3D) -> void:
	s.estado = PRESA
	s.vitima = vitima
	s.t = 0.0
	s.no.global_transform = _lataria(vitima).global_transform * (s.local as Transform3D)
	var f := _faiscas_presa()
	s.no.add_child(f)
	f.position = Vector3(-SERRA_RAIO * (1.0 - 2.0 * SERRA_DENTRO), 0.0, 0.0) # onde o disco corta a lataria
	s.faisca = f
	combate.som.tocar("dentes", s.no.global_position, 0.1)

func _faiscas_presa() -> GPUParticles3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.62, 0.12)
	var risco := BoxMesh.new()
	risco.size = Vector3(0.035, 0.22, 0.035)
	risco.material = mat
	var proc := ParticleProcessMaterial.new()
	proc.particle_flag_align_y = true
	proc.direction = Vector3(1.0, 0.6, 0.0)
	proc.spread = 50.0
	proc.initial_velocity_min = 3.0
	proc.initial_velocity_max = 9.0
	proc.gravity = Vector3(0, -20.0, 0)
	var p := GPUParticles3D.new()
	p.process_material = proc
	p.draw_pass_1 = risco
	p.amount = 12 if Mobile.ativo() else 32
	p.lifetime = 0.35
	p.local_coords = false
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-8, -5, -8), Vector3(16, 12, 16))
	return p

## Larga a serra no chao, meio enterrada e meio transparente, ate o fim da partida.
func largar(s: Dictionary, perto: Vector3) -> void:
	var chao := _no_chao(perto)
	var normal: Vector3 = chao[1] if (chao[1] as Vector3).dot(Vector3.UP) > 0.5 else Vector3.UP
	var x := normal.cross(Vector3.FORWARD).normalized()
	var base := Basis(x, normal, x.cross(normal)).orthonormalized().rotated(normal, _rng.randf() * TAU)
	mostrar_no_chao(s, Transform3D(base.rotated(base.x, deg_to_rad(14.0)).orthonormalized(), chao[0] + normal * 0.14))
	contagem.serras_chao += 1

func mostrar_no_chao(s: Dictionary, onde: Transform3D) -> void:
	s.estado = NO_CHAO
	s.vitima = null
	s.no.global_transform = onde
	if s.faisca:
		s.faisca.queue_free()
		s.faisca = null
	for mi in s.no.find_children("*", "MeshInstance3D", true, false):
		(mi as GeometryInstance3D).transparency = SERRA_TRANSPARENCIA

func tirar_serra(s: Dictionary) -> void:
	if is_instance_valid(s.no):
		s.no.queue_free()
	serras.erase(s)

## So o que se ve: disco girando, presa a lataria e faiscas. O cliente online chama so isto.
func animar_serras(delta: float) -> void:
	for s in serras:
		if not is_instance_valid(s.no) or s.estado == NO_CHAO:
			continue
		if s.estado == VOANDO:
			s.disco.rotate_y(30.0 * delta)
			continue
		if not is_instance_valid(s.vitima):
			continue
		s.t += delta
		s.no.global_transform = _lataria(s.vitima).global_transform * (s.local as Transform3D)
		if s.t < SERRA_GIRA:
			s.disco.rotate_y(25.0 * delta)
		elif s.faisca:
			s.faisca.emitting = false

func _pegaveis(dono: Variant) -> Array:
	return combate.todos().filter(func(c: Variant) -> bool:
		return c != null and is_instance_valid(c) and not c.morto and not aliado(dono, c) and not Poderes.esta_fantasma(c))

func _voar(s: Dictionary, delta: float) -> void:
	var de: Vector3 = s.no.global_position
	if s.andou > SERRA_ALCANCE:
		s.vel.y -= SERRA_QUEDA * delta
	var ate: Vector3 = de + s.vel * delta
	var fora: Array[RID] = []
	for c in combate.todos():
		if c is CollisionObject3D:
			fora.append((c as CollisionObject3D).get_rid())
	_consulta.from = de
	_consulta.to = ate
	_consulta.exclude = fora
	var parede := get_world_3d().direct_space_state.intersect_ray(_consulta)
	var limite: float = de.distance_to(parede.position) if parede else de.distance_to(ate)
	var quem: Node3D = null
	var onde := Vector3.ZERO
	for c in _pegaveis(s.dono):
		var t: Transform3D = c.global_transform
		var inv := t.affine_inverse()
		var meio := _comprimento(c) * 0.5 + 0.3
		var caixa := AABB(Vector3(-MEIA_LARGURA - 0.3, 0.0, -meio), Vector3((MEIA_LARGURA + 0.3) * 2.0, 2.2, meio * 2.0))
		var a: Vector3 = inv * de
		var bateu: Variant = a if caixa.has_point(a) else caixa.intersects_segment(a, inv * ate)
		if bateu == null:
			continue
		var p: Vector3 = t * (bateu as Vector3)
		if de.distance_to(p) <= limite:
			limite = de.distance_to(p)
			quem = c
			onde = p
	if combate.poderes:
		for i in combate.poderes.iscas_de_outros(s.dono):
			if Geometry3D.get_closest_point_to_segment(i.centro(), de, ate).distance_to(i.centro()) < 1.5:
				i.gastar()
				largar(s, i.global_position)
				return
	if quem:
		contagem.serras_certas += 1
		combate.metricas.acerto(s.dono)
		prender(s, quem, onde)
		if quem.has_method("atrasar"):
			quem.atrasar(SERRA_LENTIDAO)
	elif parede:
		largar(s, (parede.position as Vector3) + (parede.normal as Vector3) * 0.8)
	else:
		s.andou += s.vel.length() * delta
		s.no.global_position = ate
		if s.andou > SERRA_ALCANCE * 3.0 or ate.y < -50.0: # saiu do mapa
			tirar_serra(s)

func _morder(s: Dictionary) -> void:
	var v: Variant = s.vitima
	if not is_instance_valid(v) or v.morto:
		tirar_serra(s)
		return
	var total := int(round(SERRA_TEMPO_DANO / SERRA_PASSO))
	while s.mordidas < mini(int(s.t / SERRA_PASSO + 0.001), total) and not v.morto:
		s.mordidas += 1
		combate.causar(v, SERRA_DANO / total, s.dono, combate.NITRO_POR_DANO, "serra")
	if s.mordidas >= total or v.morto:
		tirar_serra(s)

func _pisar(s: Dictionary) -> void:
	var pos: Vector3 = s.no.global_position
	for c in _pegaveis(s.dono):
		if _descanso.get(c, 0.0) > 0.0 or c.global_position.distance_squared_to(pos) > 25.0:
			continue
		var p: Vector3 = c.global_transform.affine_inverse() * pos
		if absf(p.x) > MEIA_LARGURA + 0.3 or absf(p.z) > _comprimento(c) * 0.5 + 0.3 or absf(p.y) > 1.2:
			continue
		var vel: Variant = c.get("velocity")
		var v: Vector3 = vel if vel is Vector3 else Vector3.ZERO
		if Vector2(v.x, v.z).length() < SERRA_CHAO_MIN:
			continue
		_descanso[c] = SERRA_CHAO_DESCANSO
		var lado := 1.0 if _rng.randf() < 0.5 else -1.0
		if c.has_method("derrapar"):
			c.derrapar((c.global_basis.x as Vector3) * lado * 4.0, lado * 2.8, 0.8)
		combate.causar(c, SERRA_CHAO_DANO, s.dono, combate.NITRO_POR_DANO, "serra")
		combate.som.tocar("dentes", pos, 0.1)
		combate.faiscas.batida(pos, Vector3.UP, 0.6)

func _serras_passo(delta: float) -> void:
	for c in _descanso.keys():
		_descanso[c] = maxf(_descanso[c] - delta, 0.0)
	animar_serras(delta)
	for k in range(serras.size() - 1, -1, -1):
		var s: Dictionary = serras[k]
		if not is_instance_valid(s.dono) or not is_instance_valid(s.no):
			tirar_serra(s)
			continue
		match s.estado:
			VOANDO:
				_voar(s, delta)
			PRESA:
				_morder(s)
			NO_CHAO:
				_pisar(s)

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
	_serras_passo(delta)
	_granadas_passo(delta)

## Fim de partida, troca de mapa ou testes.
func limpar() -> void:
	for m in minas.duplicate():
		_tirar(m)
	for s in serras.duplicate():
		tirar_serra(s)
	_descanso.clear()
	for g in granadas:
		if is_instance_valid(g.no):
			g.no.queue_free()
	granadas.clear()
	_espera.clear()
