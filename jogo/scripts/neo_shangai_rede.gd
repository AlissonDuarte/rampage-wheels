## Caminhos de Neo Shangai: pontos dirigiveis nos tres niveis, ligados pelas rampas (mao dupla) e pelos saltos e
## quedas (so ida). Montada uma vez e guardada; quem usa sao os bots (bot.gd), por arena.caminho().
extends RefCounted

const L := preload("res://scripts/neo_shangai_layout.gd")
const PASSO := 20.0 # m entre pontos na rua
const FOLGA := 4.3 # m livres dos dois lados do ponto
const ALCANCE := 29.0 # m entre pontos ligados
const PESO_Y := 5.0 # trocar de nivel custa caro: sem motivo, ninguem sobe
## Vielas estreitas demais para a grade: [x inicial, x final, z].
const VIELAS := [[-66.0, 66.0, 207.75], [-66.0, 66.0, 222.25], [-160.0, -80.0, 205.75], [-160.0, -80.0, 224.25], [80.0, 160.0, 205.5], [80.0, 160.0, 226.0]]

static var _pronta: RefCounted

var astar := AStar3D.new()
var pontos := PackedVector3Array()
var salto := PackedByteArray() # 1 = ponta ou pouso de salto/queda
var _solidos: Array[Rect2] = [] # na rua
var _celas := {}

static func pegar() -> RefCounted:
	if _pronta == null:
		_pronta = new()
		_pronta._montar()
	return _pronta

## Pontos de "de" ate "para": x, y, z e w = 1 nos trechos de salto. Vazio se nao ha caminho.
func caminho(de: Vector3, para: Vector3, pula: bool) -> PackedVector4Array:
	var r := PackedVector4Array()
	for i in salto.size():
		if salto[i]:
			astar.set_point_disabled(i, not pula)
	for i in astar.get_id_path(astar.get_closest_point(_peso(de)), astar.get_closest_point(_peso(para)), true):
		r.append(Vector4(pontos[i].x, pontos[i].y, pontos[i].z, salto[i]))
	return r

func perto(p: Vector3) -> Vector3:
	return pontos[astar.get_closest_point(_peso(p))]

static func _peso(p: Vector3) -> Vector3:
	return Vector3(p.x, p.y * PESO_Y, p.z)

func _novo(p: Vector3, pula := 0) -> int:
	var i := pontos.size()
	pontos.append(p)
	salto.append(pula)
	astar.add_point(i, _peso(p))
	return i

static func _dir(v: Array) -> Vector3:
	return Vector3(v[0], 0, v[1])

func _montar() -> void:
	for b in L.BLOCOS:
		_solidos.append(Rect2(b.x[0], b.z[0], b.x[1] - b.x[0], b.z[1] - b.z[0]))
	for p in L.VIADUTO.pilares:
		_solidos.append(Rect2(p[0], p[1], 0, 0).grow(L.VIADUTO.pilares_raio))
	for c in L.COBERTURAS:
		if not c.id.begins_with("TUNEL"):
			for x in c.x:
				for z in c.z:
					_solidos.append(Rect2(x, z, 0, 0).grow(0.8))
	for r in L.RAMPAS:
		if r.de[2] < 1.0: # fechada embaixo ate 7 m de altura
			var a := Vector2(r.de[0], r.de[1])
			var d := (Vector2(r.ate[0], r.ate[1]) - a).normalized()
			var fim: float = r.comp * 7.6 / r.ate[2]
			_solidos.append(Rect2(a, Vector2.ZERO).expand(a + d * fim).grow_individual(absf(d.y) * r.largura * 0.5, absf(d.x) * r.largura * 0.5, absf(d.y) * r.largura * 0.5, absf(d.x) * r.largura * 0.5))
	for s in L.SALTOS:
		if s.tipo == "salto":
			var meio := Vector2(8, 4) if s.dir[0] != 0.0 else Vector2(4, 8)
			_solidos.append(Rect2(Vector2(s.centro[0], s.centro[1]) - meio, meio * 2.0))
	for i in _solidos.size():
		var g := _solidos[i].grow(FOLGA)
		_solidos[i] = g
		for cx in range(floori(g.position.x / 40.0), floori(g.end.x / 40.0) + 1):
			for cz in range(floori(g.position.y / 40.0), floori(g.end.y / 40.0) + 1):
				_celas.get_or_add(Vector2i(cx, cz), []).append(i)
	# rua
	var n := int(L.MEIA / PASSO)
	for ix in range(-n, n + 1):
		for iz in range(-n, n + 1):
			_rua(Vector2(ix, iz) * PASSO)
	for v in VIELAS:
		for k in int((v[1] - v[0]) / 16.0) + 1:
			_rua(Vector2(v[0] + k * 16.0, v[2]))
	# andares de cima
	for p in L.PLACAS:
		var tam := Vector2(p.x[1] - p.x[0], p.z[1] - p.z[0])
		var qx := maxi(roundi((tam.x - 10.0) / PASSO), 0)
		var qz := maxi(roundi((tam.y - 10.0) / PASSO), 0)
		for i in qx + 1:
			for j in qz + 1:
				var q := Vector2(p.x[0] + (tam.x * 0.5 if qx == 0 else 5.0 + (tam.x - 10.0) * i / qx), p.z[0] + (tam.y * 0.5 if qz == 0 else 5.0 + (tam.y - 10.0) * j / qz))
				if p.y > 10.0 or _limpo(q, q):
					_novo(Vector3(q.x, p.y, q.y))
	for k in 120:
		_novo(ponto_do_anel(k / 120.0))
	var chegadas := [] # [ponto, id] na rua ou em cima de placas, para ligar com o resto
	for r in L.RAMPAS:
		var a := Vector3(r.de[0], r.de[2], r.de[1])
		var b := Vector3(r.ate[0], r.ate[2], r.ate[1])
		var d := Vector3(b.x - a.x, 0, b.z - a.z).normalized()
		var antes := _novo(a - d * 6.0)
		var q := int(ceilf(r.comp / 20.0))
		for k in q + 1:
			var i := _novo(a.lerp(b, float(k) / q))
			astar.connect_points(antes, i)
			antes = i
		astar.connect_points(antes, _novo(b + d * 5.0))
	for s in L.SALTOS:
		var c := Vector3(s.centro[0], s.y, s.centro[1])
		var d := _dir(s.dir)
		var rampa: bool = s.tipo == "salto"
		var saida := _novo(c - d * (26.0 if rampa else 12.0))
		var ponta := _novo(c + d * (8.0 if rampa else 3.0) + Vector3.UP * (5.6 if rampa else 0.0), 1)
		var alto := 8.0 if s.id == "J1" or s.id == "J4" else 0.0
		var pouso := c + d * (46.0 if alto > 0.0 or rampa else (24.0 if s.y < 10.0 else 38.0))
		pouso.y = alto
		var fim := _novo(pouso, 1)
		astar.connect_points(saida, ponta, false)
		astar.connect_points(ponta, fim, false)
		chegadas.append([pouso, fim])
	# vizinhos
	var baldes := {}
	for i in pontos.size():
		baldes.get_or_add(Vector2i(floori(pontos[i].x / ALCANCE), floori(pontos[i].z / ALCANCE)), []).append(i)
	for i in pontos.size():
		if salto[i]:
			continue
		var p := pontos[i]
		var c := Vector2i(floori(p.x / ALCANCE), floori(p.z / ALCANCE))
		for dx in [-1, 0, 1]:
			for dz in [-1, 0, 1]:
				for j in baldes.get(c + Vector2i(dx, dz), []):
					if j > i and not salto[j] and absf(pontos[j].y - p.y) < 0.1 and p.distance_to(pontos[j]) <= ALCANCE and _passa(p, pontos[j]):
						astar.connect_points(i, j)
	for e in chegadas: # do pouso segue adiante, para qualquer ponto vizinho
		for j in pontos.size():
			if not salto[j] and absf(pontos[j].y - e[0].y) < 0.1 and e[0].distance_to(pontos[j]) <= ALCANCE and _passa(e[0], pontos[j]):
				astar.connect_points(e[1], j, false)

## Da para ir de a ate b em linha reta, no mesmo andar, sem bater e sem cair?
func reto(a: Vector3, b: Vector3) -> bool:
	var y := roundf(a.y / 8.0) * 8.0
	if absf(a.y - y) > 0.5 or absf(b.y - y) > 1.0 or a.distance_to(b) > 140.0:
		return false
	return _passa(Vector3(a.x, y, a.z), Vector3(b.x, y, b.z))

func _rua(q: Vector2) -> void:
	if maxf(absf(q.x), absf(q.y)) < L.MEIA - 8.0 and absf(q.x) + absf(q.y) < L.CHANFRO - 12.0 and _limpo(q, q):
		_novo(Vector3(q.x, 0, q.y))

func _passa(a: Vector3, b: Vector3) -> bool:
	var p := Vector2(a.x, a.z)
	var q := Vector2(b.x, b.z)
	if a.y < 1.0:
		return _limpo(p, q)
	if a.y < 10.0 and not _limpo(p, q, true):
		return false
	var lado := (q - p).normalized().orthogonal() * 3.0
	var n := int(p.distance_to(q) / 2.0) + 1
	for k in n + 1: # chao embaixo o tempo todo
		var m := p.lerp(q, float(k) / n)
		for s in [m - lado, m + lado]:
			if not tem_piso(s, a.y):
				return false
	for g in L.GUARDA_CORPOS:
		if absf(g[2] - a.y) < 0.1 and absf(g[5] - a.y) < 0.1 and Geometry2D.segment_intersects_segment(p, q, Vector2(g[0], g[1]), Vector2(g[3], g[4])) != null:
			return false
	return true

## Nada solido na rua entre a e b ("alto": so conta o que passa do nivel 1).
func _limpo(a: Vector2, b: Vector2, alto := false) -> bool:
	var visto := {}
	var n := maxi(int(a.distance_to(b) / 14.0), 1)
	for k in n + 1:
		var m := a.lerp(b, float(k) / n)
		for i in _celas.get(Vector2i(floori(m.x / 40.0), floori(m.y / 40.0)), []):
			if visto.has(i):
				continue
			visto[i] = true
			if alto and (i >= L.BLOCOS.size() or L.BLOCOS[i].h < 9.0):
				continue
			if _corta(_solidos[i], a, b):
				return false
	return true

static func _corta(r: Rect2, a: Vector2, b: Vector2) -> bool:
	var de := 0.0
	var ate := 1.0
	var d := b - a
	for e in 2:
		if absf(d[e]) < 0.0001:
			if a[e] < r.position[e] or a[e] > r.end[e]:
				return false
		else:
			var t1 := (r.position[e] - a[e]) / d[e]
			var t2 := (r.end[e] - a[e]) / d[e]
			de = maxf(de, minf(t1, t2))
			ate = minf(ate, maxf(t1, t2))
	return de <= ate

static func tem_piso(p: Vector2, y: float) -> bool:
	for q in L.PLACAS:
		if absf(q.y - y) < 0.1 and p.x >= q.x[0] - 0.2 and p.x <= q.x[1] + 0.2 and p.y >= q.z[0] - 0.2 and p.y <= q.z[1] + 0.2:
			return true
	return absf(L.VIADUTO.y - y) < 0.1 and absf(dist_anel(p)) <= L.VIADUTO.largura * 0.5

## Distancia ate a linha central do viaduto (negativa do lado de dentro).
static func dist_anel(p: Vector2) -> float:
	var reta: float = L.VIADUTO.meia - L.VIADUTO.raio_canto
	var x := absf(p.x) - reta
	var z := absf(p.y) - reta
	return Vector2(maxf(x, 0.0), maxf(z, 0.0)).length() + minf(maxf(x, z), 0.0) - L.VIADUTO.raio_canto

## Ponto da linha central; t de 0 a 1, do meio do lado norte em sentido horario (visto de cima).
static func ponto_do_anel(t: float) -> Vector3:
	var reta: float = L.VIADUTO.meia - L.VIADUTO.raio_canto
	var arco: float = L.VIADUTO.raio_canto * PI * 0.5
	var quarto := reta * 2.0 + arco
	var s := fposmod(t, 1.0) * quarto * 4.0
	var k := int(s / quarto) % 4
	s -= k * quarto
	var p: Vector2
	if s < reta:
		p = Vector2(s, -L.VIADUTO.meia)
	elif s < reta + arco:
		var a: float = (s - reta) / L.VIADUTO.raio_canto - PI * 0.5
		p = Vector2(reta, -reta) + Vector2(cos(a), sin(a)) * L.VIADUTO.raio_canto
	else:
		p = Vector2(L.VIADUTO.meia, -reta + s - reta - arco)
	p = p.rotated(k * PI * 0.5)
	return Vector3(p.x, L.VIADUTO.y, p.y)
