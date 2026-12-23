## Marcas de pneu no chao (borracha escura no asfalto e sulcos na areia/lama/neve).
## Usa um buffer circular em um unico ImmediateMesh global ao carro: zero nos criados por quadro.
extends MeshInstance3D

const MAX_FATIAS := 220
const PASSO_MIN := 0.42

var _malha := ImmediateMesh.new()
var _mat := StandardMaterial3D.new()
# cada fatia: [p_esq, p_dir, cor] ou [] para cortar a fita quando o pneu para de derrapar
var _trilhas: Array = [[], [], [], []]
var _ultimo: Array[Vector3] = [Vector3.INF, Vector3.INF, Vector3.INF, Vector3.INF]
var _ativo: Array[bool] = [false, false, false, false]
var _sujo := false
var _redesenho := 0.0
var _limite := 220

func _init() -> void:
	_limite = 96 if preload("res://scripts/mobile.gd").ativo() else MAX_FATIAS

func _ready() -> void:
	top_level = true
	global_transform = Transform3D.IDENTITY
	mesh = _malha
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat.vertex_color_use_as_albedo = true
	_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	material_override = _mat

func limpar() -> void:
	for i in 4:
		_trilhas[i].clear()
		_ultimo[i] = Vector3.INF
		_ativo[i] = false
	_malha.clear_surfaces()
	_sujo = false

func registrar_roda(idx: int, contato: Vector3, normal: Vector3, eixo_lado: Vector3,
		largura: float, intensidade: float, superficie: StringName) -> void:
	if intensidade < 0.22:
		if _ativo[idx]:
			_trilhas[idx].append([])
			_ativo[idx] = false
		return
	var pos := contato + normal * 0.035
	if _ativo[idx] and pos.distance_squared_to(_ultimo[idx]) < PASSO_MIN * PASSO_MIN:
		return
	_ultimo[idx] = pos
	_ativo[idx] = true

	var cor := Color(0.08, 0.08, 0.09, clampf(intensidade * 0.58, 0.12, 0.55))
	match superficie:
		&"areia": cor = Color(0.38, 0.26, 0.15, clampf(intensidade * 0.55, 0.14, 0.50))
		&"lama": cor = Color(0.22, 0.15, 0.09, clampf(intensidade * 0.55, 0.14, 0.52))
		&"grama": cor = Color(0.28, 0.23, 0.14, clampf(intensidade * 0.42, 0.10, 0.40))
		&"neve": cor = Color(0.68, 0.75, 0.84, clampf(intensidade * 0.45, 0.10, 0.44))
		&"asfalto_molhado": cor = Color(0.04, 0.04, 0.06, clampf(intensidade * 0.30, 0.08, 0.28))
		&"agua":
			if _ativo[idx]:
				_trilhas[idx].append([])
				_ativo[idx] = false
			return

	var meia := eixo_lado.normalized() * (largura * 0.5)
	var lista: Array = _trilhas[idx]
	lista.append([pos - meia, pos + meia, cor])
	while lista.size() > _limite:
		lista.pop_front()
	_sujo = true

func _process(delta: float) -> void:
	if not _sujo:
		return
	if preload("res://scripts/mobile.gd").ativo():
		_redesenho -= delta
		if _redesenho > 0.0:
			return
		_redesenho = 1.0 / 30.0
	_sujo = false
	_malha.clear_surfaces()
	var desenhou := false
	for idx in 4:
		var lista: Array = _trilhas[idx]
		var n := lista.size()
		if n < 2:
			continue
		for k in range(n - 1):
			var a: Array = lista[k]
			var b: Array = lista[k + 1]
			if a.is_empty() or b.is_empty():
				continue
			if not desenhou:
				_malha.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
				desenhou = true
			# desaparece gradualmente nas pontas mais antigas do buffer
			var fade := clampf(float(k + _limite - n) / 28.0, 0.0, 1.0)
			var ca := Color(a[2].r, a[2].g, a[2].b, a[2].a * fade)
			var cb := Color(b[2].r, b[2].g, b[2].b, b[2].a * clampf(float(k + 1 + _limite - n) / 28.0, 0.0, 1.0))
			_malha.surface_set_color(ca)
			_malha.surface_add_vertex(a[0])
			_malha.surface_set_color(ca)
			_malha.surface_add_vertex(a[1])
			_malha.surface_set_color(cb)
			_malha.surface_add_vertex(b[0])

			_malha.surface_set_color(ca)
			_malha.surface_add_vertex(a[1])
			_malha.surface_set_color(cb)
			_malha.surface_add_vertex(b[1])
			_malha.surface_set_color(cb)
			_malha.surface_add_vertex(b[0])
	if desenhou:
		_malha.surface_end()
