## Capturas da garagem numa janela real, para comparar com o modelo aprovado.
## godot --path jogo --windowed --resolution 1280x720 --position 5000,3000 --script res://testes/fotos_garagem.gd -- --saida=<pasta> --nome=pc_1280
## Celular: some --perfil-mobile --toque. --so=<nome,...> escolhe as cenas. Ponha antes um override.cfg com window/size/no_focus=true e mode=0.
extends SceneTree

const Perfil := preload("res://scripts/perfil.gd")
# nome, aba, carro, skin equipada, skin so mostrada
const CENAS := [
	["carros_phantom", "carros", 2, "padrao", ""], ["carros_night_city", "carros", 2, "night_city", ""], ["carros_police", "carros", 2, "police", ""],
	["skins_urutu", "skins", 1, "padrao", "urutu_x"], ["skins_night_city", "skins", 2, "night_city", ""], ["skins_police", "skins", 2, "padrao", "police"],
	["carros_buggy", "carros", 0, "padrao", ""], ["carros_tank", "carros", 1, "padrao", ""], ["carros_razor", "carros", 3, "padrao", ""], ["carros_tanuki", "carros", 4, "padrao", ""],
	["skins_cyberwave", "skins", 0, "padrao", "neon_roxo"], ["skins_wasteland", "skins", 0, "padrao", "ferrugem"], ["skins_flames", "skins", 3, "padrao", "razor_flames"],
	["skins_punk", "skins", 3, "padrao", "razor_punk"], ["skins_tanuki", "skins", 4, "padrao", ""], ["pilotos", "pilotos", 2, "padrao", ""], ["zoom", "carros", 1, "urutu_x", ""], ["trancada", "skins", 1, "padrao", ""],
]

func _arg(nome: String, padrao: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % nome):
			return a.substr(nome.length() + 3)
	return padrao

func _initialize() -> void:
	Perfil.arquivo = "user://perfil_garagem_%s.cfg" % _arg("nome", "x").validate_filename() # nunca mexe no perfil de quem joga
	_rodar.call_deferred()

func _quadros(n: int) -> void:
	for i in n:
		await process_frame

func _rodar() -> void:
	var pasta := _arg("saida", ProjectSettings.globalize_path("res://").path_join("../capturas"))
	DirAccess.make_dir_recursive_absolute(pasta)
	var so := _arg("so", "").split(",", false)
	DirAccess.remove_absolute(Perfil.arquivo)
	change_scene_to_file("res://menu.tscn")
	await _quadros(5)
	for c in CENAS:
		if so.size() > 0 and not c[0] in so:
			continue
		var menu: Control = current_scene
		Perfil.skins.clear()
		Perfil.escolhido = c[2]
		Perfil.skins[menu.CARROS[c[2]].arq] = c[3]
		menu.abrir("inicio") # solta o palco: cada cena comeca do zero
		await _quadros(3)
		menu.abrir("garagem")
		await _quadros(3)
		menu.mudar_aba(c[1])
		await _quadros(2)
		if c[4] != "":
			menu.ver_skin(c[4])
		if c[0] == "zoom":
			menu._garagem.dar_zoom(-99.0)
		await _quadros(3)
		if c[0] == "trancada": # nenhuma skin esta a venda ainda: desenha uma carta e o botao de exemplo por cima
			var e: Rect2 = menu.alvos["skin_urutu_x"]
			menu._cartao(e, "URUTU-X", "skins/tanque_urutu_x", false, true, func(): pass, "exemplo")
			menu._cta(menu._grupo(Rect2(menu.size.x - menu._margem() - 300, menu.size.y - menu._baixo() - 98, 300, 98)), "comprar", 100)
		var ate := Time.get_ticks_msec() + 900 # fusao entre skins
		while Time.get_ticks_msec() < ate:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(pasta.path_join("%s_%s.png" % [_arg("nome", "garagem"), c[0]]))
		print("FOTO ", c[0])
	DirAccess.remove_absolute(Perfil.arquivo)
	quit(0)
