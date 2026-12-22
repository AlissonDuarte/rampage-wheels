## Captura da tela inicial (e das janelas dela) numa janela real, para comparar com a referencia.
## godot --path jogo --resolution 1280x720 --script res://testes/fotos_tela_inicial.gd -- --saida=<pasta> --nome=pc_1280
## --equipado=0..4 ou todos (os 5 carros). Celular: some -- --perfil-mobile --toque. Use --windowed (o projeto abre maximizado). Ponha antes um override.cfg com window/size/no_focus=true.
extends SceneTree

const Perfil := preload("res://scripts/perfil.gd")

func _arg(nome: String, padrao: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % nome):
			return a.substr(nome.length() + 3)
	return padrao

func _initialize() -> void:
	Perfil.arquivo = "user://perfil_fotos_%s.cfg" % _arg("nome", "x").validate_filename() # nunca mexe no perfil de quem joga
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
	var quais := _arg("equipado", "0") # 0 Buggy, 1 Tank, 2 Phantom, 3 Razor, 4 Tanuki
	for k in (range(5) if quais == "todos" else [int(quais)]):
		await _um(k, _arg("nome", "tela_inicial") + ("_" + ["buggy", "tank", "phantom", "razor", "tanuki"][k] if quais == "todos" else ""), k == 0 or quais != "todos")
	DirAccess.remove_absolute(Perfil.arquivo)
	quit(0)

func _um(equipado: int, nome: String, extras: bool) -> void:
	DirAccess.remove_absolute(Perfil.arquivo)
	Perfil.escolhido = equipado
	var CARS := ["carro", "tanque", "interceptador", "razor", "tanuki"]
	if _arg("skin", "") != "":
		Perfil.skins[CARS[equipado]] = _arg("skin", "")
	Perfil.salvar()
	change_scene_to_file("res://menu.tscn")
	for i in 20:
		await process_frame
	var menu: Control = current_scene
	await _foto(nome)
	if extras and "--janelas" in OS.get_cmdline_user_args():
		for j in ["opcoes", "controles", "salas"]:
			menu.abrir_janela(j)
			await _foto(nome + "_" + j)
		menu.abrir_janela("")
	if extras and "--garagem" in OS.get_cmdline_user_args():
		menu.abrir("garagem")
		for i in 30:
			await process_frame
		await _foto(nome + "_garagem")
