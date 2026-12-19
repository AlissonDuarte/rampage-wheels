## Controles do celular. godot --path jogo --script res://testes/toque.gd  (com -- --foto salva imagens)
extends SceneTree

const Perfil := preload("res://scripts/perfil.gd")
const Tela := preload("res://scripts/tela.gd")

var falhas := 0
var jogo: Node
var carro: CharacterBody3D
var c: Control

func _initialize() -> void:
	Perfil.arquivo = "user://perfil_teste.cfg"
	Perfil.do_menu = true # partida como a do menu: com bots e pausa
	Tela.forcar_toque = true
	root.size = Vector2i(1560, 720) # proporcao de um iPhone deitado
	_rodar.call_deferred()

func ver(ok: bool, texto: String) -> void:
	print("ok    " if ok else "FALHA ", texto)
	if not ok:
		falhas += 1

func dedo(id: int, pos: Vector2, apertou: bool) -> void:
	var ev := InputEventScreenTouch.new()
	ev.index = id
	ev.position = pos
	ev.pressed = apertou
	root.push_input(ev, true)

func arrastar(id: int, pos: Vector2, andou := Vector2.ZERO) -> void:
	var ev := InputEventScreenDrag.new()
	ev.index = id
	ev.position = pos
	ev.relative = andou
	root.push_input(ev, true)

func quadros(n: int) -> void:
	for i in n:
		await physics_frame

func foto(nome: String) -> void:
	if not "--foto" in OS.get_cmdline_user_args():
		return
	await process_frame
	await RenderingServer.frame_post_draw
	var pasta := ProjectSettings.globalize_path("res://").path_join("../capturas")
	DirAccess.make_dir_recursive_absolute(pasta)
	root.get_texture().get_image().save_png(pasta.path_join(nome + ".png"))

func _rodar() -> void:
	jogo = load("res://main.tscn").instantiate()
	root.add_child(jogo)
	current_scene = jogo
	await quadros(30)
	carro = jogo.carro
	c = jogo.find_child("Controles", true, false)
	var painel: Control = jogo.find_child("Painel", true, false)
	var bots: Node = jogo.get_node("Bots")
	bots.mudar("treino") # sem adversarios atrapalhando as medidas
	await quadros(30)
	ver(c.has_method("repouso") and c.pausa != null, "controles de toque ligados, com pausa")
	ver(not jogo.mira.ativa, "comeca com mira automatica")
	for nome in c.BOTOES:
		if nome != "mirar" and nome != "poder":
			ver(c.peca_em(c.centro(nome)) == nome and Rect2(Vector2.ZERO, c.size).has_point(c.centro(nome)), "botao " + nome + " na tela e sem sobreposicao")
	ver(not c.visivel("poder") and c.peca_em(c.centro("poder")) == "", "botao PODER fica oculto sem poder")
	var painel_poder: Rect2 = painel.rect_poder()
	ver(Rect2(Vector2.ZERO, c.size).encloses(painel_poder), "painel de poder dentro da tela do celular (%s)" % str(painel_poder))
	ver(not painel_poder.intersects(Rect2(c.centro("pausa") - Vector2(34, 34), Vector2(68, 68)).grow(6.0)), "painel de poder nao encosta no botao de pausa")
	ver(painel.retrato_poder().id == "" and not painel.poder_visivel(), "HUD comeca sem poder e painel oculto")
	await foto("toque_parado")

	var stick: Vector2 = c.repouso()
	var inicio := carro.global_position
	dedo(0, stick, true)
	arrastar(0, stick + Vector2(0, -100))
	await quadros(90)
	ver(carro.velocidade > 5.0 and inicio.distance_to(carro.global_position) > 3.0, "analogico para cima acelera (%.1f m/s)" % carro.velocidade)
	var antes := -carro.global_basis.z
	arrastar(0, stick + Vector2(70, -70))
	await quadros(40)
	var curva := rad_to_deg(antes.signed_angle_to(-carro.global_basis.z, Vector3.UP))
	ver(curva < -10.0, "analogico para a direita vira (%.0f graus)" % curva)
	var municao: int = carro.municao
	carro.poder.guardar("tiro_forte") # foto com poder guardado na HUD e no botao PODER
	dedo(1, c.centro("atirar"), true)
	await quadros(30)
	ver(c.visivel("poder") and c.peca_em(c.centro("poder")) == "poder", "botao PODER aparece sem sobreposicao com poder guardado")
	ver(painel.poder_visivel() and painel.retrato_poder().id == "tiro_forte" and painel.retrato_poder().icone == "tiro_forte", "HUD mostra o poder guardado no celular")
	await foto("toque_dirigindo")
	ver(carro.municao < municao, "atirar gasta municao com o outro polegar dirigindo")
	dedo(1, c.centro("atirar"), false)
	carro.nitro = 100.0
	dedo(2, c.centro("nitro"), true)
	await quadros(30)
	ver(carro.nitro < 95.0, "nitro funciona")
	dedo(2, c.centro("nitro"), false)
	dedo(7, c.centro("poder"), true)
	dedo(7, c.centro("poder"), false)
	await quadros(3)
	ver(carro.poder.ultimo_acionado == "tiro_forte" and carro.poder.ativo and carro.poder.restante > 14.5, "botao PODER usa o poder guardado (%.2f s restantes)" % carro.poder.restante)
	ver(painel.retrato_poder().ativo and float(painel.retrato_poder().restante) > 14.5, "HUD mostra o poder ativo com o tempo restante")
	await foto("toque_poder")
	dedo(0, stick, false)
	await quadros(2)
	ver(not Input.is_action_pressed("acelerar") and Input.get_axis("esquerda", "direita") == 0.0 and not Input.is_action_pressed("atirar"), "soltar libera tudo")

	carro.velocity = Vector3.ZERO
	carro.velocidade = 0.0
	dedo(0, stick, true)
	arrastar(0, stick + Vector2(0, 100))
	await quadros(120)
	ver(carro.velocidade < -1.0, "analogico para baixo da re (%.1f m/s)" % carro.velocidade)
	dedo(0, stick, false)

	dedo(3, c.centro("lugar"), true)
	dedo(3, c.centro("lugar"), false)
	await quadros(5)
	ver(jogo.mira.ativa and c.peca_em(c.centro("mirar")) == "mirar", "botao troca para mira manual e mostra TRAVAR")
	var yaw: float = jogo.mira.yaw
	var meio_direito := Vector2(c.size.x * 0.68, c.size.y * 0.4)
	dedo(4, meio_direito, true)
	arrastar(4, meio_direito + Vector2(80, 0), Vector2(80, 0))
	dedo(4, meio_direito, false)
	ver(absf(angle_difference(yaw, jogo.mira.yaw)) > 0.3, "arrastar a direita gira a mira")
	dedo(5, c.centro("mirar"), true)
	dedo(5, c.centro("mirar"), false)
	await quadros(20)
	ver(Input.is_action_pressed("mirar"), "travar fica ligado")
	await foto("toque_manual")

	dedo(6, c.centro("pausa"), true)
	dedo(6, c.centro("pausa"), false)
	await process_frame
	ver(paused, "botao de pausa pausa")
	await foto("toque_pausa")
	jogo.get_node("Pausa").alternar()
	# Cancelamento de toque e interrupcao do sistema nao deixam acelerador/gatilho presos.
	dedo(10, stick, true)
	arrastar(10, stick + Vector2(0, -100))
	dedo(11, c.centro("atirar"), true)
	c._notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	ver(c._dedos.is_empty() and not Input.is_action_pressed("acelerar") and not Input.is_action_pressed("atirar"), "ir ao fundo libera direcao e gatilho")
	dedo(12, c.centro("nitro"), true)
	var cancelado := InputEventScreenTouch.new()
	cancelado.index = 12
	cancelado.position = c.centro("nitro")
	cancelado.pressed = false
	cancelado.canceled = true
	root.push_input(cancelado, true)
	ver(not Input.is_action_pressed("nitro") and not c._dedos.has(12), "toque cancelado libera nitro")
	# Um popup GUI consome o toque antes dos controles da partida.
	dedo(14, c.centro("atirar"), true)
	var bloqueio := Control.new()
	bloqueio.position = c.centro("atirar") - Vector2(80, 80)
	bloqueio.size = Vector2(160, 160)
	bloqueio.mouse_filter = Control.MOUSE_FILTER_STOP
	c.get_parent().add_child(bloqueio)
	await process_frame
	dedo(14, c.centro("atirar"), false)
	ver(not Input.is_action_pressed("atirar"), "soltar sobre popup libera gatilho ja apertado")
	dedo(13, c.centro("atirar"), true)
	ver(not Input.is_action_pressed("atirar"), "toque no popup nao dispara arma por tras")
	dedo(13, c.centro("atirar"), false)
	bloqueio.queue_free()
	print("FIM falhas=", falhas)
	quit(falhas)
