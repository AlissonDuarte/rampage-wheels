## Fotos dos carros do podio: cada um (modelo e skin da partida) e desenhado uma vez num palco 3D proprio, recortado e
## devolvido como textura. Depois disso o resultado nao gasta mais nada com 3D.
extends RefCounted

const Vitrine := preload("res://scripts/vitrine.gd")
const TAM := Vector2i(720, 460) # uns 3x o tamanho na tela
const GIRO := -2.28 # de frente, virado para a direita, como na arte
const QUADROS := 5 # o reflexo do ceu precisa de alguns quadros

## carros = [{"arq", "skin"}]; devolve uma textura (ou null) para cada um. `pai` precisa estar na arvore.
static func fotos(pai: Node, carros: Array) -> Array:
	var saida := []
	saida.resize(carros.size())
	if DisplayServer.get_name() == "headless":
		return saida
	var palcos := []
	for c in carros:
		var carro: Node3D = Vitrine.carro_3d(c.arq, true, c.skin) if c.arq != "" else null
		palcos.append(_palco(pai, carro) if carro else null)
	for i in QUADROS:
		await RenderingServer.frame_post_draw
		if not is_instance_valid(pai) or not pai.is_inside_tree():
			return saida
	for i in palcos.size():
		if palcos[i] == null:
			continue
		var im: Image = palcos[i].get_texture().get_image()
		palcos[i].queue_free()
		if im == null or im.is_empty():
			continue
		var usado := im.get_used_rect()
		if usado.size.x < 8 or usado.size.y < 8:
			continue
		im = im.get_region(usado)
		im.generate_mipmaps()
		saida[i] = ImageTexture.create_from_image(im)
	return saida

static func _palco(pai: Node, carro: Node3D) -> SubViewport:
	var vp := SubViewport.new()
	vp.size = TAM
	vp.own_world_3d = true
	vp.transparent_bg = true
	vp.msaa_3d = Viewport.MSAA_DISABLED # a foto e reduzida na tela, isso ja alisa as bordas
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	pai.add_child(vp)
	vp.add_child(carro)
	carro.rotation.y = GIRO
	var ceu_m := ProceduralSkyMaterial.new()
	ceu_m.sky_top_color = Color("8fa3bd")
	ceu_m.sky_horizon_color = Color("ffd7a3")
	ceu_m.ground_horizon_color = Color("c98a55")
	ceu_m.ground_bottom_color = Color("4a2f20")
	var ceu := Sky.new()
	ceu.sky_material = ceu_m
	ceu.radiance_size = Sky.RADIANCE_SIZE_64
	var e := Environment.new()
	e.sky = ceu
	e.background_mode = Environment.BG_CLEAR_COLOR
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.ambient_light_energy = 0.8
	e.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	e.tonemap_mode = Environment.TONE_MAPPER_ACES
	e.tonemap_exposure = 1.05
	var w := WorldEnvironment.new()
	w.environment = e
	vp.add_child(w)
	_luz(vp, Vector3(-0.5, 1.0, 0.85), Color("fff0dc"), 1.5)
	_luz(vp, Vector3(-0.8, 0.5, -1.0), Color("ffb768"), 2.0) # o sol da arte, por tras a esquerda
	_luz(vp, Vector3(1.0, 0.4, 0.3), Color("bfe0ff"), 0.4)
	# enquadra pelos cantos da caixa do carro
	var caixa := _caixa(carro)
	var cam := Camera3D.new()
	cam.fov = 22.0
	vp.add_child(cam)
	var meio := caixa.get_center()
	var olho := Vector3(0, sin(deg_to_rad(8.0)), cos(deg_to_rad(8.0)))
	var dist := 6.0
	for k in 40: # afasta ate caber
		cam.look_at_from_position(meio + olho * dist, meio)
		var cabe := true
		for i in 8:
			var p := cam.unproject_position(caixa.get_endpoint(i))
			cabe = cabe and Rect2(Vector2.ZERO, TAM).grow(-4).has_point(p)
		if cabe:
			break
		dist *= 1.06
	cam.current = true
	return vp

static func _luz(pai: Node, de: Vector3, cor: Color, forca: float) -> void:
	var l := DirectionalLight3D.new()
	pai.add_child(l)
	l.look_at_from_position(de, Vector3.ZERO)
	l.light_color = cor
	l.light_energy = forca

static func _caixa(raiz: Node3D) -> AABB:
	var tudo := AABB()
	var tem := false
	for m in raiz.find_children("*", "MeshInstance3D", true, false):
		if m.mesh and m.is_visible_in_tree():
			var a: AABB = m.global_transform * m.get_aabb()
			tudo = tudo.merge(a) if tem else a
			tem = true
	return tudo
