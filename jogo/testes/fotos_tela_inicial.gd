## Captura da tela inicial (e das janelas dela) numa janela real, para comparar com a referencia.
## godot --path jogo --resolution 1280x720 --script res://testes/fotos_tela_inicial.gd -- --saida=<pasta> --nome=pc_1280
## Celular: some -- --perfil-mobile --toque. Ponha antes um override.cfg com window/size/no_focus=true.
extends SceneTree

const Perfil := preload("res://scripts/perfil.gd")

func _arg(nome: String, padrao: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % nome):
			return a.substr(nome.length() + 3)
	return padrao

func _initialize() -> void:
	Perfil.arquivo = "user://perfil_fotos.cfg" # nunca mexe no perfil de quem joga
	_rodar.call_deferred()

func _foto(nome: String) -> void:
	for i in 30:
		await process_frame
	await RenderingServer.frame_post_draw
	var pasta := _arg("saida", ProjectSettings.globalize_path("res://").path_join("../capturas"))
	DirAccess.make_dir_recursive_absolute(pasta)
	root.get_texture().get_image().save_png(pasta.path_join(nome + ".png"))
	print("FOTO ", pasta.path_join(nome + ".png"))

func _rodar() -> void:
	DirAccess.remove_absolute(Perfil.arquivo)
	Perfil.escolhido = int(_arg("equipado", "0")) # 0 Buggy, 1 Tank, 2 Phantom, 3 Razor, 4 Tanuki
	var CARS := ["carro", "tanque", "interceptador", "razor", "tanuki"]
	if _arg("skin", "") != "":
		Perfil.skins[CARS[Perfil.escolhido]] = _arg("skin", "")
	Perfil.salvar()
	change_scene_to_file("res://menu.tscn")
	for i in 20:
		await process_frame
	var menu: Control = current_scene
	var nome := _arg("nome", "tela_inicial")
	await _foto(nome)
	if "--janelas" in OS.get_cmdline_user_args():
		for j in ["opcoes", "salas"]:
			if menu.has_method("abrir_janela"):
				menu.abrir_janela(j)
				await _foto(nome + "_" + j)
		menu.abrir_janela("")
	if "--garagem" in OS.get_cmdline_user_args():
		menu.abrir("garagem")
		for i in 30:
			await process_frame
		await _foto(nome + "_garagem")
	DirAccess.remove_absolute(Perfil.arquivo)
	quit(0)
