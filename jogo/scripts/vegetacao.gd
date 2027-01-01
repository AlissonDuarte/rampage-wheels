## Vegetação agrupada por modelo e área, com LOD e atlas compartilhado.
extends RefCounted

const BLOCO := 64.0
const MODELOS := "res://modelos/deserto/%s.glb"

static var _copas: Dictionary = {}

var _pai: Node3D
var _natural: bool
var _rng := RandomNumberGenerator.new()
var _modelos := {} # nome -> Array[ArrayMesh]
var _lotes := {} # [malha, bloco_x, bloco_z] -> Array[Transform3D]
var _alcance := {} # malha -> distancia maxima de desenho (0 = sempre)
var _lod := {} # arvore/palmeira/pinheiro proxima -> malha LOD1 simplificada ao longe
var _mat_arvore := ShaderMaterial.new()
var _mat_distante := ShaderMaterial.new()
var _mat_cacto := ShaderMaterial.new()
var _mat_atlas := ShaderMaterial.new()
var _proprios := {} # malha -> material especifico

func _init(pai: Node3D, natural := false) -> void:
	_pai = pai
	_natural = natural
	_rng.seed = 99
	var movel := preload("res://scripts/mobile.gd").ativo()
	var sh_planta: Shader = load("res://shaders/planta.gdshader")
	_mat_arvore.shader = sh_planta
	if natural and not movel:
		_mat_arvore.set_shader_parameter("fibra", preload("res://texturas/casca_grao.jpg"))
		_mat_arvore.set_shader_parameter("detalhe", 1.0)
	_mat_arvore.set_shader_parameter("vento", 0.20)
	_mat_arvore.set_shader_parameter("altura_vento", 5.5)

	_mat_distante.shader = sh_planta
	_mat_distante.set_shader_parameter("vento", 0.12)

	_mat_cacto.shader = sh_planta
	if natural and not movel:
		_mat_cacto.set_shader_parameter("fibra", preload("res://texturas/casca_grao.jpg"))
		_mat_cacto.set_shader_parameter("detalhe", 0.46)
	_mat_cacto.set_shader_parameter("vento", 0.0)
	_mat_cacto.set_shader_parameter("altura_vento", 4.0)

	_mat_atlas.shader = load("res://shaders/planta_tex.gdshader")
	_mat_atlas.set_shader_parameter("albedo", load("res://texturas/deserto/veg_atlas.png"))
	_mat_atlas.set_shader_parameter("vento", 0.16)
	for mat in [_mat_arvore, _mat_distante, _mat_cacto, _mat_atlas]:
		mat.set_shader_parameter("visual_natural", natural)

	if natural:
		# Ramos e folíolos silhuetados no mesmo lote opaco.
		if _copas.is_empty():
			_copas = {
				"palmeira": [_palmeira(11, 7.6, 11), _palmeira(23, 9.0, 11), _palmeira(11, 7.8, 5)],
				"arvore": [_arvore(7, 56), _arvore(19, 56), _arvore(7, 21)],
				"pinheiro": [_pinheiro(8), _pinheiro(6), _pinheiro(4)],
			}
		for nome in _copas:
			var malhas: Array = _copas[nome]
			for m: ArrayMesh in malhas.slice(0, 2):
				_lod[m] = malhas[2]
				_add(nome, m, 0.0)
	else:
		for nome in ["palmeira", "arvore", "pinheiro"]:
			var longe := Formas.malha_glb(MODELOS % ("veg_%s_lod1" % nome))
			var variantes := ["a"] if nome == "pinheiro" else ["a", "b"]
			for variante in variantes:
				var m := Formas.malha_glb(MODELOS % ("veg_%s_%s" % [nome, variante]))
				_lod[m] = longe
				_add(nome, m, 0.0)

	# --- Cactos e suculentas opacos estilizados ---
	var sag_a := Formas.malha_glb(MODELOS % "veg_saguaro_a")
	var sag_b := Formas.malha_glb(MODELOS % "veg_saguaro_b")
	var palma := Formas.malha_glb(MODELOS % "veg_palma")
	var barril := Formas.malha_glb(MODELOS % "veg_barril")
	var agave := Formas.malha_glb(MODELOS % "veg_agave")
	for m in [sag_a, sag_b, palma, barril, agave]:
		_proprios[m] = _mat_cacto

	_add("saguaro", sag_a, 195.0)
	_add("saguaro", sag_b, 195.0)
	_add("palma", palma, 125.0)
	_add("barril", barril, 110.0)
	_add("agave", agave, 135.0)
	_add("iuca", agave, 145.0)
	_add("ocotillo", palma, 135.0)
	_add("ocotillo", sag_b, 135.0)

	# --- Atlas 2D 4x2 compartilhado (6 malhas cruzadas enxutas substituindo todos os 10 kits PSX) ---
	var card_capim := _carta_tufo(1, 0, 1.35, 0.95, 2, Color(1.0, 1.04, 0.94))
	var card_seco := _carta_tufo(2, 0, 1.25, 0.90, 2, Color(1.06, 0.98, 0.86))
	var card_samambaia := _carta_tufo(3, 0, 1.60, 1.15, 3, Color(1.02, 1.05, 0.95))
	var card_fronde := _carta_tufo(0, 0, 1.75, 1.25, 3, Color(1.02, 1.06, 0.94))
	var card_junco := _carta_tufo(0, 1, 1.55, 1.95, 2, Color(0.98, 1.04, 0.94))
	var card_moita := _carta_tufo(1, 1, 1.95, 1.45, 3, Color(1.02, 1.04, 0.96))
	var card_cipo := _carta_cipo(2, 1, 1.45, 2.0)
	var card_flor_deserto := _carta_tufo(3, 1, 1.30, 0.95, 2, Color(1.04, 0.98, 0.90))

	for m in [card_capim, card_seco, card_samambaia, card_fronde, card_junco, card_moita, card_cipo, card_flor_deserto]:
		_proprios[m] = _mat_atlas

	# Oasis / Selva (todas compartilhando 1 unica textura + 1 unico ShaderMaterial!)
	_add("capim", card_capim, 82.0)
	_add("mato", card_capim, 82.0)
	_add("mato_alto", card_capim, 88.0)
	_add("trevo", card_capim, 65.0)
	_add("samambaia", card_samambaia, 90.0)
	_add("erva", card_samambaia, 88.0)
	_add("samambaia_g", card_fronde, 95.0)
	_add("junco", card_junco, 105.0)
	_add("moita", card_moita, 115.0)
	_add("flor", card_moita, 75.0)
	_add("aster", card_moita, 75.0)
	_add("vara_ouro", card_moita, 82.0)
	_add("sumagre", card_moita, 100.0)
	_add("cipo", card_cipo, 115.0)

	# Deserto seco
	_add("capim_seco", card_seco, 82.0)
	_add("mato_seco", card_seco, 85.0)
	_add("galhada", card_seco, 85.0)
	_add("florzinha", card_flor_deserto, 75.0)

func _add(nome: String, malha: ArrayMesh, alcance: float) -> void:
	if not _modelos.has(nome):
		_modelos[nome] = []
	_modelos[nome].append(malha)
	_alcance[malha] = alcance

func _vertice_planta(st: SurfaceTool, pos: Vector3, normal: Vector3, cor: Color) -> void:
	st.set_color(cor)
	st.set_normal(normal)
	st.add_vertex(pos)

func _foliolo(st: SurfaceTool, base: Vector3, ponta: Vector3, largura: float, cor: Color) -> void:
	var eixo := ponta - base
	var lado := eixo.cross(Vector3.UP).normalized() * largura * 0.5
	var cima := lado.cross(eixo).normalized()
	if cima.y < 0.0:
		cima = -cima
	var normal := (cima + Vector3.UP * 0.65).normalized()
	var meio := base + eixo * 0.46 + normal * largura * 0.20
	for pos in [base, meio + lado, meio - lado, meio + lado, ponta, meio - lado]:
		_vertice_planta(st, pos, normal, cor)

func _galho(st: SurfaceTool, inicio: Vector3, fim: Vector3, r0: float, r1: float, lados: int, cor: Color) -> void:
	var eixo := (fim - inicio).normalized()
	var x := eixo.cross(Vector3.FORWARD if absf(eixo.z) < 0.9 else Vector3.RIGHT).normalized()
	var y := eixo.cross(x)
	for i in lados:
		var a := TAU * i / lados
		var b := TAU * (i + 1) / lados
		var n := x * cos(a) + y * sin(a)
		var m := x * cos(b) + y * sin(b)
		for ponta in [[inicio, n, r0], [fim, n, r1], [fim, m, r1], [inicio, n, r0], [fim, m, r1], [inicio, m, r0]]:
			_vertice_planta(st, ponta[0] + ponta[1] * ponta[2], ponta[1], cor)

func _palmeira(semente: int, altura: float, pares: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = semente
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var curva := Vector3(rng.randf_range(-1.1, 1.1), 0.0, rng.randf_range(-1.1, 1.1))
	var topo := Vector3(0, -0.28, 0)
	const ANEIS := 12
	for i in ANEIS:
		var t := float(i + 1) / ANEIS
		var p := Vector3.UP * (t * altura) + curva * t * t
		var raio := lerpf(0.36, 0.20, t)
		var cor := Color("8b745e") if i % 2 == 0 else Color("74604b")
		_galho(st, topo, p, raio * 0.91, raio * 1.08, 7, cor.srgb_to_linear())
		topo = p
	var frondes := 12 if pares > 8 else 10
	for i in frondes:
		var az := TAU * i / frondes + rng.randf_range(-0.13, 0.13)
		var dir := Vector3(cos(az), 0, sin(az))
		var lado := dir.cross(Vector3.UP)
		var alta := i % 2 == 0
		var distancia := rng.randf_range(3.5, 4.8)
		var sobe := 2.9 if alta else 1.35
		var cai := 3.3 if alta else 3.1
		var anterior := topo
		for j in range(1, pares + 1):
			var t := float(j) / pares
			var centro := topo + dir * (distancia * t) + Vector3.UP * (sobe * t - cai * t * t)
			_foliolo(st, anterior, centro, 0.12 * (1.16 - t), Color("68784b").srgb_to_linear())
			var abertura := (0.38 + sin(t * 2.75) * 0.69) * rng.randf_range(0.86, 1.16)
			var tom := Color("387446").lerp(Color("79934d"), rng.randf_range(0.15, 0.8))
			for sentido in [-1.0, 1.0]:
				var ponta: Vector3 = centro + (lado * sentido + dir * 0.49 - Vector3.UP * (0.15 + t * 0.36)) * abertura
				_foliolo(st, centro, ponta, 0.22 if pares > 8 else 0.43, tom.srgb_to_linear())
			anterior = centro
	return _malha_planta(st)

func _pinheiro(pontas: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const ALTURA := 7.8
	_galho(st, Vector3.DOWN * 0.25, Vector3.UP * (ALTURA * 0.93), 0.29, 0.056, 6, Color("6a5949").srgb_to_linear())
	for i in 7:
		var t := float(i) / 6.0
		var altura := lerpf(1.25, 7.10, t)
		var alcance := lerpf(2.48, 0.50, t)
		var giro := i * 0.71
		var agulhas := Color("49705b").srgb_to_linear()
		var neve := Color("e8eef2").srgb_to_linear()
		_camada_pinheiro(st, pontas * 2, altura, alcance, giro, agulhas)
		_camada_pinheiro(st, pontas * 2, altura + alcance * 0.27, alcance * 0.81, giro, neve)
	return _malha_planta(st)

func _camada_pinheiro(st: SurfaceTool, pontas: int, altura: float, raio: float, giro: float, cor: Color) -> void:
	var borda: Array[Vector3] = []
	for j in pontas:
		var a := TAU * j / pontas + giro
		var irregular := 0.94 + sin(a * 3.0 + giro) * 0.11
		var alcance := raio * irregular * (1.0 if j % 2 == 0 else 0.59)
		borda.append(Vector3(cos(a) * alcance, altura - raio * (0.08 if j % 2 == 0 else 0.0), sin(a) * alcance))
	var pico := Vector3.UP * (altura + raio * 0.69)
	for j in pontas:
		var a := borda[j]
		var b := borda[(j + 1) % pontas]
		var n := (b - pico).cross(a - pico).normalized()
		var normal := (n * signf(n.y) + Vector3.UP * 0.65).normalized()
		_vertice_planta(st, pico, Vector3.UP, cor.lightened(0.065))
		_vertice_planta(st, a, normal, cor)
		_vertice_planta(st, b, normal, cor)

func _arvore(semente: int, folhas: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = semente
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var madeira := Color("71604b").srgb_to_linear()
	var forquilha := Vector3(rng.randf_range(-0.25, 0.25), 2.9, rng.randf_range(-0.25, 0.25))
	_galho(st, Vector3.DOWN * 0.3, forquilha, 0.51, 0.29, 8, madeira)
	for i in 6:
		var a := TAU * i / 5.0 + rng.randf_range(-0.26, 0.26)
		var ramo := forquilha + Vector3(cos(a) * 2.1, rng.randf_range(1.3, 2.6), sin(a) * 2.1) if i < 5 else forquilha + Vector3.UP * 3.25
		_galho(st, forquilha, ramo, 0.17, 0.045, 5, madeira)
		var centro := ramo + Vector3.UP * 0.33
		for j in folhas:
			var d := Vector3(rng.randfn(), rng.randfn(), rng.randfn()).normalized()
			var p := centro + d * Vector3(1.7, 1.23, 1.7) * rng.randf_range(0.33, 1.0)
			var ponta := p + (d + Vector3(rng.randf_range(-0.4, 0.4), 0.42, rng.randf_range(-0.4, 0.4))) * rng.randf_range(0.52, 1.05)
			var cor := Color("375333").lerp(Color("839851"), rng.randf_range(0.0, 0.78) + maxf(0.0, d.y) * 0.22)
			_foliolo(st, p, ponta, 0.48 if folhas > 45 else 0.74, cor.srgb_to_linear())
	return _malha_planta(st)

func _malha_planta(st: SurfaceTool) -> ArrayMesh:
	st.index()
	return st.commit()

## Cartoes cruzados leves ancorados no chao, lendo celula (col, row) do atlas 4x2 com margem de seguranca.
func _carta_tufo(col: int, row: int, largura: float, altura: float, placas: int, tom: Color) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pad := 0.014
	var u0 := (float(col) + pad) / 4.0
	var u1 := (float(col + 1) - pad) / 4.0
	var v_top := (float(row) + pad) / 2.0
	var v_bot := (float(row + 1) - pad) / 2.0
	var hw := largura * 0.5
	var y0 := -0.04
	var y1 := altura
	for k in placas:
		var ang := PI * float(k) / float(placas)
		var dir := Vector3(cos(ang), 0.0, sin(ang))
		var n := Vector3(-dir.z, 0.35, dir.x).normalized()
		var a := -dir * hw + Vector3(0.0, y0, 0.0)
		var b := dir * hw + Vector3(0.0, y0, 0.0)
		var c := dir * hw + Vector3(0.0, y1, 0.0)
		var d := -dir * hw + Vector3(0.0, y1, 0.0)
		for v in [
			[a, Vector2(u0, v_bot)], [b, Vector2(u1, v_bot)], [c, Vector2(u1, v_top)],
			[a, Vector2(u0, v_bot)], [c, Vector2(u1, v_top)], [d, Vector2(u0, v_top)],
		]:
			st.set_normal(n)
			st.set_color(tom)
			st.set_uv(v[1])
			st.add_vertex(v[0])
	return st.commit()

## Cipo pendurado ancorado no topo (y = 0 desce ate -altura).
func _carta_cipo(col: int, row: int, largura: float, altura: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pad := 0.014
	var u0 := (float(col) + pad) / 4.0
	var u1 := (float(col + 1) - pad) / 4.0
	var v_top := (float(row) + pad) / 2.0
	var v_bot := (float(row + 1) - pad) / 2.0
	var hw := largura * 0.5
	var tom := Color(0.95, 1.02, 0.92)
	for k in 2:
		var ang := PI * 0.5 * float(k)
		var dir := Vector3(cos(ang), 0.0, sin(ang))
		var n := Vector3(-dir.z, 0.25, dir.x).normalized()
		var a := -dir * hw + Vector3(0.0, -altura, 0.0)
		var b := dir * hw + Vector3(0.0, -altura, 0.0)
		var c := dir * hw
		var d := -dir * hw
		for v in [
			[a, Vector2(u0, v_bot)], [b, Vector2(u1, v_bot)], [c, Vector2(u1, v_top)],
			[a, Vector2(u0, v_bot)], [c, Vector2(u1, v_top)], [d, Vector2(u0, v_top)],
		]:
			st.set_normal(n)
			st.set_color(tom)
			st.set_uv(v[1])
			st.add_vertex(v[0])
	return st.commit()

func plantar(nome: String, pos: Vector3, escala := 1.0, giro := -1.0) -> void:
	var lista: Array = _modelos[nome]
	var b := Vector2i(floori(pos.x / BLOCO), floori(pos.z / BLOCO))
	var malha: ArrayMesh = lista[posmod(b.x * 7 + b.y * 13 + _rng.randi() % 3, lista.size())]
	var g := _rng.randf() * TAU if giro < 0.0 else giro
	var chave := [malha, b.x, b.y]
	if not _lotes.has(chave):
		_lotes[chave] = []
	_lotes[chave].append(Transform3D(Basis(Vector3.UP, g).scaled(Vector3.ONE * escala), pos))

## Cria um MultiMesh por modelo e bloco (com LOD1 automatico nas arvores); chamar depois de plantar tudo.
func fechar() -> void:
	var movel := preload("res://scripts/mobile.gd").ativo()
	for chave in _lotes:
		var lista: Array = _lotes[chave]
		var centro := Vector3.ZERO
		for t in lista:
			centro += t.origin
		centro /= lista.size()
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = chave[0]
		mm.instance_count = lista.size()
		var dados := PackedFloat32Array()
		dados.resize(lista.size() * 12)
		for i in lista.size():
			var t: Transform3D = lista[i]
			var o := t.origin - centro
			var bx := t.basis.x
			var by := t.basis.y
			var bz := t.basis.z
			dados[i * 12 + 0] = bx.x
			dados[i * 12 + 1] = by.x
			dados[i * 12 + 2] = bz.x
			dados[i * 12 + 3] = o.x
			dados[i * 12 + 4] = bx.y
			dados[i * 12 + 5] = by.y
			dados[i * 12 + 6] = bz.y
			dados[i * 12 + 7] = o.y
			dados[i * 12 + 8] = bx.z
			dados[i * 12 + 9] = by.z
			dados[i * 12 + 10] = bz.z
			dados[i * 12 + 11] = o.z
		mm.buffer = dados
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = _proprios.get(chave[0], _mat_arvore)
		mmi.position = centro
		var alcance: float = _alcance[chave[0]]
		if _lod.has(chave[0]):
			var perto := (48.0 if movel else 85.0) if _natural else (75.0 if movel else 115.0)
			var troca := perto + BLOCO * 0.5
			mmi.visibility_range_end = troca
			var mm_longe := MultiMesh.new()
			mm_longe.transform_format = MultiMesh.TRANSFORM_3D
			mm_longe.mesh = _lod[chave[0]]
			mm_longe.instance_count = lista.size()
			mm_longe.buffer = dados
			var mmi_longe := MultiMeshInstance3D.new()
			mmi_longe.multimesh = mm_longe
			mmi_longe.material_override = _mat_distante if _natural else _mat_arvore
			mmi_longe.position = centro
			mmi_longe.visibility_range_begin = troca
			mmi_longe.visibility_range_end = (170.0 if movel else 265.0) + BLOCO * 0.5
			mmi_longe.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_pai.add_child(mmi_longe)
		if alcance > 0.0:
			mmi.visibility_range_end = alcance * (0.62 if movel else 1.0) + BLOCO * 0.5
			if alcance < 160.0:
				mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_pai.add_child(mmi)
	_lotes.clear()
