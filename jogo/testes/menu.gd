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

## Tela inicial: tudo dentro da tela, alvos de toque >= 84 (44 pt no iPhone), textos sem corte, nenhum numero
## inventado, o que existe abre e o que nao existe so avisa "em breve".
func _tela_inicial(menu: Control, t: Vector2) -> void:
	var tela := Rect2(Vector2.ZERO, t)
	var dentro := true
	var grandes := true
	for nome in menu.alvos:
		var r: Rect2 = menu.alvos[nome]
		if not tela.encloses(r):
			dentro = false
			print("  fora da tela: ", nome, " ", r)
		if r.size.x < 84.0 - 0.01 or r.size.y < 84.0 - 0.01:
			grandes = false
			print("  alvo pequeno: ", nome, " ", r.size)
	ver(menu.alvos.size() >= 14, "tela inicial tem os botoes da referencia (%d)" % menu.alvos.size())
	ver(dentro, "nenhum botao sai da tela")
	ver(grandes, "todos os alvos de toque com 84 x 84 ou mais")
	var cortados := []
	var numeros := []
	var regex := RegEx.create_from_string("[0-9]")
	for l in menu._ui.find_children("*", "Label", true, false):
		var lb := l as Label
		if not lb.is_visible_in_tree():
			continue
		var f: Font = lb.get_theme_font("font")
		var tam := lb.get_theme_font_size("font_size")
		var largura := f.get_string_size(lb.text, HORIZONTAL_ALIGNMENT_LEFT, -1, tam).x
		if largura > lb.size.x + 1.0:
			cortados.append(lb.text)
		var g := lb.get_global_rect()
		if not tela.grow(1.0).encloses(g):
			cortados.append(lb.text + " (fora)")
		if regex.search(lb.text):
			numeros.append(lb.text)
	ver(cortados.is_empty(), "nenhum texto cortado na tela inicial %s" % str(cortados))
	ver(numeros.is_empty(), "nenhum numero inventado (moedas, nivel, passe) %s" % str(numeros))
	# artes oficiais: todas na tela, com mipmaps e sem distorcer (proporcao da caixa x da imagem quando nao cabe centrada)
	var ruins := []
	for nome in ["avatar", "comprar_passe", "estrela", "online", "garagem", "loja", "pilotos"]:
		var a := menu._ui.find_child("Arte_" + nome, true, false) as TextureRect
		if a == null or a.texture == null or not a.texture.get_image().has_mipmaps():
			ruins.append(nome)
		elif a.stretch_mode != TextureRect.STRETCH_KEEP_ASPECT_CENTERED and absf(a.size.aspect() / a.texture.get_size().aspect() - 1.0) > 0.01:
			ruins.append(nome + " (distorcida)")
	ver(ruins.is_empty(), "artes oficiais carregam com mipmaps e sem distorcao %s" % str(ruins))
	var molduras: int = menu._ui.find_children("Moldura*", "NinePatchRect", true, false).size() + menu._ui.find_children("@NinePatchRect*", "NinePatchRect", true, false).size()
	ver(molduras >= 7, "cartoes e atalhos usam a moldura oficial em 9-slice (%d)" % molduras)
	# o que nao existe so avisa; abre a janela de opcoes e volta
	for nome in ["loja", "pilotos", "passe", "missoes", "criar_sala", "moedas", "amigos", "correio", "aba_loja", "aba_missões"]:
		if menu.alvos.has(nome):
			await clicar(menu.alvos[nome].get_center())
			await esperar(2)
	ver(menu.tela == "inicio" and menu.janela == "" and current_scene == menu, "itens EM BREVE nao mudam de tela")
	await clicar(menu.alvos["opcoes"].get_center())
	await esperar()
	ver(menu.janela == "opcoes", "engrenagem abre as opcoes (controles)")
	await _salvar("menu_opcoes")
	menu.abrir_janela("")
	await esperar()
	# 4 cliques rapidos seguidos numa aba EM BREVE nao travam e a GARAGEM da barra de cima abre
	for i in 4:
		await clicar(menu.alvos["aba_loja"].get_center())
	await clicar(menu.alvos["aba_garagem"].get_center())
	await esperar(6)
	ver(menu.tela == "garagem", "aba GARAGEM abre a garagem")
	menu.abrir("inicio")
	await esperar(10)
	ver(menu.tela == "inicio" and menu.alvos.has("jogar"), "volta para a tela inicial")
	var vit: Control = menu.get("_vitrine")
	ver(vit != null and vit.pronto, "carro equipado aparece na plataforma")
	var sem_arte := []
	for c in menu.CARROS:
		for sk in menu.Skins.do_carro(c.arq):
			if not ResourceLoader.exists(menu.Vitrine.recorte_de(c.arq, sk.id)):
				sem_arte.append("%s:%s" % [c.arq, sk.id])
	ver(sem_arte.is_empty(), "todo carro e skin tem a arte assada da tela inicial (testes/fundo_menu.gd) %s" % str(sem_arte))
	ver(vit != null and vit.find_child("VitrineRecorte", true, false) != null, "tela inicial usa a arte assada, sem montar palco 3D")
	ver(vit == null or vit.find_children("*", "SubViewport", true, false).is_empty(), "vitrine solta o 3D depois de desenhar")

func _rodar() -> void:
	change_scene_to_file("res://menu.tscn")
	await esperar(10)
	var menu: Control = current_scene
	var t: Vector2 = menu.size
	var m: float = menu._margem()
	await _salvar("menu_inicio")
	await _tela_inicial(menu, t)
	await clicar(menu.alvos["garagem"].get_center()) # GARAGEM
	await esperar(10)
	ver(menu.tela == "garagem" and menu.find_child("*", false, false) != null, "botao abre a garagem")
	await _salvar("menu_garagem")
	var livre: float = t.x - m - 314 - (m + 134)
	var qtd: int = menu.CARROS.size() # 5 cartoes desde o Tanuki
	var larg: float = minf(196.0, (livre - (qtd - 1) * 14) / float(qtd))
	var x0: float = m + 134 + (livre - (qtd * larg + (qtd - 1) * 14)) * 0.5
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
	# garagem 3D: SubViewport, mouse drag, toque 1 dedo, pinca 2 dedos, sem auto-giro, sem botao RESETAR VISTA e fallback PNG
	var g: Node3D = menu._garagem
	ver(g != null and menu._vp is SubViewport and bool(g.estado_vista().modelo_ok), "garagem usa SubViewport com modelo 3D carregado")
	ver(is_equal_approx(menu._vp.scaling_3d_scale, 1.0) and menu._vp.msaa_3d == Viewport.MSAA_2X, "palco da garagem a 100% com MSAA 2x (tambem no celular)")
	var nitidas := true
	for arq in ["carro_neon_roxo", "carro_ferrugem", "tanque_urutu_x"]:
		var tx: Texture2D = load("res://modelos/skins/%s.png" % arq)
		nitidas = nitidas and tx != null and tx.get_image() != null and tx.get_image().has_mipmaps()
	ver(nitidas, "texturas das skins com mipmaps")
	var todos_3d := true
	for ci in menu.CARROS.size():
		menu.ver_carro(ci)
		await esperar(2)
		if not bool(g.estado_vista().modelo_ok):
			todos_3d = false
	ver(menu.CARROS.size() == 5 and menu.CARROS[4].arq == "tanuki", "garagem tem o 5o carro, o Tanuki")
	ver(todos_3d, "todos os 5 modelos 3D carregam na garagem")
	var tem_reset := false
	for l in menu.find_children("*", "Label", true, false):
		if "RESETAR" in (l as Label).text.to_upper():
			tem_reset = true
	ver(not tem_reset, "botao RESETAR VISTA foi removido")
	# Arrasto real de MOUSE (caminho normal de entrada, sobre o carro)
	var centro_carro := t * Vector2(0.5, 0.45)
	var giro0: float = float(g.estado_vista().giro)
	var mb_on := InputEventMouseButton.new()
	mb_on.button_index = MOUSE_BUTTON_LEFT; mb_on.pressed = true; mb_on.position = centro_carro
	root.push_input(mb_on, true)
	var mm := InputEventMouseMotion.new()
	mm.position = centro_carro + Vector2(140, 24); mm.relative = Vector2(140, 24); mm.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(mm, true)
	var mb_off := InputEventMouseButton.new()
	mb_off.button_index = MOUSE_BUTTON_LEFT; mb_off.pressed = false; mb_off.position = centro_carro + Vector2(140, 24)
	root.push_input(mb_off, true)
	await esperar(2)
	var giro1: float = float(g.estado_vista().giro)
	ver(absf(giro1 - giro0) > 0.5, "arrasto real de mouse gira o carro 3D (delta=%.2f)" % (giro1 - giro0))
	await esperar(8)
	ver(absf(float(g.estado_vista().giro) - giro1) > 0.02, "inercia continua girando apos soltar o mouse")
	# Arrasto real de TOQUE 1 dedo sobre o carro e sobre a UI de atributos
	var gt0: float = float(g.estado_vista().giro)
	var st_on := InputEventScreenTouch.new()
	st_on.index = 0; st_on.position = centro_carro; st_on.pressed = true
	root.push_input(st_on, true)
	var sd := InputEventScreenDrag.new()
	sd.index = 0; sd.position = centro_carro + Vector2(-120, 0); sd.relative = Vector2(-120, 0)
	root.push_input(sd, true)
	var st_off := InputEventScreenTouch.new()
	st_off.index = 0; st_off.position = centro_carro + Vector2(-120, 0); st_off.pressed = false
	root.push_input(st_off, true)
	await esperar(2)
	var gt1: float = float(g.estado_vista().giro)
	ver(absf(gt1 - gt0) > 0.4, "arrasto real de 1 dedo gira o carro 3D (delta=%.2f)" % (gt1 - gt0))
	var painel_stats := Vector2(t.x - m - 150, 240.0)
	var gp0: float = float(g.estado_vista().giro)
	var sp_on := InputEventScreenTouch.new()
	sp_on.index = 1; sp_on.position = painel_stats; sp_on.pressed = true
	root.push_input(sp_on, true)
	var spd := InputEventScreenDrag.new()
	spd.index = 1; spd.position = painel_stats + Vector2(90, 0); spd.relative = Vector2(90, 0)
	root.push_input(spd, true)
	var sp_off := InputEventScreenTouch.new()
	sp_off.index = 1; sp_off.position = painel_stats + Vector2(90, 0); sp_off.pressed = false
	root.push_input(sp_off, true)
	await esperar(2)
	ver(absf(float(g.estado_vista().giro) - gp0) > 0.3, "arrasto de 1 dedo sobre painel de atributos tambem gira")
	# Pinca real com 2 dedos aproxima o zoom
	g.dar_zoom(999.0)
	var d_antes: float = float(g.estado_vista().dist_alvo)
	var p0 := InputEventScreenTouch.new()
	p0.index = 0; p0.position = centro_carro + Vector2(-80, 0); p0.pressed = true
	var p1 := InputEventScreenTouch.new()
	p1.index = 1; p1.position = centro_carro + Vector2(80, 0); p1.pressed = true
	root.push_input(p0, true)
	root.push_input(p1, true)
	var pd := InputEventScreenDrag.new()
	pd.index = 1; pd.position = centro_carro + Vector2(180, 0); pd.relative = Vector2(100, 0)
	root.push_input(pd, true)
	var p0o := InputEventScreenTouch.new()
	p0o.index = 0; p0o.position = p0.position; p0o.pressed = false
	var p1o := InputEventScreenTouch.new()
	p1o.index = 1; p1o.position = pd.position; p1o.pressed = false
	root.push_input(p0o, true)
	root.push_input(p1o, true)
	ver(float(g.estado_vista().dist_alvo) < d_antes - 1.0, "pinca real com 2 dedos aproxima a camera")
	# Limites de pitch e zoom
	g.girar(0.0, 9999.0)
	ver(float(g.estado_vista().pitch) <= g.PITCH_MAX + 0.001, "pitch superior limitado")
	g.girar(0.0, -9999.0)
	ver(float(g.estado_vista().pitch) >= g.PITCH_MIN - 0.001, "pitch inferior limitado")
	for _k in 20:
		var mw_up := InputEventMouseButton.new()
		mw_up.button_index = MOUSE_BUTTON_WHEEL_UP; mw_up.pressed = true; mw_up.position = centro_carro
		root.push_input(mw_up, true)
		var mw_up_r := InputEventMouseButton.new()
		mw_up_r.button_index = MOUSE_BUTTON_WHEEL_UP; mw_up_r.pressed = false; mw_up_r.position = centro_carro
		root.push_input(mw_up_r, true)
	ver(is_equal_approx(float(g.estado_vista().dist_alvo), g.DIST_MIN), "zoom minimo limitado via roda do mouse")
	for _k in 20:
		var mw_dn := InputEventMouseButton.new()
		mw_dn.button_index = MOUSE_BUTTON_WHEEL_DOWN; mw_dn.pressed = true; mw_dn.position = centro_carro
		root.push_input(mw_dn, true)
		var mw_dn_r := InputEventMouseButton.new()
		mw_dn_r.button_index = MOUSE_BUTTON_WHEEL_DOWN; mw_dn_r.pressed = false; mw_dn_r.position = centro_carro
		root.push_input(mw_dn_r, true)
	ver(is_equal_approx(float(g.estado_vista().dist_alvo), g.DIST_MAX), "zoom maximo limitado via roda do mouse")
	var ok_fb: bool = g.mostrar({"arq": "modelo_inexistente_teste", "esc": 1.0})
	ver(not ok_fb, "modelo ausente retorna false para fallback PNG")
	menu.ver_carro(3)
	await esperar(2)
	# Sem giro automatico quando parado (mesmo depois de 2.5 s)
	g._vel_giro = 0.0
	g._vel_pitch = 0.0
	g._resetando = false
	var giro_parado: float = float(g.estado_vista().giro)
	await esperar(150)
	ver(absf(float(g.estado_vista().giro) - giro_parado) < 0.001, "sem giro automatico quando parado")
	await clicar(Vector2(t.x - m - 42, 54)) # casa
	await esperar()
	ver(menu.tela == "inicio", "casa volta ao inicio")
	await clicar(menu.alvos["jogar_online"].get_center()) # JOGAR ONLINE
	await esperar()
	ver(menu.janela == "salas", "abre a janela de salas")
	await _salvar("menu_salas")
	await clicar(menu.alvos["jogar"].get_center()) # JOGAR atras da janela
	await esperar()
	ver(current_scene == menu, "janela segura os toques de tras")
	menu.abrir_janela("")
	await esperar()
	await clicar(menu.alvos["jogar"].get_center()) # JOGAR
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
