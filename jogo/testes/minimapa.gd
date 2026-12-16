## Minimapa. godot --path jogo --script res://testes/minimapa.gd  (com -- --foto salva uma imagem)
extends SceneTree

var falhas := 0

func _initialize() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	root.add_child(main)
	_rodar.call_deferred(main)

func ver(ok: bool, texto: String) -> void:
	print("ok    " if ok else "FALHA ", texto)
	if not ok:
		falhas += 1

func _rodar(main: Node3D) -> void:
	for i in 5:
		await physics_frame
	main.mira.sentar(false)
	var mapa: Control = main.find_child("Minimapa", true, false)
	ver(mapa != null, "minimapa na tela")
	var alvos: Array = main.combate.inimigos
	for a in alvos:
		a._espera = 1e9
		a.vida = a.vida_max
	ver(mapa.visiveis().size() == alvos.size(), "com vida cheia todos aparecem")
	alvos[0].vida = alvos[0].vida_max * 0.8
	alvos[1].vida = alvos[1].vida_max * 0.81
	var v: Array = mapa.visiveis()
	ver(not v.has(alvos[0]), "com 80% some")
	ver(v.has(alvos[1]), "com 81% aparece")
	alvos[2].receber(9999.0)
	ver(not mapa.visiveis().has(alvos[2]), "destruido nao aparece")
	var meio: Vector2 = mapa.no_mapa(Vector3.ZERO)
	ver(meio.is_equal_approx(mapa.size * 0.5) and mapa.no_mapa(Vector3(100, 0, 0)).x > meio.x, "posicao no mapa")
	if "--foto" in OS.get_cmdline_user_args():
		for i in 90:
			await process_frame
		await RenderingServer.frame_post_draw
		var pasta := ProjectSettings.globalize_path("res://").path_join("../capturas")
		DirAccess.make_dir_recursive_absolute(pasta)
		root.get_texture().get_image().save_png(pasta.path_join("minimapa.png"))
	print("FIM falhas=%d" % falhas)
	quit(1 if falhas else 0)
