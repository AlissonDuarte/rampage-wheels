## Agrupador de geometria 2D para HUD: empacota circulos, arcos, linhas, retangulos e poligonos
## em um unico ArrayMesh (1 draw call) e agrupa textos por tamanho no final.
class_name HudLote
extends RefCounted

var _verts := PackedVector2Array()
var _cores := PackedColorArray()
var _indices := PackedInt32Array()
var _mesh := ArrayMesh.new()
var _textos := [] # Array de [fonte, pos, texto, tam, cor, contorno_tam, contorno_cor]
var _tx := Vector2.ZERO
var _sx := 1.0

func limpar() -> void:
	_verts.clear()
	_cores.clear()
	_indices.clear()
	_textos.clear()
	_tx = Vector2.ZERO
	_sx = 1.0

func transformar(offset: Vector2, escala: float) -> void:
	_tx = offset
	_sx = escala

func resetar_transform() -> void:
	_tx = Vector2.ZERO
	_sx = 1.0

func _pt(p: Vector2) -> Vector2:
	return p * _sx + _tx

func retangulo(r: Rect2, cor: Color) -> void:
	if cor.a <= 0.001 or r.size.x <= 0.0 or r.size.y <= 0.0:
		return
	var base := _verts.size()
	_verts.append(_pt(r.position))
	_verts.append(_pt(Vector2(r.end.x, r.position.y)))
	_verts.append(_pt(r.end))
	_verts.append(_pt(Vector2(r.position.x, r.end.y)))
	_cores.append(cor)
	_cores.append(cor)
	_cores.append(cor)
	_cores.append(cor)
	_indices.append(base)
	_indices.append(base + 1)
	_indices.append(base + 2)
	_indices.append(base)
	_indices.append(base + 2)
	_indices.append(base + 3)

func retangulo_borda(r: Rect2, cor: Color, larg: float) -> void:
	var w := larg * 0.5
	retangulo(Rect2(r.position.x - w, r.position.y - w, r.size.x + larg, larg), cor)
	retangulo(Rect2(r.position.x - w, r.end.y - w, r.size.x + larg, larg), cor)
	retangulo(Rect2(r.position.x - w, r.position.y + w, larg, maxf(r.size.y - larg, 0.0)), cor)
	retangulo(Rect2(r.end.x - w, r.position.y + w, larg, maxf(r.size.y - larg, 0.0)), cor)

func caixa_arredondada(r: Rect2, fundo: Color, borda: Color, larg_borda := 2.0, raio := 10.0) -> void:
	var cr := minf(raio, minf(r.size.x, r.size.y) * 0.5)
	if fundo.a > 0.001:
		var pts := _pts_caixa(r, cr, 5)
		poligono(pts, fundo)
	if borda.a > 0.001 and larg_borda > 0.0:
		var pts_b := _pts_caixa(r, cr, 5)
		pts_b.append(pts_b[0])
		polilinha(pts_b, borda, larg_borda)

static func _pts_caixa(r: Rect2, cr: float, segs: int) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var cantos := [
		[Vector2(r.end.x - cr, r.position.y + cr), -PI * 0.5, 0.0],
		[Vector2(r.end.x - cr, r.end.y - cr), 0.0, PI * 0.5],
		[Vector2(r.position.x + cr, r.end.y - cr), PI * 0.5, PI],
		[Vector2(r.position.x + cr, r.position.y + cr), PI, PI * 1.5],
	]
	for c in cantos:
		var cen: Vector2 = c[0]
		var a0: float = c[1]
		var a1: float = c[2]
		for i in segs + 1:
			var ang := lerpf(a0, a1, float(i) / float(segs))
			pts.append(cen + Vector2.from_angle(ang) * cr)
	return pts

func circulo(c: Vector2, r: float, cor: Color, segs := 32) -> void:
	if cor.a <= 0.001 or r <= 0.0:
		return
	var base := _verts.size()
	_verts.append(_pt(c))
	_cores.append(cor)
	for i in segs:
		var ang := TAU * float(i) / float(segs)
		_verts.append(_pt(c + Vector2.from_angle(ang) * r))
		_cores.append(cor)
	for i in segs:
		_indices.append(base)
		_indices.append(base + 1 + i)
		_indices.append(base + 1 + ((i + 1) % segs))

func arco(c: Vector2, r: float, a0: float, a1: float, segs: int, cor: Color, larg: float) -> void:
	if cor.a <= 0.001 or segs < 1 or absf(a1 - a0) < 0.0001:
		return
	var half := larg * 0.5
	var r_in := maxf(r - half, 0.0)
	var r_out := r + half
	var base := _verts.size()
	for i in segs + 1:
		var ang := lerpf(a0, a1, float(i) / float(segs))
		var dir := Vector2.from_angle(ang)
		_verts.append(_pt(c + dir * r_in))
		_verts.append(_pt(c + dir * r_out))
		_cores.append(cor)
		_cores.append(cor)
	for i in segs:
		var k := base + i * 2
		_indices.append(k)
		_indices.append(k + 1)
		_indices.append(k + 3)
		_indices.append(k)
		_indices.append(k + 3)
		_indices.append(k + 2)

func linha(a: Vector2, b: Vector2, cor: Color, larg: float) -> void:
	if cor.a <= 0.001:
		return
	var d := b - a
	var comp := d.length()
	if comp < 0.0001:
		return
	var n := Vector2(-d.y, d.x) / comp * (larg * 0.5)
	var base := _verts.size()
	_verts.append(_pt(a - n))
	_verts.append(_pt(a + n))
	_verts.append(_pt(b + n))
	_verts.append(_pt(b - n))
	_cores.append(cor)
	_cores.append(cor)
	_cores.append(cor)
	_cores.append(cor)
	_indices.append(base)
	_indices.append(base + 1)
	_indices.append(base + 2)
	_indices.append(base)
	_indices.append(base + 2)
	_indices.append(base + 3)

func polilinha(pts: PackedVector2Array, cor: Color, larg: float) -> void:
	for i in pts.size() - 1:
		linha(pts[i], pts[i + 1], cor, larg)

func poligono(pts: PackedVector2Array, cor: Color) -> void:
	if cor.a <= 0.001 or pts.size() < 3:
		return
	var base := _verts.size()
	for p in pts:
		_verts.append(_pt(p))
		_cores.append(cor)
	var tris := Geometry2D.triangulate_polygon(pts)
	if tris.is_empty():
		for i in range(1, pts.size() - 1):
			_indices.append(base)
			_indices.append(base + i)
			_indices.append(base + i + 1)
	else:
		for idx in tris:
			_indices.append(base + idx)

func texto_centro(fonte: Font, centro: Vector2, txt: String, tam: int, cor: Color, contorno := 0, cor_contorno := Color.TRANSPARENT) -> void:
	var tam_real := maxi(1, roundi(float(tam) * _sx))
	var larg := fonte.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, tam_real).x
	var p := _pt(centro) + Vector2(-larg * 0.5, tam_real * 0.36)
	_textos.append([fonte, p, txt, tam_real, cor, roundi(float(contorno) * _sx), cor_contorno])

func texto_esq(fonte: Font, base_pos: Vector2, txt: String, tam: int, cor: Color) -> void:
	var tam_real := maxi(1, roundi(float(tam) * _sx))
	_textos.append([fonte, _pt(base_pos), txt, tam_real, cor, 0, Color.TRANSPARENT])

func desenhar(alvo: CanvasItem) -> void:
	if not _indices.is_empty():
		_mesh.clear_surfaces()
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = _verts
		arrays[Mesh.ARRAY_COLOR] = _cores
		arrays[Mesh.ARRAY_INDEX] = _indices
		_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		alvo.draw_mesh(_mesh, null)
	if _textos.is_empty():
		return
	# Agrupa por tamanho de fonte para minimizar trocas de atlas de glifos.
	_textos.sort_custom(func(a: Array, b: Array) -> bool: return int(a[3]) < int(b[3]))
	for t: Array in _textos:
		if int(t[5]) > 0:
			alvo.draw_string_outline(t[0], t[1], t[2], HORIZONTAL_ALIGNMENT_LEFT, -1, t[3], t[5], t[6])
		alvo.draw_string(t[0], t[1], t[2], HORIZONTAL_ALIGNMENT_LEFT, -1, t[3], t[4])
