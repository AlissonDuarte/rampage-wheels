## Menu do jogo: tela inicial, garagem 3D (SubViewport com giro 360°, zoom e fallback PNG) e janelas.
## A partida continua em main.tscn. O que ainda nao existe (online, loja, passe, skins, pilotos) avisa "em breve".
extends "res://scripts/pecas.gd"

const Perfil := preload("res://scripts/perfil.gd")
const Garagem := preload("res://scripts/garagem.gd")
const Tela := preload("res://scripts/tela.gd")
const Mobile := preload("res://scripts/mobile.gd")
const Skins := preload("res://scripts/skins.gd")
const Online := preload("res://scripts/online.gd")
const Vitrine := preload("res://scripts/vitrine.gd")

# "b" = vida, velocidade, aceleracao e curva, de 1 a 5
const CARROS := [
	{"nome": "BUGGY", "arq": "carro", "arma": "Lança-foguetes", "b": [2, 3, 2, 4], "esc": 1.0},
	{"nome": "TANK", "arq": "tanque", "arma": "Escopetas duplas", "b": [5, 2, 3, 2], "esc": 0.72},
	{"nome": "PHANTOM", "arq": "interceptador", "arma": "Metralhadora", "b": [4, 4, 4, 3], "esc": 0.82},
	{"nome": "RAZOR", "arq": "razor", "arma": "Lança-chamas", "b": [2, 5, 5, 5], "esc": 0.8},
	{"nome": "TANUKI", "arq": "tanuki", "arma": "Minas e granada na batida", "b": [3, 3, 3, 3], "esc": 0.8},
]

var tela := "inicio" # "inicio" ou "garagem"
var vendo := 0 # carro mostrado na garagem
var aba := "carros" # "carros" ou "skins" (linha de cartoes embaixo)
var janela := "" # "salas", "controles" ou nada
var _ui: Control
var _palco: SubViewportContainer
var _vp: SubViewport
var _garagem: Node3D
var _fallback_ok := false # true se o ultimo modelo 3D falhou e usamos PNG
var _aviso: Control
var _online: Node # cliente do backend (login, fila, lobby)
var _arrastando := false
var _car_pos := 0.0 # posicao (em skins) do carrossel; fica entre rebuilds para deslizar
var _car_arq := ""
var _car_tw: Tween
var _car_itens: Array = []
var _car_cx := 0.0
var _car_cy := 0.0
var _car_meia := 300.0
var _toques := {} # id do dedo -> posicao atual (1 dedo gira, 2 dedos dao zoom de pinça)

func _ready() -> void:
	# ferramentas de linha de comando (capturas, bots) vao direto para a partida
	var args := OS.get_cmdline_user_args()
	if Array(args).any(func(a: String): return a == "--captura" or a.begins_with("--bots") or a.begins_with("--carro") or a.begins_with("--qtd")):
		get_tree().change_scene_to_file.call_deferred("res://main.tscn")
		return
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().paused = false
	Perfil.carregar()
	Perfil.online = {}
	_online = Online.new()
	add_child(_online)
	_online.mudou.connect(_ao_online)
	vendo = Perfil.escolhido
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_PASS
	resized.connect(montar)
	montar()

func _garantir_garagem() -> void:
	if _palco != null:
		return
	_palco = SubViewportContainer.new()
	_palco.name = "PalcoGaragem"
	_palco.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_palco.stretch = true
	_palco.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vp = SubViewport.new()
	_vp.name = "ViewportGaragem"
	_vp.own_world_3d = true
	_vp.handle_input_locally = false
	_vp.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	# celular tambem a 100% com MSAA 2x (mesmo AA da partida no mobile; em GPU de tiles como a do iPhone
	# o 2x sai quase de graça) -- a 0.80 sem AA as skins ficavam borradas e serrilhadas
	_vp.msaa_3d = Viewport.MSAA_2X
	_vp.scaling_3d_scale = 1.0
	_palco.add_child(_vp)
	_garagem = Garagem.new()
	_vp.add_child(_garagem)
	add_child(_palco)
	move_child(_palco, 0)
	_fallback_ok = not _garagem.mostrar(CARROS[vendo])
	_palco.visible = not _fallback_ok

func _liberar_garagem() -> void:
	_arrastando = false
	_toques.clear()
	_fallback_ok = false
	if _palco:
		remove_child(_palco)
		_palco.queue_free()
		_palco = null
		_vp = null
		_garagem = null

## Refaz a tela atual (troca de tela ou de tamanho da janela).
func montar() -> void:
	if _car_tw and _car_tw.is_valid():
		_car_tw.kill()
	_car_itens.clear()
	if _ui:
		if _vitrine and _vitrine.get_parent() == _ui: # a vitrine (carro ja desenhado) sobrevive a troca de tela
			_vitrine.reparent(self, false)
		remove_child(_ui)
		_ui.queue_free()
	_ui = Control.new()
	_ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_ui)
	_aviso = null
	if tela == "inicio":
		_liberar_garagem()
		_inicio()
	else:
		if _vitrine:
			_vitrine.visible = false
		_garantir_garagem()
		if _palco:
			_palco.visible = not _fallback_ok
		_tela_garagem()
	if janela == "salas":
		_janela_salas()
	elif janela == "opcoes" or janela == "controles":
		_janela_controles()

func abrir(nova: String) -> void:
	tela = nova
	janela = ""
	aba = "carros"
	vendo = Perfil.escolhido
	_arrastando = false
	_toques.clear()
	if _garagem:
		_garagem.definir_interagindo(false)
	montar.call_deferred() # o botao apertado faz parte da tela que vai ser refeita

func abrir_janela(qual: String) -> void:
	janela = qual
	if qual == "salas":
		_online.verificar()
	_arrastando = false
	_toques.clear()
	if _garagem:
		_garagem.definir_interagindo(false)
	montar.call_deferred()

func ver_carro(i: int) -> void:
	vendo = i
	if _garagem:
		_fallback_ok = not _garagem.mostrar(CARROS[i])
		if _palco:
			_palco.visible = not _fallback_ok
	montar.call_deferred()

func resetar_vista() -> void:
	if _garagem:
		_garagem.resetar_vista()

func mudar_aba(qual: String) -> void:
	aba = qual
	montar.call_deferred()

## Equipa a skin do carro que esta na garagem e mostra ela no palco 3D.
func equipar_skin(arq: String, id: String) -> void:
	Perfil.skins[arq] = id
	Perfil.salvar()
	if _garagem:
		_fallback_ok = not _garagem.mostrar(CARROS[vendo], true)
	montar.call_deferred()

func equipar() -> void:
	Perfil.escolhido = vendo
	Perfil.salvar()
	montar.call_deferred()

func jogar() -> void:
	if _online.estado == "fila":
		_online.cancelar()
	Perfil.do_menu = true
	var veu := ColorRect.new()
	veu.color = Color(0.02, 0.03, 0.07, 0.94)
	veu.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ui.add_child(veu)
	_texto(_ui, "CARREGANDO A ARENA…", Rect2(0, size.y * 0.5 - 40, size.x, 80), 44, OURO)
	for i in 3:
		await get_tree().process_frame
	get_tree().change_scene_to_file("res://main.tscn")

## Vai para a arena com a partida que o servidor formou (os outros jogadores aparecem pela rede).
func entrar_na_arena() -> void:
	var meu := 0
	for p in _online.partida.get("participants", []):
		if str(p.get("user_id", "")) == String(_online.meu_id):
			meu = int(p.get("car_index", 0))
	Perfil.online = {"url": _online.url, "match_id": str(_online.partida.get("id", "")), "car": meu, "token": _online.token(),
		"servidor": str(_online.partida.get("server_addr", "")), "token_servidor": str(_online.partida.get("server_token", ""))}
	jogar()

func em_breve(oque: String) -> void:
	if _aviso:
		_aviso.queue_free()
	_aviso = Control.new()
	_aviso.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(_aviso)
	var r := Rect2(size.x * 0.5 - 260, size.y * 0.5 - 40, 520, 80)
	_chapa(_aviso, r, "ouro", 22)
	_texto(_aviso, oque + ": em breve", r, 30)
	var some := _aviso.create_tween()
	some.tween_interval(1.3)
	some.tween_property(_aviso, "modulate:a", 0.0, 0.35)

## Area de toque sobre uma peca desenhada; afunda ao apertar.
func _toque(r: Rect2, acao: Callable, pecas: Array = []) -> void:
	var b := Button.new()
	b.position = r.position
	b.size = r.size
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for estado in ["normal", "hover", "pressed", "disabled", "focus"]:
		b.add_theme_stylebox_override(estado, StyleBoxEmpty.new())
	b.pressed.connect(acao)
	b.button_down.connect(func(): _ui.modulate = Color(0.93, 0.93, 0.93))
	b.button_up.connect(func(): _ui.modulate = Color.WHITE)
	_ui.add_child(b)

func _botao(r: Rect2, estilo: String, texto: String, tam: int, acao: Callable, corte := 24.0) -> void:
	_chapa(_ui, r, estilo, corte, true)
	_texto(_ui, texto, Rect2(r.position, r.size - Vector2(0, 2)), tam)
	_toque(r, acao)

func _icone(nome: String) -> Texture2D:
	return load("res://menu/%s.png" % nome)

func _margem() -> float:
	var base := 88.0 if size.x / size.y > 1.95 else 18.0 # celular deitado: entalhe do iPhone (47 pt de 390)
	var m := Tela.margens(self) if Mobile.ativo() else Vector4.ZERO
	return maxf(base, maxf(m.x, m.z)) # fora do entalhe do aparelho

# ---------------------------------------------------------------- tela inicial
## Layout da referencia (docs: tela inicial): barra de cima com perfil, abas, moedas e atalhos; logo no meio;
## a esquerda o passe e as missoes; embaixo GARAGEM/LOJA/PILOTOS; a direita JOGAR ONLINE, CRIAR SALA e JOGAR.
## O que o jogo ainda nao tem fica no lugar, apagado e marcado "EM BREVE", sem numeros inventados.
const TOQUE_MIN := 84.0 # 44 pt no iPhone deitado (390 pt de altura = 720 aqui)
const ABAS := [["INÍCIO", ""], ["GARAGEM", "garagem"], ["LOJA", ""], ["PILOTOS", ""], ["MISSÕES", ""]]
var alvos := {} # nome -> Rect2 dos botoes da tela atual (os testes clicam no centro)
var _vitrine: Control
var _vitrine_chave := ""

func _baixo() -> float:
	return 30.0 if size.x / size.y > 1.95 else 14.0 # barra do iPhone embaixo

func _fundo_inicio() -> void:
	var arq: String = CARROS[Perfil.escolhido].arq
	var fundo := TextureRect.new()
	fundo.name = "FundoPalco"
	fundo.texture = load("res://menu/palco_%s.jpg" % Vitrine.VARIANTE.get(arq, "a"))
	fundo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	fundo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	fundo.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fundo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(fundo)
	# o carro equipado (com a skin) e desenhado uma vez por cima da plataforma do fundo
	var chave := "%s:%s" % [arq, Perfil.skin_de(arq)]
	if _vitrine == null or _vitrine_chave != chave:
		_soltar_vitrine()
		_vitrine = Vitrine.new()
		_vitrine.name = "Vitrine"
		_vitrine.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_vitrine.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_ui.add_child(_vitrine)
		_vitrine_chave = chave
		if not _vitrine.montar(arq):
			_soltar_vitrine()
	if _vitrine:
		_vitrine.visible = true
		if _vitrine.get_parent() != _ui:
			_vitrine.reparent(_ui, false)
		_ui.move_child(_vitrine, fundo.get_index() + 1)
	else: # sem 3D: a foto do carro em cima da plataforma
		_foto(_ui, _icone(arq), Rect2(size.x * 0.5 - 190, size.y * 0.47, 380, 250))
	_desenho(_ui, Rect2(0, 0, size.x, 720), _pinta_veu.bind(size.x))

func _soltar_vitrine() -> void:
	if _vitrine:
		_vitrine.queue_free()
		_vitrine = null
	_vitrine_chave = ""

## Grupo que afunda ao apertar e cresce um pouco sob o mouse; as pecas desenhadas vao dentro dele.
func _grupo(r: Rect2) -> Control:
	var g := Control.new()
	g.position = r.position
	g.size = r.size
	g.pivot_offset = r.size * 0.5
	g.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(g)
	return g

## Area de toque (pelo menos TOQUE_MIN nos dois lados, centrada na peca) que anima o grupo.
func _acao(g: Control, acao: Callable, nome := "", ativo := true) -> void:
	var r := Rect2(g.position, g.size)
	var falta := Vector2(maxf(TOQUE_MIN - r.size.x, 0.0), maxf(TOQUE_MIN - r.size.y, 0.0))
	r = r.grow_individual(falta.x * 0.5, falta.y * 0.5, falta.x * 0.5, falta.y * 0.5)
	r.position = r.position.clamp(Vector2.ZERO, size - r.size) # crescer nao pode sair da tela
	var b := Button.new()
	b.name = "Toque_" + nome if nome != "" else "Toque"
	b.position = r.position
	b.size = r.size
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if ativo else Control.CURSOR_ARROW
	for estado in ["normal", "hover", "pressed", "disabled", "focus"]:
		b.add_theme_stylebox_override(estado, StyleBoxEmpty.new())
	b.pressed.connect(acao)
	if ativo:
		b.mouse_entered.connect(_mexer.bind(g, 1.04, 0.12))
		b.mouse_exited.connect(_mexer.bind(g, 1.0, 0.12))
		b.button_down.connect(_mexer.bind(g, 0.94, 0.06))
		b.button_up.connect(_mexer.bind(g, 1.0, 0.16))
	_ui.add_child(b)
	if nome != "":
		alvos[nome] = r

## Hover/pressao do grupo (escala com TRANS_BACK); o grupo pode ja ter sido solto ao trocar de tela.
func _mexer(g: Variant, alvo: float, tempo: float) -> void:
	if not is_instance_valid(g):
		return
	var c: Control = g
	var t := c.create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_property(c, "scale", Vector2.ONE * alvo, tempo)

## Selo "EM BREVE": o que ainda nao existe no jogo.
func _selo(pai: Control, centro: Vector2, tam := 15) -> void:
	var largura := fonte.get_string_size("EM BREVE", HORIZONTAL_ALIGNMENT_LEFT, -1, tam).x + 22.0
	var r := Rect2(centro - Vector2(largura, tam + 12.0) * 0.5, Vector2(largura, tam + 12.0))
	_desenho(pai, r, _pinta_selo)
	_texto(pai, "EM BREVE", r, tam, OURO, HORIZONTAL_ALIGNMENT_CENTER, false)

func _pinta_selo(d: Control) -> void:
	var r := Rect2(Vector2.ZERO, d.size)
	d.draw_colored_polygon(_poli(r, 6), BORDA)
	_grad(d, _poli(r.grow(-2), 5), Color("3b2c10"), Color("1c1406"), 2, r.size.y - 2)
	d.draw_polyline(_fecha(_poli(r.grow(-2), 5)), Color(OURO, 0.55), 1.5, true)

func _inicio() -> void:
	alvos.clear()
	var W := size.x
	var H := size.y
	var m := _margem()
	var mb := _baixo()
	_fundo_inicio()
	_barra_topo(W, m)
	_foto(_ui, _icone("logo"), Rect2(W * 0.5 - 180, 80, 360, 196))
	_lado_esquerdo(m, H, mb)
	_lado_direito(W, m, H, mb)

# barra de cima: perfil, abas, moedas e atalhos
func _barra_topo(W: float, m: float) -> void:
	_desenho(_ui, Rect2(0, 0, W, 76), _pinta_barra_topo)
	# perfil
	var pg := _grupo(Rect2(m, 4, 250, 70))
	_chapa(pg, Rect2(34, 10, 216, 54), "vidro", 14)
	_desenho(pg, Rect2(0, 0, 70, 70), _pinta_avatar)
	_foto(pg, _icone("capacete"), Rect2(12, 11, 46, 48))
	_texto(pg, "PILOTO", Rect2(80, 12, 160, 28), 21, CREME, HORIZONTAL_ALIGNMENT_LEFT)
	_texto(pg, "NÍVEL", Rect2(80, 38, 60, 22), 15, APAGADO, HORIZONTAL_ALIGNMENT_LEFT, false)
	_selo(pg, Vector2(186, 49), 13)
	# atalhos da direita: opcoes (existe), correio e amigos (em breve)
	var x := W - m - 62.0
	var icones := [["opcoes", _pinta_engrenagem_pq, true], ["correio", _pinta_envelope, false], ["amigos", _pinta_amigos, false]]
	for ic in icones:
		var g := _grupo(Rect2(x, 9, 58, 58))
		_chapa(g, Rect2(Vector2.ZERO, g.size), "ciano" if ic[2] else "cinza", 12)
		var desenho := _desenho(g, Rect2(13, 13, 32, 32), ic[1])
		if not ic[2]:
			desenho.modulate = Color(1, 1, 1, 0.45)
		_acao(g, abrir_janela.bind("opcoes") if ic[2] else em_breve.bind(str(ic[0]).capitalize()), ic[0], ic[2])
		x -= 84.0
	# moedas: trofeus, ouro e gemas ainda nao existem
	var mx := x + 84.0 - 12.0 - 214.0
	var mg := _grupo(Rect2(mx, 11, 214, 54))
	_chapa(mg, Rect2(Vector2.ZERO, mg.size), "cinza", 12)
	var it := [["trofeu", 10.0], ["moeda", 74.0]]
	for i in it:
		_foto(mg, _icone(i[0]), Rect2(i[1], 6, 42, 42))
	_desenho(mg, Rect2(140, 8, 38, 38), _pinta_gema)
	_desenho(mg, Rect2(184, 16, 22, 22), _pinta_mais)
	_selo(mg, Vector2(107, 52), 13)
	_acao(mg, em_breve.bind("Moedas"), "moedas", false)
	# abas no meio do que sobra
	var tam := 19
	var larguras := []
	var total := 0.0
	for a in ABAS:
		var l := maxf(fonte.get_string_size(a[0], HORIZONTAL_ALIGNMENT_LEFT, -1, tam).x + 30.0, 86.0)
		larguras.append(l)
		total += l
	var esq := m + 262.0
	var dir := mx - 10.0
	var ax := clampf(W * 0.5 - total * 0.5, esq, maxf(esq, dir - total))
	for i in ABAS.size():
		var a: Array = ABAS[i]
		var r := Rect2(ax, 0, larguras[i], 76)
		var ativa := i == 0
		var existe: bool = ativa or a[1] != ""
		var g := _grupo(r)
		_desenho(g, Rect2(Vector2.ZERO, r.size), _pinta_aba.bind(ativa, i > 0))
		_texto(g, a[0], Rect2(0, 18, r.size.x, 36), tam, CREME if existe else Color(APAGADO, 0.7), HORIZONTAL_ALIGNMENT_CENTER, existe)
		if not existe:
			_texto(g, "EM BREVE", Rect2(0, 48, r.size.x, 18), 12, Color(OURO, 0.75), HORIZONTAL_ALIGNMENT_CENTER, false)
		var acao: Callable = (func(): pass) if ativa else (abrir.bind(a[1]) if existe else em_breve.bind(str(a[0]).capitalize()))
		_acao(g, acao, "aba_" + str(a[0]).to_lower(), existe and not ativa)
		ax += larguras[i]

func _lado_esquerdo(m: float, H: float, mb: float) -> void:
	# passe (em breve)
	var py := H - mb - 100.0 - 18.0 - 84.0 - 12.0 - 194.0
	var pg := _grupo(Rect2(m, py, 300, 194))
	_chapa(pg, Rect2(Vector2.ZERO, pg.size), "vidro", 20, true)
	_foto(pg, _icone("estrela"), Rect2(14, 12, 60, 60))
	_texto(pg, "PASSE DO DESERTO", Rect2(82, 14, 210, 30), 21, OURO, HORIZONTAL_ALIGNMENT_LEFT)
	_selo(pg, Vector2(124, 58), 14)
	_desenho(pg, Rect2(16, 88, 268, 16), _pinta_trilho)
	_texto(pg, "PROGRESSO", Rect2(18, 104, 200, 22), 15, APAGADO, HORIZONTAL_ALIGNMENT_LEFT, false)
	var bg := Control.new()
	bg.position = Vector2(16, 128)
	bg.size = Vector2(268, 54)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pg.add_child(bg)
	_chapa(bg, Rect2(Vector2.ZERO, bg.size), "cinza", 14)
	_texto(bg, "COMPRAR PASSE", Rect2(0, 0, 230, 52), 22, Color(CREME, 0.5), HORIZONTAL_ALIGNMENT_CENTER, false)
	_cadeado(bg, Vector2(226, 11))
	_acao(pg, em_breve.bind("Passe"), "passe", false)
	# missoes diarias (em breve)
	var mg := _grupo(Rect2(m, py + 194.0 + 12.0, 300, 72))
	_chapa(mg, Rect2(Vector2.ZERO, mg.size), "vidro", 14)
	_desenho(mg, Rect2(16, 18, 30, 36), _pinta_prancheta)
	_texto(mg, "MISSÕES DIÁRIAS", Rect2(56, 8, 170, 56), 18, CREME, HORIZONTAL_ALIGNMENT_LEFT)
	_selo(mg, Vector2(254, 36), 12)
	_acao(mg, em_breve.bind("Missões"), "missoes", false)
	# garagem, loja e pilotos
	var nomes := [["GARAGEM", CARROS[Perfil.escolhido].arq, "garagem"], ["LOJA", "moedas", ""], ["PILOTOS", "capacete", ""]]
	for i in 3:
		var r := Rect2(m + i * 102.0, H - mb - 100.0, 94, 100)
		var existe: bool = nomes[i][2] != ""
		var g := _grupo(r)
		_chapa(g, Rect2(Vector2.ZERO, r.size), "ciano" if existe else "cinza", 16)
		var f := Control.new()
		f.mouse_filter = Control.MOUSE_FILTER_IGNORE
		f.size = r.size
		f.modulate = Color.WHITE if existe else Color(1, 1, 1, 0.5)
		g.add_child(f)
		_foto(f, _icone(nomes[i][1]), Rect2(10, 8, 74, 56))
		_texto(g, nomes[i][0], Rect2(0, 62, 94, 26), 17, CREME if existe else Color(CREME, 0.55), HORIZONTAL_ALIGNMENT_CENTER, existe)
		if not existe:
			_selo(g, Vector2(47, 8), 12)
		_acao(g, abrir.bind("garagem") if existe else em_breve.bind(nomes[i][0].capitalize()), str(nomes[i][0]).to_lower(), existe)

func _lado_direito(W: float, m: float, H: float, mb: float) -> void:
	var x := W - m - 330.0
	# JOGAR (partida rapida contra bots)
	var jr := Rect2(x, H - mb - 124.0, 330, 124)
	var jg := _grupo(jr)
	_chapa(jg, Rect2(Vector2.ZERO, jr.size), "verde", 24, true)
	_texto(jg, "JOGAR", Rect2(22, 4, 220, 88), 60, CREME)
	_texto(jg, "PARTIDA RÁPIDA · CONTRA BOTS", Rect2(16, 84, 236, 26), 15, Color("e9ffe9"), HORIZONTAL_ALIGNMENT_CENTER, false)
	_desenho(jg, Rect2(250, 30, 64, 64), _pinta_play)
	_acao(jg, jogar, "jogar")
	# CRIAR SALA (em breve: nao ha salas privadas no backend)
	var cr := Rect2(x, jr.position.y - 12.0 - 78.0, 330, 78)
	var cg := _grupo(cr)
	_chapa(cg, Rect2(Vector2.ZERO, cr.size), "cinza", 16)
	_texto(cg, "CRIAR SALA", Rect2(22, 6, 220, 40), 25, Color(CREME, 0.6), HORIZONTAL_ALIGNMENT_LEFT, false)
	_selo(cg, Vector2(66, 56), 13)
	var sl := _desenho(cg, Rect2(266, 20, 40, 38), _pinta_ajustes)
	sl.modulate = Color(1, 1, 1, 0.45)
	_acao(cg, em_breve.bind("Criar sala"), "criar_sala", false)
	# JOGAR ONLINE (fila do servidor)
	var orr := Rect2(x, cr.position.y - 14.0 - 172.0, 330, 172)
	var og := _grupo(orr)
	_chapa(og, Rect2(Vector2.ZERO, orr.size), "ciano", 22, true)
	var arte := TextureRect.new()
	arte.texture = load("res://menu/cartao_online.jpg")
	arte.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	arte.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	arte.position = Vector2(8, 8)
	arte.size = Vector2(314, 110)
	arte.mouse_filter = Control.MOUSE_FILTER_IGNORE
	og.add_child(arte)
	_desenho(og, Rect2(8, 8, 314, 110), _pinta_vinheta)
	_texto(og, "JOGAR ONLINE", Rect2(20, 104, 240, 38), 28, CREME, HORIZONTAL_ALIGNMENT_LEFT)
	_texto(og, "ARENA MULTIPLAYER", Rect2(21, 136, 240, 22), 15, Color("bfefff"), HORIZONTAL_ALIGNMENT_LEFT, false)
	_desenho(og, Rect2(262, 116, 50, 42), _pinta_pessoas)
	_acao(og, abrir_janela.bind("salas"), "jogar_online")

# ---------------------------------------------------------------- desenhos da tela inicial
func _pinta_barra_topo(d: Control) -> void:
	var w := d.size.x
	_grad(d, PackedVector2Array([Vector2(0, 0), Vector2(w, 0), Vector2(w, 72), Vector2(0, 72)]), Color(0.03, 0.05, 0.09, 0.92), Color(0.06, 0.09, 0.15, 0.78), 0, 72)
	d.draw_line(Vector2(0, 72.5), Vector2(w, 72.5), BORDA, 3.0)
	d.draw_line(Vector2(0, 74.5), Vector2(w, 74.5), Color(OURO, 0.28), 1.0)

func _pinta_aba(d: Control, ativa: bool, divisor: bool) -> void:
	var w := d.size.x
	if ativa:
		_grad(d, PackedVector2Array([Vector2(0, 0), Vector2(w, 0), Vector2(w, 72), Vector2(0, 72)]), Color(1, 1, 1, 0.02), Color(1, 1, 1, 0.16), 0, 72)
		d.draw_rect(Rect2(4, 66, w - 8, 5), OURO)
		d.draw_rect(Rect2(4, 64, w - 8, 2), Color(1, 0.95, 0.7, 0.8))
	if divisor:
		d.draw_line(Vector2(0, 20), Vector2(0, 54), Color(1, 1, 1, 0.16), 1.5)

func _pinta_avatar(d: Control) -> void:
	var c := d.size * 0.5
	var pts := PackedVector2Array()
	for i in 6:
		var a := TAU * i / 6.0 + PI / 6.0
		pts.append(c + Vector2(cos(a), sin(a)) * (d.size.x * 0.5))
	d.draw_colored_polygon(pts, BORDA)
	var dentro := PackedVector2Array()
	var miolo := PackedVector2Array()
	for p in pts:
		dentro.append(c + (p - c) * 0.9)
		miolo.append(c + (p - c) * 0.8)
	_grad(d, dentro, Color("9fd8ff"), Color("1d5a8a"), c.y - d.size.y * 0.45, c.y + d.size.y * 0.45)
	_grad(d, miolo, Color("1b3550"), Color("0a1626"), c.y - d.size.y * 0.4, c.y + d.size.y * 0.4)

func _pinta_trilho(d: Control) -> void:
	var w := d.size.x
	var h := d.size.y
	d.draw_colored_polygon(_poli(Rect2(0, 0, w, h), 5), BORDA)
	d.draw_colored_polygon(_poli(Rect2(2, 2, w - 4, h - 4), 4), Color("1d2533"))
	for k in range(1, 10):
		d.draw_line(Vector2(w * k / 10.0, 3), Vector2(w * k / 10.0, h - 3), Color(1, 1, 1, 0.06), 1.0)

func _pinta_engrenagem_pq(d: Control) -> void:
	var c := d.size * 0.5
	for i in 8:
		var a := TAU * i / 8.0
		d.draw_line(c, c + Vector2(cos(a), sin(a)) * 15.5, CREME, 7.0, true)
	d.draw_circle(c, 11, CREME)
	d.draw_circle(c, 5, Color("12476a"))

func _pinta_envelope(d: Control) -> void:
	var r := Rect2(1, 6, 30, 21)
	d.draw_rect(r, CREME)
	d.draw_polyline(PackedVector2Array([Vector2(2, 8), Vector2(16, 19), Vector2(30, 8)]), Color("2a3346"), 3.0, true)

func _pinta_amigos(d: Control) -> void:
	d.draw_circle(Vector2(21, 9), 5.5, Color(CREME, 0.75))
	d.draw_colored_polygon(PackedVector2Array([Vector2(13, 28), Vector2(15, 18), Vector2(27, 18), Vector2(31, 28)]), Color(CREME, 0.75))
	d.draw_circle(Vector2(12, 11), 6.5, CREME)
	d.draw_colored_polygon(PackedVector2Array([Vector2(1, 31), Vector2(4, 20), Vector2(20, 20), Vector2(23, 31)]), CREME)

func _pinta_pessoas(d: Control) -> void:
	d.draw_circle(Vector2(34, 10), 7, Color(CREME, 0.8))
	d.draw_colored_polygon(PackedVector2Array([Vector2(22, 38), Vector2(25, 22), Vector2(43, 22), Vector2(48, 38)]), Color(CREME, 0.8))
	d.draw_circle(Vector2(18, 13), 8.5, CREME)
	d.draw_colored_polygon(PackedVector2Array([Vector2(2, 42), Vector2(6, 26), Vector2(30, 26), Vector2(34, 42)]), CREME)

func _pinta_prancheta(d: Control) -> void:
	d.draw_colored_polygon(_poli(Rect2(0, 3, 30, 33), 4), CREME)
	d.draw_rect(Rect2(8, 0, 14, 7), Color("8fa3bd"))
	for k in 3:
		d.draw_polyline(PackedVector2Array([Vector2(5, 14 + k * 7), Vector2(8, 17 + k * 7), Vector2(12, 11 + k * 7)]), Color("2fa14f"), 2.5, true)
		d.draw_line(Vector2(15, 15 + k * 7), Vector2(25, 15 + k * 7), Color("2a3346"), 2.0)

func _pinta_ajustes(d: Control) -> void:
	for k in 3:
		var y := 6.0 + k * 13.0
		d.draw_line(Vector2(0, y), Vector2(40, y), CREME, 3.0, true)
		var px: float = [28.0, 12.0, 24.0][k]
		d.draw_circle(Vector2(px, y), 5.5, CREME)
		d.draw_circle(Vector2(px, y), 2.5, Color("2a3346"))

func _pinta_play(d: Control) -> void:
	var c := d.size * 0.5
	var r := d.size.x * 0.5
	d.draw_circle(c, r, BORDA)
	d.draw_circle(c, r - 3, Color("e9fff0"))
	d.draw_circle(c, r - 8, Color("1d9a4c"))
	var t := PackedVector2Array([c + Vector2(-8, -13), c + Vector2(14, 0), c + Vector2(-8, 13)])
	d.draw_colored_polygon(t, CREME)

func _pinta_gema(d: Control) -> void:
	var w := d.size.x
	var h := d.size.y
	var topo := [Vector2(w * 0.22, h * 0.12), Vector2(w * 0.78, h * 0.12), Vector2(w, h * 0.38), Vector2(w * 0.5, h), Vector2(0, h * 0.38)]
	d.draw_colored_polygon(PackedVector2Array(topo), BORDA)
	var dentro := []
	for p in topo:
		dentro.append(Vector2(w * 0.5, h * 0.48) + (p - Vector2(w * 0.5, h * 0.48)) * 0.82)
	d.draw_colored_polygon(PackedVector2Array([dentro[0], dentro[1], dentro[2], dentro[4]]), Color("8fe6ff"))
	d.draw_colored_polygon(PackedVector2Array([dentro[4], dentro[2], dentro[3]]), Color("1f8fd6"))
	d.draw_colored_polygon(PackedVector2Array([dentro[4], Vector2(w * 0.5, h * 0.38), dentro[3]]), Color("43b6f2"))
	d.draw_colored_polygon(PackedVector2Array([dentro[0], Vector2(w * 0.5, h * 0.12 + 2), Vector2(w * 0.5, h * 0.38), dentro[4]]), Color("d4f6ff"))

func _pinta_mais(d: Control) -> void:
	var r := Rect2(Vector2.ZERO, d.size)
	d.draw_colored_polygon(_poli(r, 4), BORDA)
	_grad(d, _poli(r.grow(-2), 3), Color("6fe08c"), Color("1f8a40"), 2, r.size.y - 2)
	var c := d.size * 0.5
	d.draw_line(c - Vector2(6, 0), c + Vector2(6, 0), CREME, 3.0)
	d.draw_line(c - Vector2(0, 6), c + Vector2(0, 6), CREME, 3.0)

func _pinta_vinheta(d: Control) -> void:
	var w := d.size.x
	var h := d.size.y
	_grad(d, PackedVector2Array([Vector2(0, h * 0.45), Vector2(w, h * 0.45), Vector2(w, h), Vector2(0, h)]), Color(0.03, 0.1, 0.2, 0.0), Color(0.03, 0.1, 0.2, 0.92), h * 0.45, h)
	d.draw_rect(Rect2(0, 0, w, h), BORDA, false, 2.0)

# ---------------------------------------------------------------- janelas
func _moldura(titulo: String, tam: Vector2) -> Vector2:
	var fundo := ColorRect.new()
	fundo.color = Color(0.01, 0.02, 0.05, 0.75)
	fundo.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ui.add_child(fundo) # tambem segura os toques nos botoes de tras
	var o := ((size - tam) * 0.5).floor()
	_chapa(_ui, Rect2(o, tam), "vidro", 34, true)
	_texto(_ui, titulo, Rect2(o + Vector2(0, 18), Vector2(tam.x, 56)), 36, OURO)
	_botao(Rect2(o + Vector2(tam.x - 98, 14), Vector2(82, 82)), "ciano", "X", 40, abrir_janela.bind(""), 18)
	return o

func _ao_online() -> void:
	if tela == "inicio" and janela == "salas":
		montar.call_deferred()

func _janela_salas() -> void:
	var o := _moldura("PARTIDA ONLINE", Vector2(760, 560))
	var st: String = _online.estado
	var ocupado := st == "conectando" or st == "fila"
	_bolinha(_ui, o + Vector2(54, 112), 8, Color("4dff94") if _online.servidor_ok else Color("ff5a4d"))
	_texto(_ui, String(_online.url).replace("https://", "").replace("http://", ""), Rect2(o + Vector2(72, 96), Vector2(460, 32)), 20, APAGADO, HORIZONTAL_ALIGNMENT_LEFT, false)
	_texto(_ui, "servidor no ar" if _online.servidor_ok else "sem resposta", Rect2(o + Vector2(520, 96), Vector2(200, 32)), 20, APAGADO, HORIZONTAL_ALIGNMENT_RIGHT, false)
	var titulo := "Pronto para jogar online"
	var sub := "Você entra na fila e o servidor forma a partida."
	var cor := CREME
	match st:
		"conectando":
			titulo = "Conectando…"
			sub = ""
		"fila":
			titulo = "Procurando jogadores…"
			sub = "Se faltar gente, bots completam a partida em cerca de 30 s."
		"pareado":
			titulo = "Partida encontrada!"
			sub = ""
			cor = Color("4dff94")
		"erro":
			titulo = "Não deu para entrar"
			sub = String(_online.mensagem)
			cor = Color("ff7a6b")
	if st == "parado" and String(_online.mensagem) != "":
		sub = String(_online.mensagem)
	_texto(_ui, titulo, Rect2(o + Vector2(0, 140), Vector2(760, 46)), 34, cor)
	if sub != "":
		_texto(_ui, sub, Rect2(o + Vector2(20, 188), Vector2(720, 34)), 21, APAGADO, HORIZONTAL_ALIGNMENT_CENTER, false)
	if st == "pareado":
		var gente: Array = _online.partida.get("participants", [])
		for i in mini(gente.size(), 5):
			var p: Dictionary = gente[i]
			var quem := "você" if str(p.get("user_id", "")) == String(_online.meu_id) else ("bot" if p.get("is_bot", false) else "jogador")
			var papel := "MOTORISTA" if str(p.get("role", "")) == "driver" else "ATIRADOR"
			_texto(_ui, "Carro %d  ·  %s  ·  %s" % [int(p.get("car_index", i)) + 1, papel, quem], Rect2(o + Vector2(0, 232 + i * 28), Vector2(760, 28)), 21, CREME if quem == "você" else APAGADO, HORIZONTAL_ALIGNMENT_CENTER, false)
		_texto(_ui, "Fase de teste: você vê os outros jogadores, mas ainda não dá para atirar neles.", Rect2(o + Vector2(20, 376), Vector2(720, 28)), 18, APAGADO, HORIZONTAL_ALIGNMENT_CENTER, false)
		_botao(Rect2(o + Vector2(40, 416), Vector2(330, 84)), "verde", "ENTRAR NA ARENA", 28, entrar_na_arena, 20)
		_botao(Rect2(o + Vector2(390, 416), Vector2(330, 84)), "vidro", "BUSCAR OUTRA", 28, func():
			_online.cancelar()
			_online.buscar("solo"), 20)
	elif ocupado:
		_botao(Rect2(o + Vector2(190, 416), Vector2(380, 84)), "vidro", "CANCELAR", 32, _online.cancelar, 20)
	else:
		_botao(Rect2(o + Vector2(190, 280), Vector2(380, 100)), "verde", "BUSCAR PARTIDA", 34, _online.buscar.bind("solo"), 24)
		var campo := LineEdit.new()
		campo.text = String(_online.url)
		campo.position = o + Vector2(40, 452)
		campo.size = Vector2(500, 56)
		campo.add_theme_font_override("font", fonte)
		campo.add_theme_font_size_override("font_size", 22)
		campo.placeholder_text = "endereço do servidor"
		campo.text_submitted.connect(func(t: String): _online.usar_url(t))
		_ui.add_child(campo)
		_botao(Rect2(o + Vector2(560, 452), Vector2(160, 56)), "vidro", "USAR", 24, func(): _online.usar_url(campo.text), 14)

func _janela_controles() -> void:
	var o := _moldura("OPÇÕES · CONTROLES", Vector2(760, 600))
	var linhas := [["W A S D", "dirigir"], ["Espaço", "derrapar"], ["Shift", "nitro"], ["F ou Ctrl", "atirar"], ["Tab", "trocar entre motorista e atirador"],
		["Botão direito", "travar a mira (atirador)"], ["R", "voltar à base"], ["B  /  M", "nível dos bots / métricas"], ["Esc", "soltar o mouse e pausar"]]
	if Tela.toque():
		linhas = [["Analógico", "acelerar, frear e virar"], ["ATIRAR", "segure para disparar"], ["NITRO", "arrancada extra"], ["DERRAPAR", "freio de mão"],
			["AUTO / MANUAL", "mira do jogo ou sua"], ["Arrastar à direita", "mirar (no modo manual)"], ["TRAVAR", "firmar a mira"], ["II", "pausa, bots e voltar à base"]]
	for i in linhas.size():
		var y := o.y + 110 + i * 50
		_texto(_ui, linhas[i][0], Rect2(o.x + 50, y, 230, 40), 24, CIANO, HORIZONTAL_ALIGNMENT_LEFT, false)
		_texto(_ui, linhas[i][1], Rect2(o.x + 300, y, 420, 40), 23, CREME, HORIZONTAL_ALIGNMENT_LEFT, false)

# ---------------------------------------------------------------- garagem
func _tela_garagem() -> void:
	var W := size.x
	var H := size.y
	var m := _margem()
	var c: Dictionary = CARROS[vendo]
	if _fallback_ok:
		var fundo := TextureRect.new()
		fundo.texture = load("res://menu/fundo.jpg")
		fundo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		fundo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		fundo.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		fundo.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_ui.add_child(fundo)
		_foto(_ui, _icone(c.arq), Rect2(W * 0.5 - 260, H * 0.5 - 190, 520, 340))
	_desenho(_ui, Rect2(0, 0, W, 720), _pinta_veu.bind(W))
	_texto(_ui, "GARAGEM", Rect2(m + 4, 16, 260, 70), 36, CREME, HORIZONTAL_ALIGNMENT_LEFT)
	var casa := Rect2(W - m - 84, 12, 84, 84)
	_chapa(_ui, casa, "ciano", 20)
	_desenho(_ui, Rect2(casa.position + Vector2(20, 20), Vector2(44, 40)), _pinta_casa)
	_toque(casa, abrir.bind("inicio"))

	_chapa(_ui, Rect2(m - 8, 102, 134, 420), "vidro", 26, true)
	var cats := [[CARROS[Perfil.escolhido].arq, "CARROS"], ["capacete", "PILOTOS"], ["spray", "SKINS"]]
	for i in 3:
		var y := 112.0 + i * 136
		var ativa := (i == 0 and aba == "carros") or (i == 2 and aba == "skins")
		_desenho(_ui, Rect2(m + 7, y, 104, 96), _pinta_hex.bind(ativa))
		_foto(_ui, _icone(cats[i][0]), Rect2(m + 13, y + 12, 92, 70))
		_texto(_ui, cats[i][1], Rect2(m - 8, y + 96, 134, 30), 21, OURO if ativa else CREME)
		if i == 1:
			_toque(Rect2(m - 8, y, 134, 128), em_breve.bind(cats[i][1].capitalize()))
		else:
			_toque(Rect2(m - 8, y, 134, 128), mudar_aba.bind("carros" if i == 0 else "skins"))

	var px := W - m - 300
	_chapa(_ui, Rect2(px, 112, 300, 322), "vidro", 26, true)
	_texto(_ui, c.nome, Rect2(px, 124, 300, 46), 38, OURO)
	_texto(_ui, c.arma, Rect2(px, 168, 300, 26), 20, CIANO, HORIZONTAL_ALIGNMENT_CENTER, false)
	var rotulos := ["VIDA", "VELOCIDADE", "ACELERAÇÃO", "CURVA"]
	for i in 4:
		var y := 204.0 + i * 54
		_texto(_ui, rotulos[i], Rect2(px + 26, y, 250, 24), 18, CREME, HORIZONTAL_ALIGNMENT_LEFT, false)
		for k in 5:
			_barra(_ui, Rect2(px + 24 + k * 49.5, y + 26, 54, 17), k < c.b[i], Color("ffa01f"))
	var dica := "arraste · pinça zoom" if Tela.toque() else "arraste · roda zoom"
	_texto(_ui, dica, Rect2(px, H - 252, 300, 30), 18, APAGADO)

	var esq := m + 134
	var livre := W - m - 314 - esq
	var qtd := CARROS.size()
	var larg := minf(196.0, (livre - (qtd - 1) * 14) / float(qtd))
	var x0 := esq + (livre - (qtd * larg + (qtd - 1) * 14)) * 0.5
	if aba == "skins":
		_carrossel(c.arq, esq + livre * 0.5, livre, H)
	else:
		for i in qtd:
			var sel := i == vendo
			var r := Rect2(x0 + i * (larg + 14), H - (164 if sel else 148), larg, 150 if sel else 134)
			_chapa(_ui, r, "ouro" if sel else "vidro", 20)
			_foto(_ui, _icone(CARROS[i].arq), Rect2(r.position + Vector2(10, 8), Vector2(larg - 20, r.size.y - 46)))
			_texto(_ui, CARROS[i].nome, Rect2(r.position + Vector2(0, r.size.y - 40), Vector2(larg, 30)), 21)
			_toque(r, ver_carro.bind(i))

	var ja := vendo == Perfil.escolhido
	_botao(Rect2(px, H - 132, 300, 118), "vidro" if ja else "verde", "EQUIPADO" if ja else "EQUIPAR", 46, equipar, 30)

## Carrossel de skins (estilo selecao de campeao): a escolhida fica maior, com moldura dourada;
## as vizinhas encolhem e esmaecem. Trocar de skin desliza a fileira em vez de pular.
func _carrossel(arq: String, cx: float, largura: float, H: float) -> void:
	if arq == "razor":
		Skins.preparar_flames()
	var lista := Skins.do_carro(arq)
	var n := lista.size()
	var alvo := 0
	for i in n:
		if lista[i].id == Perfil.skin_de(arq):
			alvo = i
	if _car_arq != arq:
		_car_arq = arq
		_car_pos = float(alvo)
	_car_cx = cx
	_car_cy = H - 84.0
	_car_meia = largura * 0.5
	_texto(_ui, lista[alvo].nome.to_upper(), Rect2(cx - 220, H - 214, 440, 40), 32, OURO)
	for k in n:
		var pt := _desenho(_ui, Rect2(cx + (k - (n - 1) * 0.5) * 22 - 7, H - 170, 14, 14), _pinta_ponto.bind(k == alvo))
		pt.name = "Ponto%d" % k
	_car_itens.clear()
	for i in n:
		var sk: Dictionary = lista[i]
		var no := Control.new()
		no.size = Vector2(150, 108)
		no.pivot_offset = no.size * 0.5
		no.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_ui.add_child(no)
		_chapa(no, Rect2(Vector2.ZERO, no.size), "vidro", 16)
		var ouro := _chapa(no, Rect2(Vector2.ZERO, no.size), "ouro", 16)
		_foto(no, _icone(sk.icone), Rect2(8, 6, 134, 96))
		var b := Button.new()
		b.flat = true
		b.focus_mode = Control.FOCUS_NONE
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		for estado in ["normal", "hover", "pressed", "disabled", "focus"]:
			b.add_theme_stylebox_override(estado, StyleBoxEmpty.new())
		b.pressed.connect(equipar_skin.bind(arq, sk.id))
		_ui.add_child(b)
		_car_itens.append({"no": no, "ouro": ouro, "botao": b})
	# setas
	for lado in [-1, 1]:
		var r := Rect2(cx + lado * (largura * 0.5 - 14) - 22, _car_cy - 30, 44, 60)
		var fim: bool = (alvo + lado < 0) or (alvo + lado >= n)
		_desenho(_ui, r, _pinta_seta.bind(lado, fim))
		if not fim:
			_toque(r, equipar_skin.bind(arq, lista[alvo + lado].id))
	_car_aplicar(_car_pos)
	if absf(_car_pos - alvo) > 0.001:
		_car_tw = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_car_tw.tween_method(_car_aplicar, _car_pos, float(alvo), 0.4)

func _car_aplicar(p: float) -> void:
	_car_pos = p
	for i in _car_itens.size():
		var it: Dictionary = _car_itens[i]
		var no: Control = it.no
		if not is_instance_valid(no):
			return
		var d := i - p
		var ad := absf(d)
		var esc := lerpf(1.32, 0.88, clampf(ad, 0.0, 1.0))
		var x := _car_cx + d * 152.0 + clampf(d, -1.0, 1.0) * 24.0
		var borda := clampf((_car_meia + 30.0 - (absf(x - _car_cx) + 75.0 * esc)) / 60.0, 0.0, 1.0)
		no.scale = Vector2.ONE * esc
		no.position = Vector2(x - 75, _car_cy - 54)
		no.modulate.a = clampf(1.0 - ad * 0.28, 0.4, 1.0) * borda
		(it.ouro as Control).modulate.a = 1.0 - clampf(ad, 0.0, 1.0)
		var b: Button = it.botao
		b.size = no.size * esc
		b.position = Vector2(x, _car_cy) - b.size * 0.5
		b.visible = borda > 0.3

func _pinta_ponto(d: Control, sel: bool) -> void:
	var c := d.size * 0.5
	d.draw_circle(c, 6.5 if sel else 4.5, BORDA)
	d.draw_circle(c, 5.0 if sel else 3.0, OURO if sel else Color("8b94a8"))

func _pinta_seta(d: Control, lado: int, apagada: bool) -> void:
	var c := d.size * 0.5
	var cor := Color(OURO, 0.25) if apagada else OURO
	var pts := PackedVector2Array([c + Vector2(-lado * 9, -20), c + Vector2(lado * 11, 0), c + Vector2(-lado * 9, 20), c + Vector2(-lado * 3, 0)])
	d.draw_colored_polygon(pts, cor)
	d.draw_polyline(PackedVector2Array([pts[0], pts[1], pts[2], pts[3], pts[0]]), BORDA, 2.0, true)

## True se o ponto esta sobre um botao real da UI (nao bloqueia em paineis decorativos).
func _sobre_botao(pos: Vector2) -> bool:
	if _ui == null:
		return false
	for filho in _ui.get_children():
		if filho is BaseButton and filho.visible and (filho as Control).get_global_rect().has_point(pos):
			return true
	return false

func _notification(n: int) -> void:
	if n == NOTIFICATION_APPLICATION_PAUSED or n == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_arrastando = false
		_toques.clear()
		if _garagem:
			_garagem.definir_interagindo(false)

## Trata mouse e toque direto em _input para nao depender de mouse_filter de fundos/paineis.
## Botoes reais continuam recebendo cliques; fora deles, arrastar gira 360° e roda/pinça da zoom.
func _input(evento: InputEvent) -> void:
	if tela != "garagem" or janela != "" or not _garagem:
		return
	if evento is InputEventScreenTouch:
		if evento.pressed and not evento.canceled:
			if not _sobre_botao(evento.position):
				_toques[evento.index] = evento.position
		else:
			_toques.erase(evento.index)
		_garagem.definir_interagindo(_arrastando or _toques.size() > 0)
	elif evento is InputEventScreenDrag and _toques.has(evento.index):
		var antes: Vector2 = _toques[evento.index]
		_toques[evento.index] = evento.position
		if _toques.size() == 1:
			var delta_p: Vector2 = evento.relative if not evento.relative.is_zero_approx() else (evento.position - antes)
			_garagem.girar(delta_p.x, delta_p.y)
		elif _toques.size() >= 2:
			var outro_id := -1
			for id in _toques:
				if id != evento.index:
					outro_id = id
					break
			if outro_id >= 0:
				var p_outro: Vector2 = _toques[outro_id]
				var d_antes := antes.distance_to(p_outro)
				var d_agora: float = evento.position.distance_to(p_outro)
				if d_antes > 10.0 and d_agora > 10.0:
					_garagem.multiplicar_zoom(d_antes / d_agora)
	elif evento is InputEventMouseButton:
		if evento.device == InputEvent.DEVICE_ID_EMULATION and _toques.size() > 0:
			return
		if evento.button_index == MOUSE_BUTTON_LEFT:
			if evento.pressed:
				_arrastando = not _sobre_botao(evento.position)
			else:
				_arrastando = false
			_garagem.definir_interagindo(_arrastando or _toques.size() > 0)
		elif evento.pressed and evento.button_index == MOUSE_BUTTON_WHEEL_UP:
			_garagem.dar_zoom(-1.4)
		elif evento.pressed and evento.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_garagem.dar_zoom(1.4)
	elif evento is InputEventMouseMotion:
		if evento.device == InputEvent.DEVICE_ID_EMULATION and _toques.size() > 0:
			return
		if _arrastando or (evento.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
			if not _arrastando and not _sobre_botao(evento.position):
				_arrastando = true
				_garagem.definir_interagindo(true)
			if _arrastando:
				_garagem.girar(evento.relative.x, evento.relative.y)
