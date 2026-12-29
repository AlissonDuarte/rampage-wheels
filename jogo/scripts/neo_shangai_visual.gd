## Aparencia de Neo Shangai: noite de chuva e neon. Tudo aqui e so desenho (a colisao esta em arena_neo_shangai.gd e nao
## depende deste arquivo). Nenhuma lampada de verdade: o neon e material aceso, a luz dele na rua vem de um mapa unico
## (_mapa_de_luz) e o brilho no molhado sao cartoes que so somam luz.
extends Node3D

const L := preload("res://scripts/neo_shangai_layout.gd")
const Malha := preload("res://scripts/neo_malha.gd")
const Mobile := preload("res://scripts/mobile.gd")

const CIANO := Color("19e3ff")
const ROSA := Color("ff2f9e")
const ROXO := Color("9a4dff")
const AMBAR := Color("ff9a2e")
const LARANJA := Color("ff6a1f")
const VERMELHO := Color("ff2a2f")
const AMARELO := Color("ffd23a")
const VERDE := Color("3dff9a")
const CORES_VERTICAL := [ROSA, CIANO, AMARELO, VERMELHO, VERDE, LARANJA, ROXO, CIANO]
const CORES_FAIXA := [AMARELO, ROSA, LARANJA, ROSA]
const CORES_ICONE := [LARANJA, CIANO, ROSA, AMARELO]
const LADO_LUZ := 512
const NEBLINA := Color("23244c")
# tipos do shader neo_estrutura
const LISO := 0.0
const ONDULADA := 1.0
const ASFALTO := 2.0
const PERIGO := 3.0
const GRADE := 4.0
const PAINEL := 5.0

## Cor da luz do ambiente em cada bairro: [cor, forca].
const AMBIENTE := {
	"centro": [Color("5f6fb8"), 1.15],
	"torre": [Color("5a80b8"), 1.15],
	"industrial": [Color("8a7a78"), 1.05],
	"mercado": [Color("b08a80"), 1.1],
	"periferia": [Color("5c68a0"), 1.1],
}

var arena: Node3D
var _m := Malha.new()
var _rng := RandomNumberGenerator.new()
var _luzes: Array = [] # [x, z, raio, cor ja multiplicada pela forca]
var _env: Environment
var _chuva: Node3D
var _mat_chuva: ShaderMaterial
var _totem: Node3D
var _som: AudioStreamPlayer
var _movel := false
var _abrigo := 0.0

func _ready() -> void:
	name = "Visual"
	_movel = Mobile.ativo()
	_rng.seed = 88
	_ambiente()
	_predios()
	_cidade_de_fundo()
	_conteineres_e_barreiras()
	_bancas()
	_pisos()
	_viaduto()
	_rampas()
	_guarda_corpos()
	_coberturas()
	_praca()
	_mercado()
	_industrial()
	_pintura_da_rua()
	_montar()
	_hologramas()
	_cair_chuva()

# ---------------------------------------------------------------- ceu, neblina e luz

func _ambiente() -> void:
	var ceu := ShaderMaterial.new()
	ceu.shader = load("res://shaders/neo_ceu.gdshader")
	ceu.set_shader_parameter("ruido", load("res://texturas/neo_ruido.png"))
	ceu.set_shader_parameter("neblina", NEBLINA)
	var sky := Sky.new()
	sky.sky_material = ceu
	sky.radiance_size = Sky.RADIANCE_SIZE_128 if _movel else Sky.RADIANCE_SIZE_256
	sky.process_mode = Sky.PROCESS_MODE_QUALITY # ceu parado: calculado uma vez
	_env = Environment.new()
	_env.background_mode = Environment.BG_SKY
	_env.sky = sky
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env.ambient_light_color = AMBIENTE.centro[0]
	_env.ambient_light_energy = AMBIENTE.centro[1]
	_env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	_env.tonemap_mode = Environment.TONE_MAPPER_ACES
	_env.tonemap_exposure = 1.0
	_env.tonemap_white = 6.0
	_env.fog_enabled = true
	_env.fog_mode = Environment.FOG_MODE_DEPTH
	_env.fog_light_color = NEBLINA
	var v: float = arena.visao()
	_env.fog_depth_begin = v * 0.3
	_env.fog_depth_end = v
	_env.fog_depth_curve = 1.5
	_env.fog_density = 1.0
	_env.fog_sky_affect = 0.0
	if not _movel:
		_env.glow_enabled = true
		_env.glow_intensity = 0.55
		_env.glow_bloom = 0.0
		_env.glow_hdr_threshold = 0.95
		_env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	_env.adjustment_enabled = true
	_env.adjustment_saturation = 1.06
	_env.adjustment_contrast = 1.05
	var we := WorldEnvironment.new()
	we.environment = _env
	add_child(we)
	var lua := DirectionalLight3D.new()
	lua.rotation_degrees = Vector3(-58, -35, 0)
	lua.light_color = Color("a9c4ff")
	lua.light_energy = 0.75
	lua.light_specular = 0.6
	lua.shadow_enabled = true
	lua.shadow_blur = 1.6
	lua.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	lua.directional_shadow_max_distance = 45.0 if _movel else 110.0
	if _movel:
		lua.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	add_child(lua)
	var cidade := DirectionalLight3D.new() # o brilho rosa da cidade, do outro lado e sem sombra
	cidade.rotation_degrees = Vector3(-24, 140, 0)
	cidade.light_color = Color("ff8fc4")
	cidade.light_energy = 0.28
	cidade.light_specular = 0.0 # senao vira uma bola branca no molhado
	add_child(cidade)

static func zona(p: Vector3) -> String:
	if absf(p.x) < 140.0 and absf(p.z) < 165.0:
		return "centro"
	if p.x > 140.0 and p.x < 280.0 and absf(p.z) < 145.0:
		return "torre"
	if p.x < -135.0 and p.z < 165.0 and p.x > -400.0 and p.z > -260.0:
		return "industrial"
	if p.z > 165.0 and p.z < 275.0 and absf(p.x) < 172.0:
		return "mercado"
	return "periferia"

func _process(dt: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var p := cam.global_position
	var a: Array = AMBIENTE[zona(p)]
	var k := 1.0 - exp(-dt * 1.2)
	_env.ambient_light_color = _env.ambient_light_color.lerp(a[0], k)
	_env.ambient_light_energy = lerpf(_env.ambient_light_energy, a[1], k)
	_abrigo = lerpf(_abrigo, arena.abrigo(p), 1.0 - exp(-dt * 5.0))
	_chuva.global_position = p
	_chuva.visible = _abrigo < 0.97
	_mat_chuva.set_shader_parameter("forca", (1.0 - _abrigo) * (0.3 if _movel else 0.36))
	if _totem:
		_totem.rotation.y += dt * 0.5

# ---------------------------------------------------------------- pecas de luz

func _luz(x: float, z: float, raio: float, cor: Color, forca: float) -> void:
	if cor == VERMELHO: # vermelho puro tinge tudo
		cor = LARANJA
		forca *= 0.7
	var l := cor.srgb_to_linear()
	_luzes.append([x, z, raio, Color(l.r * forca, l.g * forca, l.b * forca)])

## Tubo de neon de a ate b; so clareia a rua quando "raio" > 0.
func _tubo(a: Vector3, b: Vector3, cor: Color, esp := 0.14, forca := 1.5, raio := 0.0, falha := 0.0) -> void:
	_m.barra(&"neon", a, b, esp, esp, cor, Vector2(forca, falha))
	if raio > 0.0:
		var n := maxi(1, roundi(a.distance_to(b) / (raio * 0.9)))
		for i in n:
			var p := a.lerp(b, (i + 0.5) / n)
			_luz(p.x, p.z, raio, cor, 0.32 * exp(-p.y * 0.05))

## Risco de luz no chao molhado, do pe de um letreiro na direcao de quem olha.
func _reflexo(pe: Vector3, n: Vector3, meia: float, comp: float, cor: Color, forca := 0.8) -> void:
	_m.cartao(&"reflexo", Vector3(pe.x, 0.04, pe.z), n, Color(cor, forca), Vector2(meia, comp), true)

func _halo(p: Vector3, raio: float, cor: Color, forca := 0.35) -> void:
	_m.cartao(&"halo", p, Vector3.UP, Color(cor, forca), Vector2(raio, 0))

## Placa do atlas centrada em p, virada para n. px = [x, y, largura, altura] no atlas de 1024.
func _placa(p: Vector3, n: Vector3, larg: float, alt: float, px: Rect2, forca := 1.35, falha := 0.0, caixa_atras := true) -> void:
	var s := Vector3(n.z, 0, -n.x) * larg * 0.5
	var u := Vector3(0, alt * 0.5, 0)
	_m.quad(&"letreiro", p - s + u, p + s + u, p + s - u, p - s - u, n, Color.WHITE, Vector2(forca, falha), Rect2(px.position / 1024.0, px.size / 1024.0))
	if caixa_atras:
		var meio := p - n * 0.17
		_m.barra(&"estrutura", meio - s * 1.05, meio + s * 1.05, 0.3, alt * 1.05, Color("15171f"), Vector2(0.5, LISO), true)

## Nada solido nem pista passa na frente ou logo embaixo deste ponto.
func _livre(p: Vector3, pe: float) -> bool:
	for b in L.BLOCOS:
		if p.x > b.x[0] - 0.1 and p.x < b.x[1] + 0.1 and p.z > b.z[0] - 0.1 and p.z < b.z[1] + 0.1 and b.y0 + b.h > pe - 1.0:
			return false
	var q := Vector2(p.x, p.z)
	for i in arena._celas.get(arena._cela(q), []):
		var c: Dictionary = arena._pecas[i]
		if arena._dentro(c, q) > -2.0 and arena._topo(c, q) > pe - 5.5:
			return false
	return true

# ---------------------------------------------------------------- predios

func _predios() -> void:
	for b in L.BLOCOS:
		if b.tipo == "predio":
			_predio(b)
		elif b.tipo == "parede":
			_m.caixa(&"estrutura", Vector3(b.x[0], b.y0, b.z[0]), Vector3(b.x[1], b.y0 + b.h, b.z[1]), Color("6b4a38"), Vector2(0.55, ONDULADA))

func _predio(b: Dictionary) -> void:
	var c := Vector3((b.x[0] + b.x[1]) * 0.5, 0, (b.z[0] + b.z[1]) * 0.5)
	var z := zona(c)
	if c.z > 160 and c.z < 270 and absf(c.x) < 260 and c.x > -180:
		z = "mercado"
	elif c.x < -180:
		z = "industrial"
	var torre: bool = b.id == "TORRE"
	var estilo: float = {"centro": 0.0, "torre": 1.0, "industrial": 2.0, "mercado": 3.0, "periferia": 0.0}[z]
	if b.id in ["C-NE", "T-N", "P-L1", "P-L2", "N-O"]:
		estilo = 1.0
	var cores: Array = {
		"centro": [Color("3a4258"), Color("463a52"), Color("34485a")],
		"torre": [Color("26344c")],
		"industrial": [Color("5a4a40"), Color("4c4a48"), Color("63493a")],
		"mercado": [Color("5c4638"), Color("6a3f38"), Color("4c4440")],
		"periferia": [Color("353b50"), Color("403a4c"), Color("30404c")],
	}[z]
	var cor: Color = cores[_rng.randi() % cores.size()]
	if torre:
		cor = Color("1c2a42")
	var acesas := 0.5 if torre else (0.3 if estilo == 2.0 else _rng.randf_range(0.28, 0.42))
	var lo := Vector3(b.x[0], b.y0, b.z[0])
	var hi := Vector3(b.x[1], b.y0 + b.h, b.z[1])
	_m.caixa(&"fachada", lo, hi, cor, Vector2(acesas, estilo), "xXzZ")
	_m.caixa(&"estrutura", lo, hi, Color("1a1d26"), Vector2(0.4, LISO), "Y")
	_coroa(b, z, torre)
	if torre:
		_torre(lo, hi)
		return
	for lado in 4:
		_letreiros_da_parede(b, lado, z)

## Beiral, fio de neon no alto e a tralha dos telhados: casas de maquinas, caixas d'agua, antenas.
func _coroa(b: Dictionary, z: String, torre: bool) -> void:
	var y: float = b.y0 + b.h
	var cor_fio: Color = _sorteia({"centro": [CIANO, ROSA], "torre": [CIANO], "industrial": [AMBAR], "mercado": [LARANJA, VERMELHO], "periferia": [ROXO, CIANO, ROSA]}[z])
	var q := [Vector3(b.x[0], y, b.z[0]), Vector3(b.x[1], y, b.z[0]), Vector3(b.x[1], y, b.z[1]), Vector3(b.x[0], y, b.z[1])]
	for i in 4:
		_m.barra(&"estrutura", q[i] + Vector3(0, 0.3, 0), q[(i + 1) % 4] + Vector3(0, 0.3, 0), 0.7, 1.0, Color("232733"), Vector2(0.5, LISO))
		if torre or _rng.randf() < 0.75:
			_tubo(q[i] + Vector3(0, 0.95, 0), q[(i + 1) % 4] + Vector3(0, 0.95, 0), cor_fio, 0.22, 1.3)
	if torre:
		return
	var larg: float = b.x[1] - b.x[0]
	var fundo: float = b.z[1] - b.z[0]
	for i in maxi(2, int(larg * fundo / 900.0)):
		var t := Vector3(_rng.randf_range(4, 9), _rng.randf_range(2.5, 6), _rng.randf_range(4, 9))
		var p := Vector3(b.x[0] + _rng.randf_range(3, larg - 12), y, b.z[0] + _rng.randf_range(3, maxf(4.0, fundo - 12)))
		_m.caixa(&"estrutura", p, p + t, Color("2b2f3c") if z != "industrial" else Color("5a3a28"), Vector2(0.6, ONDULADA))
		if _rng.randf() < 0.5:
			var a := p + Vector3(t.x * 0.5, t.y, t.z * 0.5)
			var h := _rng.randf_range(5, 11)
			_m.barra(&"estrutura", a, a + Vector3(0, h, 0), 0.18, 0.18, Color("3a3f4c"), Vector2(0.5, LISO))
			_m.caixa(&"neon", a + Vector3(-0.2, h, -0.2), a + Vector3(0.2, h + 0.4, 0.2), VERMELHO, Vector2(1.6, 0))

func _sorteia(l: Array) -> Variant:
	return l[_rng.randi() % l.size()]

## Letreiros numa das paredes: os do alto grandes, os de baixo na altura das marquises, sempre acima de 5,5 m.
func _letreiros_da_parede(b: Dictionary, lado: int, z: String) -> void:
	var n: Vector3 = [Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK][lado]
	var em_x := lado >= 2 # a parede corre ao longo de x
	var ini: float = b.x[0] if em_x else b.z[0]
	var fim: float = b.x[1] if em_x else b.z[1]
	var plano: float = [b.x[0], b.x[1], b.z[0], b.z[1]][lado]
	var topo: float = b.y0 + b.h
	var passo: Vector2 = {"centro": Vector2(11, 18), "torre": Vector2(16, 26), "industrial": Vector2(26, 40), "mercado": Vector2(7, 12), "periferia": Vector2(20, 34)}[z]
	var u := ini + _rng.randf_range(4, 9)
	while u < fim - 4.0:
		var p := Vector3(u, 0, plano) if em_x else Vector3(plano, 0, u)
		u += _rng.randf_range(passo.x, passo.y)
		var tipo := _rng.randf()
		var falha := _rng.randf_range(0.1, 1.0) if _rng.randf() < 0.18 else 0.0
		if tipo < 0.42: # vertical, colado na parede
			var alt := minf(_rng.randf_range(8.0, 13.0), topo - 7.5)
			if alt < 5.0 or not _livre(p + n * 1.5, 6.2):
				continue
			var i := _da_zona(z, 8)
			_placa(p + n * 0.4 + Vector3(0, 6.3 + alt * 0.5, 0), n, alt * 0.25, alt, Rect2(i * 128, 0, 128, 512), 1.4, falha)
			_acender(p, n, CORES_VERTICAL[i], alt * 0.22, 11.0)
		elif tipo < 0.68: # lamina de dois lados, saindo da parede
			var alt := minf(_rng.randf_range(4.0, 6.5), topo - 7.0)
			if alt < 3.0 or not _livre(p + n * 1.8, 5.8):
				continue
			var i := _da_zona(z, 8)
			var s := Vector3(n.z, 0, -n.x)
			var c := p + n * (0.15 + alt * 0.125) + Vector3(0, 5.8 + alt * 0.5, 0)
			for k: float in [-1.0, 1.0]:
				_placa(c + s * 0.12 * k, s * k, alt * 0.25, alt, Rect2(i * 128, 0, 128, 512), 1.4, falha, false)
			_acender(p, n, CORES_VERTICAL[i], 1.0, 8.0)
		elif tipo < 0.86: # icone redondo da loja
			if topo < 11.0 or not _livre(p + n * 1.5, 6.0):
				continue
			var i := _rng.randi() % 4
			_placa(p + n * 0.4 + Vector3(0, 8.2, 0), n, 3.8, 3.8, Rect2(i * 256, 512, 256, 256), 1.3, falha)
			_acender(p, n, CORES_ICONE[i], 1.6, 9.0)
		else: # faixa larga
			if topo < 12.0 or u - passo.x > fim - 6.0 or not _livre(p + n * 1.5, 6.0):
				continue
			var i := (0 if z == "mercado" else _rng.randi() % 2)
			_placa(p + n * 0.4 + Vector3(0, 8.4, 0), n, 7.6, 3.8, Rect2(512 + i * 256, 768, 256, 128), 1.25, falha)
			_acender(p, n, CORES_FAIXA[i], 3.0, 11.0)

## Mercado e industria so usam letreiros quentes.
func _da_zona(z: String, _n: int) -> int:
	if z == "mercado":
		return _sorteia([2, 3, 5, 2, 5, 0])
	if z == "industrial":
		return _sorteia([2, 5, 2, 7])
	return _rng.randi() % 8

func _acender(p: Vector3, n: Vector3, cor: Color, meia: float, raio: float) -> void:
	var q := p + n * 3.5
	_luz(q.x, q.z, raio, cor, 0.5)
	_reflexo(p + n * 0.6, n, meia, 17.0, cor)

func _torre(lo: Vector3, hi: Vector3) -> void:
	for c: Vector2 in [Vector2(lo.x, lo.z), Vector2(hi.x, lo.z), Vector2(lo.x, hi.z), Vector2(hi.x, hi.z)]:
		_tubo(Vector3(c.x, 9.5, c.y), Vector3(c.x, hi.y, c.y), CIANO, 0.4, 1.7)
		_luz(c.x, c.y, 22.0, CIANO, 0.45)
	for y: float in [14.0, 38.0, 62.0, 86.0]:
		var q := [Vector3(lo.x, y, lo.z), Vector3(hi.x, y, lo.z), Vector3(hi.x, y, hi.z), Vector3(lo.x, y, hi.z)]
		for i in 4:
			_tubo(q[i], q[(i + 1) % 4], ROSA if y < 20.0 else CIANO, 0.25, 1.4)
	var meio := (lo + hi) * 0.5
	for n: Vector3 in [Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]:
		var p := meio + n * 23.3
		_placa(Vector3(p.x, 27, p.z), n, 15, 15, Rect2(0, 768, 256, 256), 1.5, 0.0, false)
		_placa(Vector3(p.x, 50, p.z), n, 34, 17, Rect2(512 if absf(n.x) > 0.5 else 768, 768 if absf(n.x) > 0.5 else 896, 256, 128), 1.1)
		_acender(Vector3(p.x, 0, p.z), n, ROSA, 6.0, 20.0)
	# antena no alto
	_m.barra(&"estrutura", Vector3(meio.x, hi.y, meio.z), Vector3(meio.x, hi.y + 26, meio.z), 1.0, 1.0, Color("2c3548"), Vector2(0.4, LISO))
	_m.caixa(&"neon", Vector3(meio.x - 0.7, hi.y + 26, meio.z - 0.7), Vector3(meio.x + 0.7, hi.y + 27.5, meio.z + 0.7), VERMELHO, Vector2(2.0, 0))

## Paredao de predios que fecha o mapa e uma segunda fileira mais alta atras dele.
func _cidade_de_fundo() -> void:
	for k in 8:
		var a := PI * 0.25 * k
		var d := Vector3(cos(a), 0, sin(a))
		var s := Vector3(-d.z, 0, d.x)
		var longe: float = L.MEIA if k % 2 == 0 else L.CHANFRO / sqrt(2.0)
		var meia := 260.5 if k % 2 == 0 else 128.0
		var u := -meia
		while u < meia:
			var larg := minf(_rng.randf_range(20, 38), meia - u)
			if meia - u - larg < 10.0:
				larg = meia - u
			var p := d * longe + s * u
			var q := p + s * larg
			var h := _rng.randf_range(24, 44)
			var cor: Color = _sorteia([Color("2c3246"), Color("383244"), Color("2a3a44"), Color("40343a")])
			var up := Vector3(0, h, 0)
			_m.quad(&"fachada", p + up, q + up, q, p, -d, cor, Vector2(_rng.randf_range(0.3, 0.5), float(_rng.randi() % 2)))
			var fundo := d * 8.0
			_m.quad(&"fachada", p + up, p + up + fundo, p + fundo, p, -s, cor, Vector2(0.3, 0))
			_m.quad(&"fachada", q + up, q + up + fundo, q + fundo, q, s, cor, Vector2(0.3, 0))
			if _rng.randf() < 0.6:
				_tubo(p + up - d * 0.1, q + up - d * 0.1, _sorteia([CIANO, ROSA, ROXO, AMBAR]), 0.25, 1.1)
			var c := (p + q) * 0.5
			var i := _rng.randi() % 8
			var alt := _rng.randf_range(8, 14)
			if _livre(c - d * 1.5, 6.2):
				_placa(c - d * 0.4 + Vector3(0, 7 + alt * 0.5, 0), -d, alt * 0.25, alt, Rect2(i * 128, 0, 128, 512), 1.3)
				_acender(c, -d, CORES_VERTICAL[i], alt * 0.2, 13.0)
			var atras := _rng.randf_range(46, 84)
			var r := d * 14.0
			_m.quad(&"fachada", p + r + s * 3 + Vector3(0, atras, 0), q + r - s * 3 + Vector3(0, atras, 0), q + r - s * 3, p + r + s * 3, -d, Color("20263a"), Vector2(0.42, float(_rng.randi() % 2)))
			u += larg

# ---------------------------------------------------------------- conteineres, barreiras e bancas

func _conteineres_e_barreiras() -> void:
	var cores := [Color("a8431f"), Color("1f6f7a"), Color("9a7a1c"), Color("2f5a96"), Color("7a2030"), Color("4d6b3a")]
	for b in L.BLOCOS:
		var lo := Vector3(b.x[0], b.y0, b.z[0])
		var hi := Vector3(b.x[1], b.y0 + b.h, b.z[1])
		if b.tipo == "conteiner":
			var y := lo.y
			while y < hi.y - 0.1:
				var a := Vector3(lo.x, y, lo.z)
				var c := Vector3(hi.x, y + 3.0, hi.z)
				_m.caixa(&"estrutura", a, c, _sorteia(cores), Vector2(0.5, ONDULADA))
				var ao_x := hi.x - lo.x > hi.z - lo.z
				for e: Vector3 in [a, c]: # quadros e travas das portas nas pontas
					for h: float in [y + 0.1, y + 2.9]:
						if ao_x:
							_m.barra(&"estrutura", Vector3(e.x, h, a.z), Vector3(e.x, h, c.z), 0.16, 0.2, Color("20242c"), Vector2(0.4, LISO), true)
						else:
							_m.barra(&"estrutura", Vector3(a.x, h, e.z), Vector3(c.x, h, e.z), 0.16, 0.2, Color("20242c"), Vector2(0.4, LISO), true)
					for t: float in [0.3, 0.45, 0.55, 0.7]:
						var o := Vector3(e.x, 0, lerpf(a.z, c.z, t)) if ao_x else Vector3(lerpf(a.x, c.x, t), 0, e.z)
						_m.barra(&"estrutura", o + Vector3(0, y + 0.2, 0), o + Vector3(0, y + 2.8, 0), 0.12, 0.12, Color("8a8f98"), Vector2(0.3, LISO))
				y += 3.0
			if b.h > 5.0 and _rng.randf() < 0.7:
				_m.caixa(&"neon", Vector3((lo.x + hi.x) * 0.5 - 0.5, hi.y, (lo.z + hi.z) * 0.5 - 0.5), Vector3((lo.x + hi.x) * 0.5 + 0.5, hi.y + 0.3, (lo.z + hi.z) * 0.5 + 0.5), AMBAR, Vector2(1.6, 0.3))
				_luz((lo.x + hi.x) * 0.5, (lo.z + hi.z) * 0.5, 15.0, AMBAR, 0.4)
		elif b.tipo == "barreira":
			_m.caixa(&"estrutura", lo, hi, Color("e8b21a"), Vector2(0.45, PERIGO))
			var ao_x := hi.x - lo.x > hi.z - lo.z
			var meio := (lo + hi) * 0.5
			var a := Vector3(lo.x, hi.y + 0.06, meio.z) if ao_x else Vector3(meio.x, hi.y + 0.06, lo.z)
			var c := Vector3(hi.x, hi.y + 0.06, meio.z) if ao_x else Vector3(meio.x, hi.y + 0.06, hi.z)
			_tubo(a, c, AMBAR, 0.12, 1.5, 8.0)
		elif b.tipo == "monumento":
			_monumento(lo, hi)

## Barracas do mercado: balcao aceso, toldo listrado e lanternas penduradas.
func _bancas() -> void:
	var toldos := [Color("c8361f"), Color("d88a1c"), Color("b52a4a"), Color("d8b23a"), Color("2f7f78")]
	for b in L.BLOCOS:
		if b.tipo != "banca":
			continue
		var x: float = b.x[0]
		while x < b.x[1] - 0.1:
			var f: float = minf(x + 5.0, b.x[1])
			var lo := Vector3(x, 0, b.z[0])
			var hi := Vector3(f, b.h, b.z[1])
			var cor: Color = _sorteia([Color("5a3a28"), Color("4a3430"), Color("3f3a34")])
			_m.caixa(&"estrutura", lo, hi, cor, Vector2(0.6, LISO))
			var toldo: Color = _sorteia(toldos)
			var luz: Color = _sorteia([AMBAR, LARANJA, AMARELO, AMBAR])
			for s: float in [-1.0, 1.0]:
				var z: float = b.z[0] if s < 0.0 else b.z[1]
				var n := Vector3(0, 0, s)
				# vitrine acesa com prateleira
				_m.quad(&"neon", Vector3(x + 0.35, 2.35, z + s * 0.03), Vector3(f - 0.35, 2.35, z + s * 0.03), Vector3(f - 0.35, 1.15, z + s * 0.03), Vector3(x + 0.35, 1.15, z + s * 0.03), n, luz.darkened(0.25), Vector2(0.62, 0))
				_m.caixa(&"estrutura", Vector3(x + 0.1, 0.95, minf(z, z + s * 0.35)), Vector3(f - 0.1, 1.1, maxf(z, z + s * 0.35)), Color("7a5636"), Vector2(0.5, LISO), "xXYyzZ")
				for i in 5: # potes e caixas no balcao
					var px := x + 0.6 + i * (f - x - 1.2) / 4.0
					var h := _rng.randf_range(0.25, 0.7)
					_m.caixa(&"estrutura", Vector3(px - 0.22, 1.1, z + s * 0.05 - 0.02), Vector3(px + 0.22, 1.1 + h, z + s * 0.3), _sorteia([Color("b03a24"), Color("3f6a3a"), Color("c0902c"), Color("6a4a7a"), Color("d8d0c0")]), Vector2(0.4, LISO))
				# toldo em tiras
				for i in 5:
					var ta := x + i * (f - x) / 5.0
					var tb := x + (i + 1) * (f - x) / 5.0
					_m.quad(&"estrutura", Vector3(ta, 3.35, z), Vector3(tb, 3.35, z), Vector3(tb, 2.75, z + s * 1.0), Vector3(ta, 2.75, z + s * 1.0), Vector3(0, 0.86, s * 0.5), toldo if i % 2 == 0 else Color("d8cfbc"), Vector2(0.55, LISO))
					_m.quad(&"estrutura", Vector3(ta, 3.33, z), Vector3(tb, 3.33, z), Vector3(tb, 2.73, z + s * 1.0), Vector3(ta, 2.73, z + s * 1.0), Vector3(0, -0.86, -s * 0.5), (toldo if i % 2 == 0 else Color("d8cfbc")).darkened(0.4), Vector2(0.7, LISO))
				_luz((x + f) * 0.5, z + s * 2.2, 7.5, luz, 0.65)
				_reflexo(Vector3((x + f) * 0.5, 0, z + s * 0.6), n, 1.6, 7.0, luz, 0.35)
			x = f

func _lanterna(p: Vector3, cor: Color, r := 0.42) -> void:
	for i in 6: # bojo de papel com dois aros escuros
		var a := TAU * i / 6.0
		var b := TAU * (i + 1) / 6.0
		var da := Vector3(cos(a), 0, sin(a))
		var db := Vector3(cos(b), 0, sin(b))
		var n := (da + db).normalized()
		_m.quad(&"neon", p + da * r * 0.6 + Vector3(0, r * 0.95, 0), p + db * r * 0.6 + Vector3(0, r * 0.95, 0), p + db * r + Vector3(0, 0, 0), p + da * r, n, cor, Vector2(1.15, -1))
		_m.quad(&"neon", p + da * r, p + db * r, p + db * r * 0.6 - Vector3(0, r * 0.95, 0), p + da * r * 0.6 - Vector3(0, r * 0.95, 0), n, cor.darkened(0.25), Vector2(1.0, -1))
	_m.caixa(&"neon", p + Vector3(-r * 0.4, r * 0.95, -r * 0.4), p + Vector3(r * 0.4, r * 1.2, r * 0.4), Color("1a1410"), Vector2(0.6, -1))
	_m.caixa(&"neon", p + Vector3(-r * 0.4, -r * 1.2, -r * 0.4), p + Vector3(r * 0.4, -r * 0.95, r * 0.4), Color("1a1410"), Vector2(0.6, -1), "xXyzZ")
	_halo(p, r * 4.0, cor, 0.3)

## Fio com lanternas de a ate b, com barriga no meio.
func _varal(a: Vector3, b: Vector3, n: int, cores: Array) -> void:
	var ant := a
	for i in range(1, n + 2):
		var t := float(i) / (n + 1)
		var p := a.lerp(b, t) - Vector3(0, sin(t * PI) * 0.35, 0)
		_m.barra(&"estrutura", ant, p, 0.05, 0.05, Color("101218"), Vector2(0.6, LISO))
		if i <= n:
			var cor: Color = _sorteia(cores)
			_lanterna(p - Vector3(0, 0.5, 0), cor, 0.36)
			_luz(p.x, p.z, 8.0, cor, 0.4)
		ant = p

func _mercado() -> void:
	var quentes := [LARANJA, AMBAR, AMBAR, LARANJA, VERMELHO]
	# ruas do mercado: varais de parede a parede, abaixo das lajes de 8 m e acima da camera (uns 5 m)
	for x: float in [-150, -138, -126, -114, -102, -90, -80]:
		_varal(Vector3(x, 7.1, 199.2), Vector3(x + 3, 7.1, 230.8), 6, quentes)
	for x: float in [132, 144]:
		_varal(Vector3(x, 7.4, 199.2), Vector3(x + 2, 7.4, 230.8), 6, quentes)
	for x: float in [-50, -38, -26, -14, 14, 26, 38, 50]:
		for z: float in [193.0, 208.0, 222.0, 236.0]:
			var cor: Color = _sorteia(quentes)
			_m.barra(&"estrutura", Vector3(x, 7.3, z), Vector3(x, 7.0, z), 0.05, 0.05, Color("101218"), Vector2(0.6, LISO))
			_lanterna(Vector3(x, 6.6, z), cor, 0.36)
			_luz(x, z, 9.0, cor, 0.36)
	for z: float in [170.0, 187.0, 246.0, 256.0]:
		for x: float in [-66.0, 66.0]:
			_varal(Vector3(x - 8, 7.2, z), Vector3(x + 8, 7.2, z + 2), 4, quentes)
	# marquises de lona nas paredes, acima da altura dos carros
	for b in L.BLOCOS:
		if not b.id.begins_with("M-O") and not b.id.begins_with("M-L"):
			continue
		for s: float in [-1.0, 1.0]:
			var z: float = b.z[0] if s < 0.0 else b.z[1]
			var x: float = b.x[0] + 1.0
			while x < b.x[1] - 5.0:
				var cor: Color = _sorteia([Color("b8321f"), Color("c87a1c"), Color("8f2440"), Color("2a6a64")])
				if _livre(Vector3(x + 2.5, 0, z + s * 1.2), 9.5):
					for i in 5:
						_m.quad(&"estrutura", Vector3(x + i, 5.3, z), Vector3(x + i + 1, 5.3, z), Vector3(x + i + 1, 4.5, z + s * 1.0), Vector3(x + i, 4.5, z + s * 1.0), Vector3(0, 0.8, s * 0.6), cor if i % 2 == 0 else Color("d0c6b2"), Vector2(0.55, LISO))
					_tubo(Vector3(x, 4.45, z + s * 1.0), Vector3(x + 5, 4.45, z + s * 1.0), _sorteia([AMBAR, LARANJA, VERMELHO]), 0.12, 1.4)
				x += _rng.randf_range(6, 11)

# ---------------------------------------------------------------- pisos elevados, viaduto e rampas

func _pisos() -> void:
	for p in L.PLACAS:
		var alto: bool = p.y > 12.0
		var asf: bool = p.piso != "metal"
		var lo := Vector3(p.x[0], p.y - p.esp, p.z[0])
		var hi := Vector3(p.x[1], p.y, p.z[1])
		_m.caixa(&"estrutura", lo, hi, Color("3a3e48") if asf else Color("6a7484"), Vector2(0.4, ASFALTO if asf else GRADE), "Y")
		_m.caixa(&"estrutura", lo, hi, Color("5a606e"), Vector2(0.5, LISO), "xXyzZ")
		var fio := ROSA if alto else CIANO
		if p.id in ["LAJE-MERC", "PASS-2", "PASS-3", "PONTE-MERC"]:
			fio = LARANJA
		elif p.id in ["PATIO-IND", "PONTE-IND", "PASS-1"]:
			fio = AMBAR
		if not p.id.begins_with("MERG"):
			var y: float = p.y - p.esp * 0.5
			var q := [Vector3(lo.x, y, lo.z), Vector3(hi.x, y, lo.z), Vector3(hi.x, y, hi.z), Vector3(lo.x, y, hi.z)]
			for i in 4:
				var fora: Vector3 = ((q[i] + q[(i + 1) % 4]) * 0.5 - (lo + hi) * 0.5)
				fora = (Vector3(signf(fora.x), 0, 0) if absf(fora.x) / (hi.x - lo.x) > absf(fora.z) / (hi.z - lo.z) else Vector3(0, 0, signf(fora.z))) * 0.08
				_tubo(q[i] + fora, q[(i + 1) % 4] + fora, fio, 0.2, 1.5)
		# vigas e luminarias por baixo
		var larg: float = p.x[1] - p.x[0]
		var fundo: float = p.z[1] - p.z[0]
		var ao_x := larg >= fundo
		var comp := maxf(larg, fundo)
		var t := 4.0
		while t < comp - 2.0:
			var a := Vector3(lo.x + t, lo.y - 0.2, lo.z + 0.3) if ao_x else Vector3(lo.x + 0.3, lo.y - 0.2, lo.z + t)
			var b := Vector3(lo.x + t, lo.y - 0.2, hi.z - 0.3) if ao_x else Vector3(hi.x - 0.3, lo.y - 0.2, lo.z + t)
			_m.barra(&"estrutura", a, b, 0.4, 0.4, Color("4a3a30") if p.y < 12.0 else Color("30343f"), Vector2(0.5, LISO))
			if p.y < 12.0 and int(t / 8.0) % 2 == 0:
				var m := minf(larg, fundo)
				for k in maxi(1, int(m / 26.0)):
					var c := a.lerp(b, (k + 0.5) / maxi(1, int(m / 26.0)))
					var v := Vector3(0.9, 0, 0) if ao_x else Vector3(0, 0, 0.9)
					var cor := Color("bfe8ff") if fio == CIANO else Color("ffcf8a")
					_m.barra(&"neon", c - v + Vector3(4 if ao_x else 0, 0.05, 0 if ao_x else 4), c + v + Vector3(4 if ao_x else 0, 0.05, 0 if ao_x else 4), 0.3, 0.12, cor, Vector2(1.1, 0))
					_luz(c.x + (4 if ao_x else 0), c.z + (0 if ao_x else 4), 13.0, cor, 0.4)
			t += 8.0

func _viaduto() -> void:
	var anel: Array = arena.anel_do_viaduto()
	var baixo := Vector3(0, -L.VIADUTO.esp, 0)
	var asf := Color("4a4f5e")
	for i in anel.size():
		var a: Array = anel[i]
		var b: Array = anel[(i + 1) % anel.size()]
		var partes := maxi(1, ceili(a[1].distance_to(b[1]) / 60.0))
		for k in partes:
			var t := float(k) / partes
			var u := float(k + 1) / partes
			var p: Vector3 = a[0].lerp(b[0], t)
			var q: Vector3 = a[1].lerp(b[1], t)
			var r: Vector3 = a[1].lerp(b[1], u)
			var s: Vector3 = a[0].lerp(b[0], u)
			var fora := (q - p).normalized()
			_m.quad(&"estrutura", p, q, r, s, Vector3.UP, asf, Vector2(0.4, ASFALTO))
			_m.quad(&"estrutura", p + baixo, q + baixo, r + baixo, s + baixo, Vector3.DOWN, Color("5c6270"), Vector2(0.6, LISO))
			_m.quad(&"estrutura", p, s, s + baixo, p + baixo, -fora, Color("4a505e"), Vector2(0.5, LISO))
			_m.quad(&"estrutura", q, r, r + baixo, q + baixo, fora, Color("4a505e"), Vector2(0.5, LISO))
			for e: Array in [[p, s, -fora, CIANO], [q, r, fora, ROSA]]:
				_tubo(e[0] + e[2] * 0.12 + baixo * 0.6, e[1] + e[2] * 0.12 + baixo * 0.6, e[3], 0.26, 1.7, 26.0)
			# faixas pintadas: bordas e o meio tracejado
			for f: float in [0.09, 0.91]:
				var x := p.lerp(q, f) + Vector3(0, 0.03, 0)
				var y := s.lerp(r, f) + Vector3(0, 0.03, 0)
				_m.quad(&"neon", x - fora * 0.09, x + fora * 0.09, y + fora * 0.09, y - fora * 0.09, Vector3.UP, CIANO if f < 0.5 else ROSA, Vector2(0.8, 0))
	for k in 184:
		var c: Vector3 = arena.Rede.ponto_do_anel(k / 184.0)
		var d: Vector3 = (arena.Rede.ponto_do_anel((k + 0.3) / 184.0) - c)
		d.y = 0
		var w := d.normalized().cross(Vector3.UP) * 0.12
		c.y = L.VIADUTO.y + 0.03
		_m.quad(&"estrutura", c - w, c + w, c + w + d, c - w + d, Vector3.UP, Color("d8d4c4"), Vector2(0.4, LISO))
	for i in L.VIADUTO.pilares.size():
		var p: Array = L.VIADUTO.pilares[i]
		var pe := Vector3(p[0], 0, p[1])
		var h: float = L.VIADUTO.y - L.VIADUTO.esp
		_m.cilindro(&"estrutura", pe, L.VIADUTO.pilares_raio, h, 10, Color("5c6270"), Vector2(0.6, LISO))
		_m.cilindro(&"estrutura", pe, L.VIADUTO.pilares_raio + 0.04, 1.6, 10, Color("e0a91c"), Vector2(0.5, PERIGO))
		var cor := CIANO if i % 2 == 0 else ROSA
		_m.cilindro(&"neon", pe + Vector3(0, 4.4, 0), L.VIADUTO.pilares_raio + 0.08, 0.25, 10, cor, Vector2(1.5, 0))
		_luz(pe.x, pe.z, 11.0, cor, 0.4)
		_reflexo(pe, Vector3.ZERO, 0.8, 10.0, cor, 0.35)
		# travessa no alto, com o braco para os dois lados
		var fora := Vector3(signf(p[0]), 0, 0) if absf(p[0]) > absf(p[1]) else Vector3(0, 0, signf(p[1]))
		if absf(absf(p[0]) - absf(p[1])) < 90.0:
			fora = Vector3(p[0] - signf(p[0]) * 190.0, 0, p[1] - signf(p[1]) * 190.0).normalized()
		_m.barra(&"estrutura", pe - fora * 6.5 + Vector3(0, h - 0.5, 0), pe + fora * 6.5 + Vector3(0, h - 0.5, 0), 1.6, 1.0, Color("4e5462"), Vector2(0.6, LISO), true)

func _rampas() -> void:
	for r in L.RAMPAS:
		var a := Vector3(r.de[0], 0, r.de[1])
		var d := (Vector3(r.ate[0], 0, r.ate[1]) - a).normalized()
		var e := Vector3(-d.z, 0, d.x)
		var n: Vector3 = e * r.largura * 0.5
		var c: Array = arena.cortes_rampa(r)
		for k in c.size() - 1:
			var u: Vector3 = a + d * c[k][0]
			var v: Vector3 = a + d * c[k + 1][0]
			var y := [Vector3.UP * c[k][1], Vector3.UP * c[k + 1][1], Vector3.UP * c[k][2], Vector3.UP * c[k + 1][2]]
			var cima: Vector3 = (v + y[1] - u - y[0]).cross(-e).normalized()
			cima = cima if cima.y > 0.0 else -cima
			_m.quad(&"estrutura", u - n + y[0], u + n + y[0], v + n + y[1], v - n + y[1], cima, Color("41454f"), Vector2(0.4, ASFALTO))
			if c[k][2] > 0.0 or c[k + 1][2] > 0.0:
				_m.quad(&"estrutura", u - n + y[2], u + n + y[2], v + n + y[3], v - n + y[3], -cima, Color("5c6270"), Vector2(0.6, LISO))
			for s: float in [-1.0, 1.0]:
				_m.quad(&"estrutura", u + n * s + y[0], v + n * s + y[1], v + n * s + y[3], u + n * s + y[2], e * s, Color("6c7282"), Vector2(0.6, PAINEL))
				var o: Vector3 = n * s * 0.97 + cima * 0.06
				if v.distance_to(u) > 0.5:
					_tubo(u + y[0] + o, v + y[1] + o, VERDE, 0.13, 1.2)
		# rodape aceso: a lateral da rampa nao some no escuro
		if r.de[2] < 1.0:
			for t: float in [-1.0, 1.0]:
				var o: Vector3 = n * t * 1.02 + Vector3(0, 0.5, 0)
				var cor := LARANJA if zona(a) == "mercado" else (AMBAR if zona(a) == "industrial" else CIANO)
				_tubo(a + d * 9.0 + o, a + d * r.comp * 0.86 + o, cor, 0.12, 1.2, 10.0)
		# setas de subida
		var s := 5.0
		while s < r.comp - 3.0:
			var p := a + d * s + Vector3(0, arena.perfil_rampa(r, s) + 0.04, 0)
			var q := a + d * (s + 1.6) + Vector3(0, arena.perfil_rampa(r, s + 1.6) + 0.04, 0)
			for t: float in [-1.0, 1.0]:
				_m.quad(&"neon", q - d * 0.0, q + d * 0.7, p + e * t * 2.2 + d * 0.7, p + e * t * 2.2, Vector3.UP, VERDE, Vector2(0.55, 0))
			s += 11.0
		_luz(r.de[0], r.de[1], 14.0, VERDE, 0.35)
	for s in L.SALTOS:
		if s.tipo == "queda": # aviso na beirada de onde se pode pular
			var c := Vector3(s.centro[0], s.y + 0.04, s.centro[1])
			var d := Vector3(s.dir[0], 0, s.dir[1])
			var e: Vector3 = Vector3(-d.z, 0, d.x) * s.vao * 0.5
			_m.quad(&"estrutura", c - e - d * 1.4, c + e - d * 1.4, c + e, c - e, Vector3.UP, Color("f0b81c"), Vector2(0.4, PERIGO))
			for k in 3:
				var p := c - d * (5.0 + k * 3.0)
				for t: float in [-1.0, 1.0]:
					_m.quad(&"neon", p + d * 1.6, p + d * 2.4, p + e.normalized() * t * 2.6 + d * 0.8, p + e.normalized() * t * 2.6, Vector3.UP, AMARELO, Vector2(0.7, 0))

func _guarda_corpos() -> void:
	for g in L.GUARDA_CORPOS:
		var a := Vector3(g[0], g[2], g[1])
		var b := Vector3(g[3], g[5], g[4])
		var no_anel: bool = g[2] > 15.9 and g[5] > 15.9
		_m.barra(&"estrutura", a + Vector3(0, 0.5, 0), b + Vector3(0, 0.5, 0), 0.24, 1.0, Color("5a6272") if no_anel else Color("6a6258"), Vector2(0.45, PAINEL), true)
		var cor := CIANO if g[2] < 12.0 else ROSA
		var meio := (a + b) * 0.5
		if no_anel:
			cor = CIANO if maxf(absf(meio.x), absf(meio.z)) < 300.0 and arena.Rede.dist_anel(Vector2(meio.x, meio.z)) < 0.0 else ROSA
		elif zona(meio) == "mercado":
			cor = LARANJA
		elif zona(meio) == "industrial":
			cor = AMBAR
		_tubo(a + Vector3(0, 1.06, 0), b + Vector3(0, 1.06, 0), cor, 0.12, 1.3)

func _coberturas() -> void:
	for c in L.COBERTURAS:
		var lo := Vector3(c.x[0], c.y, c.z[0])
		var hi := Vector3(c.x[1], c.y + 0.4, c.z[1])
		var meio := (lo + hi) * 0.5
		var z := zona(meio)
		var cor: Color = {"centro": CIANO, "torre": CIANO, "industrial": AMBAR, "mercado": LARANJA, "periferia": ROSA}[z]
		var tunel: bool = c.id.begins_with("TUNEL")
		_m.caixa(&"estrutura", lo, hi, Color("5c4234") if z == "industrial" else Color("3c4454"), Vector2(0.4, ONDULADA if z == "industrial" else LISO), "xXYyzZ")
		var q := [lo, Vector3(hi.x, lo.y, lo.z), Vector3(hi.x, lo.y, hi.z), Vector3(lo.x, lo.y, hi.z)]
		for i in 4:
			_tubo(q[i] + Vector3(0, 0.2, 0), q[(i + 1) % 4] + Vector3(0, 0.2, 0), cor, 0.22, 1.6)
		if not tunel:
			for p: Vector2 in arena.postes(c):
				_m.cilindro(&"estrutura", Vector3(p.x, 0, p.y), 0.25, c.y, 8, Color("596172"), Vector2(0.4, LISO))
				_m.cilindro(&"neon", Vector3(p.x, 2.6, p.y), 0.28, 0.18, 8, cor, Vector2(1.4, 0))
		# luminarias do teto
		var branca := Color("d8f0ff") if cor != AMBAR else Color("ffd39a")
		var ao_x := hi.x - lo.x > hi.z - lo.z
		var comp := maxf(hi.x - lo.x, hi.z - lo.z)
		var larg := minf(hi.x - lo.x, hi.z - lo.z)
		var filas := 2 if larg > 18.0 else 1
		var t := 4.0
		while t < comp - 2.0:
			for f in filas:
				var w := lerpf(-0.5, 0.5, (f + 0.5) / filas) * larg
				var p := Vector3(lo.x + t, lo.y - 0.08, meio.z + w) if ao_x else Vector3(meio.x + w, lo.y - 0.08, lo.z + t)
				var v := Vector3(1.6, 0, 0) if ao_x else Vector3(0, 0, 1.6)
				_m.barra(&"neon", p - v, p + v, 0.4, 0.14, branca, Vector2(1.3, 0.4 if _rng.randf() < 0.12 else 0.0))
				_luz(p.x, p.z, 11.0, branca, 0.5)
			t += 9.0

# ---------------------------------------------------------------- praca central e industria

func _monumento(lo: Vector3, hi: Vector3) -> void:
	_m.caixa(&"estrutura", lo, hi, Color("262c3e"), Vector2(0.25, LISO))
	for y: float in [1.2, 5.0, 11.0, 17.0, 21.6]:
		var q := [Vector3(lo.x, y, lo.z), Vector3(hi.x, y, lo.z), Vector3(hi.x, y, hi.z), Vector3(lo.x, y, hi.z)]
		for i in 4:
			_tubo(q[i], q[(i + 1) % 4], CIANO if y < 12.0 else ROSA, 0.24, 1.8)
	for n: Vector3 in [Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]:
		var i := 1 if absf(n.x) > 0.5 else 0
		_placa(n * 7.15 + Vector3(0, 13.9, 0), n, 5.2, 5.2, Rect2(0, 768, 256, 256), 1.5, 0.0, false)
		_placa(n * 7.15 + Vector3(0, 8.0, 0), n, 10.5, 5.2, Rect2(512 + i * 256, 768, 256, 128), 1.4, 0.0, false)
		_reflexo(n * 7.4, n, 5.0, 22.0, CIANO if i else ROSA, 0.6)
	_luz(0, 0, 46.0, CIANO, 0.55)
	_luz(0, 0, 26.0, ROSA, 0.4)

func _praca() -> void:
	# aneis de luz embutidos no piso
	for r: Array in [[14.0, ROSA, 0.75], [38.0, CIANO, 0.7], [62.0, CIANO, 0.6]]:
		var n := 72
		for i in n:
			if r[0] > 30.0 and i % 6 == 5:
				continue
			var a := TAU * i / n
			var b := TAU * (i + 1) / n
			var p := Vector3(cos(a), 0, sin(a))
			var q := Vector3(cos(b), 0, sin(b))
			var y := Vector3(0, 0.03, 0)
			_m.quad(&"neon", p * r[0] + y, q * r[0] + y, q * (r[0] + 0.28) + y, p * (r[0] + 0.28) + y, Vector3.UP, r[1], Vector2(r[2], 0))
	for i in 12:
		var a := TAU * i / 12.0
		_luz(cos(a) * 38.0, sin(a) * 38.0, 14.0, CIANO if i % 2 == 0 else ROSA, 0.4)
	# teloes voltados para a praca
	for t: Array in [[80, -85, 1, 0], [-80, -85, 1, 1], [-95, 85, -1, 0], [90, 85, -1, 1]]:
		var n := Vector3(0, 0, t[2])
		var p := Vector3(t[0], 24, t[1]) + n * 0.5
		var px := Rect2(768, 896, 256, 128) if t[3] == 0 else Rect2(768, 768, 256, 128)
		_placa(p, n, 26, 13, px, 1.35)
		var s := Vector3(13.4, 0, 0)
		for y: float in [-6.8, 6.8]:
			_tubo(p - s + Vector3(0, y, 0), p + s + Vector3(0, y, 0), CIANO, 0.25, 1.6)
		for x: float in [-1.0, 1.0]:
			_tubo(p + s * x + Vector3(0, -6.8, 0), p + s * x + Vector3(0, 6.8, 0), CIANO, 0.25, 1.6)
		_luz(p.x, p.z + n.z * 9.0, 28.0, ROSA if t[3] == 0 else CIANO, 0.55)
		_reflexo(Vector3(p.x, 0, p.z), n, 9.0, 34.0, ROSA if t[3] == 0 else CIANO, 0.55)
	# grandes logotipos de neon na C-O, virados para o centro
	_placa(Vector3(-89.6, 14, 42), Vector3.RIGHT, 12, 12, Rect2(512, 512, 256, 256), 1.4)
	_acender(Vector3(-90, 0, 42), Vector3.RIGHT, ROSA, 5.0, 18.0)
	# cabos cruzando as avenidas, bem no alto
	for k: Array in [[Vector3(30, 26, -110), Vector3(-30, 24, -104)], [Vector3(30, 22, -138), Vector3(-30, 25, -130)], [Vector3(-60, 24, 110), Vector3(40, 26, 104)], [Vector3(-60, 20, 140), Vector3(40, 23, 146)], [Vector3(40, 28, -205), Vector3(-40, 26, -215)]]:
		var ant: Vector3 = k[0]
		for i in range(1, 9):
			var t := i / 8.0
			var p: Vector3 = k[0].lerp(k[1], t) - Vector3(0, sin(t * PI) * 3.5, 0)
			_m.barra(&"estrutura", ant, p, 0.14, 0.14, Color("0c0e14"), Vector2(0.6, LISO))
			ant = p

func _trelica(a: Vector3, b: Vector3, lado: float, cor: Color) -> void:
	var d := (b - a).normalized()
	var s := (d.cross(Vector3.UP) if absf(d.y) < 0.9 else Vector3.RIGHT).normalized() * lado * 0.5
	var u := s.normalized().cross(d) * lado * 0.5
	var q := [s + u, s - u, -s - u, -s + u]
	for i in 4:
		_m.barra(&"estrutura", a + q[i], b + q[i], 0.22, 0.22, cor, Vector2(0.5, LISO))
	var n := maxi(1, roundi(a.distance_to(b) / (lado * 1.4)))
	for k in n:
		var p := a.lerp(b, float(k) / n)
		var r := a.lerp(b, float(k + 1) / n)
		for i in 4:
			_m.barra(&"estrutura", p + q[i], r + q[(i + 1) % 4], 0.12, 0.12, cor, Vector2(0.5, LISO))

func _guindaste(pe: Vector3, h: float, lanca: Vector3, cor: Color) -> void:
	var topo := pe + Vector3(0, h, 0)
	_trelica(pe, topo, 2.0, cor)
	_trelica(topo - lanca * 0.3, topo + lanca, 1.6, cor)
	_m.barra(&"estrutura", topo + Vector3(0, 6, 0), topo + lanca * 0.8 + Vector3(0, 0.8, 0), 0.1, 0.1, Color("14161c"), Vector2(0.6, LISO))
	_m.barra(&"estrutura", topo + Vector3(0, 6, 0), topo - lanca * 0.28 + Vector3(0, 0.8, 0), 0.1, 0.1, Color("14161c"), Vector2(0.6, LISO))
	_trelica(topo, topo + Vector3(0, 6, 0), 1.0, cor)
	var c := topo - lanca * 0.27
	_m.caixa(&"estrutura", c - Vector3(1.6, 3.2, 1.6), c + Vector3(1.6, -0.6, 1.6), Color("4a4e58"), Vector2(0.6, LISO), "xXYyzZ")
	var g := topo + lanca * 0.7
	_m.barra(&"estrutura", g, g - Vector3(0, h * 0.35, 0), 0.08, 0.08, Color("14161c"), Vector2(0.6, LISO))
	for p: Vector3 in [topo + Vector3(0, 6.2, 0), topo + lanca]:
		_m.caixa(&"neon", p - Vector3(0.3, 0.3, 0.3), p + Vector3(0.3, 0.3, 0.3), VERMELHO, Vector2(1.8, 0))
		_halo(p, 3.0, VERMELHO, 0.4)

func _industrial() -> void:
	var ferro := Color("b86a1c")
	_guindaste(Vector3(-245, 18, -190), 26, Vector3(26, 0, 22), ferro)
	_guindaste(Vector3(-209, 18, 202), 24, Vector3(-30, 0, -14), ferro)
	_guindaste(Vector3(-370, 16, 80), 24, Vector3(24, 0, -20), Color("a8481c"))
	_guindaste(Vector3(-370, 16, -90), 28, Vector3(20, 0, 26), ferro)
	# tanques e chamines nos telhados
	for p: Array in [[-255, 18, -165, 5.0, 9.0], [-235, 18, -215, 4.0, 7.0], [-200, 18, 180, 4.0, 8.0], [-380, 16, 40, 6.0, 10.0], [-360, 16, 120, 5.0, 8.0], [-380, 16, -50, 5.0, 9.0], [-362, 16, -120, 6.0, 8.0]]:
		_m.cilindro(&"estrutura", Vector3(p[0], p[1], p[2]), p[3], p[4], 14, Color("7a5038"), Vector2(0.5, LISO), true)
		_m.cilindro(&"neon", Vector3(p[0], p[1] + p[4] - 0.7, p[2]), p[3] + 0.08, 0.22, 14, AMBAR, Vector2(1.2, 0))
	# canos nas paredes, acima dos carros
	for b in L.BLOCOS:
		if b.id not in ["I-N", "I-S", "P-O1", "P-O2"]:
			continue
		for lado: Array in [[b.x[0] - 0.45, -1.0], [b.x[1] + 0.45, 1.0]]:
			for k in 3:
				var y := 6.6 + k * 0.9
				_m.barra(&"estrutura", Vector3(lado[0], y, b.z[0] + 2), Vector3(lado[0], y, b.z[1] - 2), 0.5, 0.5, [Color("8a5a34"), Color("5a6a6a"), Color("7a3a24")][k], Vector2(0.4, LISO))
			var z: float = b.z[0] + 9.0
			while z < b.z[1] - 4.0:
				_m.caixa(&"neon", Vector3(lado[0] + lado[1] * 0.25 - 0.3, 5.6, z - 1.0), Vector3(lado[0] + lado[1] * 0.25 + 0.3, 5.8, z + 1.0), AMBAR, Vector2(1.5, 0))
				_acender(Vector3(lado[0], 0, z), Vector3(lado[1], 0, 0), AMBAR, 1.2, 13.0)
				z += 19.0
	# grelhas com vapor
	for p: Array in [[-250, 45], [-232, 78], [-250, 108], [-228, 145], [-275, -35], [-232, -105], [-190, -115], [-160, 40], [-150, -10], [-330, -60], [-335, 60], [-280, 200], [-203, 60], [-25, -100], [24, 100], [-70, 30], [68, -40], [-150, 206], [70, 208], [-168, -200]]:
		var pe := Vector3(p[0], 0.03, p[1])
		_m.quad(&"estrutura", pe + Vector3(-1.4, 0, -0.9), pe + Vector3(1.4, 0, -0.9), pe + Vector3(1.4, 0, 0.9), pe + Vector3(-1.4, 0, 0.9), Vector3.UP, Color("3c414c"), Vector2(0.4, GRADE))
		_m.cartao(&"vapor", pe, Vector3.UP, Color(Color("8f94a8") if p[0] > -135 else Color("a08f84"), 0.5), Vector2(2.4, 7.5), true)

# ---------------------------------------------------------------- pintura da rua

func _faixa(a: Vector2, b: Vector2, larg: float, cor: Color) -> void:
	var d := (b - a).normalized()
	var w := Vector2(-d.y, d.x) * larg * 0.5
	var y := 0.025
	_m.quad(&"estrutura", Vector3(a.x - w.x, y, a.y - w.y), Vector3(a.x + w.x, y, a.y + w.y), Vector3(b.x + w.x, y, b.y + w.y), Vector3(b.x - w.x, y, b.y - w.y), Vector3.UP, cor, Vector2(0.3, LISO))

func _tracejado(a: Vector2, b: Vector2, cor: Color) -> void:
	var n := int(a.distance_to(b) / 9.0)
	for i in n:
		_faixa(a.lerp(b, (i + 0.2) / n), a.lerp(b, (i + 0.7) / n), 0.26, cor)

func _pintura_da_rua() -> void:
	var branca := Color("b8bcc4")
	var amarela := Color("d8a72a")
	for k in 4:
		var g := PI * 0.5 * k
		_tracejado(Vector2(418, -250).rotated(g), Vector2(418, 250).rotated(g), amarela)
		_tracejado(Vector2(412, 256).rotated(g), Vector2(256, 412).rotated(g), amarela)
		_tracejado(Vector2(334, -230).rotated(g), Vector2(334, 230).rotated(g), branca)
	_tracejado(Vector2(0, -182), Vector2(0, -66), branca)
	_tracejado(Vector2(162, -230), Vector2(162, -70), branca)
	_tracejado(Vector2(-180, -230), Vector2(-180, -100), amarela)
	_tracejado(Vector2(160, 70), Vector2(160, 125), branca)
	_tracejado(Vector2(-240, 20), Vector2(-240, 48), amarela)
	_tracejado(Vector2(-240, 90), Vector2(-240, 165), amarela)
	for f: Array in [[0, -78, true, 44], [0, 78, true, 60], [-76, 0, false, 30]]: # faixas de pedestre na saida da praca
		var n := int(f[3] / 2.4)
		for i in n:
			var t: float = (i - (n - 1) * 0.5) * 2.4
			if f[2]:
				_faixa(Vector2(f[0] + t, f[1] - 2.6), Vector2(f[0] + t, f[1] + 2.6), 1.1, branca)
			else:
				_faixa(Vector2(f[0] - 2.6, f[1] + t), Vector2(f[0] + 2.6, f[1] + t), 1.1, branca)

# ---------------------------------------------------------------- hologramas, chuva, materiais

func _mat(shader: String, luz: Texture2D) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/%s.gdshader" % shader)
	m.set_shader_parameter("ruido", load("res://texturas/neo_ruido.png"))
	if luz:
		m.set_shader_parameter("luz", luz)
	return m

## Soma de todas as luzes de neon vistas de cima, sobre os 880 m do mapa.
func _mapa_de_luz() -> ImageTexture:
	var f := PackedFloat32Array()
	f.resize(LADO_LUZ * LADO_LUZ * 3)
	var esc := LADO_LUZ / (L.MEIA * 2.0)
	for l in _luzes:
		var cx: float = (l[0] + L.MEIA) * esc
		var cz: float = (l[1] + L.MEIA) * esc
		var r: float = l[2] * esc
		var cor: Color = l[3]
		var r2 := r * r
		for j in range(maxi(0, floori(cz - r)), mini(LADO_LUZ - 1, ceili(cz + r)) + 1):
			var dz := (j + 0.5 - cz) * (j + 0.5 - cz)
			for i in range(maxi(0, floori(cx - r)), mini(LADO_LUZ - 1, ceili(cx + r)) + 1):
				var q := 1.0 - ((i + 0.5 - cx) * (i + 0.5 - cx) + dz) / r2
				if q > 0.0:
					q *= q
					var k := (j * LADO_LUZ + i) * 3
					f[k] += cor.r * q
					f[k + 1] += cor.g * q
					f[k + 2] += cor.b * q
	var img := Image.create_from_data(LADO_LUZ, LADO_LUZ, false, Image.FORMAT_RGBF, f.to_byte_array())
	img.convert(Image.FORMAT_RGBE9995)
	return ImageTexture.create_from_image(img)

func _montar() -> void:
	var t := Time.get_ticks_msec()
	var luz := _mapa_de_luz()
	var t2 := Time.get_ticks_msec()
	var letreiro := _mat("neo_letreiro", null)
	letreiro.set_shader_parameter("atlas", load("res://texturas/neo_letreiros.png"))
	var mats := {
		&"estrutura": _mat("neo_estrutura", luz), &"fachada": _mat("neo_fachada", luz), &"neon": _mat("neo_neon", null),
		&"letreiro": letreiro, &"reflexo": _mat("neo_reflexo", null), &"halo": _mat("neo_halo", null), &"vapor": _mat("neo_vapor", null),
	}
	var tri := _m.montar(self, mats, {&"reflexo": 125.0, &"halo": 150.0, &"vapor": 95.0}, {&"reflexo": 30.0, &"halo": 4.0, &"vapor": 9.0}, [&"estrutura", &"fachada"])
	var chao := MeshInstance3D.new()
	chao.name = "Chao"
	var p := PlaneMesh.new()
	p.size = Vector2(960, 960)
	chao.mesh = p
	var mc := _mat("neo_chao", luz)
	mc.set_shader_parameter("rico", not _movel)
	chao.material_override = mc
	chao.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(chao)
	if OS.has_environment("NEO_DEBUG"):
		print("neo visual: %d luzes, mapa %d ms, malhas %d ms, %d triangulos, %d nos" % [_luzes.size(), t2 - t, Time.get_ticks_msec() - t2, tri, get_child_count()])

func _painel_holo(tam: Vector2, px: Rect2, tex: String, cima: Color, baixo: Color, forca: float, alcance: float) -> MeshInstance3D:
	var a := Vector3(-tam.x * 0.5, tam.y * 0.5, 0)
	var v := [a, a + Vector3(tam.x, 0, 0), a + Vector3(tam.x, -tam.y, 0), a + Vector3(0, -tam.y, 0)]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var uv := [px.position, Vector2(px.end.x, px.position.y), px.end, Vector2(px.position.x, px.end.y)]
	for i: int in [0, 1, 2, 0, 2, 3]:
		st.set_color(cima.srgb_to_linear())
		st.set_uv(uv[i])
		st.set_uv2(Vector2(forca, 0.0 if i < 2 else 1.0))
		st.add_vertex(v[i])
	var g := MeshInstance3D.new()
	g.mesh = st.commit()
	var mat := _mat("neo_holo", null)
	mat.set_shader_parameter("imagem", load("res://texturas/%s.png" % tex))
	mat.set_shader_parameter("cor_baixo", baixo)
	mat.set_shader_parameter("alcance", alcance)
	g.material_override = mat
	g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return g

func _hologramas() -> void:
	var tudo := Rect2(0, 0, 1, 1)
	var flor := Rect2(0, 0.75, 0.25, 0.25)
	var longe: float = arena.visao()
	var d := _painel_holo(Vector2(116, 58), tudo, "neo_dragao", CIANO, ROSA, 1.5, longe * 1.3)
	d.position = Vector3(0, 66, -92)
	add_child(d)
	var e := _painel_holo(Vector2(60, 30), tudo, "neo_dragao", AMBAR, VERMELHO, 2.0, longe * 1.3)
	e.position = Vector3(0, 44, 268)
	add_child(e)
	for p: Array in [[-240, 52, -190, 0.9, "neo_letreiros", Rect2(0.25, 0.5, 0.25, 0.25), AMBAR, LARANJA], [215, 70, 202, 2.4, "neo_letreiros", Rect2(0.75, 0.5, 0.25, 0.25), CIANO, ROXO], [95, 74, -222, 0.0, "neo_letreiros", Rect2(0.25, 0.75, 0.25, 0.25), ROSA, ROXO]]:
		var h := _painel_holo(Vector2(24, 24), p[5], p[4], p[6], p[7], 1.8, longe * 1.2)
		h.position = Vector3(p[0], p[1], p[2])
		h.rotation.y = p[3]
		add_child(h)
	_totem = Node3D.new()
	_totem.position = Vector3(0, 31, 0)
	add_child(_totem)
	for i in 2:
		var h := _painel_holo(Vector2(13, 13), flor, "neo_letreiros", CIANO, ROSA, 1.1, longe)
		h.rotation.y = PI * 0.5 * i
		_totem.add_child(h)

func _cair_chuva() -> void:
	_chuva = Node3D.new()
	add_child(_chuva)
	_mat_chuva = _mat("neo_chuva", null)
	for c: Array in ([[5.0, 9.0, 0.8]] if _movel else [[4.0, 8.0, 0.9], [9.0, 13.0, 0.6]]):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in 16:
			var u := [i / 16.0, (i + 1) / 16.0]
			for q: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				st.set_color(Color(1, 1, 1, c[2]))
				st.set_uv(Vector2(u[q.x], q.y))
				st.set_uv2(Vector2(roundf(c[0] * 1.6), c[1] * 0.12))
				st.add_vertex(Vector3(cos(u[q.x] * TAU) * c[0], (0.5 - q.y) * c[1] * 2.0, sin(u[q.x] * TAU) * c[0]))
		var g := MeshInstance3D.new()
		g.mesh = st.commit()
		g.material_override = _mat_chuva
		g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		g.extra_cull_margin = 20.0
		_chuva.add_child(g)
	if DisplayServer.get_name() == "headless":
		return
	_som = AudioStreamPlayer.new() # fora da musica, para nao abaixar com ela
	_som.stream = load("res://sons/amb_cyber_chuva.ogg")
	_som.volume_db = -24.0 if _movel else -20.0
	_som.bus = &"Mundo" if AudioServer.get_bus_index("Mundo") >= 0 else &"Master"
	add_child(_som)
	_som.play()
