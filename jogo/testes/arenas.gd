## Varias arenas: catalogo, contrato de cada uma, dois niveis de piso, troca na partida local e no servidor, 10 carros.
## godot --headless --path jogo --script res://testes/arenas.gd
extends SceneTree

const Arenas := preload("res://scripts/arenas.gd")
const Superficies := preload("res://scripts/superficies.gd")
const Perfil := preload("res://scripts/perfil.gd")
const Salas := preload("res://scripts/salas.gd")
## Piso do deserto, ponto a ponto, gravado antes de existir mais de uma arena.
const DESERTO_TERRENO := "c7096b04389d72ad5ffb91a495eff8a4"
const DESERTO_MAPA := "ed1a9ff72f76caf5e0ddcfdaadaea3ab"
var falhas := 0

func _initialize() -> void:
	_rodar.call_deferred()

func ver(ok: bool, texto: String) -> void:
	print("ok    " if ok else "FALHA ", texto)
	falhas += 0 if ok else 1

func _bate(arena: Node3D, de: Vector3) -> Dictionary:
	return arena.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(de, de + Vector3.DOWN * 20.0))

func _rodar() -> void:
	_catalogo()
	await _contrato()
	_servidor_config()
	await _servidor()
	await _partida_local()
	print("FIM falhas=%d" % falhas)
	quit(1 if falhas else 0)

func _catalogo() -> void:
	ver(Arenas.id("") == "deserto" and Arenas.id("parque_do_deserto") == "deserto" and Arenas.id("deserto") == "deserto" and Arenas.id("neo_shangai") == "neo_shangai" and Arenas.id("lua") == "deserto", "ids, nome antigo e padrao")
	ver(Arenas.existe("parque_do_deserto") and not Arenas.existe("lua"), "arena desconhecida")
	ver(Arenas.visiveis() == ["deserto", "neo_shangai", "fabrica_colapsada"], "as tres arenas aparecem para o jogador")
	ver(Arenas.da_partida() == "deserto", "sem escolha: deserto")
	Perfil.online = {"arena": "neo_shangai"}
	ver(Arenas.da_partida() == "neo_shangai", "partida online manda na arena")
	Perfil.online = {}
	Arenas.teste = true
	Salas.opcoes = {"mode": "solo", "arena": "deserto", "fill_bots": true, "bot_difficulty": "normal", "min_cars": 3}
	ver(Salas.opcoes_carros() == [2, 3, 4, 5], "sala no deserto: 2 a 5 carros")
	Salas.escolher_arena("neo_shangai")
	ver(Salas.opcoes_carros() == [6, 7, 8, 9, 10] and Salas.opcoes.min_cars == 8, "sala em Neo Shangai: 6 a 10 carros")
	Salas.escolher_arena("deserto")
	ver(Salas.opcoes.min_cars == 5, "de volta ao deserto: ate 5")
	var m: Node = root.get_node("Musica")
	for id in Arenas.CATALOGO:
		var t: Array = m.trilha(id)
		var a := Arenas.dados(id)
		var tem: bool = a.musica.all(func(f): return ResourceLoader.exists(f))
		ver(t[0] == (a.musica if tem else m.CAMADAS) and t[1] == (a.compasso if tem else m.COMPASSO), "trilha de %s%s" % [id, "" if tem else " (ainda a padrao)"])

func _contrato() -> void:
	for id in Arenas.CATALOGO:
		var d := Arenas.dados(id)
		var arena := Arenas.criar(id)
		root.add_child(arena)
		await physics_frame
		await physics_frame
		ver(Superficies.arena == arena, "%s: e a arena ativa" % id)
		var bases: Array = arena.pontos_de_partida()
		var perto := INF
		var ruins := 0
		var neo: bool = id == "neo_shangai"
		for i in bases.size():
			for j in i:
				perto = minf(perto, bases[i].origin.distance_to(bases[j].origin))
			var chao := _bate(arena, bases[i].origin + Vector3.UP * 2.0)
			var frente: Vector3 = -bases[i].basis.z
			if chao.is_empty() or absf(chao.position.y - bases[i].origin.y + 1.0) > 0.6 or (not neo and frente.dot(-bases[i].origin.normalized()) < 0.95) or (neo and not arena.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(bases[i].origin, bases[i].origin + frente * 25.0)).is_empty()):
				ruins += 1
		ver(bases.size() >= d.max_carros and perto > 12.0 and ruins == 0, "%s: %d largadas no chao com a frente livre, a %.0f m uma da outra" % [id, bases.size(), perto])
		ver(arena.esferas_de_poder().size() == (30 if neo else 25) and arena._turbos.size() >= (2 if id == "fabrica_colapsada" else 5), "%s: esferas e setas" % id)
		var img: Image = arena.imagem_mapa()
		ver(img.get_width() == int(arena.raio() * 2.0 / 3.0), "%s: minimapa do tamanho do mapa" % id)
		var fora := 0
		for r in arena.raios_de_ronda():
			fora += 0 if r < arena.raio() - 20.0 else 1
		ver(fora == 0, "%s: ronda dos bots dentro do mapa" % id)
		if id == "deserto":
			var t := PackedStringArray()
			for x in range(-300, 301, 7):
				for z in range(-300, 301, 7):
					for y in [-6.0, -1.0, 0.0, 5.0]:
						t.append(str(arena.terreno_em(Vector3(x, y, z))))
			ver("".join(t).md5_text() == DESERTO_TERRENO, "deserto: piso identico ao de sempre")
			ver(img.get_data().hex_encode().md5_text() == DESERTO_MAPA, "deserto: minimapa identico")
		elif neo:
			_dois_niveis(arena)
		arena.free()
		ver(Superficies.arena == null, "%s: saiu, ninguem fica com ela" % id)

func _dois_niveis(arena: Node3D) -> void:
	for x in [100.0, 200.0]:
		var cima := _bate(arena, Vector3(x, 20.0, 300.0))
		var baixo := _bate(arena, Vector3(x, 4.0, 300.0))
		ver(absf(cima.position.y - 16.0) < 0.05 and Superficies.de(cima, false) == &"asfalto_molhado" and arena.terreno_em(cima.position) == Superficies.PISO_MOLHADO, "em cima do viaduto: asfalto molhado")
		ver(absf(baixo.position.y) < 0.05 and Superficies.de(baixo, false) == &"asfalto" and arena.terreno_em(baixo.position).y == 11.0, "embaixo dele: asfalto seco")
		ver(arena.superficie(cima.position, Vector3.UP) == &"asfalto_molhado" and arena.superficie(baixo.position, Vector3.UP) == &"asfalto", "a mesma resposta pela posicao")
	var degrau := 0.0
	var antes := 0.0
	for i in 221: # da rua ao topo da rampa
		var bate := _bate(arena, Vector3(79.0 + i * 0.3, 12.0, 3.0))
		degrau = maxf(degrau, absf(bate.position.y - antes))
		antes = bate.position.y
	ver(degrau < 0.12 and absf(antes - 8.0) < 0.05, "rampa sem degrau (maior %.2f m)" % degrau)
	ver(not arena.mesmo_nivel(0.0, 8.0) and arena.mesmo_nivel(0.4, 1.0), "niveis separados")

func _servidor_config() -> void:
	var casos := [["", 4, true], ["", 5, false], ["deserto", 4, true], ["parque_do_deserto", 4, true], ["parque_do_deserto", 5, false], ["neo_shangai", 9, true], ["neo_shangai", 10, false], ["fabrica_colapsada", 4, true], ["fabrica_colapsada", 5, false], ["lua", 0, false], [7, 0, false]]
	for c in casos:
		var s: Node = load("res://servidor/partida.gd").new()
		s.cfg.merge({"porta": 19377, "match_id": "x", "arena": c[0], "assentos": [{"car": c[1], "role": "driver", "token": "t"}]}, true)
		var erro: String = s._ler_config()
		ver((erro == "") == c[2], "servidor, arena '%s' carro %d: %s" % [c[0], c[1], "aceita" if erro == "" else erro])
		s.free()

func _servidor() -> void:
	var s: Node3D = load("res://servidor/partida.gd").new()
	var gente := [{"car": 0, "role": "driver", "bot": false}]
	for i in range(1, 10):
		gente.append({"car": i, "role": "driver", "bot": true})
	s.cfg.merge({"porta": 19377, "match_id": "x", "arena": "neo_shangai", "assentos": [{"car": 0, "role": "driver", "token": "t"}], "participantes": gente}, true)
	root.add_child(s)
	ver(s.arena.raio() == 440.0 and s.carros.size() == 10 and s.bots.size() == 9, "servidor monta Neo Shangai com 10 carros")
	s._comecar_mundo() # como se o primeiro jogador tivesse entrado
	await _conferir_carros(s.carros.values(), "servidor")
	s.free()

## Todos descem no chao, dentro do mapa, e os bots saem do lugar.
func _conferir_carros(carros: Array, onde: String) -> void:
	var de := carros.map(func(c): return c.global_position)
	for i in 420:
		await physics_frame
	var ruins := 0
	var andaram := 0
	for i in carros.size():
		var p: Vector3 = carros[i].global_position
		ruins += 1 if p.y < -0.5 or p.y > 24.0 or maxf(absf(p.x), absf(p.z)) > 441.0 else 0
		andaram += 1 if p.distance_to(de[i]) > 25.0 else 0
	ver(ruins == 0 and andaram >= carros.size() - 2, "%s: %d carros no mapa, %d andando" % [onde, carros.size(), andaram])

func _partida_local() -> void:
	Perfil.do_menu = true
	Perfil.arena = "neo_shangai"
	change_scene_to_file(Arenas.CENA)
	for i in 10:
		await process_frame
	var main: Node = current_scene
	ver(main.arena.name == "Arena" and main.arena.raio() == 440.0, "partida rapida abre Neo Shangai")
	ver(main.combate.inimigos.size() == 7, "contra 7 bots")
	ver(main.find_children("*", "WorldEnvironment", true, false).size() == 1, "um ceu so")
	var mapa: Node = main.find_child("Minimapa", true, false)
	ver(mapa == null or mapa._raio == 440.0, "minimapa na escala da arena")
	await _conferir_carros([main.carro] + main.combate.inimigos, "local")
	ver(main.combate.inimigos.any(func(c): return c.is_on_floor() and Superficies.terreno(c.global_position, Vector3.UP) == &"asfalto_molhado"), "bots no asfalto molhado")
	Perfil.arena = "deserto"
	change_scene_to_file(Arenas.CENA)
	for i in 10:
		await process_frame
	ver(current_scene.arena.raio() == Relevo.RAIO_PAREDAO and current_scene.combate.inimigos.size() == 4 and Superficies.arena == current_scene.arena, "e o deserto volta como era: 4 bots")
