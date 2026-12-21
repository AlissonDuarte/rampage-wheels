## Icones da garagem (271x214, fundo transparente). Janela (precisa renderizar):
## godot --path jogo --script <este arquivo>
extends SceneTree

func _initialize() -> void:
	_rodar.call_deferred()

func _rodar() -> void:
	for nome in ["phantom_night_city", "phantom_police"]:
		var mundo := Node3D.new()
		root.add_child(mundo)
		mundo.add_child(load("res://modelos/%s.glb" % nome).instantiate())
		root.transparent_bg = true
		var env := Environment.new()
		env.background_mode = Environment.BG_COLOR
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = Color("d2d7ff")
		env.ambient_light_energy = 1.25
		var cam := Camera3D.new()
		mundo.add_child(cam)
		cam.environment = env
		cam.fov = 28
		cam.position = Vector3(-6.8, 4.7, -8.4)
		cam.look_at(Vector3(0, 1.23, 0))
		cam.make_current()
		for pos in [Vector3(-3, 5, -2), Vector3(2, 2, 3)]:
			var l := DirectionalLight3D.new()
			l.light_energy = 2.1
			l.light_color = Color("ffe3d1") if pos.z > 0 else Color.WHITE
			mundo.add_child(l)
			l.position = pos
			l.look_at(Vector3.ZERO)
		for i in 8:
			await process_frame
		await RenderingServer.frame_post_draw
		var img := root.get_texture().get_image()
		img = img.get_region(img.get_used_rect())
		var k := minf(266.0 / img.get_width(), 210.0 / img.get_height())
		img.resize(roundi(img.get_width() * k), roundi(img.get_height() * k), Image.INTERPOLATE_LANCZOS)
		var dst := Image.create(271, 214, false, img.get_format())
		dst.blit_rect(img, Rect2i(Vector2i.ZERO, img.get_size()), (dst.get_size() - img.get_size()) / 2)
		dst.save_png("res://menu/skins/%s.png" % nome)
		print("icone ", nome)
		mundo.queue_free()
		await process_frame
	quit()
