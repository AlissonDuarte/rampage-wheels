## Menu. godot --path jogo --script res://testes/menu.gd  (com -- --foto salva imagens)
extends SceneTree

const Perfil := preload("res://scripts/perfil.gd")

var falhas := 0
var foto := false

func _initialize() -> void:
	foto = "--foto" in OS.get_cmdline_user_args()
	Perfil.arquivo = "user://perfil_teste.cfg" # nunca mexe no perfil de quem joga
	DirAccess.remove_absolute(Perfil.arquivo)
	_rodar.call_deferred()

func ver(ok: bool, texto: String) -> void:
	print("ok    " if ok else "FALHA ", texto)
	if not ok:
		falhas += 1

func _salvar(nome: String) -> void:
	if not foto:
		return
	for i in 40:
		await process_frame
	await RenderingServer.frame_post_draw
	var pasta := ProjectSettings.globalize_path("res://").path_join("../capturas")
	DirAccess.make_dir_recursive_absolute(pasta)
	root.get_texture().get_image().save_png(pasta.path_join(nome + ".png"))

## Clica de verdade no botao cujo centro fica em p. Apertar e soltar vao no mesmo quadro:
## entre quadros, a janela fora da tela pode cancelar o clique.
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

func esperar(n := 4) -> void:
	for i in n:
		await process_frame

func _rodar() -> void:
	change_scene_to_file("res://menu.tscn")
	await esperar(10)
	var menu: Control = current_scene
	var t: Vector2 = menu.size
	var m: float = menu._margem()
	await _salvar("menu_inicio")
	await clicar(Vector2(m + 75, t.y - 72)) # GARAGEM
	await esperar(10)
	ver(menu.tela == "garagem" and menu.find_child("*", false, false) != null, "botao abre a garagem")
	await _salvar("menu_garagem")
	var livre: float = t.x - m - 314 - (m + 134)
	var larg: float = minf(196.0, (livre - 42) / 4.0)
	var x0: float = m + 134 + (livre - (4 * larg + 42)) * 0.5
	await clicar(Vector2(x0 + 3 * (larg + 14) + larg * 0.5, t.y - 80)) # RAZOR
	await esperar()
	if menu.vendo != 3:
		print("  depurar: sob o ponteiro=", root.gui_get_hovered_control(), " tela=", menu.tela, " tamanho=", menu.size)
	ver(menu.vendo == 3 and Perfil.escolhido == 0, "cartao mostra o carro sem equipar")
	await clicar(Vector2(t.x - m - 150, t.y - 73)) # EQUIPAR
	await esperar()
	ver(Perfil.escolhido == 3, "equipar guarda o carro")
	Perfil.escolhido = 0
	Perfil.carregar()
	ver(Perfil.escolhido == 3, "a escolha fica salva")
	await _salvar("menu_garagem_razor")
	# garagem 3D: SubViewport, rotacao com inercia, zoom (roda e pinca), reset, auto-giro e fallback PNG
	var g: Node3D = menu._garagem
	ver(g != null and menu._vp is SubViewport and bool(g.estado_vista().modelo_ok), "garagem usa SubViewport com modelo 3D carregado")
	var todos_3d := true
	for ci in 4:
		menu.ver_carro(ci)
		await esperar(2)
		if not bool(g.estado_vista().modelo_ok):
			todos_3d = false
	ver(todos_3d, "todos os 4 modelos 3D carregam na garagem")
	var giro0: float = float(g.estado_vista().giro)
	g.definir_interagindo(true)
	g.girar(120.0, 40.0)
	g.definir_interagindo(false)
	var giro1: float = float(g.estado_vista().giro)
	ver(absf(giro1 - giro0) > 0.5, "arrastar gira o carro 3D")
	await esperar(8)
	ver(absf(float(g.estado_vista().giro) - giro1) > 0.02, "inercia continua girando apos soltar")
	g.girar(0.0, 9999.0)
	ver(float(g.estado_vista().pitch) <= g.PITCH_MAX + 0.001, "pitch superior limitado")
	g.girar(0.0, -9999.0)
	ver(float(g.estado_vista().pitch) >= g.PITCH_MIN - 0.001, "pitch inferior limitado")
	g.dar_zoom(-999.0)
	ver(is_equal_approx(float(g.estado_vista().dist_alvo), g.DIST_MIN), "zoom minimo limitado")
	g.dar_zoom(999.0)
	ver(is_equal_approx(float(g.estado_vista().dist_alvo), g.DIST_MAX), "zoom maximo limitado")
	# pinca com dois dedos no celular
	var d_antes: float = float(g.estado_vista().dist_alvo)
	g.multiplicar_zoom(0.7)
	ver(float(g.estado_vista().dist_alvo) < d_antes, "zoom de pinca aproxima a camera")
	await clicar(Vector2(t.x - m - 150, t.y - 214)) # RESETAR VISTA
	await esperar(35)
	ver(absf(float(g.estado_vista().dist) - g.DIST_PADRAO) < 0.8 and absf(float(g.estado_vista().pitch) - g.PITCH_PADRAO) < 0.08, "botao RESETAR VISTA volta ao angulo e zoom padrao")
	var ok_fb: bool = g.mostrar({"arq": "modelo_inexistente_teste", "esc": 1.0})
	ver(not ok_fb, "modelo ausente retorna false para fallback PNG")
	menu.ver_carro(3)
	await esperar(2)
	# volta ao carro 3 equipado e checa auto-giro
	g._ocioso = g.ESPERA_AUTO_GIRO + 0.5
	g._vel_giro = 0.0
	g._resetando = false
	var giro_auto0: float = float(g.estado_vista().giro)
	await esperar(10)
	ver(float(g.estado_vista().giro) > giro_auto0 + 0.005, "giro automatico lento roda quando parado")
	await clicar(Vector2(t.x - m - 42, 54)) # casa
	await esperar()
	ver(menu.tela == "inicio", "casa volta ao inicio")
	await clicar(Vector2(t.x - m - 150, t.y - 211)) # ENTRAR EM SALA
	await esperar()
	ver(menu.janela == "salas", "abre a janela de salas")
	await _salvar("menu_salas")
	await clicar(Vector2(t.x - m - 170, t.y - 80)) # JOGAR atras da janela
	await esperar()
	ver(current_scene == menu, "janela segura os toques de tras")
	menu.abrir_janela("")
	await esperar()
	await clicar(Vector2(t.x - m - 170, t.y - 80)) # JOGAR
	for i in 900:
		await process_frame
		if current_scene and current_scene != menu and current_scene.get("carro"):
			break
	await esperar(20)
	var main: Node = current_scene
	ver(main != null and main.get("carro") != null, "jogar abre a partida")
	if main and main.get("carro"):
		ver(main.carro.modelo == 3, "entra com o carro equipado")
		ver(main.get_node("Bots").modo == "medio" and main.combate.inimigos.size() == 4, "com quatro bots")
		await _salvar("menu_partida")
		var pausa: CanvasLayer = main.get_node("Pausa")
		pausa.alternar()
		ver(paused, "pausa para o jogo")
		await _salvar("menu_pausa")
		pausa._sair()
		await esperar(10)
		ver(not paused and current_scene != null and current_scene.get("tela") != null, "volta ao menu")
	DirAccess.remove_absolute(Perfil.arquivo)
	print("FIM falhas=%d" % falhas)
	quit(1 if falhas else 0)
