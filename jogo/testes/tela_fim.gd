## O jogo de verdade recebe o fim da partida e mostra o placar. Com --fotos=<pasta> (janela fora da tela) salva a imagem.
extends "res://testes/servidor.gd"

func _testar() -> void:
	if not await _subir(1, {"vazio_s": 2, "regras": {"duracao_s": 4}, "participantes": [{"car": 0, "role": "driver", "bot": false},
			{"car": 1, "role": "driver", "bot": true}, {"car": 2, "role": "driver", "bot": true}]}):
		ver(false, "servidor pronto")
		return
	var Perfil := load("res://scripts/perfil.gd")
	Perfil.do_menu = true
	Perfil.online = {"url": "http://127.0.0.1:9", "match_id": PARTIDA, "car": 0, "token": "-",
		"servidor": "ws://127.0.0.1:%d/match/%d" % [porta, porta], "token_servidor": "tok-0"}
	change_scene_to_file("res://main.tscn")
	await process_frame
	await process_frame
	var rede: Node = current_scene.get_node("Rede")
	ver(await esperar(func(): return rede.acabou and rede.tela_fim.visible, 30.0), "placar final aparece no jogo")
	await pausa(1.5)
	ver(not current_scene.carro.is_physics_processing(), "carro para no fim")
	await esperar(func(): return rede.tela_fim.find_children("*", "Label", true, false).any(func(l): return "gravar" in l.text), 15.0)
	var textos: Array = rede.tela_fim.find_children("*", "Label", true, false).map(func(l): return l.text)
	ver("Você" in textos and "Bot 2" in textos and textos.any(func(t): return "gravar" in t), "placar lista os carros e avisa o registro")
	var pasta := _arg("fotos", "")
	if pasta != "":
		await RenderingServer.frame_post_draw
		DirAccess.make_dir_recursive_absolute(pasta)
		root.get_texture().get_image().save_png(pasta.path_join("placar_final_%dx%d.png" % [root.size.x, root.size.y]))
	await pausa(4.0)
	ver(rede.tela_fim.visible and rede.estado == "online" or rede.acabou, "placar fica depois que o servidor fecha")
