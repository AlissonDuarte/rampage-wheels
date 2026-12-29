## Skins. godot --headless --path jogo --script res://testes/skins.gd  (com -- --foto salva imagens em ../capturas)
extends SceneTree

const Perfil := preload("res://scripts/perfil.gd")
const Skins := preload("res://scripts/skins.gd")
const Carro := preload("res://scripts/carro.gd")

var falhas := 0
var foto := false

func _initialize() -> void:
	foto = "--foto" in OS.get_cmdline_user_args()
	Perfil.arquivo = "user://perfil_teste_skins.cfg" # nunca mexe no perfil de quem joga
	DirAccess.remove_absolute(Perfil.arquivo)
	_rodar.call_deferred()

func ver(ok: bool, texto: String) -> void:
	print("ok    " if ok else "FALHA ", texto)
	if not ok:
		falhas += 1

func esperar(n := 4) -> void:
	for i in n:
		await process_frame

func _razor_flames() -> void:
	var lista := Skins.do_carro("razor")
	ver(lista.size() >= 2 and lista[1].id == "razor_flames" and lista[1].nome == "RAZOR FLAMES", "Razor oferece Flames")
	ver(ResourceLoader.exists("res://menu/skins/razor_flames.png"), "icone da Flames")
	var base: PackedScene = Carro.MODELOS[3].cena
	ver(Skins.cena_de(base, "razor", "padrao") == base and Skins._flames == null, "Razor padrao nao carrega a Flames")
	Skins.preparar_flames()
	var cena := Skins.cena_de(base, "razor", "razor_flames")
	ver(cena.resource_path == "res://modelos/razor_flames.glb" and cena == Skins.cena_de(base, "razor", "razor_flames"), "cena Flames em cache")
	var no := cena.instantiate()
	var original := base.instantiate()
	var total := 0
	var emissao := false
	var sombras := true
	for parte in no.find_children("*", "MeshInstance3D", true, false):
		var mi := parte as MeshInstance3D
		total += mi.mesh.get_faces().size() / 3
		sombras = sombras and mi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		for i in mi.mesh.get_surface_count():
			var mat := mi.get_active_material(i) as BaseMaterial3D
			emissao = emissao or (mat != null and mat.emission_enabled and mat.emission_texture != null)
	ver(emissao and sombras and total > 0 and total <= 35000, "emissao, sombras e orcamento da Flames (%d triangulos)" % total)
	ver(no.find_children("*", "CollisionObject3D", true, false).is_empty() and no.find_children("*", "CollisionShape3D", true, false).is_empty(), "Flames nao adiciona colisao")
	for nome in Carro.MODELOS[3].rodas:
		var roda := no.find_child(nome, true, false) as Node3D
		var ref := original.find_child(nome, true, false) as Node3D
		ver(roda != null and roda.position.is_equal_approx(ref.position), "%s usa o pivo original" % nome)
	var torre := no.find_child("torre", true, false) as Node3D
	var bocas: Array = Skins.ajuste("razor", "bocas", [], "razor_flames")
	ver(bocas.size() == 2 and Skins.ajuste("razor", "fogo", [], "razor_flames").size() == 4, "duas bocas e quatro escapes")
	for i in 2:
		var arma := no.find_child(["arma_e", "arma_d"][i], true, false) as MeshInstance3D
		var ok := arma != null and torre != null and arma.get_parent() == torre and bocas.size() == 2
		if ok:
			var ponta := arma.transform * arma.get_aabb()
			print("   ", arma.name, " ", ponta, " boca ", bocas[i])
			ok = ponta.grow(0.09).has_point(bocas[i]) and absf(ponta.position.z - bocas[i].z) < 0.1
		ver(ok, "boca %d acompanha a ponta do dragao" % i)
	original.free()
	no.free()

func _tocar(menu: Control, alvo: String) -> void:
	await clicar(menu.alvos[alvo].get_center())

func _salvar(nome: String) -> void:
	if not foto:
		return
	await esperar(30)
	await RenderingServer.frame_post_draw
	var pasta := ProjectSettings.globalize_path("res://").path_join("../capturas")
	DirAccess.make_dir_recursive_absolute(pasta)
	root.get_texture().get_image().save_png(pasta.path_join(nome + ".png"))

func _salvar_rapido(nome: String) -> void:
	await RenderingServer.frame_post_draw
	var pasta := ProjectSettings.globalize_path("res://").path_join("../capturas")
	DirAccess.make_dir_recursive_absolute(pasta)
	root.get_texture().get_image().save_png(pasta.path_join(nome + ".png"))

func clicar(p: Vector2) -> void:
	var mexeu := InputEventMouseMotion.new()
	mexeu.position = p
	root.push_input(mexeu, true)
	for apertou in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = apertou
		ev.position = p
		root.push_input(ev, true)
	await process_frame

## Caminho da textura da skin, se alguma peca do no a usa ("" se nenhuma).
func _textura(no: Node) -> String:
	for mi in no.find_children("*", "MeshInstance3D", true, false):
		var malha := mi as MeshInstance3D
		if malha.mesh == null:
			continue
		for i in malha.mesh.get_surface_count():
			var m: Material = malha.get_active_material(i)
			if m is StandardMaterial3D and (m as StandardMaterial3D).albedo_texture != null:
				var c := (m as StandardMaterial3D).albedo_texture.resource_path
				if "skins/" in c:
					return c
	return ""

func _razor_punk() -> void:
	var skin := Skins.achar("razor", "razor_punk")
	ver(skin.nome == "RAZOR PUNK" and skin.preco == 0, "Razor oferece Punk")
	ver(ResourceLoader.exists("res://menu/skins/razor_punk.png"), "icone da Punk")
	var base: PackedScene = Carro.MODELOS[3].cena
	ver(Skins.cena_de(base, "razor", "padrao") == base, "Razor padrao preservado")
	var cena := Skins.cena_de(base, "razor", "razor_punk")
	ver(cena.resource_path == "res://modelos/razor_punk.glb", "Punk usa cena propria")
	var no := cena.instantiate()
	var total := 0
	for parte in no.find_children("*", "MeshInstance3D", true, false):
		var mi := parte as MeshInstance3D
		total += mi.mesh.get_faces().size() / 3
		var mat := mi.get_active_material(0) as BaseMaterial3D
		ver(mat != null and mat.albedo_texture != null and mat.roughness_texture != null, "Punk texturizada em " + mi.name)
	ver(total > 0 and total <= 90000, "Punk dentro do limite (%d triangulos)" % total)
	for nome in Carro.MODELOS[3].rodas:
		var roda := no.find_child(nome, true, false) as MeshInstance3D
		ver(roda != null and absf(roda.position.y + roda.get_aabb().position.y) < 0.015, "Punk no chao " + nome)
	var torre := no.find_child("torre", true, false)
	var bocas: Array = Skins.ajuste("razor", "bocas", [], "razor_punk")
	for i in 2:
		var arma := no.find_child(["arma_e", "arma_d"][i], true, false) as MeshInstance3D
		var ok := arma != null and torre != null and arma.get_parent() == torre and bocas.size() == 2
		if ok:
			var ponta := arma.transform * Vector3(0, 0, arma.get_aabb().position.z)
			ok = ponta.distance_to(bocas[i]) < 0.025
		ver(ok, "bico %d no eixo da arma da Punk" % i)
	ver(Skins.ajuste("razor", "fogo", [], "razor_punk").size() == 4, "quatro escapes da Punk")
	no.free()

## Textura original + emissivo em todas as pecas; devolve o total de triangulos. So albedo (Phantom): rugosidade e metal
## fixos, sem o mapa espelhado e o relevo que faziam pontos brancos.
func _textura_propria(no: Node, nome: String, so_albedo := false) -> int:
	var total := 0
	var ok := true
	for parte in no.find_children("*", "MeshInstance3D", true, false):
		var mi := parte as MeshInstance3D
		total += mi.mesh.get_faces().size() / 3
		var m := mi.get_active_material(0) as BaseMaterial3D
		ok = ok and m != null and m.albedo_texture != null and m.emission_enabled and m.emission_texture != null
		if ok and so_albedo:
			ok = m.roughness_texture == null and m.metallic_texture == null and not m.normal_enabled and m.roughness > 0.45 and m.metallic < 0.3
		elif ok:
			ok = m.roughness_texture != null and m.normal_enabled
	ver(ok, ("%s: textura e emissivo, sem mapa espelhado nem relevo, em todas as pecas" if so_albedo else "%s: textura, rugosidade, relevo e emissivo em todas as pecas") % nome)
	return total

func _night_city() -> void:
	var lista := Skins.do_carro("interceptador")
	ver(lista.size() == 3 and lista[1].id == "night_city" and lista[1].nome == "NIGHT CITY", "Phantom oferece Night City")
	ver(ResourceLoader.exists("res://menu/skins/phantom_night_city.png"), "icone Night City")
	var base: PackedScene = Carro.MODELOS[2].cena
	ver(Skins.cena_de(base, "interceptador", "padrao") == base, "Phantom padrao preservado")
	var cena := Skins.cena_de(base, "interceptador", "night_city")
	ver(cena.resource_path == "res://modelos/phantom_night_city.glb", "Night City usa cena propria")
	var no := cena.instantiate()
	var total := _textura_propria(no, "Night City", true)
	ver(total > 0 and total <= 85000, "Night City dentro do limite (%d triangulos)" % total)
	for nome in Carro.MODELOS[2].rodas:
		var roda := no.find_child(nome, true, false) as MeshInstance3D
		ver(roda != null and absf(roda.position.y + roda.get_aabb().position.y) < 0.015, "%s encosta no chao" % nome)
	var torre := no.find_child("torre", true, false) as Node3D
	var arma := no.find_child("arma_d", true, false) as Node3D
	var canos := no.find_child("canos", true, false) as MeshInstance3D
	var hierarquia := torre != null and arma != null and canos != null and arma.get_parent() == torre and canos.get_parent() == arma
	ver(hierarquia, "torre gira com arma_d e canos")
	var bocas: Array = Skins.ajuste("interceptador", "bocas", [], "night_city")
	if hierarquia:
		var ponta := arma.transform * canos.transform * Vector3(0, 0, canos.get_aabb().position.z)
		ver(bocas.size() == 1 and ponta.distance_to(bocas[0]) < 0.015, "boca no eixo da metralhadora")
	ver(Skins.ajuste("interceptador", "fogo", [], "night_city").size() == 4, "dois pares de escapes laterais")
	no.free()

func _police() -> void:
	var lista := Skins.do_carro("interceptador")
	ver(lista[2].id == "police" and lista[2].nome == "POLICE", "Phantom oferece Police")
	ver(ResourceLoader.exists("res://menu/skins/phantom_police.png"), "icone Police")
	var cena := Skins.cena_de(Carro.MODELOS[2].cena, "interceptador", "police")
	ver(cena.resource_path == "res://modelos/phantom_police.glb", "Police usa cena propria")
	var no := cena.instantiate()
	var total := _textura_propria(no, "Police", true)
	ver(total > 0 and total <= 85000, "Police dentro do limite (%d triangulos)" % total)
	for nome in Carro.MODELOS[2].rodas:
		var roda := no.find_child(nome, true, false) as MeshInstance3D
		ver(roda != null and absf(roda.position.y + roda.get_aabb().position.y) < 0.015, "Police: %s encosta no chao" % nome)
	var canos := no.find_child("canos", true, false) as MeshInstance3D
	ver(canos != null and canos.get_parent().name == "arma_d" and canos.get_parent().get_parent().name == "torre", "Police: torre gira a arma")
	var torre := no.find_child("torre", true, false) as Node3D
	var bocas: Array = Skins.ajuste("interceptador", "bocas", [], "police")
	if canos != null and torre != null:
		var ponta: Vector3 = canos.get_parent().transform * canos.transform * Vector3(0, 0, canos.get_aabb().position.z)
		ver(bocas.size() == 1 and absf(ponta.z - bocas[0].z) < 0.015 and absf(ponta.y - bocas[0].y) < 0.12, "Police: boca na ponta da metralhadora")
	ver(Skins.ajuste("interceptador", "fogo", [], "police").size() == 4, "quatro escapes")
	no.free()

func _tracer() -> void:
	ver(Skins.achar("interceptador", "night_city").has("tracer"), "Night City define o rastro")
	for par in [["interceptador", "padrao"], ["carro", "neon_roxo"], ["tanque", "urutu_x"], ["razor", "razor_punk"]]:
		ver(not Skins.achar(par[0], par[1]).has("tracer"), "%s mantem o rastro atual" % par[1])
	var salvas: Dictionary = Perfil.skins.duplicate()
	Perfil.skins["interceptador"] = "night_city"
	var eu := Carro.new()
	eu.modelo = 2
	var bot := Carro.new()
	bot.modelo = 2
	bot.piloto = Node.new()
	ver(Skins.tracer_de(eu).a > 0.0 and Skins.tracer_de(bot).a == 0.0 and Skins.tracer_de(null).a == 0.0, "so o carro do jogador recebe o rastro roxo")
	eu.remoto = true
	ver(Skins.tracer_de(eu).a == 0.0, "carro remoto fica com o rastro normal")
	eu.remoto = false
	var vfx: Node3D = preload("res://scripts/efeitos_tiro.gd").new()
	root.add_child(vfx)
	var roxo: int = vfx.rastro("metralha", Vector3.ZERO, Vector3.FORWARD, 100.0, 1.0, eu) % vfx.N_RASTROS
	var normal: int = vfx.rastro("metralha", Vector3.ZERO, Vector3.FORWARD, 100.0, 1.0, bot) % vfx.N_RASTROS
	ver(vfx._r_tinta[roxo] == Skins.achar("interceptador", "night_city").tracer and vfx._r_tinta[normal].a == 0.0, "rastro roxo so na bala da Night City")
	ver(vfx._r_fim[roxo] == vfx._r_fim[normal], "mesmo alcance de rastro")
	var antes: int = vfx.perfil
	vfx.perfil = 1
	ver(vfx._px_rastro(true) < -3.0 and vfx._px_rastro(false) == 2.0, "no celular so o rastro da skin engrossa")
	vfx.perfil = 0
	ver(vfx._px_rastro(true) == -1.5, "no PC o rastro da skin fica como antes")
	vfx.perfil = antes
	Perfil.skins["interceptador"] = "padrao"
	vfx.limpar()
	var depois: int = vfx.rastro("metralha", Vector3.ZERO, Vector3.FORWARD, 100.0, 1.0, eu) % vfx.N_RASTROS
	ver(vfx._r_tinta[depois].a == 0.0, "Phantom padrao volta ao rastro atual")
	Perfil.skins = salvas
	vfx.free()
	bot.piloto.free()
	bot.free()
	eu.free()

func _sirene() -> void:
	ver(Skins.achar("interceptador", "police").get("sirene", false) and not Skins.achar("interceptador", "night_city").get("sirene", false), "so a Police tem sirene")
	var salvas: Dictionary = Perfil.skins.duplicate()
	var carro_salvo: int = Perfil.escolhido
	Perfil.escolhido = 2
	Perfil.do_menu = true
	Perfil.skins["interceptador"] = "police"
	var jogo: Node = load("res://main.tscn").instantiate()
	root.add_child(jogo)
	current_scene = jogo
	await esperar(30)
	jogo.get_node("Bots").mudar("treino")
	var carro: Node = jogo.carro
	var s: Node = null
	for f in carro.get_children():
		if f.get_script() == preload("res://scripts/sirene.gd"):
			s = f
	ver(s != null and s.nivel == 0.0, "parada: sirene calada")
	# chama a sirene na mao, com a velocidade fixada
	s.set_physics_process(false)
	var rodar := func(kmh: float, seg: float) -> void:
		carro.velocity = Vector3(kmh / 3.6, 0.0, 0.0)
		for i in int(seg * 60.0):
			s._physics_process(1.0 / 60.0)
	rodar.call(119.0, 1.0)
	ver(s.nivel == 0.0, "abaixo de 120 nao toca")
	rodar.call(121.0, 1.0)
	await esperar(2)
	ver(s.nivel > 0.9 and not s.tocadores[0].stream_paused, "acima de 120 toca o wail")
	rodar.call(121.0, 5.0)
	ver(s.nivel == 0.0 and s.tocadores[0].stream_paused, "depois do toque ela descansa")
	for i in 10:
		rodar.call(119.0, 0.1)
		rodar.call(120.5, 0.1)
	ver(s.nivel == 0.0, "oscilar em 119-120 nao religa")
	rodar.call(130.0, 12.0)
	ver(s.nivel > 0.9, "passado o intervalo toca de novo")
	rodar.call(90.0, 1.0)
	ver(s.nivel == 0.0, "abaixo de 100 para")
	rodar.call(130.0, 1.0)
	ver(s.nivel == 0.0, "frear e acelerar logo nao religa")
	rodar.call(130.0, 12.0)
	carro.morto = true
	s._physics_process(1.0 / 60.0)
	ver(s.nivel == 0.0 and not s.tocadores[0].playing, "morto: sirene para")
	carro.morto = false
	s.set_physics_process(true)
	Perfil.skins["interceptador"] = "night_city"
	await esperar(20)
	ver(s.nivel == 0.0, "Night City nao toca sirene")
	Perfil.skins["interceptador"] = "padrao"
	await esperar(10)
	ver(s.nivel == 0.0, "Phantom padrao nao toca sirene")
	jogo.queue_free()
	await esperar(5)
	Perfil.skins = salvas
	Perfil.escolhido = carro_salvo

func _rodar() -> void:
	# sem janela o Godot usa uma tela quadrada; testa no formato do PC, ou no do iPhone com --perfil-mobile
	if DisplayServer.get_name() == "headless":
		await process_frame
		root.size = Vector2i(1792, 828) if "--perfil-mobile" in OS.get_cmdline_user_args() else Vector2i(1280, 720)
	_tracer()
	_police()
	_razor_punk()
	_night_city()
	# dados
	var lista := Skins.do_carro("carro")
	ver(lista.size() == 3 and lista[1].id == "neon_roxo" and lista[2].id == "ferrugem", "Buggy tem Padrao, Neon Roxo e Ferrugem")
	var tk := Skins.do_carro("tanque")
	ver(tk.size() == 2 and tk[1].id == "urutu_x" and tk[1].nome == "URUTU-X", "Tank tem Padrao e Urutu-X")
	ver(Skins.do_carro("interceptador")[0].id == "padrao" and Skins.do_carro("razor")[0].id == "padrao", "Phantom e Razor mantem Padrao como primeira opcao")
	ver(ResourceLoader.exists("res://modelos/tanque_urutu.glb") and ResourceLoader.exists("res://menu/skins/tanque_urutu_x.png"), "modelo e icone da skin Urutu-X existem")
	# a Urutu-X tem modelo proprio (cores da foto em cor por vertice) e mantem os nos que o jogo anima
	var base_tk: PackedScene = load("res://modelos/tanque.glb")
	ver(Skins.cena_de(base_tk, "tanque", "padrao") == base_tk, "skin padrao usa o modelo base do Tank")
	var cena_u := Skins.cena_de(base_tk, "tanque", "urutu_x")
	ver(cena_u != base_tk and cena_u.resource_path.ends_with("tanque_urutu.glb"), "Urutu-X usa modelo proprio")
	var tanque: Node3D = cena_u.instantiate()
	root.add_child(tanque)
	var nos_ok := true
	for nome in ["chassi", "torre", "arma_e", "arma_d"]:
		if tanque.find_child(nome, true, false) == null:
			nos_ok = false
			print("   falta no ", nome)
	ver(nos_ok, "Urutu-X tem chassi, torre e armas")
	var arma := tanque.find_child("arma_e", true, false)
	ver(arma != null and arma.get_parent() == tanque.find_child("torre", true, false), "armas giram junto com a torre")
	var cor_ok := false
	var chassi := tanque.find_child("chassi", true, false) as MeshInstance3D
	if chassi != null:
		var mat := chassi.get_active_material(0)
		cor_ok = mat is BaseMaterial3D and (mat as BaseMaterial3D).albedo_texture != null and chassi.mesh.get_faces().size() / 3 > 20000
	ver(cor_ok, "chassi da Urutu-X tem textura e malha detalhada (>20 mil triangulos)")
	var bocas: Array = Skins.ajuste("tanque", "bocas", [], "urutu_x")
	ver(bocas.size() == 2 and Skins.ajuste("tanque", "bocas", [1], "padrao") == [1], "bocas da Urutu-X sao proprias; padrao usa as do carro")
	var total := 0
	for mi in tanque.find_children("*", "MeshInstance3D", true, false):
		total += (mi as MeshInstance3D).mesh.get_faces().size() / 3
	ver(total < 90000, "Urutu-X dentro do orcamento de triangulos (%d)" % total)
	tanque.queue_free()
	ver(Perfil.skin_de("carro") == "padrao", "sem escolha: padrao")
	Perfil.skins["carro"] = "neon_roxo"
	Perfil.salvar()
	Perfil.skins.clear()
	Perfil.carregar()
	ver(Perfil.skin_de("carro") == "neon_roxo", "a skin equipada e salva e lida de volta")
	for sk in ["neon_roxo", "ferrugem"]:
		ver(ResourceLoader.exists("res://modelos/skins/carro_%s.png" % sk) and ResourceLoader.exists("res://menu/skins/carro_%s.png" % sk), "texturas da skin %s existem" % sk)
	_razor_flames()
	# partida: o Buggy sai com a skin
	var main: Node3D = load("res://main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await esperar(25)
	main.combate.remover_alvos()
	main.mira.sentar(false)
	var carro: CharacterBody3D = main.carro
	ver(carro.modelo == 0 and _textura(carro._visual).ends_with("carro_neon_roxo.png"), "partida: Buggy usa a textura Neon Roxo")
	carro.trocar_modelo()
	await esperar(5)
	ver(not _textura(carro._visual).ends_with("carro_neon_roxo.png"), "outro carro nao pega a skin do Buggy")
	for i in carro.MODELOS.size() - 1: # da a volta pelos outros carros (5 desde o Tanuki) e chega de novo no Buggy
		carro.trocar_modelo()
	await esperar(5)
	ver(carro.modelo == 0 and _textura(carro._visual).ends_with("carro_neon_roxo.png"), "voltando ao Buggy a skin continua")
	# explosoes no estilo da skin
	var laranja := Skins.neon(Color("ff762a"))
	ver(laranja.h > 0.55 and laranja.h < 0.85 and laranja.b > laranja.r, "fogo laranja vira azul-violeta (matiz %.2f)" % laranja.h)
	var branco := Skins.neon(Color("fff1b3"))
	ver(branco.v > 0.9 and branco.s < 0.5 and branco.b > branco.r, "miolo claro vira ciano-branco")
	ver(Skins.estilo_de(carro) == "neon", "carro do jogador com Neon Roxo: explosao neon")
	var antes: int = main.combate.get_child_count()
	main.combate.explodir(Vector3(0, 5, 0), 1.0, "neon")
	main.combate.foguete_acertou(Vector3(3, 5, 0), false, "neon")
	await esperar(3)
	var neons := 0
	for f in main.combate.get_children():
		if f.get("estilo") == "neon":
			neons += 1
	ver(main.combate.get_child_count() >= antes + 2 and neons == 2, "explodir e foguete_acertou carregam o estilo neon (%d)" % neons)
	# Ferrugem: explosao de gasolina (vermelho forte + fumaca preta)
	var verm := Skins.gasolina(Color("ff762a"))
	ver(verm.r > 0.9 and verm.g < 0.35 and verm.b < 0.2, "gasolina: laranja vira vermelho forte")
	var fum := Skins.gasolina(Color(0.45, 0.16, 0.03, 0.9))
	ver(fum.v < 0.3 and absf(fum.a - 0.9) < 0.001, "gasolina: fumaca marrom vira preta")
	var cinza := Skins.gasolina(Color("635d60"))
	ver(cinza.v < 0.25, "gasolina: cinza vira preto de oleo")
	Perfil.skins["carro"] = "ferrugem"
	ver(Skins.estilo_de(carro) == "gasolina", "carro com Ferrugem: explosao de gasolina")
	var antes2: int = main.combate.get_child_count()
	main.combate.explodir(Vector3(0, 6, 0), 1.0, "gasolina")
	main.combate.foguete_acertou(Vector3(4, 6, 0), false, "gasolina")
	await esperar(3)
	var gas := 0
	for f in main.combate.get_children():
		if f.get("estilo") == "gasolina":
			gas += 1
	ver(gas == 2 and main.combate.get_child_count() >= antes2 + 2, "explodir e foguete_acertou carregam o estilo gasolina (%d)" % gas)
	Perfil.skins["carro"] = "neon_roxo"
	var bots_ok := true
	for b in main.combate.inimigos:
		bots_ok = bots_ok and Skins.estilo_de(b) == ""
	ver(Skins.estilo_de(null) == "" and bots_ok, "alvos, bots e null: fogo normal")
	if foto:
		var pe := Vector3(90, main.arena.altura(90, 150) + 0.15, 150)
		for e in main.combate.get_children():
			if e.get("estilo") != null:
				e.queue_free()
		carro.global_position = pe + Vector3(0, 0, 80)
		main._camera_livre = true
		main.combate.explodir(pe + Vector3(-7, 0, 0), 1.4, "gasolina")
		main.combate.explodir(pe + Vector3(9, 0, 0), 1.4, "")
		await create_timer(0.45).timeout
		main.camera.global_position = pe + Vector3(0, 5, 26)
		main.camera.look_at(pe + Vector3(0, 2, 0))
		await _salvar_rapido("skin_gas_explosao")
		await create_timer(0.6).timeout
		await _salvar_rapido("skin_gas_explosao2")
		await create_timer(2.0).timeout
		main.combate.foguete_acertou(pe + Vector3(-3, 1, 5), false, "gasolina")
		main.combate.foguete_acertou(pe + Vector3(5, 1, 5), false, "")
		await create_timer(0.14).timeout
		await _salvar_rapido("skin_gas_foguete")
		# limpa as explosoes antes da foto do carro
		for e in main.combate.get_children():
			if e.get("estilo") != null:
				e.queue_free()
		await create_timer(0.5).timeout
		# o Buggy da partida com a Ferrugem
		for k in 4:
			carro.trocar_modelo()
		Perfil.skins["carro"] = "ferrugem"
		for k in 4:
			carro.trocar_modelo()
		await esperar(5)
		ver(_textura(carro._visual).ends_with("carro_ferrugem.png"), "partida: Buggy usa a textura Ferrugem")
		carro.global_transform = Transform3D(Basis.looking_at(Vector3(0, 0, -1)), pe)
		carro.velocity = Vector3.ZERO
		carro.velocidade = 0.0
		main.camera.global_position = pe + Vector3(5.2, 3.6, 7.6)
		main.camera.look_at(pe + Vector3(0, 0.9, 0))
		await esperar(10)
		await _salvar_rapido("skin_ferrugem_partida")
		Perfil.skins["carro"] = "neon_roxo"
	if foto:
		var p := Vector3(90, main.arena.altura(90, 150) + 0.15, 150)
		main._camera_livre = true
		carro.global_transform = Transform3D(Basis.looking_at(Vector3(0, 0, -1)).rotated(Vector3.UP, 0.0), p)
		carro.velocity = Vector3.ZERO
		carro.velocidade = 0.0
		main.camera.global_position = p + Vector3(5.2, 3.6, 7.6)
		main.camera.look_at(p + Vector3(0, 0.9, 0))
		await _salvar("skin_partida")
	main.queue_free()
	await esperar(5)
	# garagem: aba SKINS
	Perfil.skins.clear()
	Perfil.salvar()
	change_scene_to_file("res://menu.tscn")
	await esperar(10)
	var menu: Control = current_scene
	await _tocar(menu, "garagem")
	await esperar(10)
	ver(menu.tela == "garagem" and menu.aba == "carros", "garagem abre na aba CARROS")
	ver(menu.find_child("SeloSkin", true, false) == null, "selo da skin escondido na skin padrao da aba CARROS")
	await _tocar(menu, "aba_skins")
	await esperar(10)
	ver(menu.aba == "skins", "categoria SKINS abre a lista de skins")
	ver(menu.find_child("SeloSkin", true, false) != null, "selo da skin na aba SKINS")
	await _salvar("skin_garagem_aba")
	var todas := true
	for sk in Skins.do_carro("carro"):
		todas = todas and menu.alvos.has("skin_" + str(sk.id))
	ver(todas, "um cartao por skin")
	ver(menu.alvos["skin_padrao"].position.y == menu.alvos["skin_neon_roxo"].position.y - 6.0, "a skin mostrada fica 6 px mais alta")
	await _tocar(menu, "skin_neon_roxo")
	await esperar(10)
	if foto:
		await _salvar_rapido("skin_fusao")
	ver(menu._garagem._fantasmas.size() == 1, "troca de skin: o carro antigo ainda aparece em fusao")
	await esperar(50)
	ver(Perfil.skin_de("carro") == "padrao" and menu.alvos.has("equipar"), "tocar no cartao so mostra a skin")
	ver(menu._garagem._fantasmas.size() == 0, "a fusao termina e o carro antigo some")
	ver(menu._garagem._suporte.get_child(0).scale.is_equal_approx(menu._garagem._esc_novo) and menu._garagem._esc_novo.x > 1.1, "depois da fusao o carro volta ao tamanho certo")
	ver(_textura(menu._garagem).ends_with("carro_neon_roxo.png"), "o carro do palco 3D troca para a skin")
	await _tocar(menu, "aba_carros")
	await esperar(60)
	ver(Perfil.skin_de("carro") == "padrao" and _textura(menu._garagem) == "", "sair sem equipar volta para a skin equipada")
	await _tocar(menu, "aba_skins")
	await esperar(5)
	await _tocar(menu, "seta_d")
	await esperar(60)
	await _tocar(menu, "equipar")
	await esperar(5)
	ver(Perfil.skin_de("carro") == "neon_roxo" and not menu.alvos.has("equipar"), "a seta passa para a proxima skin e EQUIPAR guarda")
	await _salvar("skin_garagem_neon")
	await _tocar(menu, "skin_padrao")
	await esperar(60)
	await _tocar(menu, "equipar")
	await esperar(5)
	ver(Perfil.skin_de("carro") == "padrao" and _textura(menu._garagem) == "", "voltar ao Padrao tira a skin")
	await _tocar(menu, "skin_ferrugem") # pula uma
	await esperar(60)
	await _tocar(menu, "equipar")
	await esperar(5)
	ver(Perfil.skin_de("carro") == "ferrugem" and _textura(menu._garagem).ends_with("carro_ferrugem.png"), "equipar a Ferrugem guarda e mostra no palco 3D")
	await _salvar("skin_garagem_ferrugem")
	# cliques rapidos no meio da fusao nao deixam carro duplicado
	await _tocar(menu, "skin_neon_roxo")
	await esperar(5)
	await _tocar(menu, "skin_padrao")
	await esperar(70)
	await _tocar(menu, "equipar")
	await esperar(5)
	ver(Perfil.skin_de("carro") == "padrao" and _textura(menu._garagem) == "", "cliques rapidos terminam na ultima skin")
	var carros := 0
	for f in menu._garagem._suporte.get_children():
		if not f.is_queued_for_deletion():
			carros += 1
	ver(carros == 1, "so um carro no palco depois da fusao (%d)" % carros)
	ver(Perfil.skin_de("carro") == "padrao", "perfil guarda a ultima skin")
	await _sirene()
	DirAccess.remove_absolute(Perfil.arquivo)
	print("FIM falhas=%d" % falhas)
	quit(1 if falhas > 0 else 0)
