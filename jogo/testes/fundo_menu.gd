## Fotografa os carros da tela inicial com fundo transparente, na mesma camera da arte do deserto do dono
## (arte/tela_inicial/originais/fundo_deserto.png): a camera foi calculada pelos quatro cantos da plataforma da arte.
## Precisa de janela (renderiza); o menu so usa as imagens prontas.
## godot --path jogo --windowed --resolution 320x180 --script res://testes/fundo_menu.gd -- --pasta=<tmp> [--so=a,b,carro:padrao]
## Por item saem <nome>.png (carro) e <nome>_s0/_s1.png (piso branco sem/com o carro: a razao e a sombra), e bocas.json
## (pixel do escape). Depois: python arte/tela_inicial/palco_pos.py <tmp> (junta com a arte, cor, fumaca -> menu/palco).
extends SceneTree

const Vitrine := preload("res://scripts/vitrine.gd")
const Skins := preload("res://scripts/skins.gd")
const Escapes := preload("res://scripts/escapes.gd")
const ARTE := Vector2(1344, 756) # pixels da arte
const FOV := 38.13 # vertical, na arte
const PITCH := -2.527
const PISO := -3.0 # piso da plataforma em relacao a camera (camera na origem)
const MEIO := Vector3(-0.6, PISO, -13.6) # apoio do carro: meio da plataforma, puxado para a frente (longe do logo)
const GIRO := 150.6 # graus: frente do carro para a rampinha da arte
# tamanho na arte (px): largura e altura maximas do carro em destaque
const MAX := Vector2(450, 304)
# carros das rampas do fundo: pixel de apoio, distancia, para onde olha, tamanho em px de altura
const RAMPAS := [[Vector2(418, 412), 31.0, Vector3(0.62, -0.17, 0.66), 104.0], [Vector2(935, 414), 31.0, Vector3(-0.70, -0.17, 0.62), 104.0]]

var cam: Camera3D
var vp: SubViewport
var pasta := ""
var sol: DirectionalLight3D
var env: Environment
var bocas := {}

func _arg(nome: String, padrao: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % nome):
			return a.substr(nome.length() + 3)
	return padrao

func _initialize() -> void:
	_rodar.call_deferred()

func _carro(nome: String, skin: String) -> Node3D:
	var perfil: GDScript = load("res://scripts/perfil.gd")
	var antes: Dictionary = perfil.skins.duplicate()
	perfil.skins[nome] = skin # so na memoria: este script nunca salva o perfil
	var c := Vitrine.carro_3d(nome)
	perfil.skins = antes
	return c

## Altura do ponto mais baixo do carro (rodas/esteira): ele pousa no chao em vez de flutuar na altura da suspensao.
func _base(c: Node3D) -> float:
	return _caixa(c).position.y * c.scale.y

func _caixa(c: Node3D) -> AABB:
	var total := AABB()
	for no in c.find_children("*", "MeshInstance3D", true, false):
		var mi := no as MeshInstance3D
		if mi.mesh == null or not mi.visible:
			continue
		var t := mi.transform
		var p: Node = mi.get_parent()
		while p != c and p is Node3D:
			t = (p as Node3D).transform * t
			p = p.get_parent()
		# pelos vertices: a caixa da peca girada sobra e deixava o carro no ar
		for sup in mi.mesh.get_surface_count():
			var vs: PackedVector3Array = mi.mesh.surface_get_arrays(sup)[Mesh.ARRAY_VERTEX]
			for i in range(0, vs.size(), 3):
				var v := t * vs[i]
				total = AABB(v, Vector3.ZERO) if total.size == Vector3.ZERO and total.position == Vector3.ZERO else total.expand(v)
	return total

## Sombra de contato: mancha macia embaixo do carro (na foto o SSAO sozinho deixava as rodas soltas do piso).
func _contato(c: Node3D) -> void:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	g.colors = PackedColorArray([Color(0, 0, 0, 0.88), Color(0, 0, 0, 0.62), Color(0, 0, 0, 0)])
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(0.5, 0.0)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_texture = t
	m.albedo_color = Color(0.10, 0.05, 0.03, 0.95)
	var caixa := _caixa(c)
	var chao := caixa.position.y + 0.02
	var meio := caixa.get_center()
	var manchas := [[meio.x, meio.z, caixa.size.x * 1.15, caixa.size.z * 1.0]]
	for sx in [-1, 1]: # uma por roda
		for sz in [-1, 1]:
			manchas.append([meio.x + sx * caixa.size.x * 0.37, meio.z + sz * caixa.size.z * 0.30, caixa.size.x * 0.42, caixa.size.z * 0.34])
	for k in manchas:
		var q := PlaneMesh.new()
		q.size = Vector2(k[2], k[3])
		var mi := Formas.no(c, q, m, Vector3(k[0], chao, k[1]))
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.set_meta("mancha", true)
		chao += 0.002

## Pixel da arte de um ponto do mundo.
func _px(p: Vector3) -> Vector2:
	return cam.unproject_position(p) * ARTE.y / float(vp.size.y)

## Caixa do carro na tela (px da arte), pelos cantos da caixa dele.
func _na_tela(c: Node3D) -> Rect2:
	var cx := _caixa(c)
	var r := Rect2(_px(c.global_transform * cx.position), Vector2.ZERO)
	for i in 8:
		r = r.expand(_px(c.global_transform * cx.get_endpoint(i)))
	return r

func _piso(t: Transform3D, tam: float) -> MeshInstance3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.3, 0.3, 0.3)
	m.roughness = 1.0
	m.metallic_specular = 0.0
	var p := PlaneMesh.new()
	p.size = Vector2.ONE * tam
	var mi := Formas.no(vp, p, m)
	mi.global_transform = t
	return mi

func _tirar(nome: String) -> void:
	for i in 6:
		await process_frame
	await RenderingServer.frame_post_draw
	vp.get_texture().get_image().save_png(pasta.path_join(nome + ".png"))

## Tres fotos: carro sozinho, piso branco sem e com o carro (so a sombra dele).
func _fotos(nome: String, carros: Array, pisos: Array) -> void:
	for p in pisos:
		p.visible = false
	await _tirar(nome)
	var luz := env.ambient_light_energy
	env.ambient_light_energy = 0.22 # sombra funda, mas nao preta
	for p in pisos:
		p.visible = true
	for c in carros:
		c.visible = false
	await _tirar(nome + "_s0")
	for c in carros:
		c.visible = true
		_contato(c)
		for no in c.find_children("*", "GeometryInstance3D", true, false):
			if not no.has_meta("mancha"):
				no.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	await _tirar(nome + "_s1")
	env.ambient_light_energy = luz
	for n in carros + pisos:
		n.free()
	print("FUNDO ", nome)

func _luz() -> void:
	env = Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	# luz ambiente e reflexos vem da propria arte, espelhada em volta: o carro pega as cores do lugar
	var a := Image.load_from_file(ProjectSettings.globalize_path("res://").path_join("../arte/tela_inicial/originais/fundo_deserto.png"))
	a.convert(Image.FORMAT_RGB8)
	a.resize(512, 288)
	var e := a.duplicate()
	e.flip_x()
	var pano := Image.create(1024, 512, false, Image.FORMAT_RGB8)
	# horizonte da arte (linha 126 de 288) no meio do panorama
	for y in 512:
		var o := clampi(126 + int((y - 256) * 0.72), 0, 287)
		pano.blit_rect(e, Rect2i(256, o, 256, 1), Vector2i(0, y))
		pano.blit_rect(a, Rect2i(0, o, 512, 1), Vector2i(256, y))
		pano.blit_rect(e, Rect2i(0, o, 256, 1), Vector2i(768, y))
	pano.generate_mipmaps()
	var pm := PanoramaSkyMaterial.new()
	pm.panorama = ImageTexture.create_from_image(pano)
	var sky := Sky.new()
	sky.sky_material = pm
	sky.radiance_size = Sky.RADIANCE_SIZE_256
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 1.2
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.0
	env.tonemap_white = 3.0
	env.ssao_enabled = true
	env.ssao_radius = 0.7
	env.ssao_intensity = 1.6
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)
	# sol baixo, da esquerda e um pouco por tras, como na arte
	sol = DirectionalLight3D.new()
	sol.rotation_degrees = Vector3(-34, -98, 0)
	sol.light_color = Color("ffd2a0")
	sol.light_energy = 2.5
	sol.light_angular_distance = 1.5
	sol.shadow_enabled = true
	sol.shadow_blur = 1.6
	sol.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sol.directional_shadow_max_distance = 45.0
	vp.add_child(sol)
	for d in [[Vector3(-14, -150, 0), Color("ffb877"), 1.3], [Vector3(-24, -20, 0), Color("ffe9d6"), 0.45]]: # contraluz e preenchimento
		var l := DirectionalLight3D.new()
		l.rotation_degrees = d[0]
		l.light_color = d[1]
		l.light_energy = d[2]
		vp.add_child(l)

func _rodar() -> void:
	pasta = _arg("pasta", OS.get_user_data_dir().path_join("palco"))
	DirAccess.make_dir_recursive_absolute(pasta)
	vp = SubViewport.new()
	vp.size = Vector2i(3154, 1774) # 2x a imagem final: palco_pos.py reduz (bordas lisas)
	vp.transparent_bg = true
	vp.own_world_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	RenderingServer.directional_shadow_atlas_set_size(4096, true)
	RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_ULTRA)
	root.add_child(vp)
	cam = Camera3D.new()
	cam.fov = FOV
	cam.rotation_degrees.x = PITCH
	cam.far = 200.0
	vp.add_child(cam)
	cam.current = true
	_luz()
	await process_frame
	var so := _arg("so", "").split(",", false)
	for v in Vitrine.RAMPAS:
		if not so.is_empty() and not v in so:
			continue
		var carros := []
		var pisos := []
		for i in 2:
			var r: Array = RAMPAS[i]
			var c := _carro(Vitrine.RAMPAS[v][i], "padrao")
			vp.add_child(c)
			var onde: Vector3 = cam.project_position(r[0] * vp.size.y / ARTE.y, r[1])
			var b := Basis.looking_at((r[2] as Vector3).normalized())
			c.global_transform = Transform3D(b, onde)
			var k: float = r[3] / _na_tela(c).size.y
			c.global_transform = Transform3D(b.scaled_local(Vector3.ONE * k), onde - b.y * _caixa(c).position.y * k)
			pisos.append(_piso(Transform3D(b, onde), 9.0))
			carros.append(c)
		await _fotos("palco_" + v, carros, pisos)
	for nome in Vitrine.VARIANTE:
		for sk in Skins.do_carro(nome):
			if not so.is_empty() and not ("%s:%s" % [nome, sk.id]) in so:
				continue
			var c := _carro(nome, sk.id)
			vp.add_child(c)
			c.rotation_degrees.y = GIRO
			c.position = MEIO
			for k in 3: # escala ate caber em MAX
				var t := _na_tela(c).size
				c.scale *= minf(MAX.x / t.x, MAX.y / t.y)
				var cx := _caixa(c)
				var meio := c.basis * cx.get_center()
				c.position = Vector3(MEIO.x - meio.x, PISO - cx.position.y * c.scale.y, MEIO.z - meio.z)
			var chave := "heroi_%s_%s" % [nome, sk.id]
			bocas[chave] = _boca(c, nome)
			await _fotos(chave, [c], [_piso(Transform3D(Basis(), MEIO), 14.0)])
	var f := FileAccess.open(pasta.path_join("bocas_%d.json" % OS.get_process_id()), FileAccess.WRITE)
	f.store_string(JSON.stringify(bocas))
	quit(0)

## Pixel (na arte) da ponta do escape mais a direita na tela.
func _boca(c: Node3D, nome: String) -> Array:
	var cx := _caixa(c)
	var melhor := Vector2(-1, 0)
	for lado in [1.0, -1.0]:
		var p := Vector3(cx.get_center().x + lado * cx.size.x * 0.36, cx.position.y + cx.size.y * 0.42, cx.end.z)
		if Escapes.CANOS.has(nome):
			var k: Vector3 = Escapes.CANOS[nome].centro
			p = Vector3(k.x * lado, k.y, k.z)
		var q := _px(c.global_transform * p)
		if q.x > melhor.x:
			melhor = q
	return [melhor.x, melhor.y]
