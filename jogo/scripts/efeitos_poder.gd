## Efeitos reais dos poderes das esferas (os de uso unico, de tempo e os de quem acerta/leva dano).
## Funciona por fora do carro: le poder.ativacoes para saber quando um poder foi acionado e, enquanto ele
## dura, aplica o efeito a cada passo de fisica. Tiro inversor e Cortina de fumaca continuam no combate/carro.
## Bots tambem usam poderes (BOTS_USAM). Numeros em poderes.gd (dados) e nas constantes abaixo.
extends Node

const Poderes := preload("res://scripts/poderes.gd")
const Isca := preload("res://scripts/isca_poder.gd")

const BOTS_USAM := true
const PULO := 17.0 # m/s para cima (GRAVIDADE 26: cerca de 5,5 m de altura)
const GRAV_BAIXA := 0.62 # fracao da gravidade que some no ar com Baixa gravidade
const CHAMAS_RAIO := 5.5 # m ao redor do carro em chamas
const CHAMAS_DANO := 11.0 # por segundo
const CHAMAS_EMPURRA := 0.9 # m/s somados a cada estalo (5 por segundo)
const GRANADA_DANO := 60.0
const GRANADA_RAIO := 6.0 # medido ate a lataria (BALANCEAMENTO_BUGGY.md §2)
const GRANADA_VEL := 22.0 # m/s horizontal maximo do arremesso
const GRANADA_QUEDA := 22.0
const GRANADA_ESCALA := 3.8 # modelo real tem 9.12 cm -> ~35 cm legivel em voo
const GRANADA_GLB := "res://modelos/granada.glb"
const SOBRECARGA_GRANADA := 4.0 # segundos entre granadas automaticas
const RECARGA_EXTRA := 1.0 # recarga rapida: passa a correr em dobro (1 s a mais por segundo)
const ISCA_ENTRE := 1.6
const ISCA_ALCANCE_MISSIL := 35.0
const ESPERA_BOT := [1.5, 4.0] # segundos com o poder guardado antes de o bot pensar em usar

var combate: Node3D
var iscas: Array = []

var _vistos := {} # carro -> ativacoes ja tratadas
var _escudo := {} # carro -> dano que o escudo ainda absorve
var _bolha := {} # carro -> malha do escudo
var _flash := {} # carro -> brilho do ultimo golpe absorvido (decai)
const ESCUDO_SH := preload("res://shaders/escudo_casco.gdshader")
var _reforco := {} # carro -> {base, modelo}
var _fantasma := {} # carro -> true
var _relogio_fantasma := 0.0
var _chamas := {} # carro -> segundos ate o proximo estalo
var _iscando := {} # carro -> segundos ate a proxima isca
var _auto_granada := {} # carro -> segundos ate a proxima granada (sobrecarga)
var _granadas: Array = []
var _espera_bot := {}
var _sons := {} # nome -> AudioStream
var _ultimo_som := {} # nome -> instante (nao empilha o mesmo som)
static var _malha_granada: Mesh
static var _mat_granada: Material
static var _granada_tentada := false

# ---------------------------------------------------------------- som

const VOLUME_PROPRIO := -5.0 # dB: abaixo dos tiros e do alarme de pane, para nao cobrir a partida
const VOLUME_RIVAL := -9.0

## Toca um som de poder (poder_<nome>.wav) no ponto do carro; o do proprio jogador e mais alto que o dos outros.
func tocar(nome: String, quem: Node3D, espera_minima := 0.0) -> void:
	var agora := Time.get_ticks_msec() * 0.001
	if espera_minima > 0.0 and agora - _ultimo_som.get(nome, -9.0) < espera_minima:
		return
	_ultimo_som[nome] = agora
	if nome == "":
		return
	if not _sons.has(nome):
		var arq := "res://sons/poder_%s.wav" % nome
		if not ResourceLoader.exists(arq):
			return
		_sons[nome] = load(arq)
	var movel_s: bool = preload("res://scripts/mobile.gd").ativo()
	if movel_s:
		var cam := combate.get_viewport().get_camera_3d()
		if cam != null and cam.global_position.distance_squared_to(quem.global_position) > 90.0 * 90.0:
			return
	var v := AudioStreamPlayer3D.new()
	v.stream = _sons[nome]
	v.volume_db = VOLUME_PROPRIO if quem == combate.carro else VOLUME_RIVAL
	v.unit_size = 10.0
	v.max_distance = 90.0
	v.max_db = 3.0
	v.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED
	if movel_s:
		v.attenuation_filter_db = 0.0
	v.bus = &"Mundo" if AudioServer.get_bus_index("Mundo") >= 0 else &"Master"
	v.finished.connect(v.queue_free)
	combate.add_child(v)
	v.global_position = quem.global_position
	v.play()

# ---------------------------------------------------------------- consultas

func fantasma(alvo: Variant) -> bool:
	return Poderes.esta_fantasma(alvo)

## Para os tiros ignorarem quem esta como fantasma.
func rids_fantasmas() -> Array:
	var r := []
	for a in _fantasma:
		if is_instance_valid(a):
			r.append(a.get_rid())
	return r

func _forte(autor: Variant) -> bool:
	var p: Variant = autor.get("poder") if autor != null else null
	return p != null and (p.ativo_id("tiro_forte") or p.ativo_id("sobrecarga"))

## Dano final de um acerto: Tiro aprimorado/Sobrecarga de quem atira e Escudo/Fantasma de quem leva.
func ajustar_dano(alvo: Node3D, dano: float, autor: Node3D) -> float:
	if _forte(autor):
		dano *= 1.0 + float(Poderes.PODERES.tiro_forte.bonus_dano)
	var q: Variant = alvo.get("poder")
	if q == null:
		return dano
	if q.ativo_id("fantasma"):
		return 0.0
	if q.ativo_id("escudo") and _escudo.get(alvo, 0.0) > 0.0:
		var absorve := minf(dano, _escudo[alvo])
		_escudo[alvo] -= absorve
		dano -= absorve
		if _escudo[alvo] <= 0.001:
			q.quebrar()
			tocar("escudo_quebra", alvo)
		elif absorve > 0.0:
			tocar("escudo_absorve", alvo, 0.12)
			_flash[alvo] = 1.0
	return dano

## Isca mais proxima de "de" que o carro "dono" tenha soltado (para desviar misseis).
func isca_de(dono: Node3D, de: Vector3, alcance := ISCA_ALCANCE_MISSIL) -> Node3D:
	var melhor: Node3D = null
	var menor := alcance
	for i in iscas:
		if is_instance_valid(i) and not i.morto and i.dono == dono and i.centro().distance_to(de) < menor:
			menor = i.centro().distance_to(de)
			melhor = i
	return melhor

## Iscas de OUTROS carros (alvos falsos para quem procura alvo).
func iscas_de_outros(quem: Node3D) -> Array:
	return iscas.filter(func(i): return is_instance_valid(i) and not i.morto and i.dono != quem)

# ---------------------------------------------------------------- laco principal

func _physics_process(delta: float) -> void:
	if combate == null:
		return
	_relogio_fantasma += delta
	var carros: Array = []
	for a in combate.todos():
		if a.get("poder") != null:
			carros.append(a)
	for car in carros:
		_carro(car, delta)
	_granadas_passo(delta)
	iscas = iscas.filter(func(i): return is_instance_valid(i) and not i.morto)
	if _relogio_fantasma >= 0.5:
		_relogio_fantasma = 0.0
		_atravessar_todos()

func _carro(car: Node3D, delta: float) -> void:
	var p: Variant = car.poder
	if car.morto:
		_apagar(car)
		return
	if p.ativacoes != _vistos.get(car, 0):
		_vistos[car] = p.ativacoes
		_ao_usar(car, str(p.ultimo_acionado))
	_reforco_passo(car)
	var ativo_id: String = p.id if p.ativo else ""
	# efeitos de duracao
	if ativo_id == "turbo":
		car.turbo = maxf(car.turbo, 0.25)
	if ativo_id == "recarga_rapida" or ativo_id == "sobrecarga":
		for i in car._recarga.size():
			if car._recarga[i] > 0.0:
				car._recarga[i] = maxf(car._recarga[i] - RECARGA_EXTRA * delta, 0.001)
	if ativo_id == "baixa_gravidade" and not car.is_on_floor():
		car.velocity.y += car.GRAVIDADE * GRAV_BAIXA * delta
	if ativo_id == "em_chamas":
		_em_chamas(car, delta)
	if ativo_id == "iscas":
		_iscas_passo(car, delta)
	if ativo_id == "sobrecarga":
		_sobrecarga_passo(car, delta)
	# fantasma: liga e desliga o visual e a travessia
	var fantasma_agora := ativo_id == "fantasma"
	if fantasma_agora:
		car._cadencia = maxf(car._cadencia, 0.1) # sem atirar
	if fantasma_agora != _fantasma.has(car):
		_fantasma_mudou(car, fantasma_agora)
	if _flash.has(car):
		_flash[car] = maxf(_flash[car] - delta * 3.0, 0.0)
	# escudo: a bolha acompanha enquanto o poder estiver ativo
	if p.ativo_id("escudo"):
		_bolha_mostrar(car)
	elif _bolha.has(car):
		_bolha_tirar(car)
	if BOTS_USAM and car.get("piloto") != null and car.piloto.get("nivel") not in [null, "humano"]: # "humano" = jogador no servidor
		_bot_decide(car, delta)

## Online com servidor: o efeito e decidido la; aqui so o que se ve (e a travessia/gravidade que a predicao precisa).
func apresentar(car: Node3D, escudo: float, delta: float) -> void:
	var p: Variant = car.poder
	var id: String = p.id if p.ativo and not car.morto else ""
	if (id == "fantasma") != _fantasma.has(car):
		_fantasma_mudou(car, id == "fantasma")
	if id == "escudo":
		if escudo < _escudo.get(car, escudo):
			_flash[car] = 1.0
		_escudo[car] = escudo
		_flash[car] = maxf(_flash.get(car, 0.0) - delta * 3.0, 0.0)
		_bolha_mostrar(car)
	elif _bolha.has(car):
		_bolha_tirar(car)
	if id == "em_chamas":
		combate._arder(car)
	if id == "baixa_gravidade" and car == combate.carro and not car.is_on_floor():
		car.velocity.y += car.GRAVIDADE * GRAV_BAIXA * delta
	car._atualizar_cortina()

## Morreu: tudo que o poder tinha ligado para.
func _apagar(car: Node3D) -> void:
	if _fantasma.has(car):
		_fantasma_mudou(car, false)
	if _bolha.has(car):
		_bolha_tirar(car)
	_escudo.erase(car)
	_chamas.erase(car)
	_iscando.erase(car)
	_auto_granada.erase(car)
	_espera_bot.erase(car)
	_reforco_passo(car)

# ---------------------------------------------------------------- uso

func _ao_usar(car: Node3D, id: String) -> void:
	tocar(id, car)
	if is_inside_tree():
		var des := get_tree().root.get_node_or_null("Desempenho")
		if des and des.habilitado:
			des.marcar_evento("poder", id)
	match id:
		"turbo":
			car.acelerar_turbo()
		"pulo":
			car.lancar(PULO)
		"municao_extra":
			_municiar(car)
		"reparo":
			car.vida = minf(car.vida_max, car.vida + car.vida_max * float(Poderes.PODERES.reparo.cura))
		"escudo":
			_escudo[car] = float(Poderes.PODERES.escudo.absorcao)
		"nitro_cheio":
			car.nitro = 100.0
		"reforco":
			if not _reforco.has(car):
				var base: float = car.vida_max
				_reforco[car] = {"base": base, "modelo": car.modelo}
				car.vida_max = base * (1.0 + float(Poderes.PODERES.reforco.vida_extra))
			car.vida += _reforco[car].base * float(Poderes.PODERES.reforco.vida_extra)
		"granadas":
			_lancar_granada(car)
		"minas": # uma por uso, atras do carro
			var comprimento: float = car.MODELOS[car.modelo].comprimento if car.get("modelo") != null else 4.4
			combate.tanuki.soltar_mina(car, car.global_transform * Vector3(0, 0, comprimento * 0.5 + 0.9))
		"troca_lugar":
			if not _trocar_lugar(car):
				car.poder.guardar("troca_lugar") # ninguem para trocar: o poder volta inteiro
		"sobrecarga":
			_municiar(car)
			_auto_granada[car] = 1.0
		"em_chamas":
			_chamas[car] = 0.0
		"iscas":
			_iscando[car] = 0.0

func _municiar(car: Node3D) -> void:
	var d: Dictionary = car.MODELOS[car.modelo]
	for i in car._pente.size():
		car._pente[i] = d.municao
		car._reserva[i] = d.reserva
		car._recarga[i] = 0.0
	car.municao = d.municao * d.pentes

func _reforco_passo(car: Node3D) -> void:
	if not _reforco.has(car):
		return
	var r: Dictionary = _reforco[car]
	if car.morto or car.modelo != r.modelo:
		if car.modelo == r.modelo:
			car.vida_max = r.base # morreu: volta ao normal; renascer ja enche ate a base
		_reforco.erase(car)

func _trocar_lugar(car: Node3D) -> bool:
	var alvo: Node3D = null
	var menor := INF
	for a in combate.todos():
		if a == car or a.morto or a.get("poder") == null or fantasma(a):
			continue
		var d: float = car.global_position.distance_to(a.global_position)
		if d < menor:
			menor = d
			alvo = a
	if alvo == null:
		return false
	var meu := car.global_transform
	var dele := alvo.global_transform
	car.global_transform = dele
	alvo.global_transform = meu
	for c in [car, alvo]:
		c.velocity = Vector3.ZERO
		if c.get("velocidade") != null:
			c.velocidade = 0.0
	combate.explodir(meu.origin, 0.5)
	combate.explodir(dele.origin, 0.5)
	return true

# ---------------------------------------------------------------- fantasma

func _fantasma_mudou(car: Node3D, liga: bool) -> void:
	if liga:
		_fantasma[car] = true
		_atravessar(car)
	else:
		_fantasma.erase(car)
		for outro in combate.todos():
			if outro != car and is_instance_valid(outro):
				car.remove_collision_exception_with(outro)
				outro.remove_collision_exception_with(car)
	_transparencia(car, 0.6 if liga else 0.0)

func _atravessar(car: Node3D) -> void:
	for outro in combate.todos():
		if outro != car and is_instance_valid(outro):
			car.add_collision_exception_with(outro)
			outro.add_collision_exception_with(car)

func _atravessar_todos() -> void:
	for car in _fantasma.keys():
		if is_instance_valid(car):
			_atravessar(car)

func _transparencia(car: Node3D, valor: float) -> void:
	var visual: Node = car.get("_visual")
	if visual == null:
		return
	for no in visual.find_children("*", "GeometryInstance3D", true, false):
		(no as GeometryInstance3D).transparency = valor

# ---------------------------------------------------------------- escudo

func _bolha_mostrar(car: Node3D) -> void:
	var restante: float = _escudo.get(car, 0.0)
	var cheio := float(Poderes.PODERES.escudo.absorcao)
	var bolha: MeshInstance3D = _bolha.get(car)
	if bolha == null:
		bolha = MeshInstance3D.new()
		var esfera := SphereMesh.new()
		esfera.radius = 1.0
		esfera.height = 2.0
		var movel_e: bool = preload("res://scripts/mobile.gd").ativo()
		esfera.radial_segments = 18 if movel_e else 32
		esfera.rings = 10 if movel_e else 16
		var info: Dictionary = car.MODELOS[car.modelo]
		var r: float = info.raio_corpo
		# elipsoide que cobre o carro inteiro: mais larga que o corpo e quase do comprimento todo
		var tam := Vector3(r * 1.6, r * 1.35, float(info.comprimento) * 0.62)
		var m := ShaderMaterial.new()
		m.shader = ESCUDO_SH
		m.set_shader_parameter("escala", tam)
		esfera.material = m
		bolha.mesh = esfera
		bolha.scale = tam
		bolha.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		bolha.position = Vector3(0, r * 0.95, 0)
		car.add_child(bolha)
		_bolha[car] = bolha
	var m2: ShaderMaterial = bolha.mesh.material
	m2.set_shader_parameter("forca", clampf(restante / cheio, 0.0, 1.0))
	m2.set_shader_parameter("impacto", _flash.get(car, 0.0))

func _bolha_tirar(car: Node3D) -> void:
	var b: Node = _bolha.get(car)
	if b != null and is_instance_valid(b):
		b.queue_free()
	_bolha.erase(car)

# ---------------------------------------------------------------- em chamas

func _em_chamas(car: Node3D, delta: float) -> void:
	_chamas[car] = _chamas.get(car, 0.0) - delta
	if _chamas[car] > 0.0:
		return
	_chamas[car] = 0.2
	combate._arder(car)
	for a in combate.todos():
		if a == car or a.morto or fantasma(a):
			continue
		var d: Vector3 = a.centro() - car.centro()
		if d.length() > CHAMAS_RAIO:
			continue
		var blindagem: float = a.MODELOS[a.modelo].get("contra_fogo", 1.0) if a.get("modelo") != null and a.get("MODELOS") != null else 1.0
		combate.causar(a, CHAMAS_DANO * 0.2 * blindagem, car, combate.NITRO_POR_FOGO, "chama")
		combate._arder(a)
		if a.has_method("derrapar"):
			var fora := Vector3(d.x, 0, d.z).normalized()
			a.derrapar(fora * CHAMAS_EMPURRA, 0.0, 0.0)

# ---------------------------------------------------------------- iscas

func _iscas_passo(car: Node3D, delta: float) -> void:
	_iscando[car] = _iscando.get(car, 0.0) - delta
	if _iscando[car] > 0.0:
		return
	_iscando[car] = ISCA_ENTRE
	var i := Isca.new()
	i.dono = car
	combate.add_child(i)
	var lado := -car.global_basis.x * randf_range(-3.5, 3.5)
	i.global_position = car.global_position + lado - car.global_basis.z * randf_range(-2.0, 2.0)
	iscas.append(i)

# ---------------------------------------------------------------- granadas

func _boca(car: Node3D) -> Vector3:
	var t: Variant = car.get("_torre")
	return (t.global_position if t != null else car.global_position) + Vector3(0, 1.2, 0)

static func _garantir_granada() -> void:
	if _granada_tentada:
		return
	_granada_tentada = true
	if ResourceLoader.exists(GRANADA_GLB):
		var rec := load(GRANADA_GLB)
		if rec is PackedScene:
			var inst: Node = (rec as PackedScene).instantiate()
			var mi := inst.find_child("Granada", true, false) as MeshInstance3D
			if mi == null:
				var lista := inst.find_children("*", "MeshInstance3D", true, false)
				if not lista.is_empty():
					mi = lista[0] as MeshInstance3D
			if mi != null and mi.mesh != null:
				_malha_granada = mi.mesh
				var mat_base := mi.mesh.surface_get_material(0)
				if mat_base is StandardMaterial3D:
					var copia := (mat_base as StandardMaterial3D).duplicate()
					copia.emission_enabled = true
					copia.emission = Color("4a5412")
					copia.emission_energy_multiplier = 0.18
					_mat_granada = copia
			inst.free()
	if _malha_granada == null:
		var esfera := SphereMesh.new()
		esfera.radius = 0.08
		esfera.height = 0.16
		esfera.radial_segments = 12
		esfera.rings = 6
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.18, 0.22, 0.16)
		m.emission_enabled = true
		m.emission = Color(1.0, 0.42, 0.1)
		m.emission_energy_multiplier = 0.9
		esfera.material = m
		_malha_granada = esfera

func _lancar_granada(car: Node3D) -> void:
	var de := _boca(car)
	var frente: Vector3 = -(car.get("_torre") if car.get("_torre") != null else car).global_basis.z
	frente = Vector3(frente.x, 0, frente.z).normalized()
	var alvo: Node3D = combate.alvo_para(car.centro(), frente, 45.0, 120.0, car)
	var vel: Vector3
	if alvo:
		var falta: Vector3 = alvo.centro() - de
		var tempo := clampf(Vector2(falta.x, falta.z).length() / GRANADA_VEL, 0.5, 1.9)
		vel = Vector3(falta.x, 0, falta.z) / tempo + Vector3(0, falta.y / tempo + 0.5 * GRANADA_QUEDA * tempo, 0)
	else:
		vel = frente * 17.0 + Vector3(0, 8.5, 0)
	_garantir_granada()
	var malha := MeshInstance3D.new()
	malha.mesh = _malha_granada
	if _mat_granada != null:
		malha.material_override = _mat_granada
	malha.scale = Vector3.ONE * GRANADA_ESCALA
	malha.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	malha.visibility_range_end = 95.0 if preload("res://scripts/mobile.gd").ativo() else 140.0
	combate.add_child(malha)
	malha.global_position = de
	_granadas.append({"no": malha, "vel": vel + car.velocity * 0.5, "autor": car, "idade": 0.0})

func _granadas_passo(delta: float) -> void:
	var mundo: World3D = combate.get_world_3d() if combate else get_viewport().find_world_3d()
	if mundo == null:
		return
	var espaco := mundo.direct_space_state
	for k in range(_granadas.size() - 1, -1, -1):
		var g: Dictionary = _granadas[k]
		var no: Node3D = g.no
		g.idade += delta
		g.vel.y -= GRANADA_QUEDA * delta
		var de := no.global_position
		var ate: Vector3 = de + g.vel * delta
		var rq := PhysicsRayQueryParameters3D.create(de, ate)
		if is_instance_valid(g.autor):
			rq.exclude = [g.autor.get_rid()] + rids_fantasmas()
		var bate := espaco.intersect_ray(rq)
		if bate:
			_explodir_granada(bate.position + bate.normal * 0.3, g.autor, bate.normal)
			no.queue_free()
			_granadas.remove_at(k)
		elif g.idade > 4.0:
			no.queue_free()
			_granadas.remove_at(k)
		else:
			no.global_position = ate
			no.rotate_x(10.0 * delta)
			no.rotate_z(5.5 * delta)

func _explodir_granada(pos: Vector3, autor: Node3D, normal := Vector3.UP) -> void:
	combate.explodir(pos, 0.85 if preload("res://scripts/mobile.gd").ativo() else 1.3)
	combate.aplicar_splash(pos, normal, GRANADA_RAIO, GRANADA_DANO, autor, "granada", null)

# ---------------------------------------------------------------- sobrecarga

func _sobrecarga_passo(car: Node3D, delta: float) -> void:
	_auto_granada[car] = _auto_granada.get(car, SOBRECARGA_GRANADA) - delta
	if _auto_granada[car] > 0.0:
		return
	_auto_granada[car] = SOBRECARGA_GRANADA
	_lancar_granada(car) # sempre lanca (sem alvo, sai em arco para a frente do carro)

# ---------------------------------------------------------------- bots

## O nivel do bot muda so quanto ele demora para usar o poder guardado ("poder" em Bot.NIVEIS; medio = 1).
func _demora(car: Node3D) -> float:
	var b: Variant = car.piloto
	return float(b.NIVEIS[b.nivel].poder) if b != null and "nivel" in b else 1.0

## Regras simples: o bot espera um pouco e usa o poder quando faz sentido.
func _bot_decide(bot: Node3D, delta: float) -> void:
	var p: Variant = bot.poder
	if p.vazio() or p.ativo:
		_espera_bot.erase(bot)
		return
	if not _espera_bot.has(bot):
		_espera_bot[bot] = randf_range(ESPERA_BOT[0], ESPERA_BOT[1]) * _demora(bot)
	_espera_bot[bot] -= delta
	if _espera_bot[bot] > 0.0:
		return
	_espera_bot[bot] = 0.5
	var perto := INF
	for a in combate.todos():
		if a != bot and not a.morto:
			perto = minf(perto, bot.centro().distance_to(a.centro()))
	var vida: float = bot.vida / bot.vida_max
	var usa := false
	match str(p.id):
		"turbo", "pulo", "baixa_gravidade":
			usa = perto < 45.0
		"fantasma", "escudo", "cortina_fumaca":
			usa = perto < 40.0 and vida < 0.7
		"em_chamas":
			usa = perto < 6.0
		"municao_extra":
			var d_m: Dictionary = bot.MODELOS[bot.modelo]
			var max_m: float = float((int(d_m.municao) + int(d_m.reserva)) * int(d_m.pentes))
			var frac_m: float = float(int(bot.municao) + bot.reserva_total()) / maxf(max_m, 1.0)
			usa = bot.municao < 3 or frac_m <= Poderes.LIMIAR_PIEDADE_MUNICAO
		"recarga_rapida", "tiro_forte", "tiro_inversor", "sobrecarga", "granadas", "iscas":
			usa = perto < 40.0
		"reparo", "reforco":
			usa = vida < 0.65 if str(p.id) == "reparo" else perto < 60.0
		"nitro_cheio":
			usa = bot.nitro < 40.0
		"minas": # em quem vem atras ou acabou de passar rente
			var piloto: Variant = bot.get("piloto")
			usa = piloto != null and piloto.has_method("rival_atras") and piloto.rival_atras()
		"troca_lugar":
			usa = vida < 0.4 and perto < 60.0
	if usa:
		bot.usar_poder()
