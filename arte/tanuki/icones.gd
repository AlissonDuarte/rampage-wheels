## Icones do Tanuki (janela; fora da tela e sem foco com override.cfg):
## godot --path jogo --position -4000,-4000 --script ../arte/tanuki/icones.gd
## - menu/tanuki.png: retrato da garagem e do kill feed (fundo transparente, 271x214);
## - hud/kf3/arma_serra.png, arma_mina.png e arma_granada.png: losango do kill feed (200x200, contorno escuro como os outros).
extends SceneTree

func _initialize() -> void:
	_rodar.call_deferred()

func _render(cena: Node3D, cam_pos: Vector3, olhar: Vector3, fov: float, luz := 1.0) -> Image:
	var mundo := Node3D.new()
	root.add_child(mundo)
	mundo.add_child(cena)
	root.transparent_bg = true
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("d2d7ff")
	env.ambient_light_energy = 1.25 * luz
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	var cam := Camera3D.new()
	mundo.add_child(cam)
	cam.environment = env
	cam.fov = fov
	cam.position = cam_pos
	cam.look_at(olhar)
	cam.make_current()
	for pos in [Vector3(-3, 5, -2), Vector3(2, 2, 3)]:
		var l := DirectionalLight3D.new()
		l.light_energy = 2.1 * luz
		l.light_color = Color("ffe3d1") if pos.z > 0 else Color.WHITE
		mundo.add_child(l)
		l.position = pos
		l.look_at(Vector3.ZERO)
	for i in 8:
		await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img = img.get_region(img.get_used_rect())
	mundo.queue_free()
	await process_frame
	return img

func _caber(img: Image, w: int, h: int, folga: int) -> Image:
	var k := minf(float(w - folga) / img.get_width(), float(h - folga) / img.get_height())
	img.resize(roundi(img.get_width() * k), roundi(img.get_height() * k), Image.INTERPOLATE_LANCZOS)
	var dst := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.convert(Image.FORMAT_RGBA8)
	dst.blit_rect(img, Rect2i(Vector2i.ZERO, img.get_size()), (dst.get_size() - img.get_size()) / 2)
	return dst

## Contorno escuro de "r" px em volta do que nao e transparente (os icones do kill feed tem um).
func _contorno(img: Image, r: int) -> Image:
	var w := img.get_width()
	var h := img.get_height()
	var out := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var borda := Color("1a1410")
	for y in h:
		for x in w:
			var a := 0.0
			for dy in range(-r, r + 1):
				for dx in range(-r, r + 1):
					if dx * dx + dy * dy > r * r:
						continue
					var xx := x + dx
					var yy := y + dy
					if xx >= 0 and yy >= 0 and xx < w and yy < h:
						a = maxf(a, img.get_pixel(xx, yy).a)
			out.set_pixel(x, y, Color(borda, a))
	out.blend_rect(img, Rect2i(0, 0, w, h), Vector2i.ZERO)
	return out

func _rodar() -> void:
	var carro: Node3D = load("res://modelos/tanuki.glb").instantiate()
	var img := await _render(carro, Vector3(-6.8, 4.7, -8.4), Vector3(0, 1.23, 0), 28)
	_caber(img, 271, 214, 5).save_png("res://menu/tanuki.png")
	print("icone tanuki")
	var serra: Node3D = load("res://modelos/serra.glb").instantiate()
	img = await _render(serra, Vector3(0.0, 2.3, 0.9), Vector3.ZERO, 34, 0.8)
	_contorno(_caber(img, 200, 200, 26), 5).save_png("res://hud/kf3/arma_serra.png")
	print("icone serra")
	var mina: Node3D = load("res://modelos/mina.glb").instantiate()
	img = await _render(mina, Vector3(0.0, 0.95, 1.45), Vector3(0, 0.08, 0), 34, 0.5)
	_contorno(_caber(img, 200, 200, 26), 5).save_png("res://hud/kf3/arma_mina.png")
	print("icone mina")
	var EP := preload("res://scripts/efeitos_poder.gd")
	EP._garantir_granada()
	var g := MeshInstance3D.new()
	g.mesh = EP._malha_granada
	if EP._mat_granada != null:
		g.material_override = EP._mat_granada
	g.rotation_degrees = Vector3(0, 0, -35)
	var raiz := Node3D.new()
	raiz.add_child(g)
	var aabb := g.get_aabb()
	img = await _render(raiz, aabb.get_center() + Vector3(0.05, 0.08, 0.32) * maxf(aabb.size.length(), 0.1) * 6.0, aabb.get_center(), 30, 0.6)
	_contorno(_caber(img, 200, 200, 26), 5).save_png("res://hud/kf3/arma_granada.png")
	print("icone granada")
	quit()
