## Tiros, dano, explosoes e os carros-alvo de treino.
extends Node3D

const EXPLOSAO := preload("res://assets/BinbunVFX_Vol2/ExplosionFX/effects/ground/vfx_ground_explosion_01.tscn")
const Inimigo := preload("res://scripts/inimigo.gd")
const Som := preload("res://scripts/som.gd")
const Destrocos := preload("res://scripts/destrocos.gd")
const RENASCE := 5.0 # segundos (GDD)
const NITRO_POR_DANO := 0.7 # quanto da barra cada ponto de dano da

var carro: CharacterBody3D
var arena: Node3D
var inimigos: Array = []
var som := Som.new()
var destrocos := Destrocos.new()
var _tiros: Array = [] # {no, vel, dano, autor, alvo, resta}
var _mats := {}
var _batida := 0.0 # descanso entre duas batidas

func _ready() -> void:
	add_child(som)
	add_child(destrocos)

## Carros de treino a frente da base: parados, giram a torre e atiram de volta.
func criar_alvos() -> void:
	var base: Transform3D = arena.pontos_de_partida()[0]
	var frente := -base.basis.z
	var lado := base.basis.x
	var lista := [[30.0, 10.0, 0], [46.0, -12.0, 1], [66.0, 13.0, 1], [88.0, -5.0, 0]]
	for d in lista:
		var p: Vector3 = base.origin + frente * d[0] + lado * d[1]
		p.y = arena.altura(p.x, p.z)
		var alvo := Inimigo.new()
		alvo.combate = self
		alvo.tipo = d[2]
		alvo.transform = Transform3D(base.basis.rotated(Vector3.UP, PI + d[1] * 0.02), p)
		add_child(alvo)
		inimigos.append(alvo)
	# um de tocaia na camara do subterraneo
	var tocaia := Inimigo.new()
	tocaia.combate = self
	tocaia.tipo = 1
	tocaia.position = Vector3(Tuneis.CAMARA.x, Tuneis.FUNDO, Tuneis.CAMARA.y)
	tocaia.rotation.y = PI * 0.5
	add_child(tocaia)
	inimigos.append(tocaia)

func remover_alvos() -> void:
	for a in inimigos:
		a.queue_free()
	inimigos.clear()
	for t in _tiros:
		t.no.queue_free()
	_tiros.clear()

## Alvo vivo mais proximo dentro do alcance e do angulo (graus para cada lado).
func alvo_para(origem: Vector3, frente: Vector3, alcance: float, angulo: float) -> Node3D:
	var melhor: Node3D = null
	var menor := alcance
	for a in inimigos:
		if a.morto:
			continue
		var d: Vector3 = a.centro() - origem
		var dist := d.length()
		if dist < menor and rad_to_deg(frente.angle_to(Vector3(d.x, 0, d.z))) <= angulo:
			menor = dist
			melhor = a
	return melhor

func disparar(autor: CollisionObject3D, de: Vector3, direcao: Vector3, tipo: String, velocidade: float, dano: float, alvo: Node3D = null, duracao := 2.5) -> void:
	var meu := autor == carro
	var no: MeshInstance3D
	var comprido := 9.0
	match tipo:
		"missil":
			no = Formas.esfera(self, 0.2, _brilho(Color("ff5a3d")), de, Vector3.ONE, 8)
			comprido = 4.0
			var voo := AudioStreamPlayer3D.new() # o chiado acompanha o foguete
			som.ajustar(voo, "foguete_voo")
			voo.autoplay = true
			no.add_child(voo)
		"chumbo":
			no = Formas.esfera(self, 0.07, _brilho(Color("ffd27a")), de, Vector3.ONE, 6)
			comprido = 5.0
		_:
			no = Formas.esfera(self, 0.08, _brilho(Color("ffe27a") if meu else Color("ff6a4d")), de, Vector3.ONE, 6)
	no.look_at_from_position(de, de + direcao, Vector3.UP)
	no.scale = Vector3(1, 1, comprido)
	_tiros.append({"no": no, "vel": direcao * velocidade, "dano": dano, "autor": autor, "alvo": alvo if tipo == "missil" else null, "resta": duracao, "passou": false})
	if tipo != "chumbo":
		clarao(de, 0.3 if tipo == "metralha" else 0.8, 0.05)

func causar(alvo: Node3D, dano: float, autor: Node3D) -> void:
	if alvo.morto or (autor != carro and alvo != carro):
		return # sem fogo amigo entre os carros de treino
	var real := minf(dano, alvo.vida)
	alvo.receber(real)
	if autor == carro or alvo == carro:
		carro.nitro = minf(carro.nitro + real * NITRO_POR_DANO, 100.0)

## Encontrao: os dois se machucam, mais quem leva a pancada.
func batida(alvo: Node3D, velocidade: float) -> void:
	if _batida > 0.0 or velocidade < 8.0 or alvo.morto:
		return
	_batida = 0.8
	causar(alvo, velocidade * 1.4, carro)
	causar(carro, velocidade * 0.5, alvo)

func explodir(pos: Vector3, tamanho: float) -> void:
	som.distante("explosao", pos)
	var e: Node3D = EXPLOSAO.instantiate()
	e.one_shot = true
	e.position = pos
	e.scale = Vector3.ONE * tamanho
	add_child(e)
	get_tree().create_timer(4.0).timeout.connect(e.queue_free)

func _physics_process(delta: float) -> void:
	_batida = maxf(_batida - delta, 0.0)
	var espaco := get_world_3d().direct_space_state
	for i in range(_tiros.size() - 1, -1, -1):
		var t: Dictionary = _tiros[i]
		var no: MeshInstance3D = t.no
		# o missil persegue o alvo travado
		if t.alvo != null and is_instance_valid(t.alvo) and not t.alvo.morto:
			var querido: Vector3 = (t.alvo.centro() - no.global_position).normalized() * t.vel.length()
			t.vel = t.vel.lerp(querido, 1.0 - exp(-5.0 * delta))
		var de := no.global_position
		var ate: Vector3 = de + t.vel * delta
		var consulta := PhysicsRayQueryParameters3D.create(de, ate)
		if is_instance_valid(t.autor):
			consulta.exclude = [t.autor.get_rid()]
		var bate := espaco.intersect_ray(consulta)
		t.resta -= delta
		if bate:
			var quem = bate.collider
			if (quem == carro or inimigos.has(quem)) and is_instance_valid(t.autor):
				causar(quem, t.dano, t.autor)
			clarao(bate.position, 0.45 if t.dano < 10.0 else 1.8, 0.12)
			_som_batida(bate, quem == carro or inimigos.has(quem), t.dano)
		elif t.autor != carro and not t.passou:
			_som_passando(t, de, ate)
		if bate or t.resta <= 0.0:
			no.queue_free()
			_tiros.remove_at(i)
		else:
			no.global_position = ate

func _som_batida(bate: Dictionary, veiculo: bool, dano: float) -> void:
	if dano >= 10.0: # foguete explode onde bate
		som.distante("foguete_explode", bate.position)
		return
	if veiculo:
		som.tocar("impacto_metal", bate.position, 0.05)
	else:
		som.tocar("impacto_areia" if bate.normal.y > 0.8 else "impacto_rocha", bate.position, 0.05)
	if bate.normal.y <= 0.8 and randf() < 0.25:
		som.tocar("ricochete", bate.position, 0.2)

## Zunido quando uma bala inimiga cruza perto do carro do jogador sem acertar.
func _som_passando(t: Dictionary, de: Vector3, ate: Vector3) -> void:
	var centro: Vector3 = carro.centro()
	var perto := Geometry3D.get_closest_point_to_segment(centro, de, ate)
	if carro.morto or perto.distance_to(centro) > 7.0 or perto.is_equal_approx(ate):
		return
	t.passou = true
	if not perto.is_equal_approx(de):
		som.tocar("passa", perto, 0.06)

func _brilho(cor: Color) -> StandardMaterial3D:
	if not _mats.has(cor):
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = cor
		_mats[cor] = m
	return _mats[cor]

func clarao(pos: Vector3, raio: float, tempo: float) -> void:
	var c := Formas.esfera(self, raio, _brilho(Color("fff2b0")), pos, Vector3.ONE, 8)
	c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	get_tree().create_timer(tempo).timeout.connect(c.queue_free)
