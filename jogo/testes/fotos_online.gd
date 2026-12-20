## Capturas da tela PARTIDA ONLINE em cada estado (dados de exemplo). Use com janela:
## godot --path jogo --script res://testes/fotos_online.gd  (salva em ../capturas)
extends SceneTree

func _initialize() -> void:
	_rodar.call_deferred()

func _foto(nome: String) -> void:
	for i in 12:
		await process_frame
	await RenderingServer.frame_post_draw
	var pasta := ProjectSettings.globalize_path("res://").path_join("../capturas")
	DirAccess.make_dir_recursive_absolute(pasta)
	root.get_texture().get_image().save_png(pasta.path_join(nome + ".png"))

func _rodar() -> void:
	change_scene_to_file("res://menu.tscn")
	for i in 10:
		await process_frame
	var m: Control = current_scene
	m._online.arquivo = "user://online_fotos.cfg"
	m._online.servidor_ok = true
	m.janela = "salas"
	for caso in [["parado", ""], ["fila", ""], ["erro", "Sem conexão com o servidor."], ["pareado", ""]]:
		m._online.estado = caso[0]
		m._online.mensagem = caso[1]
		m._online.meu_id = "eu"
		m._online.partida = {"participants": [
			{"user_id": "eu", "car_index": 0, "role": "driver", "is_bot": false},
			{"user_id": "b1", "car_index": 1, "role": "driver", "is_bot": true},
			{"user_id": "b2", "car_index": 2, "role": "gunner", "is_bot": true},
			{"user_id": "b3", "car_index": 3, "role": "driver", "is_bot": true},
			{"user_id": "b4", "car_index": 4, "role": "driver", "is_bot": true}]} if caso[0] == "pareado" else {}
		m.montar()
		await _foto("online_" + caso[0])
	quit()
