## Menu. godot --path jogo --script res://testes/menu.gd  (com -- --foto salva imagens)
extends SceneTree

const Perfil := preload("res://scripts/perfil.gd")
const Online := preload("res://scripts/online.gd")

var falhas := 0
var foto := false

func _initialize() -> void:
	foto = "--foto" in OS.get_cmdline_user_args()
	Perfil.arquivo = "user://perfil_teste.cfg" # nunca mexe no perfil de quem joga
	DirAccess.remove_absolute(Perfil.arquivo)
	_conta_de_teste("token-de-teste")
	_rodar.call_deferred()

## Conta de mentira, num arquivo proprio: o menu aparece como logado sem falar com servidor.
func _conta_de_teste(refresh: String, url := "http://127.0.0.1:9") -> void:
	Online.arquivo_padrao = "user://online_teste_menu.cfg"
	Online._sessoes.clear()
	var c := ConfigFile.new()
	c.set_value("servidor", "url", url)
	c.set_value("conta", "refresh", refresh)
	c.save(Online.arquivo_padrao)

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

## Garagem: alvos dentro da tela, com 44 pt e sem encostar um no outro; textos sem contorno; 24 px entre a fileira e o botao.
func _garagem_layout(menu: Control, t: Vector2) -> void:
	for aba in ["carros", "pilotos", "skins"]:
		await clicar(menu.alvos["aba_" + aba].get_center())
		await esperar()
		ver(menu.aba == aba, "aba %s abre" % aba.to_upper())
		var ok := true
		var nomes: Array = menu.alvos.keys()
		for a in nomes:
			var r: Rect2 = menu.alvos[a]
			if not Rect2(Vector2.ZERO, t).encloses(r) or r.size.x < 83.9 or r.size.y < 83.9:
				ok = false
				print("  fora da tela ou pequeno: ", a, " ", r)
			for b in nomes:
				if a < b and r.grow(-0.5).intersects(menu.alvos[b]):
					ok = false
					print("  encosta: ", a, " ", r, " em ", b, " ", menu.alvos[b])
		ver(ok, "garagem %s: botoes na tela, grandes e separados" % aba)
		var limpo := true
		for l in menu._ui.find_children("*", "Label", true, false):
			var rot := l as Label
			var f := rot.get_theme_font("font")
			if rot.has_theme_constant_override("outline_size") or f.get_string_size(rot.text, HORIZONTAL_ALIGNMENT_LEFT, -1, rot.get_theme_font_size("font_size")).x > rot.size.x + 1.0:
				limpo = false
				print("  contorno ou corte: ", rot.text)
		ver(limpo, "garagem %s: textos sem contorno e sem corte" % aba)
		if aba != "pilotos":
			var fim := 0.0
			for a in nomes:
				if str(a).begins_with("carro_") or str(a).begins_with("skin_") or a == "seta_d":
					fim = maxf(fim, menu.alvos[a].end.x)
			ver(fim > 0.0 and t.x - menu._margem() - 300.0 - fim >= 23.9, "garagem %s: 24 px ate o botao da direita" % aba)
	# estados do botao: comprar mostra o preco (nenhuma skin a venda ainda)
	var g: Control = menu._grupo(Rect2(0, 0, 300, 98))
	menu._cta(g, "comprar", 100)
	ver(menu.alvos.has("comprar") and g.find_children("*", "Label", true, false).size() == 2, "botao COMPRAR com preco")
	menu.mudar_aba("carros")
	await esperar()

## O chao do carro cai no meio da plataforma da arte, com qualquer zoom.
func _apoiado(menu: Control, t: Vector2) -> void:
	var g: Node3D = menu._garagem
	var pior := 0.0
	for d in [g.DIST_MAX, g.DIST_MIN]:
		g._dist = d
		g._dist_alvo = d
		g._aplicar_vista()
		var h: TextureRect = menu._hangar
		var meio: Vector2 = h.position + g.CENTRO / g.ARTE * h.size
		var k: float = t.y / menu._vp.size.y
		pior = maxf(pior, meio.distance_to(g._camera.unproject_position(Vector3.ZERO) * k))
		# e o anel tambem: na arte ele vai de 328 a 1012 (meio do anel laranja)
		var de := INF
		var ate := -INF
		for a in 72:
			var q: float = g._camera.unproject_position(Vector3(cos(TAU * a / 72.0), 0, sin(TAU * a / 72.0)) * g.RAIO_ANEL).x * k
			de = minf(de, q)
			ate = maxf(ate, q)
		pior = maxf(pior, maxf(absf(de - (h.position.x + 328.0 / 1344.0 * h.size.x)), absf(ate - (h.position.x + 1012.0 / 1344.0 * h.size.x))))
		ver(h.position.x <= 0.5 and h.position.y <= 0.5 and h.position.x + h.size.x >= t.x - 0.5 and h.position.y + h.size.y >= t.y - 0.5, "a arte cobre a tela toda")
	ver(pior < 3.0, "carro no meio da plataforma, no tamanho do anel da arte (erro %.1f px)" % pior)
	ver(menu._garagem._suporte.find_child("SombraContato", true, false) != null, "sombra de contato embaixo do carro")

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
	for nome in ["pilotos", "passe", "comprar_passe", "amigos", "correio", "aba_pilotos"]:
		if menu.alvos.has(nome):
			await clicar(menu.alvos[nome].get_center())
			await esperar(2)
	ver(menu.tela == "inicio" and menu.janela == "" and current_scene == menu, "itens EM BREVE nao mudam de tela")
	for nome in ["missoes", "aba_missões"]: # sem servidor: a janela abre, diz que esta indisponivel e fecha
		await clicar(menu.alvos[nome].get_center())
		await esperar()
		ver(menu.janela == "missoes" and menu._ui.find_children("*", "Label", true, false).any(func(l): return l.text == "Indisponível no momento"), "%s abre as missoes, indisponiveis sem servidor" % nome)
		await clicar(menu.alvos["fechar"].get_center())
		await esperar()
	await clicar(menu.alvos["opcoes"].get_center())
	await esperar()
	ver(menu.janela == "opcoes", "engrenagem abre as opcoes (controles)")
	await _salvar("menu_opcoes")
	menu.abrir_janela("")
	await esperar()
	# 4 cliques rapidos seguidos numa aba EM BREVE nao travam e a GARAGEM da barra de cima abre
	for i in 4:
		await clicar(menu.alvos["aba_pilotos"].get_center())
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
	# sem janela o Godot usa uma tela quadrada; testa no formato do PC, ou no do iPhone com --perfil-mobile
	if DisplayServer.get_name() == "headless":
		await process_frame
		root.size = Vector2i(1792, 828) if "--perfil-mobile" in OS.get_cmdline_user_args() else Vector2i(1280, 720)
	change_scene_to_file("res://menu.tscn")
	await esperar(10)
	var menu: Control = current_scene
	var t: Vector2 = menu.size
	print("tela ", t)
	var m: float = menu._margem()
	await _salvar("menu_inicio")
	await _tela_inicial(menu, t)
	await clicar(menu.alvos["garagem"].get_center()) # GARAGEM
	await esperar(10)
	ver(menu.tela == "garagem" and menu.find_child("*", false, false) != null, "botao abre a garagem")
	await _salvar("menu_garagem")
	await _garagem_layout(menu, t)
	await clicar(menu.alvos["carro_3"].get_center()) # RAZOR
	await esperar()
	if menu.vendo != 3:
		print("  depurar: sob o ponteiro=", root.gui_get_hovered_control(), " tela=", menu.tela, " tamanho=", menu.size)
	ver(menu.vendo == 3 and Perfil.escolhido == 0, "cartao mostra o carro sem equipar")
	ver(menu.alvos.has("equipar"), "carro nao equipado mostra EQUIPAR")
	await clicar(menu.alvos["equipar"].get_center())
	await esperar()
	ver(Perfil.escolhido == 3, "equipar guarda o carro")
	ver(not menu.alvos.has("equipar") and menu.find_child("CTA_equipado", true, false) != null, "equipado: botao grafite, sem toque")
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
	# a camera segue a arte do hangar: arrastar para cima ou para baixo nao mexe nela
	var cam: Transform3D = g._camera.transform
	g.girar(40.0)
	await esperar(3)
	ver(g._camera.transform.is_equal_approx(cam), "a camera fica parada na altura da arte")
	for _k in 20:
		var mw_up := InputEventMouseButton.new()
		mw_up.button_index = MOUSE_BUTTON_WHEEL_UP; mw_up.pressed = true; mw_up.position = centro_carro
		root.push_input(mw_up, true)
		var mw_up_r := InputEventMouseButton.new()
		mw_up_r.button_index = MOUSE_BUTTON_WHEEL_UP; mw_up_r.pressed = false; mw_up_r.position = centro_carro
		root.push_input(mw_up_r, true)
	ver(is_equal_approx(float(g.estado_vista().dist_alvo), g.dist_min()), "zoom minimo limitado via roda do mouse")
	for _k in 20:
		var mw_dn := InputEventMouseButton.new()
		mw_dn.button_index = MOUSE_BUTTON_WHEEL_DOWN; mw_dn.pressed = true; mw_dn.position = centro_carro
		root.push_input(mw_dn, true)
		var mw_dn_r := InputEventMouseButton.new()
		mw_dn_r.button_index = MOUSE_BUTTON_WHEEL_DOWN; mw_dn_r.pressed = false; mw_dn_r.position = centro_carro
		root.push_input(mw_dn_r, true)
	ver(is_equal_approx(float(g.estado_vista().dist_alvo), g.DIST_MAX), "zoom maximo limitado via roda do mouse")
	await _apoiado(menu, t)
	for ci in menu.CARROS.size(): # no zoom maximo nenhum carro entra na barra, nas abas ou no painel
		menu.ver_carro(ci)
		await esperar(2)
		g.dar_zoom(-99.0)
		g._dist = g._dist_alvo
		g._aplicar_vista()
		var ky: float = t.y / menu._vp.size.y
		var topo: float = g._camera.unproject_position(Vector3(0, g._corpo.y, 0)).y * ky
		var lado: float = g._camera.unproject_position(Vector3(g._corpo.x, 0, 0)).x * ky
		ver(topo >= 58.0 and lado <= t.x - m - 300.0 and g._dist < g.DIST_MAX - 1.0, "zoom do %s para antes da interface (topo %.0f, lado %.0f)" % [menu.CARROS[ci].nome, topo, lado])
	g.dar_zoom(99.0)
	var ok_fb: bool = g.mostrar({"arq": "modelo_inexistente_teste", "esc": 1.0})
	ver(not ok_fb, "modelo ausente retorna false para fallback PNG")
	menu.ver_carro(3)
	await esperar(2)
	# Sem giro automatico quando parado (mesmo depois de 2.5 s)
	g._vel_giro = 0.0
	g._resetando = false
	var giro_parado: float = float(g.estado_vista().giro)
	await esperar(150)
	ver(absf(float(g.estado_vista().giro) - giro_parado) < 0.001, "sem giro automatico quando parado")
	ver(menu._vp.render_target_update_mode == SubViewport.UPDATE_DISABLED, "carro parado: o palco 3D para de desenhar")
	g.girar(30.0)
	await esperar(1)
	ver(menu._vp.render_target_update_mode == SubViewport.UPDATE_ALWAYS, "girou: o palco 3D volta a desenhar")
	await clicar(menu.alvos["casa"].get_center())
	await esperar()
	ver(menu.tela == "inicio", "casa volta ao inicio")
	var onde_jogar: Vector2 = menu.alvos["jogar"].get_center()
	await clicar(menu.alvos["jogar_online"].get_center()) # JOGAR ONLINE
	await esperar()
	ver(menu.janela == "salas", "abre a janela de salas")
	await _salvar("menu_salas")
	await clicar(onde_jogar) # JOGAR atras da janela
	await esperar()
	ver(current_scene == menu, "janela segura os toques de tras")
	menu.abrir_janela("")
	await esperar()
	await clicar(menu.alvos["jogar"].get_center()) # JOGAR
	await esperar()
	ver(menu.janela == "arena", "jogar pergunta a arena")
	await clicar(menu.alvos["arena_deserto"].get_center())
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
		main.combate.metricas.dano(main.carro, main.combate.inimigos[0], 40.0)
		pausa._sair()
		await esperar(6)
		var fim: CanvasLayer = main.get_node_or_null("ResultadoLocal")
		var textos: Array = [] if fim == null else fim.find_children("*", "Label", true, false).filter(func(l): return l.is_visible_in_tree()).map(func(l): return l.text)
		ver(paused and "RESULTADO DA PARTIDA" in textos and "Você" in textos and "40" in textos, "partida local: sair mostra o desempenho")
		ver("Sem prêmios: moedas, XP, troféus e missões só nas partidas online." in textos and not textos.any(func(t): return "Você ganhou" in t or "Gravando" in t), "e nenhum premio")
		ver(root.find_children("*", "Node", true, false).filter(func(n): return n.get_script() == Online).is_empty(), "a partida local nao fala com o servidor")
		await _salvar("menu_resultado_local")
		if fim:
			var volta: Button = fim.find_child("Voltar", true, false)
			ver(volta.size.y >= (84.0 if load("res://scripts/tela.gd").toque() else 40.0) and Rect2(Vector2.ZERO, root.get_visible_rect().size).encloses(volta.get_global_rect()), "botao de voltar cabe e tem tamanho de toque")
			volta.pressed.emit()
		await esperar(10)
		ver(not paused and current_scene != null and current_scene.get("tela") != null, "volta ao menu")
	DirAccess.remove_absolute(Perfil.arquivo)
	print("FIM falhas=%d" % falhas)
	quit(1 if falhas else 0)
