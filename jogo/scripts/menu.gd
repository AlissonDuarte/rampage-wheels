## Menu do jogo: tela inicial, garagem 3D (SubViewport com giro 360°, zoom e fallback PNG) e janelas.
## A partida continua em main.tscn. O que ainda nao existe (online, loja, passe, skins, pilotos) avisa "em breve".
extends "res://scripts/pecas.gd"

const Perfil := preload("res://scripts/perfil.gd")
const Garagem := preload("res://scripts/garagem.gd")
const Tela := preload("res://scripts/tela.gd")
const Mobile := preload("res://scripts/mobile.gd")
const Skins := preload("res://scripts/skins.gd")
const Online := preload("res://scripts/online.gd")

# "b" = vida, velocidade, aceleracao e curva, de 1 a 5
const CARROS := [
	{"nome": "BUGGY", "arq": "carro", "arma": "Lança-foguetes", "b": [2, 3, 2, 4], "esc": 1.0},
	{"nome": "TANK", "arq": "tanque", "arma": "Escopetas duplas", "b": [5, 2, 3, 2], "esc": 0.72},
	{"nome": "PHANTOM", "arq": "interceptador", "arma": "Metralhadora", "b": [4, 4, 4, 3], "esc": 0.82},
	{"nome": "RAZOR", "arq": "razor", "arma": "Lança-chamas", "b": [2, 5, 5, 5], "esc": 0.8},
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
	var eh_mobile := Mobile.ativo()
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
	_vp.msaa_3d = Viewport.MSAA_DISABLED if eh_mobile else Viewport.MSAA_2X
	_vp.scaling_3d_scale = 0.80 if eh_mobile else 1.0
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
		_garantir_garagem()
		if _palco:
			_palco.visible = not _fallback_ok
		_tela_garagem()
	if janela == "salas":
		_janela_salas()
	elif janela == "controles":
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
	var base := 48.0 if size.x / size.y > 1.95 else 18.0 # celular deitado: margem segura
	var m := Tela.margens(self) if Mobile.ativo() else Vector4.ZERO
	return maxf(base, maxf(m.x, m.z)) # fora do entalhe do aparelho

# ---------------------------------------------------------------- tela inicial
func _inicio() -> void:
	var W := size.x
	var H := size.y
	var m := _margem()
	var fundo := TextureRect.new()
	fundo.texture = load("res://menu/fundo.jpg")
	fundo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	fundo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	fundo.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fundo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(fundo)
	_desenho(_ui, Rect2(0, 0, W, 720), _pinta_veu.bind(W))
	_foto(_ui, _icone("logo"), Rect2(W * 0.5 - 200, 14, 400, 190))

	# perfil
	_chapa(_ui, Rect2(m + 20, 18, 250, 72), "vidro", 26, true)
	_chapa(_ui, Rect2(m, 10, 88, 88), "ciano", 18)
	_foto(_ui, _icone("capacete"), Rect2(m + 10, 20, 68, 68))
	_texto(_ui, "Piloto", Rect2(m + 102, 22, 160, 34), 25, CREME, HORIZONTAL_ALIGNMENT_LEFT, false)
	_texto(_ui, "Nv 1", Rect2(m + 102, 54, 50, 24), 17, CIANO, HORIZONTAL_ALIGNMENT_LEFT, false)
	for k in 8:
		_barra(_ui, Rect2(m + 152 + k * 13, 59, 16, 14), false, Color("43e56b"))
	# trofeus, moedas e controles
	var aj := Rect2(W - m - 84, 12, 84, 84)
	_chapa(_ui, aj, "ciano", 20)
	_desenho(_ui, Rect2(aj.position + Vector2(16, 16), Vector2(52, 52)), _pinta_engrenagem)
	_toque(aj, abrir_janela.bind("controles"))
	var x := aj.position.x - 344
	_chapa(_ui, Rect2(x, 18, 130, 70), "vidro", 20)
	_foto(_ui, _icone("trofeu"), Rect2(x + 8, 24, 54, 56))
	_texto(_ui, "0", Rect2(x + 62, 18, 62, 68), 27)
	_chapa(_ui, Rect2(x + 142, 18, 188, 70), "vidro", 20)
	_foto(_ui, _icone("moeda"), Rect2(x + 150, 26, 52, 54))
	_texto(_ui, "0", Rect2(x + 204, 18, 66, 68), 27)
	_chapa(_ui, Rect2(x + 270, 24, 58, 58), "verde", 14)
	_texto(_ui, "+", Rect2(x + 270, 20, 58, 62), 40)
	_toque(Rect2(x + 142, 12, 196, 84), em_breve.bind("Moedas"))

	# passe
	var py := H - 354.0
	_chapa(_ui, Rect2(m, py, 312, 212), "vidro", 26, true)
	_foto(_ui, _icone("estrela"), Rect2(m + 18, py + 18, 68, 68))
	_texto(_ui, "PASSE DO DESERTO", Rect2(m + 94, py + 20, 206, 30), 21, OURO, HORIZONTAL_ALIGNMENT_LEFT)
	_texto(_ui, "nível 0 de 30", Rect2(m + 94, py + 52, 200, 26), 18, APAGADO, HORIZONTAL_ALIGNMENT_LEFT, false)
	for k in 10:
		_barra(_ui, Rect2(m + 22 + k * 27, py + 96, 33, 17), false, CIANO)
	_botao(Rect2(m + 20, py + 122, 272, 76), "ouro_cheio", "COMPRAR PASSE", 27, em_breve.bind("Passe"), 18)

	# garagem e loja
	for i in 2:
		var r := Rect2(m + i * 162, H - 130, 150, 116)
		_chapa(_ui, r, "ciano", 22)
		_foto(_ui, _icone(CARROS[Perfil.escolhido].arq if i == 0 else "moedas"), Rect2(r.position + Vector2(16, 8), Vector2(118, 72)))
		_texto(_ui, "GARAGEM" if i == 0 else "LOJA", Rect2(r.position + Vector2(0, 78), Vector2(150, 30)), 23)
		_toque(r, abrir.bind("garagem") if i == 0 else em_breve.bind("Loja"))

	# jogar e salas
	var bx := W - m - 340
	_botao(Rect2(bx + 20, H - 358, 320, 90), "ciano", "CRIAR SALA", 32, em_breve.bind("Criar sala"))
	_botao(Rect2(bx + 20, H - 256, 320, 90), "ciano", "JOGAR ONLINE", 32, abrir_janela.bind("salas"))
	var jr := Rect2(bx, H - 152, 340, 138)
	_chapa(_ui, jr, "verde", 34, true)
	_texto(_ui, "JOGAR", Rect2(bx, jr.position.y, 340, 102), 64)
	_texto(_ui, "partida rápida · contra bots", Rect2(bx, jr.position.y + 92, 340, 30), 19, CREME, HORIZONTAL_ALIGNMENT_CENTER, false)
	_toque(jr, jogar)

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
		_botao(Rect2(o + Vector2(390, 416), Vector2(330, 84)), "vidro", "OK", 32, _online.cancelar, 20)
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
	var o := _moldura("CONTROLES", Vector2(760, 600))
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
	var larg := minf(196.0, (livre - 3 * 14) / 4.0)
	var x0 := esq + (livre - (4 * larg + 3 * 14)) * 0.5
	if aba == "skins":
		_carrossel(c.arq, esq + livre * 0.5, livre, H)
	else:
		for i in 4:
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
