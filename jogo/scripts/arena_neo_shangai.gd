@tool
## Arena 2, "Neo Shangai": cidade molhada em tres niveis (rua, passarelas a 8 m e viaduto a 16 m). Aqui ficam a colisao e
## as regras, iguais no PC, no celular e no servidor; as medidas vem de neo_shangai_layout.gd, os caminhos dos bots de
## neo_shangai_rede.gd e tudo que e so aparencia de neo_shangai_visual.gd.
extends "res://scripts/arena_base.gd"

const L := preload("res://scripts/neo_shangai_layout.gd")
const Rede := preload("res://scripts/neo_shangai_rede.gd")
const SECO := Vector2(1.15, 11.0)
const N1 := 8.0
const N2 := 16.0
const GUARDA := 1.1 # m, altura do guarda-corpo
const CELA := 20.0
const CORES_ORBE := {"vermelho": Poderes.VERMELHO, "azul": Poderes.AZUL, "verde": Poderes.VERDE, "roxo": Poderes.ROXO, "dourado": Poderes.DOURADO}
## Tambores e caixotes que se partem: [x, z, y, caixote]. Os do viaduto avisam a bifurcacao dos mergulhos.
const QUEBRAVEIS := [
	[-244, -292, 16, false], [292, -244, 16, false], [244, 292, 16, false], [-292, 244, 16, false],
	[-250, 160, 0, true], [-232, 162, 0, false], [-160, -36, 0, true], [-205, -50, 0, false], [-275, 0, 0, true],
	[60, 206, 0, true], [-62, 224, 0, true], [30, 246, 0, false], [70, -62, 0, false], [-70, 60, 0, true],
	[160, 30, 0, true], [250, -20, 0, false], [320, 250, 0, true], [-330, -250, 0, false], [100, 330, 0, true], [-100, -330, 0, false],
]

var _pecas: Array = [] # tudo que pode estar por cima ou por baixo de alguem: ver _peca_*
var _celas := {} # quadra de 20 m -> indices em _pecas
var _chaos := {} # corpos de asfalto
var _visual: Node3D

func _ready() -> void:
	_rng.seed = 2077
	cores_salto = [Color("5a6478"), Color("485062"), Color("2b3040")]
	_colisao()
	for s in L.SALTOS:
		if s.tipo == "salto":
			salto(Vector2(s.centro[0], s.centro[1]), rad_to_deg(atan2(-s.dir[0], -s.dir[1])))
	for t in L.TURBOS:
		turbo(Vector2(t.x, t.z), atan2(t.dir[1], t.dir[0]), t.y)
	for q in QUEBRAVEIS:
		quebravel(Vector2(q[0], q[1]), q[3], q[2])
	_marcas.clear() # o mapa desta arena tem desenho proprio
	_juntar_malhas(self, 75.0)
	_bases()
	for o in L.ORBES:
		var cat: String = CORES_ORBE[o.cor]
		var ouro := cat == Poderes.DOURADO
		_balao_poder(Vector3(o.x, o.y, o.z), Poderes.cor(cat), 1.5 if ouro else 0.9, cat)
		if ouro:
			Efeitos.circulo(self, Vector3(o.x, o.y - 3.2, o.z), 4.0, Poderes.cor(cat))
	if not so_fisica:
		_visual = load("res://scripts/neo_shangai_visual.gd").new()
		_visual.arena = self
		add_child(_visual)
		_limitar_visao(self)
	else:
		_podar_desenho()

# ---------------------------------------------------------------- contrato

func raio() -> float:
	return L.MEIA

func partidas() -> Array:
	return L.PARTIDAS.map(func(p): return Vector3(p.x, 0, p.z))

func pontos_de_partida() -> Array[Transform3D]:
	var l: Array[Transform3D] = []
	for p in L.PARTIDAS:
		l.append(Transform3D(Basis(Vector3.UP, atan2(-p.dir[0], -p.dir[1])), Vector3(p.x, p.y, p.z)))
	return l

func raios_de_ronda() -> Array:
	return [60.0, 180.0, 300.0, 400.0]

func mesmo_nivel(a: float, b: float) -> bool:
	return absf(a - b) < 2.0

func tem_niveis() -> bool:
	return true

func nivel_de(y: float) -> int:
	return 0 if y < 4.0 else (1 if y < 12.0 else 2)

## O piso mais alto que ainda esta embaixo (ou ate 1 m acima) de y_ref.
func altura_em(x: float, z: float, y_ref: float) -> float:
	var melhor := 0.0
	var p := Vector2(x, z)
	for i in _celas.get(_cela(p), []):
		var q: Dictionary = _pecas[i]
		if q.piso and _dentro(q, p) >= 0.0:
			var y := _topo(q, p)
			if y <= y_ref + 1.0 and y > melhor:
				melhor = y
	return melhor

## 1 bem embaixo de um teto, 0 ao relento, com a troca em 2 m.
func abrigo(pos: Vector3) -> float:
	var p := Vector2(pos.x, pos.z)
	var t := 0.0
	for i in _celas.get(_cela(p), []):
		var q: Dictionary = _pecas[i]
		var d := _dentro(q, p)
		if d > -1.0 and _topo(q, p) - q.esp > pos.y + 1.5:
			t = maxf(t, clampf((d + 1.0) * 0.5, 0.0, 1.0))
	return t

func terreno_em(pos: Vector3) -> Vector2:
	return Superficies.PISO_MOLHADO.lerp(SECO, abrigo(pos))

func superficie(pos: Vector3, normal: Vector3) -> StringName:
	if normal.y < 0.6:
		return &"rocha"
	return &"asfalto" if abrigo(pos) > 0.5 else &"asfalto_molhado"

func ponto_de_ronda() -> Vector3:
	var rede: RefCounted = Rede.pegar()
	var nivel: int = [0, 0, 1, 1, 2, 2, 2].pick_random()
	for i in 40:
		var k: int = randi() % rede.pontos.size()
		if nivel_de(rede.pontos[k].y) == nivel and not rede.salto[k]:
			return rede.pontos[k]
	return rede.pontos[0]

func caminho(de: Vector3, para: Vector3, pula: bool) -> PackedVector4Array:
	return Rede.pegar().caminho(de, para, pula)

func reto(de: Vector3, para: Vector3) -> bool:
	return Rede.pegar().reto(de, para)

func via_perto(p: Vector3) -> Vector3:
	return Rede.pegar().perto(p)

# ---------------------------------------------------------------- minimapa

const MAPA_M := 1.0 # m por ponto da imagem
const COR_NIVEL := [Color("39415a"), Color("1fb6cc"), Color("a64fe0")]

func alcance_mapa() -> float:
	return 220.0

## Uma imagem por nivel (rua, passarelas, viaduto) e a ultima com as rampas.
func imagens_mapa() -> Array[Image]:
	var lista: Array[Image] = []
	var lado := int(L.MEIA * 2.0 / MAPA_M)
	for i in 4:
		lista.append(Image.create_empty(lado, lado, false, Image.FORMAT_RGBA8))
	var pinta := func(img: Image, x: Array, z: Array, cor: Color) -> void:
		img.fill_rect(Rect2i(roundi((x[0] + L.MEIA) / MAPA_M), roundi((z[0] + L.MEIA) / MAPA_M), roundi((x[1] - x[0]) / MAPA_M), roundi((z[1] - z[0]) / MAPA_M)), cor)
	for j in range(2, lado - 2): # octogono, linha por linha
		var z := absf(j * MAPA_M - L.MEIA)
		var x := minf(L.MEIA, L.CHANFRO - z) - 1.0
		pinta.call(lista[0], [-x, x], [j * MAPA_M - L.MEIA, (j + 1) * MAPA_M - L.MEIA], COR_NIVEL[0])
	for b in L.BLOCOS:
		if b.h > 2.0:
			pinta.call(lista[0], b.x, b.z, Color("141827"))
	for c in L.COBERTURAS:
		pinta.call(lista[0], c.x, c.z, Color("6b6440"))
	for p in L.PLACAS:
		pinta.call(lista[1 if p.y < 12.0 else 2], p.x, p.z, COR_NIVEL[1 if p.y < 12.0 else 2])
	pinta.call(lista[1], [187, 233], [-23, 23], Color("141827"))
	for k in 1500:
		var c := Rede.ponto_do_anel(k / 1500.0)
		pinta.call(lista[2], [c.x - 6.5, c.x + 6.5], [c.z - 6.5, c.z + 6.5], COR_NIVEL[2])
	for r in L.RAMPAS:
		var a := Vector2(r.de[0], r.de[1])
		var b := Vector2(r.ate[0], r.ate[1])
		var q := Rect2(a, Vector2.ZERO).expand(b).grow(3.0)
		pinta.call(lista[3], [q.position.x, q.end.x], [q.position.y, q.end.y], Color("7dff9b"))
	return lista

# ---------------------------------------------------------------- pecas: quem esta em cima, quem esta embaixo

func _cela(p: Vector2) -> Vector2i:
	return Vector2i(floori(p.x / CELA), floori(p.y / CELA))

func _anotar(q: Dictionary, area: Rect2) -> void:
	_pecas.append(q)
	var g := area.grow(1.0)
	for cx in range(floori(g.position.x / CELA), floori(g.end.x / CELA) + 1):
		for cz in range(floori(g.position.y / CELA), floori(g.end.y / CELA) + 1):
			_celas.get_or_add(Vector2i(cx, cz), []).append(_pecas.size() - 1)

## Metros para dentro da borda (negativo = fora).
func _dentro(q: Dictionary, p: Vector2) -> float:
	if q.has("anel"):
		return L.VIADUTO.largura * 0.5 - absf(Rede.dist_anel(p))
	var r: Rect2 = q.area
	return minf(minf(p.x - r.position.x, r.end.x - p.x), minf(p.y - r.position.y, r.end.y - p.y))

func _topo(q: Dictionary, p: Vector2) -> float:
	return perfil_rampa(q.rampa, (p - Vector2(q.rampa.de[0], q.rampa.de[1])).dot(q.dir)) if q.has("rampa") else q.y

## Altura da rampa a s metros do pe: meia inclinacao nos primeiros e nos ultimos 8 m.
static func perfil_rampa(r: Dictionary, s: float) -> float:
	var t: float = L.TRANSICAO_RAMPA
	var inc: float = (r.ate[2] - r.de[2]) / (r.comp - t)
	s = clampf(s, 0.0, r.comp)
	return r.de[2] + inc * (minf(s, t) * 0.5 + clampf(s - t, 0.0, r.comp - 2.0 * t) + maxf(s - r.comp + t, 0.0) * 0.5)

# ---------------------------------------------------------------- colisao

func _caixa(x: Array, z: Array, y0: float, y1: float, tipo: StringName) -> void:
	var tam := Vector3(x[1] - x[0], y1 - y0, z[1] - z[0])
	var c := Formas.corpo(self, Formas.forma_caixa(tam), Vector3(x[0] + x[1], y0 + y1, z[0] + z[1]) * 0.5)
	_material_de(c, tipo)

## "terreno" fica sem marca e pergunta a superficie() pela posicao.
func _material_de(c: Node3D, tipo: StringName) -> void:
	if tipo == &"terreno":
		_chaos[c.get_instance_id()] = true
	else:
		c.set_meta("superficie", tipo)

func _faces(f: PackedVector3Array, tipo: StringName) -> void:
	var forma := ConcavePolygonShape3D.new()
	forma.backface_collision = true
	forma.set_faces(f)
	_material_de(Formas.corpo(self, forma), tipo)

static func _quad(f: PackedVector3Array, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	f.append_array([a, b, c, a, c, d])

func superficie_do_corpo(corpo: Node3D) -> StringName:
	return &"terreno" if _chaos.has(corpo.get_instance_id()) else &"metal" # sem marca: rua ou rampa de salto

func _colisao() -> void:
	# a rua e o que tem asfalto perguntam pela posicao: molhado ao relento, seco debaixo de teto
	_caixa([-520, 520], [-520, 520], -2.0, 0.0, &"terreno")
	for k in 8:
		var reto := k % 2 == 0
		var a := PI * 0.25 * k
		var d := Vector3(cos(a), 0, sin(a))
		var longe: float = L.MEIA if reto else L.CHANFRO / sqrt(2.0)
		Formas.corpo(self, Formas.forma_caixa(Vector3(6, 24, 530 if reto else 262)), d * (longe + 3.0) + Vector3(0, 12, 0), Vector3(0, -a, 0)).set_meta("superficie", &"rocha")
	for b in L.BLOCOS:
		_caixa(b.x, b.z, b.y0, b.y0 + b.h, &"metal" if b.tipo in ["conteiner", "parede"] else &"rocha")
	for p in L.PLACAS:
		_caixa(p.x, p.z, p.y - p.esp, p.y, &"metal" if p.piso == "metal" else &"terreno")
		var area := Rect2(p.x[0], p.z[0], p.x[1] - p.x[0], p.z[1] - p.z[0])
		_anotar({"area": area, "y": p.y, "esp": p.esp, "piso": true}, area)
	for c in L.COBERTURAS:
		_caixa(c.x, c.z, c.y, c.y + 0.4, &"metal")
		var area := Rect2(c.x[0], c.z[0], c.x[1] - c.x[0], c.z[1] - c.z[0])
		_anotar({"area": area, "y": c.y + 0.4, "esp": 0.4, "piso": true}, area)
		if not c.id.begins_with("TUNEL"):
			for q in postes(c):
				Formas.corpo(self, Formas.forma_cilindro(0.25, c.y), Vector3(q.x, c.y * 0.5, q.y)).set_meta("superficie", &"metal")
	for r in L.RAMPAS:
		_rampa(r)
	for p in L.VIADUTO.pilares:
		var h: float = L.VIADUTO.y - L.VIADUTO.esp
		Formas.corpo(self, Formas.forma_cilindro(L.VIADUTO.pilares_raio, h), Vector3(p[0], h * 0.5, p[1])).set_meta("superficie", &"rocha")
	var f := PackedVector3Array()
	var anel := anel_do_viaduto()
	for i in anel.size():
		var a: Array = anel[i]
		var b: Array = anel[(i + 1) % anel.size()]
		var baixo := Vector3(0, -L.VIADUTO.esp, 0)
		_quad(f, a[0], a[1], b[1], b[0])
		_quad(f, a[0] + baixo, a[1] + baixo, b[1] + baixo, b[0] + baixo)
		_quad(f, a[0], b[0], b[0] + baixo, a[0] + baixo)
		_quad(f, a[1], b[1], b[1] + baixo, a[1] + baixo)
	_faces(f, &"terreno")
	var tudo := Rect2(-310, -310, 620, 620)
	_pecas.append({"anel": true, "y": L.VIADUTO.y, "esp": L.VIADUTO.esp, "piso": true})
	for cx in range(floori(tudo.position.x / CELA), floori(tudo.end.x / CELA) + 1):
		for cz in range(floori(tudo.position.y / CELA), floori(tudo.end.y / CELA) + 1):
			if absf(Rede.dist_anel((Vector2(cx, cz) + Vector2(0.5, 0.5)) * CELA)) < 9.0 + CELA * 0.75:
				_celas.get_or_add(Vector2i(cx, cz), []).append(_pecas.size() - 1)
	for g in L.GUARDA_CORPOS:
		var a := Vector3(g[0], g[2], g[1])
		var b := Vector3(g[3], g[5], g[4])
		var c := Formas.corpo(self, Formas.forma_caixa(Vector3(0.3, GUARDA, a.distance_to(b) + 0.1)), (a + b) * 0.5 + Vector3(0, GUARDA * 0.5, 0))
		c.basis = Basis.looking_at(b - a)
		c.set_meta("superficie", &"metal")

static func postes(c: Dictionary) -> Array[Vector2]:
	var l: Array[Vector2] = []
	for x in [c.x[0] + 0.4, c.x[1] - 0.4]:
		for z in [c.z[0] + 0.4, c.z[1] - 0.4]:
			l.append(Vector2(x, z))
	return l

## [borda de dentro, borda de fora] a cada 3,75 graus das curvas.
static func anel_do_viaduto() -> Array:
	var l := []
	var reta: float = L.VIADUTO.meia - L.VIADUTO.raio_canto
	for k in 4:
		var c := Vector3([1, 1, -1, -1][k] * reta, L.VIADUTO.y, [-1, 1, 1, -1][k] * reta)
		for i in 25:
			var a := deg_to_rad(-90.0 + 90.0 * k + 3.75 * i)
			var d := Vector3(cos(a), 0, sin(a))
			l.append([c + d * (L.VIADUTO.raio_canto - L.VIADUTO.largura * 0.5), c + d * (L.VIADUTO.raio_canto + L.VIADUTO.largura * 0.5)])
	return l

## Cortes da rampa: [s, altura do topo, altura de baixo]. Fechada ate o chao enquanto o topo nao chega a 7 m.
static func cortes_rampa(r: Dictionary) -> Array:
	var esp := 0.8 if r.ate[2] < 10.0 else 1.2
	var passos := [0.0, L.TRANSICAO_RAMPA, r.comp - L.TRANSICAO_RAMPA, r.comp]
	var da_rua: bool = r.de[2] < 1.0
	var abre := 0.0
	if da_rua:
		abre = L.TRANSICAO_RAMPA + (7.0 - perfil_rampa(r, L.TRANSICAO_RAMPA)) * (r.comp - L.TRANSICAO_RAMPA) / r.ate[2]
		passos.append_array([minf(abre, r.comp - 8.1), minf(abre, r.comp - 8.1) + 0.05])
	passos.sort()
	var l := []
	for s in passos:
		var y := perfil_rampa(r, s)
		l.append([s, y, 0.0 if da_rua and s <= minf(abre, r.comp - 8.1) else y - esp])
	return l

func _rampa(r: Dictionary) -> void:
	var a := Vector3(r.de[0], 0, r.de[1])
	var d := (Vector3(r.ate[0], 0, r.ate[1]) - a).normalized()
	var n: Vector3 = Vector3(-d.z, 0, d.x) * r.largura * 0.5
	var f := PackedVector3Array()
	var c := cortes_rampa(r)
	for k in c.size() - 1:
		var u: Vector3 = a + d * c[k][0]
		var v: Vector3 = a + d * c[k + 1][0]
		var y := [Vector3.UP * c[k][1], Vector3.UP * c[k + 1][1], Vector3.UP * c[k][2], Vector3.UP * c[k + 1][2]]
		_quad(f, u - n + y[0], u + n + y[0], v + n + y[1], v - n + y[1])
		if c[k][2] > 0.0 or c[k + 1][2] > 0.0:
			_quad(f, u - n + y[2], u + n + y[2], v + n + y[3], v - n + y[3])
		for s in [-1.0, 1.0]:
			_quad(f, u + n * s + y[0], v + n * s + y[1], v + n * s + y[3], u + n * s + y[2])
	_faces(f, &"terreno")
	var e := Vector2(d.x, d.z)
	var area := Rect2(Vector2(a.x, a.z), Vector2.ZERO).expand(Vector2(r.ate[0], r.ate[1]))
	var w: float = r.largura * 0.5
	area = area.grow_individual(absf(e.y) * w, absf(e.x) * w, absf(e.y) * w, absf(e.x) * w)
	_anotar({"area": area, "rampa": r, "dir": e, "esp": 0.8 if r.ate[2] < 10.0 else 1.2, "piso": true}, area)
