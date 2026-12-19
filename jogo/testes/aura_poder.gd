## Teste e fotos da aura de poder nos carros (spec proposta_vfx/AURA.md, PC e mobile).
## Uso: godot --headless --fixed-fps 60 --path jogo --script res://testes/aura_poder.gd
## Fotos: godot --path jogo --resolution 1560x720 --position 2000,2000 --script res://testes/aura_poder.gd -- --perfil-mobile --foto --saida=<pasta>
extends SceneTree

const Poderes := preload("res://scripts/poderes.gd")
const Carro := preload("res://scripts/carro.gd")
const Bot := preload("res://scripts/bot.gd")

var falhas := 0
var main: Node3D
var carro: CharacterBody3D

func _initialize() -> void:
	_rodar.call_deferred()

func ver(ok: bool, texto: String) -> void:
	print("ok    " if ok else "FALHA ", texto)
	if not ok:
		falhas += 1

func _quadros(n: int) -> void:
	for i in n:
		await process_frame

func _fis(n: int) -> void:
	for i in n:
		await physics_frame

func _arg(nome: String, padrao: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with(nome + "="):
			return a.get_slice("=", 1)
	return padrao

func _rodar() -> void:
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await _quadros(20)
	await _fis(10)
	carro = main.carro
	var combate: Node3D = main.combate
	combate.remover_alvos()
	main.mira.sentar(false)

	var aura: Node3D = carro.get_node_or_null("AuraPoder")
	ver(aura != null, "jogador tem no AuraPoder")
	ver(aura != null and not aura.visible and aura.estado() == "nenhum", "sem poder: aura oculta")

	# Cria um bot rival para testar cortina de fumaca, fantasma e distancia.
	var rival := Carro.new()
	rival.arena = main.arena
	rival.combate = combate
	rival.piloto = Bot.new()
	rival.piloto.carro = rival
	rival.piloto.combate = combate
	rival.piloto.nivel = "facil"
	rival.modelo = 2
	rival.transform = carro.global_transform.translated_local(Vector3(0, 0, -25))
	combate.add_child(rival)
	rival.add_child(rival.piloto)
	combate.inimigos.append(rival)
	await _quadros(5)
	var aura_bot: Node3D = rival.get_node_or_null("AuraPoder")
	ver(aura_bot != null, "bot tem no AuraPoder")

	var exemplos := [
		["azul", "turbo"],
		["vermelho", "tiro_forte"],
		["verde", "escudo"],
		["roxo", "baixa_gravidade"],
		["dourado", "sobrecarga"],
	]
	var fazer_foto := "--foto" in OS.get_cmdline_user_args() and DisplayServer.get_name() != "headless"
	var saida := _arg("--saida", "user://aura_fotos")
	var p_foto := Vector3(90, main.arena.altura(90, 150) + 0.15, 150)
	if fazer_foto:
		DirAccess.make_dir_recursive_absolute(saida)
		var eh_mobile := "--perfil-mobile" in OS.get_cmdline_user_args()
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		DisplayServer.window_set_size(Vector2i(1560, 720) if eh_mobile else Vector2i(1280, 720))
		await _quadros(5)
		carro.global_transform = Transform3D(Basis.looking_at(Vector3(0, 0, -1)), p_foto)
		carro.velocity = Vector3.ZERO
		carro.velocidade = 0.0
		rival.global_position = p_foto + Vector3(0, 0, -200)
		main._camera_livre = true
		main.camera.global_position = p_foto + Vector3(5.2, 3.6, 7.6)
		main.camera.look_at(p_foto + Vector3(0, 0.9, 0))
		await _quadros(15)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(saida.path_join("sem_poder.png"))

	for par in exemplos:
		var cat: String = par[0]
		var pid: String = par[1]
		var cor_esperada: Color = Poderes.cor(cat)
		carro.poder.limpar()
		carro.poder.guardar(pid)
		if fazer_foto:
			carro.turbo = 0.0
			carro.global_transform = Transform3D(Basis.looking_at(Vector3(0, 0, -1)), p_foto)
			carro.velocity = Vector3.ZERO
			carro.velocidade = 0.0
			main.camera.global_position = p_foto + Vector3(5.2, 3.6, 7.6)
			main.camera.look_at(p_foto + Vector3(0, 0.9, 0))
		await _quadros(35)
		ver(aura.visible and aura.estado() == "guardado", "%s guardado: aura visivel" % cat)
		ver(aura.malha_unica(), "%s guardado: 1 quad (1 draw call)" % cat)
		ver(aura.nivel() < 0.05 and is_equal_approx(aura.escala_atual(), 1.35), "%s guardado: nivel 0 e escala 1.35x" % cat)
		ver(aura.cor_atual() == cor_esperada, "%s guardado: cor exata da esfera" % cat)
		if fazer_foto:
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(saida.path_join("%s_guardado.png" % cat))
		carro.usar_poder()
		await _quadros(25)
		if fazer_foto:
			carro.global_transform = Transform3D(Basis.looking_at(Vector3(0, 0, -1)), p_foto)
			carro.velocity = Vector3.ZERO
			carro.velocidade = 0.0
			main.camera.global_position = p_foto + Vector3(5.2, 3.6, 7.6)
			main.camera.look_at(p_foto + Vector3(0, 0.9, 0))
			await _quadros(3)
		ver(aura.visible and aura.estado() == "ativo", "%s ativo: aura visivel" % cat)
		ver(aura.nivel() > 0.95 and is_equal_approx(aura.escala_atual(), 1.90), "%s ativo: nivel 1 e escala 1.90x" % cat)
		if fazer_foto:
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(saida.path_join("%s_ativo.png" % cat))

	# Limpar poder -> recolhe em 0.4 s e some.
	carro.poder.limpar()
	await _quadros(40)
	ver(not aura.visible and aura.estado() == "nenhum", "apos limpar poder: aura some")

	# Troca de modelo mantem escala proporcional ao comprimento (Buggy 3.6 m -> Mini Tanque 6.2 m).
	carro.poder.guardar("turbo")
	await _quadros(20)
	var esc_buggy: float = aura.get_node("Aura").scale.x
	carro.trocar_modelo()
	carro.poder.guardar("turbo")
	await _quadros(20)
	var esc_tanque: float = aura.get_node("Aura").scale.x
	ver(esc_tanque > esc_buggy, "Mini Tanque usa aura maior que Buggy (%.2f -> %.2f)" % [esc_buggy, esc_tanque])
	carro.poder.limpar()

	# Cortina de fumaca: bot oculto a 40 m nao mostra aura; a 8 m mostra; dono sempre ve.
	rival.global_position = main.camera.global_position + Vector3(0, 0, -40)
	rival.global_position.y = main.arena.altura(rival.global_position.x, rival.global_position.z)
	rival.poder.limpar()
	rival.poder.guardar("cortina_fumaca")
	rival.usar_poder()
	await _quadros(20)
	ver(not aura_bot.visible and aura_bot.oculto_por_fumaca(), "bot com cortina a 40 m: aura oculta")
	rival.global_position = main.camera.global_position + Vector3(0, 0, -8)
	rival.global_position.y = main.arena.altura(rival.global_position.x, rival.global_position.z)
	await _quadros(5)
	ver(aura_bot.visible and not aura_bot.oculto_por_fumaca(), "bot com cortina a 8 m: aura visivel")
	carro.poder.limpar()
	carro.poder.guardar("cortina_fumaca")
	carro.usar_poder()
	await _quadros(15)
	ver(aura.visible, "dono com cortina continua vendo propria aura")

	# Fantasma: aura azul com visivel x0.5, irma de _visual.
	carro.poder.limpar()
	carro.poder.guardar("fantasma")
	carro.usar_poder()
	await _quadros(20)
	ver(aura.get_parent() == carro and aura.visible and aura.visivel_fator() <= 0.55 and aura.visivel_fator() >= 0.45, "fantasma: aura continua visivel com visivel x0.5 (%.2f)" % aura.visivel_fator())

	# Aviso nos ultimos 2 s: restante <= 2.0 faz piscar entre 0.4 e 1.0.
	carro.poder.restante = 1.5
	var min_v := 1.0
	var max_v := 0.0
	for i in 20:
		await _quadros(1)
		min_v = minf(min_v, aura.visivel_fator())
		max_v = maxf(max_v, aura.visivel_fator())
	ver(min_v < max_v - 0.1, "ultimos 2 s: aura pisca como aviso (%.2f..%.2f)" % [min_v, max_v])

	# Distancia: longe da camera (> alcance) oculta.
	rival.poder.limpar()
	rival.poder.guardar("turbo")
	rival.usar_poder()
	var dist_longe := 180.0
	rival.global_position = main.camera.global_position + Vector3(0, 0, -dist_longe)
	await _quadros(10)
	ver(not aura_bot.visible and aura_bot.oculto_por_distancia(), "bot distante (>%.0fm): aura suspensa" % dist_longe)

	# Morte: fade de 0.15 s e some.
	carro.receber(99999.0)
	await _quadros(20)
	ver(not aura.visible and aura.nivel() == 0.0, "ao morrer: aura some apos fade de 0.15 s")

	if fazer_foto:
		var p_tanque := Vector3(105, main.arena.altura(105, 150) + 0.15, 150)
		carro._renascer()
		carro.modelo = 1
		carro._montar()
		carro.global_transform = Transform3D(Basis.looking_at(Vector3(0, 0, -1)), p_tanque)
		rival.global_position = p_tanque + Vector3(0, 0, -200)
		carro.poder.guardar("escudo")
		carro.usar_poder()
		main.camera.global_position = p_tanque + Vector3(7.0, 4.8, 10.5)
		main.camera.look_at(p_tanque + Vector3(0, 1.3, 0))
		await _quadros(25)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(saida.path_join("tanque_verde_escudo_ativo.png"))

	print("FIM aura_poder falhas=", falhas)
	quit(falhas)
