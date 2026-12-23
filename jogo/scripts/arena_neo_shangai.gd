@tool
## Arena 2, "Neo Shangai". PROVISORIA: ruas molhadas, quarteiroes de caixa e um viaduto seco, so para o fluxo de varias
## arenas e de dois niveis rodar de ponta a ponta. O mapa de verdade (blockout) substitui as pecas daqui.
extends "res://scripts/arena_base.gd"

const RAIO := 430.0
const QUADRA := 86.0 # m de uma esquina a outra
const PREDIO := 56.0
const VIADUTO_Y := 7.0
const VIADUTO := 180.0 # meio comprimento, ao longo do eixo X
const VIADUTO_L := 10.0 # meia largura
const RAMPA := 70.0 # comprimento de cada rampa de acesso
const PRACA := 32.0 # meio lado da praca suspensa, no centro
const NEON := [Color("ff2fa0"), Color("22e0ff"), Color("9b5cff"), Color("ffb02e")]

func _ready() -> void:
	_rng.seed = 2077
	_ambiente()
	_rua()
	_paredao()
	_predios()
	_viaduto()
	for g in [45.0, 135.0, 225.0, 315.0]:
		var p := Vector2.from_angle(deg_to_rad(g)) * 350.0
		turbo(p, deg_to_rad(g + 90.0))
	turbo(Vector2(VIADUTO + RAMPA + 14.0, 0), PI) # embalo para subir
	turbo(Vector2(-VIADUTO - RAMPA - 14.0, 0), 0.0)
	turbo(Vector2(0, 0), 0.0, VIADUTO_Y)
	salto(Vector2(0, 250), 0.0)
	salto(Vector2(0, -250), 180.0)
	for i in 10:
		var p := Vector2.from_angle(TAU * (i + 0.5) / 10.0) * 320.0
		quebravel(p, i % 2 == 0)
	quebravel(Vector2(90, 5), true, VIADUTO_Y)
	quebravel(Vector2(-90, -5), false, VIADUTO_Y)
	_bases()
	_esferas()
	_juntar_malhas(self, 75.0)
	_limitar_visao(self)

# ---------------------------------------------------------------- contrato

func raio() -> float:
	return RAIO

func partidas() -> Array:
	var l := []
	for i in 10:
		l.append(Vector2.from_angle(TAU * i / 10.0 + 0.16) * 370.0)
	return l

func raios_de_ronda() -> Array:
	return [350.0, 350.0, 172.0, 60.0]

func mesmo_nivel(a: float, b: float) -> bool:
	return absf(a - b) < 3.0

## Altura do piso do viaduto neste ponto, ou -INF onde ele nao passa.
static func piso_alto(p: Vector2) -> float:
	if maxf(absf(p.x), absf(p.y)) <= PRACA:
		return VIADUTO_Y
	if absf(p.y) > VIADUTO_L or absf(p.x) > VIADUTO + RAMPA:
		return -INF
	return VIADUTO_Y * clampf((VIADUTO + RAMPA - absf(p.x)) / RAMPA, 0.0, 1.0)

func _no_viaduto(pos: Vector3) -> bool:
	return pos.y > piso_alto(Vector2(pos.x, pos.z)) - 0.6

func terreno_em(pos: Vector3) -> Vector2:
	return Vector2(1.15, 11.0) if _no_viaduto(pos) and piso_alto(Vector2(pos.x, pos.z)) > -1.0 else Superficies.PISO_MOLHADO

func superficie(pos: Vector3, normal: Vector3) -> StringName:
	if normal.y < 0.75:
		return &"rocha"
	return &"asfalto" if piso_alto(Vector2(pos.x, pos.z)) > -1.0 and _no_viaduto(pos) else &"asfalto_molhado"

func _cor_mapa(p: Vector2) -> Color:
	if piso_alto(p) > -1.0:
		return Color("c9ced8")
	for c in _quadras():
		if absf(p.x - c.x) < PREDIO * 0.5 and absf(p.y - c.y) < PREDIO * 0.5:
			return Color("2a2350")
	return Color("4a5468")

# ---------------------------------------------------------------- pecas

func _peca(tam: Vector3, pos: Vector3, mat: Material, tipo: StringName, rot := Vector3.ZERO) -> void:
	Formas.caixa(self, tam, mat, pos, rot)
	Formas.corpo(self, Formas.forma_caixa(tam), pos, rot).set_meta("superficie", tipo)

func _rua() -> void:
	_peca(Vector3(RAIO * 2.2, 2.0, RAIO * 2.2), Vector3(0, -1.0, 0), Formas.mat(Color("2b3040"), 0.28), &"asfalto_molhado")

func _paredao() -> void:
	var n := 48
	var largo := TAU * RAIO / n + 2.0
	for i in n:
		var a := TAU * i / n
		var p := Vector3(cos(a), 0, sin(a)) * (RAIO + 2.0)
		_peca(Vector3(4.0, 14.0, largo), p + Vector3(0, 7.0, 0), Formas.mat(Color("3a3f55")), &"rocha", Vector3(0, -a, 0))
		if i % 2 == 0:
			Formas.caixa(self, Vector3(0.3, 0.5, largo * 0.8), Formas.mat(NEON[(i / 2) % NEON.size()], 0.5, 2.2), p + Vector3(0, 5.0, 0) - p.normalized() * 2.2, Vector3(0, -a, 0))

static func _quadras() -> Array[Vector2]:
	var l: Array[Vector2] = []
	for i in range(-4, 4):
		for j in range(-4, 4):
			var c := Vector2(i + 0.5, j + 0.5) * QUADRA
			if c.length() > 75.0 and c.length() < 265.0:
				l.append(c)
	return l

func _predios() -> void:
	for c in _quadras():
		var alto := _rng.randf_range(16.0, 58.0)
		_peca(Vector3(PREDIO, alto, PREDIO), Vector3(c.x, alto * 0.5, c.y), Formas.mat([Color("4b4f6b"), Color("565074"), Color("3f4a66")][_rng.randi() % 3]), &"rocha")
		var neon := Formas.mat(NEON[_rng.randi() % NEON.size()], 0.5, 2.2)
		for y in [4.5, minf(alto - 2.0, 12.0)]:
			Formas.caixa(self, Vector3(PREDIO + 0.5, 0.45, PREDIO + 0.5), neon, Vector3(c.x, y, c.y))

func _viaduto() -> void:
	var piso := Formas.mat(Color("6f7688"), 0.8)
	var guia := Formas.mat(Color("22e0ff"), 0.5, 1.8)
	const GROSSO := 0.8
	_peca(Vector3(PRACA * 2.0, GROSSO, PRACA * 2.0), Vector3(0, VIADUTO_Y - GROSSO * 0.5, 0), piso, &"asfalto")
	var vao := VIADUTO - PRACA
	var subida := atan2(VIADUTO_Y, RAMPA)
	for s in [-1.0, 1.0]:
		_peca(Vector3(vao, GROSSO, VIADUTO_L * 2.0), Vector3(s * (PRACA + vao * 0.5), VIADUTO_Y - GROSSO * 0.5, 0), piso, &"asfalto")
		var rot := Vector3(0, 0, -s * subida)
		var meio := Vector3(s * (VIADUTO + RAMPA * 0.5), VIADUTO_Y * 0.5, 0) - Basis.from_euler(rot).y * GROSSO * 0.5
		_peca(Vector3(Vector2(RAMPA, VIADUTO_Y).length(), GROSSO, VIADUTO_L * 2.0), meio, piso, &"asfalto", rot)
		for z in [-1.0, 1.0]:
			_peca(Vector3(vao, 1.1, 0.5), Vector3(s * (PRACA + vao * 0.5), VIADUTO_Y + 0.55, z * (VIADUTO_L - 0.25)), guia, &"metal")
			for x in range(int(PRACA), int(VIADUTO) + 1, 37):
				_peca(Vector3(1.6, VIADUTO_Y - GROSSO, 1.6), Vector3(s * x, (VIADUTO_Y - GROSSO) * 0.5, z * 7.5), piso, &"rocha")

func _esferas() -> void:
	var cats := [Poderes.AZUL, Poderes.VERMELHO, Poderes.VERDE, Poderes.ROXO]
	var i := 0
	for anel in [[8, 340.0, 0.35], [8, 172.0, 0.0], [4, 60.0, PI * 0.25]]:
		for k in anel[0]:
			var p: Vector2 = Vector2.from_angle(TAU * k / anel[0] + anel[2]) * anel[1]
			if anel[1] == 172.0: # nas esquinas
				p = [Vector2(172, 86), Vector2(86, 172), Vector2(-86, 172), Vector2(-172, 86), Vector2(-172, -86), Vector2(-86, -172), Vector2(86, -172), Vector2(172, -86)][k]
			_balao_poder(Vector3(p.x, 2.4, p.y), Poderes.cor(cats[i % 4]), 0.9, cats[i % 4])
			i += 1
	for x in [-140.0, -60.0, 60.0, 140.0]:
		_balao_poder(Vector3(x, VIADUTO_Y + 2.4, 0), Poderes.cor(cats[i % 4]), 0.9, cats[i % 4])
		i += 1
	_balao_poder(Vector3(0, VIADUTO_Y + 3.2, 14), Poderes.cor(Poderes.DOURADO), 1.5, Poderes.DOURADO)
	Efeitos.circulo(self, Vector3(0, VIADUTO_Y, 14), 4.0, Poderes.cor(Poderes.DOURADO))

func _ambiente() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("1b1840")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("8f93d8")
	env.ambient_light_energy = 0.9
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.0
	env.fog_enabled = true
	env.fog_light_color = Color("3a2f6b")
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_depth_begin = visao() * 0.35
	env.fog_depth_end = visao()
	env.fog_depth_curve = 1.6
	env.fog_density = 1.0
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var lua := DirectionalLight3D.new()
	lua.rotation_degrees = Vector3(-52, 40, 0)
	lua.light_color = Color("b9c8ff")
	lua.light_energy = 1.1
	lua.shadow_enabled = true
	lua.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	lua.directional_shadow_max_distance = 70.0 if preload("res://scripts/mobile.gd").ativo() else 110.0
	add_child(lua)
