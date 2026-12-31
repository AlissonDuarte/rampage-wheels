## Subterraneo: camara central, quatro rampas de acesso e um corredor em laco.
## Otimizado para celular: 1 OmniLight3D principal + emissivos assados (sem ReflectionProbe nem 6 luzes).
class_name Tuneis
extends RefCounted

const FUNDO := -7.0
const TETO := -0.5
const COBERTOS := [
	[75, -99, 99, -75], # camara
	[66, -81, 75, -72], [84, -75, 93, -66], [99, -87, 105, -78], [78, -108, 87, -99], # bocas
	[66, -108, 75, -81], [75, -108, 78, -99], # laco
]
# rampas abertas: [retangulo, ponta na superficie, ponta no fundo]
const RAMPAS := [
	[[36, -81, 66, -72], Vector2(36, -76.5), Vector2(66, -76.5)],
	[[84, -66, 93, -36], Vector2(88.5, -36), Vector2(88.5, -66)],
	[[105, -87, 135, -78], Vector2(135, -82.5), Vector2(105, -82.5)],
	[[78, -135, 87, -108], Vector2(82.5, -135), Vector2(82.5, -108)],
]
const AREA := Rect2(30, -141, 111, 111)
const CAMARA := Vector2(87, -87)

static func _dentro(r: Array, p: Vector2) -> bool:
	return p.x > r[0] and p.x < r[2] and p.y > r[1] and p.y < r[3]

## Ponto do terreno que precisa ficar vazado (a boca das rampas).
static func abertura(p: Vector2) -> bool:
	for r in RAMPAS:
		if _dentro(r[0], p):
			return true
	return false

static func em(p: Vector2) -> bool:
	if abertura(p):
		return true
	for r in COBERTOS:
		if _dentro(r, p):
			return true
	return false

static func _chao(p: Vector2) -> float:
	for r in RAMPAS:
		if _dentro(r[0], p):
			var eixo: Vector2 = r[2] - r[1]
			return FUNDO * clampf((p - r[1]).dot(eixo) / eixo.length_squared(), 0.0, 1.0)
	return FUNDO

static func construir(a: Node3D) -> void:
	var raiz := Node3D.new()
	a.add_child(raiz)
	# Tons quentes de concreto/arenito com leve luz propria para leitura clara sem ReflectionProbe
	var concreto := Formas.mat(Color("948374"), 0.90)
	var parede := Formas.mat(Color("7d6658"), 0.92, 0.07)
	var piso := Formas.mat(Color("665d58"), 0.88, 0.06)
	var amarelo := Formas.mat(Color("f2b82e"), 0.68)
	var ardosia := Formas.mat(Color("3c3f48"), 0.78)
	for r in COBERTOS:
		var meio := Vector2(r[0] + r[2], r[1] + r[3]) * 0.5
		var tam := Vector2(r[2] - r[0], r[3] - r[1])
		_bloco(raiz, Vector3(tam.x, 1.0, tam.y), piso, Vector3(meio.x, FUNDO - 0.5, meio.y))
		_bloco(raiz, Vector3(tam.x, 0.45, tam.y), concreto, Vector3(meio.x, TETO + 0.225, meio.y))
	for r in RAMPAS:
		var cima := Vector3(r[1].x, 0.0, r[1].y)
		var baixo := Vector3(r[2].x, FUNDO, r[2].y)
		var larg: float = minf(r[0][2] - r[0][0], r[0][3] - r[0][1])
		var base := Basis.looking_at(baixo - cima, Vector3.UP)
		var pos := (cima + baixo) * 0.5 - base.y * 0.5
		_bloco(raiz, Vector3(larg, 1.0, cima.distance_to(baixo) + 0.3), piso, pos, base)
		# marcos sinalizados na entrada
		var lado := Vector3(-(r[2] - r[1]).normalized().y, 0, (r[2] - r[1]).normalized().x)
		for s in [-1.0, 1.0]:
			var p: Vector3 = cima + lado * s * (larg * 0.5 + 0.6)
			for k in 6:
				_bloco(raiz, Vector3(0.7, 0.6, 0.7), amarelo if k % 2 == 0 else ardosia, p + Vector3(0, 0.3 + k * 0.6, 0))
			Formas.esfera(raiz, 0.35, Formas.mat(Color("ff9234"), 0.4, 2.6), p + Vector3(0, 4.0, 0))
	# paredes: em cada lado de celula que nao tem vizinha escavada
	var feitas := {}
	for r in COBERTOS + [RAMPAS[0][0], RAMPAS[1][0], RAMPAS[2][0], RAMPAS[3][0]]:
		for x in range(r[0], r[2], 3):
			for z in range(r[1], r[3], 3):
				var c := Vector2(x + 1.5, z + 1.5)
				if feitas.has(c):
					continue
				feitas[c] = true
				var aberta := abertura(c)
				for d in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
					var viz: Vector2 = c + d * 3.0
					var borda: Vector2 = c + d * 1.5
					var tam := Vector3(0.8, 0.0, 3.0) if d.x != 0.0 else Vector3(3.0, 0.0, 0.8)
					var centro: Vector2 = borda + d * 0.4
					if em(viz):
						if aberta and not abertura(viz):
							_bloco(raiz, Vector3(tam.x, 0.8, tam.z), concreto, Vector3(centro.x, 0.4, centro.y))
						continue
					var chao := _chao(c - d * 1.4)
					if aberta and _chao(borda - d * 0.05) > -0.2:
						continue
					var topo := 0.8 if aberta else TETO
					var base_y := minf(chao, _chao(c + d * 1.4)) - 1.6
					tam.y = topo - base_y
					_bloco(raiz, tam, parede, Vector3(centro.x, (topo + base_y) * 0.5, centro.y))
	_recheio(a, raiz)
	a._juntar_malhas(raiz, 24.0)

static func _bloco(pai: Node3D, tam: Vector3, material: Material, pos: Vector3, base := Basis.IDENTITY) -> void:
	var mi := Formas.caixa(pai, tam, material, pos)
	mi.basis = base
	Formas.corpo(pai, Formas.forma_caixa(tam), pos).basis = base

## Colunas, caixotes e 1 luz central principal + placas emissivas no teto (otimizado p/ iPhone).
static func _recheio(a: Node3D, raiz: Node3D) -> void:
	var pilar := Formas.mat(Color("8a7c70"), 0.88, 0.06)
	var faixa := Formas.mat(Color("f2b82e"), 0.65, 0.15)
	for d in [Vector2(-5.5, -5.5), Vector2(5.5, -5.5), Vector2(-5.5, 5.5), Vector2(5.5, 5.5)]:
		var p: Vector2 = CAMARA + d
		_bloco(raiz, Vector3(1.8, 6.6, 1.8), pilar, Vector3(p.x, FUNDO + 3.3, p.y))
		Formas.caixa(raiz, Vector3(1.9, 0.5, 1.9), faixa, Vector3(p.x, FUNDO + 1.2, p.y))
	var caixote := Formas.mat(Color("b8804a"), 0.86, 0.05)
	for d in [Vector2(-10.5, -10.5), Vector2(10.5, 10.5), Vector2(10.5, -10.5), Vector2(-16.5, -18), Vector2(-19.5, -2)]:
		var p: Vector2 = CAMARA + d
		_bloco(raiz, Vector3(1.9, 1.9, 1.9), caixote, Vector3(p.x, FUNDO + 0.95, p.y))
		_bloco(raiz, Vector3(1.4, 1.4, 1.4), caixote, Vector3(p.x, FUNDO + 2.6, p.y))

	# 1 unica OmniLight3D quente na camara central (substitui 6 luzes + ReflectionProbe)
	var luz := OmniLight3D.new()
	luz.position = Vector3(CAMARA.x, TETO - 1.1, CAMARA.y)
	luz.light_color = Color("ffb26e")
	luz.light_energy = 2.8
	luz.omni_range = 34.0
	luz.shadow_enabled = false
	luz.distance_fade_enabled = true
	luz.distance_fade_begin = 68.0
	raiz.add_child(luz)

	# Luminarias emissivas nos corredores (custo 0 de iluminacao dinamica)
	var luminarias := [
		[CAMARA, Color("ff784e")],
		[Vector2(70.5, -76.5), Color("ffc272")],
		[Vector2(88.5, -70.5), Color("ffc272")],
		[Vector2(102, -82.5), Color("ffc272")],
		[Vector2(82.5, -103.5), Color("ffc272")],
		[Vector2(70.5, -94.5), Color("58ccff")],
	]
	for l in luminarias:
		Formas.caixa(raiz, Vector3(1.4, 0.20, 1.4), Formas.mat(l[1], 0.4, 2.4), Vector3(l[0].x, TETO - 0.1, l[0].y))
	a.marca(CAMARA, 12.0, Color("48424e"))
