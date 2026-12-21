## Assa o fundo da tela inicial na arena do jogo: arquibancadas, bandeiras, a plataforma do meio (sem carro:
## o carro equipado entra por cima, em scripts/vitrine.gd) e dois carros em rampas. Precisa de janela (renderiza).
## godot --path jogo --resolution 640x360 --script res://testes/fundo_menu.gd -- [--variante=a|b] [--com_carro] [--saida=x.jpg]
## Sem --saida grava menu/palco_<variante>.jpg. --com_carro poe o carro do meio (so para conferir o encaixe).
extends SceneTree

const Vitrine := preload("res://scripts/vitrine.gd")
const Arena := preload("res://scripts/arena.gd")

const ALTURA := 1080
const LUGAR := Vector2(48.0, 222.0) # centro da plataforma na arena (base 1, olhando para o paredao)

var arena: Node3D
var _rng := RandomNumberGenerator.new()

func _arg(nome: String, padrao: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % nome):
			return a.substr(nome.length() + 3)
	return padrao

func _initialize() -> void:
	_rodar.call_deferred()

func _mat(cor: Color, rug := 0.8, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = cor
	m.roughness = rug
	m.metallic = metal
	return m

func _bloco(pai: Node3D, tam: Vector3, pos: Vector3, mat: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	return Vitrine._bloco(pai, tam, pos, mat, rot)

## Arquibancada coberta com publico: degraus, assentos, gente colorida, telhado e faixa listrada.
func _arquibancada(pai: Node3D, t: Transform3D, largura: float) -> void:
	var a := Node3D.new()
	a.transform = t
	pai.add_child(a)
	var concreto := _mat(Color("9a8f86"), 0.9)
	var aco := _mat(Color("4a4f58"), 0.45, 0.8)
	var degraus := 7
	for i in degraus:
		var y := 0.55 * (i + 1)
		var z := -0.95 * i
		_bloco(a, Vector3(largura, y, 0.95), Vector3(0, y * 0.5, z), concreto)
		_bloco(a, Vector3(largura, 0.12, 0.35), Vector3(0, y + 0.06, z + 0.2), _mat(Color("2c6fd0") if i % 2 == 0 else Color("e9eef5"), 0.6))
		# publico: tronco e cabeca, cores sorteadas, alguns lugares vazios
		var x := -largura * 0.5 + 0.4
		while x < largura * 0.5 - 0.4:
			if _rng.randf() < 0.78:
				var cor := Color.from_hsv(_rng.randf(), _rng.randf_range(0.2, 0.6), _rng.randf_range(0.35, 0.85))
				_bloco(a, Vector3(0.42, 0.55, 0.3), Vector3(x, y + 0.4, z - 0.12), _mat(cor, 0.85))
				var cab := SphereMesh.new()
				cab.radius = 0.15
				cab.height = 0.3
				var mi := MeshInstance3D.new()
				mi.mesh = cab
				mi.material_override = _mat(Color.from_hsv(0.07, 0.45, _rng.randf_range(0.35, 0.8)), 0.7)
				mi.position = Vector3(x, y + 0.82, z - 0.12)
				a.add_child(mi)
			x += _rng.randf_range(0.5, 0.75)
	var topo := 0.55 * degraus
	var fundo_z := -0.95 * (degraus - 1)
	_bloco(a, Vector3(largura, topo + 0.6, 0.4), Vector3(0, (topo + 0.6) * 0.5, fundo_z - 0.7), concreto)
	# telhado em balanco sobre colunas
	var alto := topo + 3.6
	for k in 5:
		var x := -largura * 0.5 + 0.3 + k * (largura - 0.6) / 4.0
		_bloco(a, Vector3(0.22, alto, 0.22), Vector3(x, alto * 0.5, fundo_z - 0.9), aco)
		_bloco(a, Vector3(0.16, 0.16, 7.6), Vector3(x, alto - 0.2, fundo_z + 2.4), aco, Vector3(-8, 0, 0))
	_bloco(a, Vector3(largura + 0.6, 0.18, 7.8), Vector3(0, alto + 0.1, fundo_z + 2.4), _mat(Color("3a3f47"), 0.5, 0.6), Vector3(-8, 0, 0))
	# faixa listrada na frente do telhado
	var listras := int(largura / 1.2)
	for k in listras:
		var x := -largura * 0.5 + (k + 0.5) * largura / listras
		_bloco(a, Vector3(largura / listras, 0.75, 0.08), Vector3(x, alto - 0.75, fundo_z + 6.25), _mat(Color("d8322b") if k % 2 == 0 else Color("f4c21b"), 0.7))
	# holofotes
	for lado in [-1, 1]:
		_bloco(a, Vector3(0.2, 4.0, 0.2), Vector3(lado * (largura * 0.5 + 0.4), alto + 2.0, fundo_z - 0.9), aco)
		var luz := _bloco(a, Vector3(1.2, 0.8, 0.3), Vector3(lado * (largura * 0.5 + 0.4), alto + 4.1, fundo_z - 0.7), _mat(Color("2d3036"), 0.4, 0.7))
		luz.rotation_degrees = Vector3(-20, 0, 0)

## Mastro com bandeira vertical (estandarte), sem texto.
func _estandarte(pai: Node3D, pos: Vector3, cor: Color, faixa: Color) -> void:
	var aco := _mat(Color("50555e"), 0.4, 0.8)
	_bloco(pai, Vector3(0.14, 6.4, 0.14), pos + Vector3(0, 3.2, 0), aco)
	_bloco(pai, Vector3(1.4, 0.1, 0.1), pos + Vector3(0.7, 6.3, 0), aco)
	var pano := _bloco(pai, Vector3(1.35, 3.6, 0.04), pos + Vector3(0.72, 4.4, 0), _mat(cor, 0.85))
	pano.rotation_degrees = Vector3(0, 0, 0)
	_bloco(pai, Vector3(1.36, 0.35, 0.05), pos + Vector3(0.72, 3.4, 0), _mat(faixa, 0.85))
	_bloco(pai, Vector3(1.36, 0.18, 0.05), pos + Vector3(0.72, 5.8, 0), _mat(faixa, 0.85))

func _carro_em_rampa(pai: Node3D, nome: String, pos: Vector3, giro: float) -> void:
	var r := Vitrine.rampa()
	r.position = pos
	r.rotation_degrees.y = giro
	pai.add_child(r)
	var c := Vitrine.carro_3d(nome, false)
	if c:
		c.transform = Vitrine.pose_na_rampa()
		c.rotate_object_local(Vector3.UP, deg_to_rad(float(Vitrine.FRENTE.get(nome, 0.0))))
		r.add_child(c)

## Tira da foto o que a arena plantou no lugar do conjunto (arvores, cactos, bandeiras da base, moitas).
func _limpar(centro: Vector3, raio: float) -> void:
	var c2 := Vector2(centro.x, centro.z)
	for no in arena.find_children("*", "GeometryInstance3D", true, false):
		if no is MultiMeshInstance3D:
			var mm: MultiMesh = (no as MultiMeshInstance3D).multimesh
			if mm == null:
				continue
			for i in mm.instance_count:
				var g: Vector3 = (no as Node3D).global_transform * mm.get_instance_transform(i).origin
				if Vector2(g.x, g.z).distance_to(c2) < raio:
					mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ONE * 0.0001), mm.get_instance_transform(i).origin))
		elif no is VisualInstance3D:
			var caixa: AABB = (no as VisualInstance3D).get_aabb()
			var g := (no as Node3D).global_transform * caixa
			var meio := g.get_center()
			if g.size.length() < 30.0 and Vector2(meio.x, meio.z).distance_to(c2) < raio:
				(no as Node3D).visible = false

## Arte do cartao JOGAR ONLINE: dois carros do jogo lado a lado, de frente, na arena.
func _cartao() -> void:
	var lugar := Vector2(92.0, 206.0)
	var chao: float = arena.altura(lugar.x, lugar.y)
	var c := Node3D.new()
	c.position = Vector3(lugar.x, chao, lugar.y)
	c.rotation_degrees.y = Vitrine.PALCO_GIRO + 25.0
	root.add_child(c)
	_limpar(c.position, 18.0)
	var dados := [["carro", Vector3(-2.3, 0, 0.4), 205.0], ["razor", Vector3(2.5, 0, -1.6), 152.0]]
	for d in dados:
		var car := Vitrine.carro_3d(d[0], false)
		car.position = d[1]
		car.rotation_degrees.y = d[2]
		c.add_child(car)
	var vp := SubViewport.new()
	vp.size = Vector2i(960, 336)
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var cam := Camera3D.new()
	cam.fov = 38.0
	vp.add_child(cam)
	var xf := c.global_transform
	cam.look_at_from_position(xf * Vector3(0.4, 1.5, 9.5), xf * Vector3(0.2, 1.1, -0.5))
	cam.current = true
	for i in 40:
		await process_frame
	await RenderingServer.frame_post_draw
	var saida := _arg("saida", ProjectSettings.globalize_path("res://menu/cartao_online.jpg"))
	vp.get_texture().get_image().save_jpg(saida, 0.88)
	print("FUNDO ", saida)
	quit(0)

func _rodar() -> void:
	_rng.seed = 7
	var variante := _arg("variante", "a")
	arena = Arena.new()
	root.add_child(arena)
	for i in 5:
		await process_frame
	if "--cartao" in OS.get_cmdline_user_args():
		await _cartao()
		return
	var giro := Vitrine.PALCO_GIRO
	var chao: float = arena.altura(LUGAR.x, LUGAR.y)
	var conjunto := Node3D.new()
	conjunto.position = Vector3(LUGAR.x, chao, LUGAR.y)
	conjunto.rotation_degrees.y = giro
	root.add_child(conjunto)
	_limpar(conjunto.position, 34.0)
	conjunto.add_child(Vitrine.plataforma())
	if "--com_carro" in OS.get_cmdline_user_args():
		var nome_heroi := _arg("heroi", "carro")
		var heroi := Vitrine.carro_3d(nome_heroi, false)
		heroi.position = Vector3(0, Vitrine.DECK_Y, 0)
		heroi.rotation_degrees.y = Vitrine.CARRO_GIRO + float(Vitrine.FRENTE.get(nome_heroi, 0.0))
		conjunto.add_child(heroi)
	var lados: Array = Vitrine.RAMPAS[variante]
	_carro_em_rampa(conjunto, lados[0], Vector3(-6.4, 0, -11.5), 180.0 + 24.0)
	_carro_em_rampa(conjunto, lados[1], Vector3(6.6, 0, -12.5), 180.0 - 26.0)
	_arquibancada(conjunto, Transform3D(Basis(Vector3.UP, deg_to_rad(30)), Vector3(-24, 0, -18)), 18.0)
	_arquibancada(conjunto, Transform3D(Basis(Vector3.UP, deg_to_rad(-32)), Vector3(25, 0, -20)), 18.0)
	_estandarte(conjunto, Vector3(-15.5, 0, -6), Color("e2471f"), Color("ffc02a"))
	_estandarte(conjunto, Vector3(15.0, 0, -7), Color("d22d2d"), Color("ffc02a"))
	_estandarte(conjunto, Vector3(-5.5, 0, -19), Color("e8701c"), Color("ffffff"))
	_estandarte(conjunto, Vector3(5.0, 0, -21), Color("d22d2d"), Color("ffc02a"))
	var vp := SubViewport.new()
	vp.size = Vector2i(roundi(ALTURA * Vitrine.ASPECTO), ALTURA)
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var cam := Camera3D.new()
	cam.fov = Vitrine.FOV
	vp.add_child(cam)
	var xf := conjunto.global_transform
	cam.look_at_from_position(xf * Vitrine.CAMERA, xf * Vitrine.OLHAR)
	cam.current = true
	for i in 40:
		await process_frame
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	var saida := _arg("saida", ProjectSettings.globalize_path("res://menu/palco_%s.jpg" % variante))
	img.save_jpg(saida, 0.88)
	print("FUNDO ", saida, " ", img.get_size(), " chao ", chao)
	quit(0)
