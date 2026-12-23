## Fotografa todos os carros e skins para o podio do resultado: camera quase na altura do piso, como a dos pedestais da
## arte (menu/fim/fundo_podio.jpg). Precisa de janela (renderiza); o jogo so usa as imagens prontas.
## godot --path jogo --windowed --resolution 320x180 --script res://testes/fotos_podio.gd -- --pasta=<tmp> [--so=carro:padrao]
## Por item saem <carro>_<skin>.png e <carro>_<skin>_s.png (so a sombra de contato, na mesma camera).
## Depois: python arte/fim_partida/carros_podio.py <tmp>   Skin nova: rodar os dois de novo.
extends "res://testes/fundo_menu.gd"

const ALTURA := 3.2 # graus da camera acima do piso
const FRENTE := -130.0 # frente do carro para a direita e para quem olha
const LONGE := 30.0
const ENCOSTA := 0.07 # vertices ate esta altura (fracao do carro) tocam o piso

func _rodar() -> void:
	pasta = _arg("pasta", OS.get_user_data_dir().path_join("podio"))
	DirAccess.make_dir_recursive_absolute(pasta)
	vp = SubViewport.new()
	vp.size = Vector2i(2048, 1400)
	vp.transparent_bg = true
	vp.own_world_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	cam = Camera3D.new()
	cam.fov = 9.0
	vp.add_child(cam)
	cam.current = true
	_luz()
	sol.shadow_enabled = false
	# de frente para o carro: a arte tem o sol atras, a esquerda, e os holofotes dos pedestais na frente
	for d in [[Vector3(-28, -32, 0), Color("fff1df"), 0.95], [Vector3(-8, 38, 0), Color("ffdcb4"), 0.4]]:
		var l := DirectionalLight3D.new()
		l.rotation_degrees = d[0]
		l.light_color = d[1]
		l.light_energy = d[2]
		vp.add_child(l)
	await process_frame
	var so := _arg("so", "").split(",", false)
	for nome in Vitrine.VARIANTE:
		for sk in Skins.do_carro(nome):
			if not so.is_empty() and not ("%s:%s" % [nome, sk.id]) in so:
				continue
			var c := _carro(nome, sk.id)
			vp.add_child(c)
			c.rotation_degrees.y = FRENTE
			var cx := _caixa(c)
			c.scale *= 3.0 / cx.size.length()
			var meio := c.basis * cx.get_center()
			c.position = Vector3(-meio.x, -(c.basis * cx.position).y, -meio.z)
			var alvo := Vector3(0, cx.size.y * c.scale.y * 0.5, 0)
			var a := deg_to_rad(ALTURA)
			cam.look_at_from_position(alvo + Vector3(0, sin(a), cos(a)) * LONGE, alvo)
			await _tirar("%s_%s" % [nome, sk.id])
			for no in c.find_children("*", "GeometryInstance3D", true, false):
				no.visible = false
			_contato(c)
			await _tirar("%s_%s_s" % [nome, sk.id])
			c.free()
			print("PODIO ", nome, " ", sk.id)
	quit(0)

## Sombra de contato: uma mancha larga e fraca embaixo do carro e uma escura onde cada roda (ou ponta de esteira) toca o piso.
func _contato(c: Node3D) -> void:
	var cx := _caixa_de(c, INF)
	var pes := _caixa_de(c, cx.position.y + cx.size.y * ENCOSTA)
	var meio := pes.get_center()
	var chao := cx.position.y
	_mancha(c, Vector3(meio.x, chao, meio.z), Vector2(pes.size.x * 1.25, pes.size.z * 1.22), 0.8, 0.45)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var pe := _caixa_de(c, cx.position.y + cx.size.y * ENCOSTA, meio, Vector2(sx, sz))
			var m := pe.get_center()
			chao += 0.001
			_mancha(c, Vector3(m.x, chao, m.z), Vector2(maxf(pe.size.x, 0.2) * 1.7, maxf(pe.size.z, 0.2) * 1.7), 1.0, 0.6)

func _mancha(c: Node3D, onde: Vector3, tam: Vector2, forca: float, miolo: float) -> void:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, miolo, 1.0])
	g.colors = PackedColorArray([Color(0, 0, 0, forca), Color(0, 0, 0, forca * 0.72), Color(0, 0, 0, 0)])
	var t := GradientTexture2D.new()
	t.gradient = g
	t.width = 256
	t.height = 256
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(0.5, 0.0)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_texture = t
	var q := PlaneMesh.new()
	q.size = tam
	Formas.no(c, q, m, onde).set_meta("mancha", true)

## Caixa dos vertices ate a altura `ate`; com `lado`, so os daquele quadrante em volta de `meio`.
func _caixa_de(c: Node3D, ate: float, meio := Vector3.ZERO, lado := Vector2.ZERO) -> AABB:
	var total := AABB()
	var tem := false
	for no in c.find_children("*", "MeshInstance3D", true, false):
		var mi := no as MeshInstance3D
		if mi.mesh == null or mi.has_meta("mancha") or mi.name == "elo":
			continue
		var t := mi.transform
		var p: Node = mi.get_parent()
		while p != c and p is Node3D:
			t = (p as Node3D).transform * t
			p = p.get_parent()
		for sup in mi.mesh.get_surface_count():
			for v0 in (mi.mesh.surface_get_arrays(sup)[Mesh.ARRAY_VERTEX] as PackedVector3Array):
				var v: Vector3 = t * v0
				if v.y > ate or (v.x - meio.x) * lado.x < 0.0 or (v.z - meio.z) * lado.y < 0.0:
					continue
				total = total.expand(v) if tem else AABB(v, Vector3.ZERO)
				tem = true
	return total
