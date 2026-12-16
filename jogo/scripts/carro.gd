## Carro de teste da arena (direcao arcade). Os carros definitivos vem depois.
extends CharacterBody3D

const VEL_MAX := 27.0
const VEL_RE := 9.0
const ACELERACAO := 17.0
const GRAVIDADE := 26.0
# fogo = bocas de escape; raio_roda gira a roda na velocidade certa; vel/acel/giro = peso do veiculo
const MODELOS := [
	{"nome": "Buggy", "cena": preload("res://modelos/carro.glb"), "raio_roda": 0.66, "raio_corpo": 0.95, "comprimento": 3.6,
		"fogo": [Vector3(-0.6, 0.95, 2.22), Vector3(0.6, 0.95, 2.22)], "largura_fogo": 0.2, "camera": Vector2(8.6, 3.1),
		"rodas": ["roda_fe", "roda_fd", "roda_te", "roda_td"], "esteira": false, "vel": 1.0, "acel": 1.0, "giro": 1.0, "alcance": 2.4,
		"vida": 90.0, "arma": "missil", "municao": 1, "reserva": 5, "dano": 28.0, "intervalo": 0.45, "recarga": 4.5, "tiro_vel": 55.0, "alcance_tiro": 70.0,
		"pentes": 2, "bocas": [Vector3(-0.82, 0.72, -1.15), Vector3(0.82, 0.72, -1.15)]},
	{"nome": "Mini Tanque", "cena": preload("res://modelos/tanque.glb"), "raio_roda": 0.43, "raio_corpo": 1.6, "comprimento": 5.6,
		"fogo": [Vector3(0, 1.81, 2.98)], "largura_fogo": 0.55, "camera": Vector2(13.0, 6.2),
		"rodas": ["roda_e0", "roda_e1", "roda_e2", "roda_e3", "roda_e4", "roda_e5", "roda_d0", "roda_d1", "roda_d2", "roda_d3", "roda_d4", "roda_d5"],
		"esteira": true, "vel": 0.75, "acel": 0.55, "giro": 0.75, "alcance": 3.4,
		"vida": 220.0, "arma": "espingarda", "municao": 4, "reserva": 40, "dano": 6.0, "intervalo": 0.42, "recarga": 3.2, "tiro_vel": 120.0, "alcance_tiro": 42.0,
		"pentes": 2, "alterna": true, "bocas": [Vector3(-1.34, 0.44, -1.65), Vector3(1.34, 0.44, -1.65)]},
	{"nome": "Interceptador", "cena": preload("res://modelos/interceptador.glb"), "raio_roda": 0.52, "raio_corpo": 1.15, "comprimento": 5.0,
		"fogo": [Vector3(-0.5, 0.6, 2.7), Vector3(0.5, 0.6, 2.7)], "largura_fogo": 0.22, "camera": Vector2(10.0, 4.0),
		"rodas": ["roda_fe", "roda_fd", "roda_te", "roda_td"], "esteira": false, "vel": 0.92, "acel": 0.85, "giro": 0.9, "alcance": 2.8,
		"vida": 140.0, "arma": "metralha", "municao": 50, "reserva": 300, "dano": 2.5, "intervalo": 0.05, "recarga": 3.0, "tiro_vel": 170.0, "alcance_tiro": 70.0,
		"pentes": 1, "bocas": [Vector3(0, 0.42, -1.25)]},
	# dentes = o bico crava no alvo e o faz derrapar (combate.gd, dentada); municao = decimos de segundo de fogo
	{"nome": "Razor", "cena": preload("res://modelos/razor.glb"), "raio_roda": 0.53, "raio_corpo": 1.1, "comprimento": 5.4,
		"fogo": [Vector3(-0.42, 0.52, 2.72), Vector3(0.42, 0.52, 2.72)], "largura_fogo": 0.2, "camera": Vector2(9.6, 3.6),
		"rodas": ["roda_fe", "roda_fd", "roda_te", "roda_td"], "esteira": false, "vel": 1.1, "acel": 1.35, "giro": 1.15, "alcance": 2.8, "dentes": true,
		"vida": 95.0, "arma": "chama", "municao": 30, "reserva": 180, "dano": 13.0, "intervalo": 0.095, "recarga": 2.6, "tiro_vel": 32.0, "alcance_tiro": 12.0,
		"pentes": 1, "bocas": [Vector3(-0.27, 0.40, -1.14), Vector3(0.27, 0.40, -1.14)]},
]
# caminho da esteira em (frente, altura); igual ao de arte/tanque.py
const BITOLA := 1.55
const PASSO := 0.255

var velocidade := 0.0
var vida := 0.0
var municao := 0 # total carregado
var nitro := 0.0 # 0..100, enche causando ou levando dano
var usando_nitro := false
var _pente: Array[int] = [] # cartuchos em cada arma independente
var _recarga: Array[float] = [] # segundos que faltam, por arma
var _reserva: Array[int] = [] # cartuchos guardados de cada arma
var _ativa := 0 # arma em uso (o tanque leva duas espingardas)
var _armas_nos: Array[Node3D] = [] # pecas que recuam e abaixam ao recarregar
var _repouso: Array[Vector3] = []
var _recuo: Array[float] = [0.0, 0.0]
var _canos: Node3D
var _sons_recarga: Array[AudioStreamPlayer3D] = [] # acompanham o carro, um por arma
const Motor := preload("res://scripts/motor.gd")
var _nome_recarga := {"missil": "recarga_foguete", "espingarda": "recarga_escopeta", "metralha": "recarga_metralha", "chama": "recarga_chama"}
var morto := false
var renasce := 0.0
var combate: Node3D
var mira: Node # lugar do atirador; quando ativo, a arma segue a camera
var _cadencia := 0.0
var _torre: Node3D
var modelo := 0
var _colisao := CollisionShape3D.new()
var arena: Node3D
var turbo := 0.0 # segundos de turbo restantes
var _lancamento := 0.0
var _giro_roda := 0.0
var _esterco := 0.0
var _elos: Array[MultiMesh] = [] # esquerda, direita
var _andado := [0.0, 0.0]
var _caminho: Array[Vector2] = []
var _comprimento := 0.0
var _chamas: Array[MeshInstance3D] = []
var partida := Transform3D()
var _visual := Node3D.new()
var _rodas: Array[Node3D] = []
var _no_chao := false
var _subida := 0.0
const LancaChamas := preload("res://scripts/lanca_chamas.gd")
const Poeira := preload("res://scripts/poeira.gd")
var _chama: Node3D # jato do lanca-chamas (so no carro que tem)
var _soprando := 0.0 # segundos ate o jato apagar
var _rodando := 0.0 # segundos derrapando sem controle
var _rodopio := 0.0 # rad/s enquanto derrapa
var _poeira := Poeira.new()

func _ready() -> void:
	add_child(Motor.new())
	_colisao.rotation.x = PI * 0.5
	add_child(_colisao)
	floor_max_angle = deg_to_rad(50)
	floor_snap_length = 0.45
	floor_constant_speed = true
	add_child(_visual)
	add_child(_poeira)
	_montar()
	partida = global_transform

## Os modelos vem de arte/carro.py, tanque.py e interceptador.py (Blender).
func _montar() -> void:
	for filho in _visual.get_children():
		filho.queue_free()
	_rodas.clear()
	_chamas.clear()
	var dados: Dictionary = MODELOS[modelo]
	var no: Node3D = dados.cena.instantiate()
	_visual.add_child(no)
	for nome in dados.rodas:
		_rodas.append(no.find_child(nome, true, false))
	_elos.clear()
	if dados.esteira:
		_montar_esteiras(no.find_child("elo", true, false))
	var forma := CapsuleShape3D.new()
	forma.radius = dados.raio_corpo
	forma.height = dados.comprimento
	_colisao.shape = forma
	_colisao.position.y = dados.raio_corpo
	_torre = no.find_child("torre", true, false)
	vida = dados.vida
	nitro = 0.0
	_canos = no.find_child("canos", true, false)
	_armas_nos.clear()
	_repouso.clear()
	for nome in ["arma_e", "arma_d"]:
		var arma: Node3D = no.find_child(nome, true, false)
		if arma:
			_armas_nos.append(arma)
			_repouso.append(arma.position)
	_municiar()
	if _chama:
		_chama.queue_free()
		_chama = null
	if dados.arma == "chama":
		_chama = LancaChamas.new()
		add_child(_chama)

## Levou uma dentada: o carro escorrega na direcao da pancada e roda; volante e pedais quase nao respondem.
func derrapar(impulso: Vector3, giro: float, segundos: float) -> void:
	velocity.x += impulso.x
	velocity.z += impulso.z
	_rodopio = giro
	_rodando = segundos
	_poeira.emitting = true

func sem_controle() -> bool:
	return _rodando > 0.0

func reserva_total() -> int:
	var total := 0
	for n in _reserva:
		total += n
	return total

## 0..1 do pente que esta sendo trocado (o mais adiantado).
func recarga_feita() -> float:
	var feita := 0.0
	for t in _recarga:
		if t > 0.0:
			feita = maxf(feita, 1.0 - t / MODELOS[modelo].recarga)
	return feita

func _municiar() -> void:
	_calar_recargas()
	var dados: Dictionary = MODELOS[modelo]
	_pente.clear()
	_recarga.clear()
	_reserva.clear()
	for i in dados.pentes:
		_pente.append(dados.municao)
		_recarga.append(0.0)
		_reserva.append(dados.reserva)
	_ativa = 0
	_recuo = [0.0, 0.0]
	municao = dados.municao * dados.pentes

## Os elos sao um so modelo repetido ao longo do caminho, para poderem correr.
func _montar_esteiras(elo: MeshInstance3D) -> void:
	_caminho.assign([Vector2(-1.62, 0.10), Vector2(1.62, 0.10)])
	for d in [[2.12, -52.0, 90.0], [-2.12, 90.0, 232.0]]:
		for i in 9:
			var a := deg_to_rad(lerpf(d[1], d[2], i / 8.0))
			_caminho.append(Vector2(d[0] + cos(a) * 0.52, 0.86 + sin(a) * 0.52))
	_comprimento = 0.0
	for i in _caminho.size():
		_comprimento += _caminho[i].distance_to(_caminho[(i + 1) % _caminho.size()])
	for lado in 2:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = elo.mesh
		mm.instance_count = roundi(_comprimento / PASSO)
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		_visual.add_child(mmi)
		_elos.append(mm)
		_posicionar_elos(lado)
	elo.visible = false

func _posicionar_elos(lado: int) -> void:
	var mm := _elos[lado]
	var x := -BITOLA if lado == 0 else BITOLA
	for k in mm.instance_count:
		var d := fposmod(_comprimento * k / mm.instance_count + _andado[lado], _comprimento)
		var i := 0
		while d > _caminho[i].distance_to(_caminho[(i + 1) % _caminho.size()]):
			d -= _caminho[i].distance_to(_caminho[(i + 1) % _caminho.size()])
			i += 1
		var a := _caminho[i]
		var t := (_caminho[(i + 1) % _caminho.size()] - a).normalized()
		var p := a + t * d
		var frente := Vector3(0, t.y, -t.x)
		var para_fora := Vector3(0, -t.x, -t.y)
		var base := Basis((-para_fora).cross(-frente), -para_fora, -frente)
		mm.set_instance_transform(k, Transform3D(base, Vector3(x, p.y, -p.x)))

func trocar_modelo() -> void:
	modelo = (modelo + 1) % MODELOS.size()
	_montar()

## Faixa de setas: tranco imediato e velocidade extra por alguns segundos.
func acelerar_turbo() -> void:
	if turbo <= 0.0:
		var frente := -global_transform.basis.z
		velocidade = maxf(velocidade, 36.0 * MODELOS[modelo].vel)
		velocity.x = frente.x * velocidade
		velocity.z = frente.z * velocidade
	turbo = 2.0

func centro() -> Vector3:
	return global_position + Vector3(0, MODELOS[modelo].raio_corpo, 0)

## Turbo da pista ou nitro da barra.
func acelerado() -> bool:
	return turbo > 0.0 or usando_nitro

func receber(dano: float) -> void:
	vida -= dano
	if vida <= 0.0:
		vida = 0.0
		morto = true
		_calar_recargas()
		_rodando = 0.0
		_poeira.emitting = false
		if _chama:
			_chama.parar()
		renasce = combate.RENASCE
		combate.destrocos.soltar(_visual)
		combate.explodir(global_position, 2.0 if modelo == 1 else 1.4)
		_visual.visible = false
		turbo = 0.0

func _renascer() -> void:
	morto = false
	_visual.visible = true
	vida = MODELOS[modelo].vida
	_municiar()
	nitro = 0.0
	global_transform = partida
	velocity = Vector3.ZERO
	velocidade = 0.0

## Atirador: a torre segue o alvo mais proximo; segurar o gatilho atira em sequencia.
func _armas(delta: float) -> void:
	var dados: Dictionary = MODELOS[modelo]
	_cadencia = maxf(_cadencia - delta, 0.0)
	for i in _pente.size():
		if _recarga[i] > 0.0:
			_recarga[i] -= delta
			if _recarga[i] <= 0.0:
				var poe := mini(dados.municao - _pente[i], _reserva[i])
				_pente[i] += poe
				_reserva[i] -= poe
				combate.som.tocar("pronta", _torre.global_position)
	# arma em uso vazia: passa para a outra, se ela estiver carregada
	if _pente[_ativa] <= 0 and _pente.size() > 1 and _pente[1 - _ativa] > 0:
		_ativa = 1 - _ativa

	var alvo: Node3D = combate.alvo_para(centro(), -global_transform.basis.z, dados.alcance_tiro, 180.0)
	var angulo := 0.0
	if alvo:
		var local: Vector3 = _visual.global_basis.inverse() * (alvo.centro() - centro())
		angulo = atan2(-local.x, -local.z)
	if mira and mira.ativa: # manual: a torre persegue a mira com velocidade limitada
		alvo = null
		var para: Vector3 = _visual.global_basis.inverse() * (mira.destino() - centro())
		var falta := wrapf(atan2(-para.x, -para.z) - _torre.rotation.y, -PI, PI)
		var passo: float = mira.GIRO_ARMA[dados.arma] * delta
		_torre.rotation.y += clampf(falta, -passo, passo)
	else:
		_torre.rotation.y = lerp_angle(_torre.rotation.y, angulo, 1.0 - exp(-9.0 * delta))
	_animar_armas(delta)

	if Input.is_action_pressed("atirar") and _cadencia <= 0.0 and _pente[_ativa] > 0:
		if dados.arma == "chama":
			_soprar(dados, alvo)
		else:
			_atirar(dados, alvo)
	elif Input.is_action_just_pressed("atirar") and _pente[_ativa] <= 0:
		combate.som.tocar("vazio", _torre.global_position)
	municao = 0
	for n in _pente:
		municao += n
	if _chama:
		_soprando -= delta
		if _soprando > 0.0:
			_jatos(dados, alvo)
		else:
			_chama.acompanhar(global_position)
			_chama.parar()

## Lanca-chamas: um gole de combustivel a cada decimo de segundo, pelos dois bicos juntos.
func _soprar(dados: Dictionary, alvo: Node3D) -> void:
	_cadencia = dados.intervalo
	_pente[0] -= 1
	_soprando = dados.intervalo + 0.06
	var b := _bicos(dados, alvo)
	combate.soprar(self, (b[0][0] + b[0][1]) * 0.5, ((b[1][0] + b[1][1]) as Vector3).normalized(), dados.dano)
	if _pente[0] <= 0 and _reserva[0] > 0:
		_recarga[0] = dados.recarga
		_som_recarga(0, dados)

## [bocas, direcoes] dos dois bicos neste instante.
func _bicos(dados: Dictionary, alvo: Node3D) -> Array:
	var bocas := []
	var direcoes := []
	for i in 2:
		var boca: Vector3 = _torre.global_transform * dados.bocas[i]
		var d: Vector3 = -_torre.global_basis.z
		if mira and mira.ativa:
			d = direcao_manual(boca)
		elif alvo: # a torre ainda pode estar girando: so a altura e corrigida
			var ate: Vector3 = alvo.centro() - boca
			d = (Vector3(d.x, 0, d.z).normalized() * Vector2(ate.x, ate.z).length() + Vector3(0, ate.y, 0)).normalized()
		bocas.append(boca)
		direcoes.append(d)
	return [bocas, direcoes]

func _jatos(dados: Dictionary, alvo: Node3D) -> void:
	var b := _bicos(dados, alvo)
	var livres := []
	for i in 2:
		livres.append(combate.livre_ate(self, b[0][i], b[1][i]))
		_recuo[i] = 0.03 + randf() * 0.02 # treme com a pressao
	_chama.soprar(global_position, b[0], b[1], livres)

func _atirar(dados: Dictionary, alvo: Node3D) -> void:
	_cadencia = dados.intervalo
	_pente[_ativa] -= 1
	var lado := _ativa # com duas armas, cada uma dispara do seu lado
	var boca: Vector3 = _torre.global_transform * dados.bocas[lado]
	var direcao: Vector3 = (alvo.centro() - boca).normalized() if alvo else -_torre.global_basis.z
	if mira and mira.ativa:
		direcao = direcao_manual(boca)
		alvo = mira.travado # so o foguete usa
	_recuo[lado] = 0.05 if dados.arma == "metralha" else 0.22
	var tipo: String = "chumbo" if dados.arma == "espingarda" else dados.arma
	var fora: int = 1 if dados.pentes == 1 else lado * 2 - 1 # -1 esquerda, 1 direita
	combate.vfx.atirador_local = mira != null and mira.ativa
	var arma: Node3D = _armas_nos[lado] if lado < _armas_nos.size() else _torre # abaixa na recarga, e o fio vai junto
	combate.vfx.disparo(tipo, boca, direcao, self, fora, arma)
	match dados.arma:
		"missil":
			combate.som.distante("foguete_tiro", boca)
		"espingarda":
			combate.som.distante("escopeta", boca)
		_:
			combate.som.rajada(self, boca)
	match dados.arma:
		"espingarda": # 8 bagos espalhados
			for i in 8:
				var espalha := Vector3(randf_range(-1, 1), randf_range(-0.6, 0.6), randf_range(-1, 1)) * 0.045
				combate.disparar(self, boca, (direcao + espalha).normalized(), "chumbo", dados.tiro_vel, dados.dano, null, 0.4)
		"metralha":
			var espalha := Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * 0.02
			combate.disparar(self, boca, (direcao + espalha).normalized(), "metralha", dados.tiro_vel, dados.dano)
		_:
			combate.disparar(self, boca, direcao, dados.arma, dados.tiro_vel, dados.dano, alvo)
	if dados.get("alterna", false):
		# um tiro de cada lado; so recarrega quando os dois esvaziam, e os dois juntos
		var outra := 1 - lado
		if _pente[outra] > 0:
			_ativa = outra
		elif _pente[lado] <= 0:
			_ativa = 0
			for i in _pente.size():
				if _reserva[i] > 0:
					_recarga[i] = dados.recarga
					combate.vfx.fumegar(self, tipo, i * 2 - 1, dados.recarga)
			if reserva_total() > 0:
				_som_recarga(0, dados)
	elif _pente[_ativa] <= 0 and _reserva[_ativa] > 0:
		_recarga[_ativa] = dados.recarga
		if tipo == "chumbo":
			combate.vfx.fumegar(self, tipo, fora, dados.recarga)
		_som_recarga(lado, dados)

## Para onde sai o tiro manual: vai ao ponto mirado, mas so se a torre ja chegou la.
func direcao_manual(boca: Vector3) -> Vector3:
	var d: Vector3 = mira.destino() - boca
	var cano := -_torre.global_basis.z
	var plano_cano := Vector3(cano.x, 0, cano.z).normalized()
	var plano := Vector3(d.x, 0, d.z)
	if plano_cano.angle_to(plano) < deg_to_rad(12.0):
		return d.normalized()
	return (plano_cano * plano.length() + Vector3(0, d.y, 0)).normalized()

## Ponto onde os canos estao apontando agora, a mesma distancia da mira.
func ponto_dos_canos() -> Vector3:
	var boca: Vector3 = _torre.global_transform * Vector3(0, MODELOS[modelo].bocas[0].y, MODELOS[modelo].bocas[0].z)
	return boca + direcao_manual(boca) * boca.distance_to(mira.destino())

func _som_recarga(lado: int, dados: Dictionary) -> void:
	while _sons_recarga.size() <= lado:
		var v := AudioStreamPlayer3D.new()
		add_child(v)
		_sons_recarga.append(v)
	var s := _sons_recarga[lado]
	combate.som.ajustar(s, _nome_recarga[dados.arma])
	s.pitch_scale = 1.0 # o tempo tem de bater com a recarga
	s.position = Vector3(dados.bocas[lado].x, 1.5, 0)
	s.play()

func _calar_recargas() -> void:
	for s in _sons_recarga:
		s.stop()

## Recuo a cada tiro, arma abaixada enquanto recarrega e canos girando.
func _animar_armas(delta: float) -> void:
	for i in _armas_nos.size():
		var k := mini(i, _recarga.size() - 1)
		_recuo[i] = move_toward(_recuo[i], 0.0, delta * 1.4)
		_armas_nos[i].position = _repouso[i] + Vector3(0, 0, _recuo[i])
		var baixa := -0.55 if _recarga[k] > 0.0 else 0.0
		_armas_nos[i].rotation.x = lerp_angle(_armas_nos[i].rotation.x, baixa, 1.0 - exp(-10.0 * delta))
	if _canos and Input.is_action_pressed("atirar") and _pente[0] > 0:
		_canos.rotate_z(28.0 * delta)

## Plataforma de mola.
func lancar(forca: float) -> void:
	_lancamento = forca

func _physics_process(delta: float) -> void:
	var gas := Input.get_action_strength("acelerar") - Input.get_action_strength("frear")
	var giro := Input.get_axis("esquerda", "direita")
	var derrapa := Input.is_action_pressed("derrapar")
	var chao := is_on_floor()
	var frente := -global_transform.basis.z
	var dados: Dictionary = MODELOS[modelo]
	if morto:
		renasce -= delta
		velocity = Vector3.ZERO
		velocidade = 0.0
		usando_nitro = false
		if renasce <= 0.0:
			_renascer()
		return
	usando_nitro = Input.is_action_pressed("nitro") and nitro > 0.0 and chao
	if usando_nitro:
		nitro = maxf(nitro - 30.0 * delta, 0.0)

	var piso: Vector2 = arena.terreno_em(global_position)
	turbo = maxf(turbo - delta, 0.0)

	if chao:
		var alvo := gas * (VEL_MAX if gas >= 0.0 else VEL_RE)
		alvo *= piso.x * dados.vel
		var taxa := ACELERACAO if absf(gas) > 0.0 else 9.0
		if turbo > 0.0:
			alvo = 42.0 * dados.vel
			taxa = 60.0
		if usando_nitro:
			alvo = 44.0 * dados.vel
			taxa = 45.0
		if _rodando > 0.0: # sem tracao: so perde embalo
			alvo = 0.0
			taxa = 9.0
		velocidade = move_toward(velocidade, alvo, taxa * dados.acel * delta)
	var fator := clampf(velocidade / 7.0, -1.0, 1.0)
	if dados.esteira and velocidade > -2.0:
		fator = 1.0 # tanque gira no proprio eixo, mesmo parado
	var rotacao: float = -giro * (2.9 if derrapa else 2.1) * dados.giro * fator
	if _rodando > 0.0:
		_rodando -= delta
		_rodopio *= exp(-1.1 * delta)
		rotacao = rotacao * 0.2 + _rodopio
		if _rodando <= 0.0: # os pneus agarram: segue no rumo em que ficou apontado
			_poeira.emitting = false
			velocidade = velocity.dot(-global_transform.basis.z)
	rotate_y(rotacao * delta)

	var aderencia := (minf(2.0, piso.y) if derrapa else piso.y) if chao else 0.6
	if _rodando > 0.0:
		aderencia = 0.5
	var plano := Vector3(velocity.x, 0, velocity.z).lerp(frente * velocidade, 1.0 - exp(-aderencia * delta))
	velocity.x = plano.x
	velocity.z = plano.z
	velocity.y -= GRAVIDADE * delta
	if _lancamento > 0.0:
		velocity.y = _lancamento
		_lancamento = 0.0
		floor_snap_length = 0.0
		_no_chao = false
	elif velocity.y <= 0.0:
		floor_snap_length = 0.45
	var impacto := absf(velocidade)
	move_and_slide()
	arena.interagir(self)
	for i in get_slide_collision_count():
		var quem := get_slide_collision(i).get_collider()
		if combate.inimigos.has(quem):
			combate.batida(quem, impacto, get_slide_collision(i).get_normal(), get_slide_collision(i).get_position())
	_armas(delta)

	if is_on_wall():
		velocidade = move_toward(velocidade, get_real_velocity().dot(frente), 60.0 * delta)
	# mantem o embalo vertical ao sair de uma rampa
	if _no_chao and not is_on_floor() and _subida > 2.0:
		velocity.y = _subida
	_no_chao = is_on_floor()
	_subida = get_real_velocity().y if _no_chao else 0.0

	var cima := get_floor_normal() if is_on_floor() else Vector3.UP
	var lado := frente.cross(cima).normalized()
	var alvo_base := Basis(lado, cima, lado.cross(cima))
	_visual.global_basis = _visual.global_basis.orthonormalized().slerp(alvo_base.orthonormalized(), 1.0 - exp(-10.0 * delta))
	for chama in _chamas:
		chama.visible = acelerado()
		chama.scale = Vector3(1.0, randf_range(0.75, 1.35), 1.0)
	_giro_roda = fposmod(_giro_roda - velocidade * delta / float(MODELOS[modelo].raio_roda), TAU)
	_esterco = lerpf(_esterco, -giro * 0.45, 1.0 - exp(-10.0 * delta))
	for i in _rodas.size():
		# as duas primeiras sao as dianteiras: tambem viram
		_rodas[i].rotation = Vector3(_giro_roda, _esterco if i < 2 and not dados.esteira else 0.0, 0.0)
	for n in _elos.size():
		# ao virar, uma esteira corre mais que a outra
		var v := velocidade + rotacao * BITOLA * (-1.0 if n == 0 else 1.0)
		if absf(v) > 0.05:
			_andado[n] = fposmod(_andado[n] - v * delta, _comprimento)
			_posicionar_elos(n)

	if Input.is_action_just_pressed("trocar"):
		trocar_modelo()

	if Input.is_action_just_pressed("reiniciar") or global_position.y < -20.0:
		global_transform = partida
		velocity = Vector3.ZERO
		velocidade = 0.0
		turbo = 0.0
