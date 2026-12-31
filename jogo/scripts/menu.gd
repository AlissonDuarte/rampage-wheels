## Menu do jogo: tela inicial, garagem 3D (SubViewport com giro 360°, zoom e fallback PNG) e janelas.
## A partida continua em main.tscn. O que ainda nao existe (passe, pilotos, pagamento da loja) avisa "em breve".
extends "res://scripts/pecas.gd"

const Perfil := preload("res://scripts/perfil.gd")
const Garagem := preload("res://scripts/garagem.gd")
const Tela := preload("res://scripts/tela.gd")
const Mobile := preload("res://scripts/mobile.gd")
const Skins := preload("res://scripts/skins.gd")
const Musica := preload("res://scripts/musica.gd")
const Online := preload("res://scripts/online.gd")
const Vitrine := preload("res://scripts/vitrine.gd")
const Diario := preload("res://scripts/diario.gd")
const MenuDiario := preload("res://scripts/menu_diario.gd")
const Salas := preload("res://scripts/salas.gd")
const TelaCarga := preload("res://scripts/tela_carga.gd")
const MenuSalas := preload("res://scripts/menu_salas.gd")
const MenuConta := preload("res://scripts/menu_conta.gd")
const MenuRank := preload("res://scripts/menu_rank.gd")
const Emblema := preload("res://scripts/emblema.gd")
const MenuPerfil := preload("res://scripts/menu_perfil.gd")
const MenuLoja := preload("res://scripts/menu_loja.gd")
const VidaInicio := preload("res://scripts/vida_inicio.gd")
const ChaveAnimacao := preload("res://scripts/chave_animacao.gd")

# "b" = vida, velocidade, aceleracao e curva, de 1 a 5
const CARROS := [
	{"nome": "BUGGY", "arq": "carro", "arma": "Lança-foguetes", "b": [2, 3, 2, 4], "esc": 1.0},
	{"nome": "TANK", "arq": "tanque", "arma": "Escopetas duplas", "b": [5, 2, 3, 2], "esc": 0.72},
	{"nome": "PHANTOM", "arq": "interceptador", "arma": "Metralhadora", "b": [4, 4, 4, 3], "esc": 0.82},
	{"nome": "RAZOR", "arq": "razor", "arma": "Lança-chamas", "b": [2, 5, 5, 5], "esc": 0.8},
	{"nome": "TANUKI", "arq": "tanuki", "arma": "Mina grudenta e granada na batida", "b": [3, 3, 3, 3], "esc": 0.8},
]

var tela := "inicio" # "inicio", "garagem", "perfil" ou "loja"
var secao_loja := "destaques" # secoes de menu_loja.gd
var volta_loja := "inicio" # tela de onde a loja foi aberta
var rolo_loja := 0 # rolagem da lista de skins
var loja: Control # tela da loja aberta (menu_loja.gd) ou null
var aba_perfil := "geral" # abas de menu_perfil.gd
var vendo := 0 # carro mostrado na garagem
var aba := "carros" # "carros", "pilotos" (em breve) ou "skins"
var skin_vista := "" # skin mostrada na aba SKINS e ainda nao equipada (vazio = a equipada)
var janela := "" # "salas" (partida online), "criar", "codigo", "lobby", "controles", "missoes", "bonus", "rank", "avatar", "arena" ou nada
var diario: Node # saldos, missoes e bonus de login (diario.gd)
var pagina_missoes := 0
var salas: Node # sala personalizada (salas.gd)
var copiado := "" # codigo de sala que ja foi para a area de transferencia
static var bonus_visto := "" # data do bonus que ja abriu sozinho nesta execucao
var _saindo := false
var expulsar_quem := 0 # peer_id esperando o segundo toque para sair da sala
var conta: Control # tela de conta aberta (menu_conta.gd) ou null
var _ui: Control
var _palco: SubViewportContainer
var _vp: SubViewport
var _garagem: Node3D
var _hangar: TextureRect # arte do hangar atras do carro
var _fallback_ok := false # true se o ultimo modelo 3D falhou e usamos PNG
var _aviso: Control
var _online: Node # cliente do backend (login, fila, lobby)
var _arrastando := false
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
	Musica.de(self).menu()
	var servidor := _conta_de_teste_local(args)
	_online = Online.new()
	add_child(_online)
	if servidor != "":
		_online.usar_url(servidor)
	_online.mudou.connect(_ao_online)
	_online.precisa_conta.connect(_ao_precisa_conta)
	salas = Salas.new()
	salas.online = _online
	add_child(salas)
	salas.mudou.connect(_ao_salas)
	salas.iniciou.connect(_sala_iniciou)
	vendo = Perfil.escolhido
	diario = Diario.new()
	diario.url = _online.url
	add_child(diario)
	diario.mudou.connect(_ao_diario)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_PASS
	resized.connect(montar)
	montar()
	if Online.recado != "":
		abrir_conta.call_deferred(Online.recado)
		Online.recado = ""
	elif _online.logado():
		diario.atualizar()
		if Perfil.de_novo == "criar":
			abrir_janela("criar")
		elif Perfil.de_novo != "": # JOGAR NOVAMENTE no resultado de uma partida online
			abrir_janela("salas")
			if Perfil.de_novo == "fila":
				_online.buscar.call_deferred(_online.modo_fila)
	elif Perfil.de_novo == "criar":
		abrir_janela("criar")
	# primeira vez (ou sessao vencida): pede a conta. Testes e ferramentas que nao mexem na conta nao veem a tela
	elif not _online.sem_conta() and (Perfil.arquivo == "user://perfil.cfg" or Online.arquivo_padrao != "user://online.cfg"):
		abrir_conta.call_deferred("", true)
	Perfil.de_novo = ""

## Teste local com varios clientes no mesmo PC: -- --conta=a --servidor=http://127.0.0.1:8080
## Cada --conta usa um arquivo proprio (user://online_teste_<conta>.cfg); a conta e o endereco de quem joga nao mudam.
func _conta_de_teste_local(args: PackedStringArray) -> String:
	var servidor := ""
	var quem := ""
	for a in args:
		if a.begins_with("--servidor="):
			servidor = a.get_slice("=", 1)
		elif a.begins_with("--conta="):
			quem = a.get_slice("=", 1).validate_filename()
	if servidor != "" or quem != "":
		Online.arquivo_padrao = "user://online_teste_%s.cfg" % (quem if quem != "" else "local")
	return servidor

func _garantir_garagem() -> void:
	if _palco != null:
		return
	_palco = SubViewportContainer.new()
	_palco.name = "PalcoGaragem"
	_palco.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_palco.stretch = true
	# o palco e transparente e ja sai pre-multiplicado: assim as bordas ficam limpas e o brilho do neon soma na arte
	var soma := CanvasItemMaterial.new()
	soma.blend_mode = CanvasItemMaterial.BLEND_MODE_PREMULT_ALPHA
	_palco.material = soma
	_palco.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vp = SubViewport.new()
	_vp.name = "ViewportGaragem"
	_vp.own_world_3d = true
	_vp.transparent_bg = true
	_vp.handle_input_locally = false # quem liga e desliga o desenho do palco e a garagem.gd
	# celular tambem a 100% com MSAA 2x (mesmo AA da partida no mobile; em GPU de tiles como a do iPhone
	# o 2x sai quase de graça) -- a 0.80 sem AA as skins ficavam borradas e serrilhadas
	_vp.msaa_3d = Viewport.MSAA_2X
	_vp.scaling_3d_scale = 1.0
	_palco.add_child(_vp)
	_hangar = TextureRect.new()
	_hangar.name = "Hangar"
	_hangar.texture = load("res://menu/garagem/hangar.jpg")
	_hangar.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_hangar.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_hangar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_hangar)
	move_child(_hangar, 0)
	_garagem = Garagem.new()
	_garagem.fundo = _hangar
	_vp.add_child(_garagem)
	add_child(_palco)
	move_child(_palco, 1)
	_mostrar_carro()

## Carro (e skin) da vez no palco; sem o modelo 3D entra a foto dele.
func _mostrar_carro(suave := false) -> void:
	var c: Dictionary = CARROS[vendo].duplicate()
	c["skin"] = skin_vista
	_fallback_ok = not _garagem.mostrar(c, suave)
	_palco.visible = not _fallback_ok

func _skin_mostrada() -> String:
	return skin_vista if skin_vista != "" else Perfil.skin_de(CARROS[vendo].arq)

func _liberar_garagem() -> void:
	_arrastando = false
	_toques.clear()
	_fallback_ok = false
	if _palco:
		remove_child(_palco)
		_palco.queue_free()
		_palco = null
		_hangar.queue_free()
		_hangar = null
		_vp = null
		_garagem = null

## Refaz a tela atual (troca de tela ou de tamanho da janela).
func montar() -> void:
	if _saindo: # carregando a arena: nao redesenhar por cima do carregamento
		return
	if _ui:
		if _vitrine and _vitrine.get_parent() == _ui: # a vitrine (carro ja desenhado) sobrevive a troca de tela
			_vitrine.reparent(self, false)
		remove_child(_ui)
		_ui.queue_free()
	_ui = Control.new()
	_ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_ui)
	if conta: # a tela de conta continua por cima
		move_child(conta, -1)
	_aviso = null
	loja = null
	if tela == "inicio":
		_liberar_garagem()
		_inicio()
	elif tela == "perfil":
		_liberar_garagem()
		if _vitrine:
			_vitrine.visible = false
		MenuPerfil.montar(self)
	elif tela == "loja":
		_liberar_garagem()
		if _vitrine:
			_vitrine.visible = false
		loja = MenuLoja.new()
		loja.montar(self)
	else:
		if _vitrine:
			_vitrine.visible = false
		_garantir_garagem()
		if _palco:
			_palco.visible = not _fallback_ok
		_tela_garagem()
	if janela == "salas":
		MenuSalas.fila(self)
	elif janela == "criar":
		MenuSalas.criar(self)
	elif janela == "codigo":
		MenuSalas.entrar(self)
	elif janela == "lobby":
		MenuSalas.lobby(self)
	elif janela == "editar":
		MenuSalas.editar(self)
	elif janela == "arena":
		MenuSalas.arena(self)
	elif janela == "opcoes" or janela == "controles":
		_janela_controles()
	elif janela == "missoes":
		MenuDiario.missoes(self)
	elif janela == "bonus":
		MenuDiario.bonus(self)
	elif janela == "rank":
		MenuRank.janela(self)
	elif janela == "avatar":
		MenuPerfil.janela_avatar(self)

func abrir(nova: String) -> void:
	if nova == "loja" and tela != "loja":
		volta_loja = tela
		secao_loja = "destaques"
		rolo_loja = 0
	tela = nova
	janela = ""
	aba = "carros"
	skin_vista = ""
	vendo = Perfil.escolhido
	_arrastando = false
	_toques.clear()
	if _garagem:
		_garagem.definir_interagindo(false)
	if nova == "perfil":
		aba_perfil = "geral"
		diario.url = _online.url
		diario.carregar_perfil()
	montar.call_deferred() # o botao apertado faz parte da tela que vai ser refeita

## Pilulas de moedas e gemas: loja bloqueada (em breve).
func abrir_pacotes() -> void:
	em_breve("Loja")

## Cartao da tela inicial: com conta abre o perfil (a conta fica num botao de la); sem conta pede para entrar.
func abrir_perfil() -> void:
	if _online.logado():
		abrir("perfil")
	else:
		abrir_conta("Entre ou crie uma conta para ver seu perfil.")

func mudar_aba_perfil(qual: String) -> void:
	aba_perfil = qual
	if qual == "historico":
		diario.carregar_historico()
	montar.call_deferred()

func escolher_avatar(id: String) -> void:
	if await diario.trocar_avatar(id) and janela == "avatar":
		abrir_janela("")

func abrir_janela(qual: String) -> void:
	var rede := qual == "salas" # salas por codigo (criar/entrar) nao pedem conta
	if (rede or qual in ["missoes", "bonus", "rank"]) and not _online.logado():
		abrir_conta("Entre ou crie uma conta para usar o online." if rede else "Missões, bônus diário e ranking precisam de uma conta.")
		return
	janela = qual
	if rede:
		_online.verificar()
	salas.erro = ""
	if qual in ["missoes", "bonus", "rank", "avatar"]:
		diario.erro = ""
	if qual in ["missoes", "bonus", "rank"]:
		diario.url = _online.url
		diario.atualizar() # progresso fresco; a tela se refaz quando chegar
	_arrastando = false
	_toques.clear()
	if _garagem:
		_garagem.definir_interagindo(false)
	montar.call_deferred()

func ver_carro(i: int) -> void:
	vendo = i
	skin_vista = ""
	if _garagem:
		_mostrar_carro()
	montar.call_deferred()

func resetar_vista() -> void:
	if _garagem:
		_garagem.resetar_vista()

func mudar_aba(qual: String) -> void:
	aba = qual
	if skin_vista != "": # sair sem equipar volta para a skin que o carro usa
		skin_vista = ""
		if _garagem:
			_mostrar_carro(true)
	montar.call_deferred()

## Mostra a skin no palco sem equipar (o botao EQUIPAR confirma).
func ver_skin(id: String) -> void:
	if id == _skin_mostrada():
		return
	skin_vista = id
	if _garagem:
		_mostrar_carro(true)
	montar.call_deferred()

## Equipa o que esta no palco: o carro e a skin dele.
func equipar() -> void:
	Perfil.escolhido = vendo
	Perfil.skins[CARROS[vendo].arq] = _skin_mostrada()
	skin_vista = ""
	Perfil.salvar()
	montar.call_deferred()

## Partida rapida na arena escolhida (janela "arena").
func jogar_em(id: String) -> void:
	Perfil.arena = id
	Perfil.salvar()
	jogar()

## A proxima arena da fila online.
func trocar_arena() -> void:
	var ids := Salas.Arenas.visiveis()
	Perfil.arena = ids[(ids.find(Salas.Arenas.escolhida()) + 1) % ids.size()]
	Perfil.salvar()
	montar.call_deferred()

func jogar() -> void:
	if _online.estado == "fila":
		_online.cancelar()
	Perfil.do_menu = true
	_saindo = true
	var arena_id: String = str(Perfil.online.get("arena", "")) if not Perfil.online.is_empty() else Salas.Arenas.escolhida()
	var carro: Dictionary = CARROS[clampi(Perfil.escolhido, 0, CARROS.size() - 1)]
	TelaCarga.abrir(get_tree(), carro.arq, carro.nome, arena_id)
	for i in 3:
		await get_tree().process_frame
	get_tree().change_scene_to_file(Salas.Arenas.CENA)

## Vai para a arena com a partida formada (EOS P2P ou servidor).
func entrar_na_arena() -> void:
	var e_p2p := bool(_online.partida.get("p2p", false))
	if not e_p2p and _pede_conta():
		return
	var meu := 0
	if e_p2p:
		var p2p := get_node_or_null("/root/SalaP2P")
		var meu_pid: int = p2p.meu_peer_id if p2p else 0
		for p in _online.partida.get("participants", []):
			if int(p.get("peer_id", -1)) == meu_pid:
				meu = int(p.get("car_index", 0))
				break
		Perfil.online = {
			"p2p": true,
			"host": bool(_online.partida.get("host", false)),
			"match_id": str(_online.partida.get("id", "")),
			"car": meu,
			"arena": Salas.Arenas.id(str(_online.partida.get("arena", ""))),
			"custom": true,
			"ranked": false,
			"url": _online.url if _online.logado() else "",
		}
		jogar()
		return
	for p in _online.partida.get("participants", []):
		if str(p.get("user_id", "")) == String(_online.meu_id):
			meu = int(p.get("car_index", 0))
	Perfil.online = {"url": _online.url, "match_id": str(_online.partida.get("id", "")), "car": meu, "token": _online.token(),
		"servidor": str(_online.partida.get("server_addr", "")), "token_servidor": str(_online.partida.get("server_token", "")),
		"arena": Salas.Arenas.id(str(_online.partida.get("arena", "")))}
	if _online.partida.has("ranked"): # o backend diz se a partida vale trofeus
		Perfil.online["ranked"] = bool(_online.partida.ranked)
	Perfil.online["custom"] = bool(_online.partida.get("custom", false))
	jogar()

func abrir_conta(motivo := "", primeira := false) -> void:
	if conta != null or _saindo:
		return
	janela = ""
	conta = MenuConta.new()
	conta.menu = self
	conta.online = _online
	conta.motivo = motivo
	conta.primeira = primeira
	add_child(conta)
	montar.call_deferred()

func fechar_conta() -> void:
	if conta:
		conta.queue_free()
		conta = null
	montar.call_deferred()

func conta_entrou() -> void:
	bonus_visto = ""
	fechar_conta()
	diario.url = _online.url
	diario.atualizar()

func conta_saiu() -> void:
	diario.esquecer()
	fechar_conta()
	abrir_conta.call_deferred("Você saiu da conta.", true)

## Chegou resposta do backend: redesenha e, se o bonus do dia esta esperando, abre o popup uma vez.
func _ao_diario() -> void:
	if _saindo:
		return
	if not _online.logado() and not _online.sem_conta() and not diario.falso.is_valid():
		diario.esquecer()
		abrir_conta.call_deferred("Sua sessão expirou. Entre de novo.", true)
		return
	if tela == "inicio" and janela == "" and diario.bonus_pendente() and bonus_visto != str(diario.daily.get("date", "")):
		bonus_visto = str(diario.daily.get("date", ""))
		janela = "bonus"
	if tela == "loja" and loja and janela == "" and conta == null:
		loja.saldos()
		return
	if not janela in ["salas", "opcoes", "codigo", "lobby", "editar"]: # nao apagar o que se esta digitando
		montar.call_deferred()

func em_breve(oque: String) -> void:
	if _aviso:
		_aviso.queue_free()
	_aviso = Control.new()
	_aviso.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(_aviso)
	# na garagem, logo abaixo da barra (nunca por cima do carro); na loja, dentro da barra (nunca por cima dos itens)
	var r := Rect2(size.x * 0.5 - 220, BARRA_ALTO + 16.0 if tela == "garagem" else size.y * 0.5 - 36, 440, 72)
	if tela == "loja":
		r = Rect2(size.x * 0.5 - 200, 3, 400, 54)
	_painel(_aviso, r).modulate = PAINEL_TOM
	_rotulo(_aviso, oque + ": em breve", r, 28, DOURADO, HORIZONTAL_ALIGNMENT_CENTER)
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
## O que o jogo ainda nao tem fica no lugar com um cadeado discreto (o toque avisa "em breve"), sem numeros inventados.
const TOQUE_MIN := 84.0 # 44 pt no iPhone deitado (390 pt de altura = 720 aqui)
const ABAS := [["INÍCIO", ""], ["GARAGEM", "garagem"], ["LOJA", ""], ["PILOTOS", ""], ["MISSÕES", "missoes"]]
const PECA_FOLGA := 24.0 # = PAD de arte/tela_inicial/pecas.py
# cores suaves, na luz quente da arte do deserto: branco creme, cinza de areia e dourado menos vivo
const BRANCO_TXT := Color("f6eee2")
const CINZA_TXT := Color("cfc6b9") # subtitulos
const FECHADO_TXT := Color("a49c92") # o que ainda nao existe
const DOURADO := Color("e3b765")
const TOM_ARTE := Color(0.95, 0.93, 0.91) # artes oficiais: so um fio mais quentes
const BARRA_COR := Color(0.11, 0.095, 0.09, 0.62) # faixa fina translucida de cima
const BARRA_ALTO := 58.0
# moldura oficial (menu/ui/arte_moldura.png, 9-slice feita por arte/tela_inicial/artes_oficiais.py): margens em px da textura
const MOLDURA_X := 96
const MOLDURA_Y := 38
const MOLDURA_TOM := Color(1.0, 0.955, 0.91, 0.74) # placa leve e quente
const RECORTE_UI := preload("res://menu/recorte_ui.gdshader")
const FONTE_FORTE := preload("res://fontes/RobotoCondensed-Bold.ttf")
const FONTE_MEDIA := preload("res://fontes/RobotoCondensed-Medium.ttf")
static var FONTE_TITULO := _inclinada(preload("res://fontes/RobotoCondensed-Black.ttf"))
var alvos := {} # nome -> Rect2 dos botoes da tela atual (os testes clicam no centro)
var _vitrine: Control
var _vitrine_chave := ""
var _vida: Control # animacao leve da tela inicial (vida_inicio.gd)
var _pulsa: Control # pecas do JOGAR
var _halo: CanvasItem

static func _inclinada(base: Font) -> FontVariation:
	var f := FontVariation.new()
	f.base_font = base
	f.variation_transform = Transform2D(Vector2(1, 0.2), Vector2(0, 1), Vector2.ZERO) # inclina para a direita
	return f

func _baixo() -> float:
	return 30.0 if size.x / size.y > 1.95 else 14.0 # barra do iPhone embaixo

func _fundo_inicio() -> void:
	var arq: String = CARROS[Perfil.escolhido].arq
	# arte do deserto com o carro equipado (com a skin) em cima da plataforma
	var chave := "%s:%s" % [arq, Perfil.skin_de(arq)]
	if _vitrine == null or _vitrine_chave != chave:
		_soltar_vitrine()
		_vitrine = Vitrine.new()
		_vitrine.name = "Vitrine"
		_vitrine.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_vitrine.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_ui.add_child(_vitrine)
		_vitrine_chave = chave
		_vitrine.mostrar(arq, Perfil.skin_de(arq))
	_vitrine.visible = true
	if _vitrine.get_parent() != _ui:
		_vitrine.reparent(_ui, false)
	_ui.move_child(_vitrine, 0)
	if not _vitrine.pronto: # sem recorte assado: a foto do carro em cima da plataforma
		_foto(_ui, _icone(arq), Rect2(size.x * 0.5 - 190, size.y * 0.47, 380, 250))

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
		b.mouse_entered.connect(_mexer.bind(g, 1.03, 0.12, 1.1))
		b.mouse_exited.connect(_mexer.bind(g, 1.0, 0.12, 1.0))
		b.button_down.connect(_mexer.bind(g, 0.97, 0.06, 1.16))
		b.button_up.connect(_mexer.bind(g, 1.0, 0.16, 1.0))
	_ui.add_child(b)
	if nome != "":
		alvos[nome] = r

## Hover/pressao do grupo (escala 1,03 / 0,97 com TRANS_BACK e um leve brilho); o grupo pode ja ter sido solto ao trocar de tela.
func _mexer(g: Variant, alvo: float, tempo: float, brilho := 1.0) -> void:
	if not is_instance_valid(g):
		return
	var c: Control = g
	var t := c.create_tween().set_parallel().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_property(c, "scale", Vector2.ONE * alvo, tempo)
	t.tween_property(c, "modulate", Color(brilho, brilho, brilho), tempo)

func _inicio() -> void:
	alvos.clear()
	var W := size.x
	var H := size.y
	var m := _margem()
	var mb := _baixo()
	_fundo_inicio()
	_barra_topo(W, m)
	_foto(_ui, _icone("logo_inicio"), Rect2(W * 0.5 - 205, 64, 410, 220))
	_lado_esquerdo(m, H, mb)
	_lado_direito(W, m, H, mb)
	_vida = VidaInicio.new()
	_vida.palco = _vitrine
	_vida.jogar = _pulsa
	_vida.brilho = _halo
	_vida.size = size
	_ui.add_child(_vida)
	_ui.move_child(_vida, 1) # entre o palco e as pecas

## Placa pronta (menu/ui/<nome>.png, feita por arte/tela_inicial/pecas.py): 2x, com PECA_FOLGA de sombra em volta.
func _peca(pai: Control, nome: String, pos := Vector2.ZERO) -> TextureRect:
	var t := TextureRect.new()
	t.texture = load("res://menu/ui/%s.png" % nome)
	t.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t.position = pos - Vector2.ONE * PECA_FOLGA
	t.size = t.texture.get_size() * 0.5
	pai.add_child(t)
	return t

## Arte oficial (menu/ui/arte_<nome>, 2x) desenhada em r sem distorcer: cabe na caixa e fica centrada embaixo.
func _arte(pai: Control, nome: String, r: Rect2) -> TextureRect:
	var t := TextureRect.new()
	var caminho := "res://menu/ui/arte_%s.png" % nome
	t.texture = load(caminho if ResourceLoader.exists(caminho) else caminho.get_basename() + ".jpg")
	t.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t.position = r.position
	t.size = r.size
	t.name = "Arte_" + nome
	t.modulate = TOM_ARTE
	pai.add_child(t)
	return t

## Painel com a moldura oficial em 9-slice (cantos chanfrados), a meia escala (textura 2x), alfa 0,85.
func _painel(pai: Control, r: Rect2, escala := 0.5) -> NinePatchRect:
	var n := NinePatchRect.new()
	n.name = "Moldura"
	n.texture = load("res://menu/ui/arte_moldura.png")
	n.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	n.patch_margin_left = MOLDURA_X
	n.patch_margin_right = MOLDURA_X
	n.patch_margin_top = MOLDURA_Y
	n.patch_margin_bottom = MOLDURA_Y
	n.mouse_filter = Control.MOUSE_FILTER_IGNORE
	n.position = r.position
	n.size = r.size / escala
	n.scale = Vector2.ONE * escala
	n.modulate = MOLDURA_TOM
	pai.add_child(n)
	return n

## Texto da tela inicial: fonte condensada do modelo aprovado, sombra curta e contorno so quando pedido.
func _rotulo(pai: Control, t: String, r: Rect2, tam: int, cor := BRANCO_TXT, alinhar := HORIZONTAL_ALIGNMENT_LEFT, fonte_r: Font = FONTE_FORTE, contorno := Color(0, 0, 0, 0)) -> Label:
	var l := Label.new()
	l.text = t
	l.position = r.position
	l.size = r.size
	l.horizontal_alignment = alinhar
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_override("font", fonte_r)
	l.add_theme_font_size_override("font_size", tam)
	l.add_theme_color_override("font_color", cor)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.65))
	l.add_theme_constant_override("shadow_offset_x", 0)
	l.add_theme_constant_override("shadow_offset_y", 2)
	if contorno.a > 0.0:
		l.add_theme_color_override("font_outline_color", contorno)
		l.add_theme_constant_override("outline_size", maxi(4, tam / 7))
	pai.add_child(l)
	return l

func _largura(t: String, tam: int, f: Font = FONTE_FORTE) -> float:
	return f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, tam).x

# barra de cima: perfil, abas, moedas e atalhos. Cadeado = ainda nao existe (o toque avisa "em breve")
func _barra_topo(W: float, m: float) -> void:
	# faixa fina translucida, sem caixas em volta das abas
	var faixa := _desenho(_ui, Rect2(0, 0, W, BARRA_ALTO), func(d: Control):
		d.draw_rect(Rect2(Vector2.ZERO, d.size), BARRA_COR)
		d.draw_rect(Rect2(0, d.size.y - 1.0, d.size.x, 1.0), Color(1, 1, 1, 0.07)))
	faixa.name = "BarraTopo"
	# perfil: placa com nome e nivel, avatar oficial por cima
	var pg := _grupo(Rect2(m, 3, 290, 96))
	_peca(pg, "perfil")
	_arte(pg, "avatar", Rect2(4, 0, 84, 96))
	var logado: bool = _online.logado()
	var foto := MenuPerfil.avatar(diario.perfil if logado else {})
	if foto != MenuPerfil.AVATARES[0]: # o oficial ja vem na moldura
		_foto(pg, MenuPerfil.foto(foto), Rect2(7.6, 9.6, 76.8, 76.8)).name = "FotoPerfil"
	var nome: String = (_online.apelido if _online.apelido != "" else "PILOTO") if logado else "SEM CONTA"
	var tam := 22
	while tam > 13 and _largura(nome, tam) > 128.0:
		tam -= 1
	_rotulo(pg, nome, Rect2(98, 21, 130, 28), tam).clip_text = true
	var rank: Dictionary = diario.rank if logado else {}
	var linha_rank := "SEM PRÊMIOS" if not logado else (MenuRank.nome(rank) if not rank.is_empty() else ("Carregando…" if diario.carregando else "Rank indisponível"))
	_desenho(pg, Rect2(95, 49, 128, 19), func(d: Control): d.draw_colored_polygon(_poli(Rect2(Vector2.ZERO, d.size), 4), Color("17202b"))) # cobre a barra de nivel da placa
	_rotulo(pg, linha_rank, Rect2(98, 48, 124, 20), 15, CINZA_TXT if rank.is_empty() else DOURADO, HORIZONTAL_ALIGNMENT_LEFT, FONTE_MEDIA)
	_acao(pg, abrir_perfil, "perfil")
	if logado: # o emblema (no lugar do cadeado) abre o ranking; o resto do cartao, o perfil
		var rg := _grupo(Rect2(m + 222, 22, 58, 58))
		if not rank.is_empty():
			rg.add_child(Emblema.criar(rank.tier, int(rank.get("division", 0)), Rect2(-2, -2, 62, 62)))
		_acao(rg, abrir_janela.bind("rank"), "rank")
	# atalhos da direita: opcoes (existe), correio e amigos (em breve). Opcoes entra por ultimo: fica por cima
	var passo := 84.0 if W / size.y > 1.95 else 58.0
	var icones := [["amigos", 2.0, false], ["correio", 1.0, false], ["opcoes", 0.0, true]]
	for ic in icones:
		var g := _grupo(Rect2(W - m - 44.0 - ic[1] * passo, 8, 44, 42))
		_peca(g, ic[0])
		_acao(g, abrir_janela.bind("opcoes") if ic[2] else em_breve.bind(str(ic[0]).capitalize()), ic[0], ic[2])
	# moedas: trofeus, ouro e gemas ainda nao existem
	var mx := W - m - 44.0 - 2.0 * passo - (34.0 if passo > 60.0 else 10.0) - 262.0
	var mg := _grupo(Rect2(mx, 12, 262, 34))
	if _online.logado():
		MenuDiario.pilulas(self, mg, [["trofeus", "trophies", 0.0], ["moedas_topo", "coins", 82.0], ["gemas", "gems", 164.0]])
		_acao(mg, abrir_pacotes, "moedas")
	else: # sem conta nao ha saldo: no lugar, o convite
		_chapa(mg, Rect2(8, -3, 246, 40), "ouro", 10.0)
		_rotulo(mg, "ENTRAR / CRIAR CONTA", Rect2(8, -3, 246, 40), 19, BRANCO_TXT, HORIZONTAL_ALIGNMENT_CENTER)
		_acao(mg, abrir_conta, "entrar")
	# abas no meio do que sobra
	var larguras := []
	var total := 0.0
	for a in ABAS:
		var fechada: bool = a[0] != ABAS[0][0] and a[1] == ""
		var l := maxf(_largura(a[0], 19) + (42.0 if fechada else 28.0), TOQUE_MIN)
		larguras.append(l)
		total += l
	var esq := m + 298.0
	var dir := mx - 8.0
	var ax := clampf(W * 0.5 - total * 0.5, esq, maxf(esq, dir - total))
	for i in ABAS.size():
		var a: Array = ABAS[i]
		var ativa := i == 0
		var existe: bool = ativa or a[1] != ""
		var g := _grupo(Rect2(ax, 0, larguras[i], BARRA_ALTO))
		var tw := _largura(a[0], 19)
		var x0: float = (larguras[i] - tw - (0.0 if existe else 15.0)) * 0.5
		if ativa: # so a linha dourada de 3 px sob a aba ativa
			var linha := _desenho(g, Rect2(x0 - 6.0, BARRA_ALTO - 4.0, tw + 12.0, 3.0), func(d: Control): d.draw_rect(Rect2(Vector2.ZERO, d.size), DOURADO))
			linha.name = "LinhaAtiva"
		_rotulo(g, a[0], Rect2(x0, 15, tw + 2.0, 30), 19, BRANCO_TXT if ativa else (Color("ddd4c8") if existe else FECHADO_TXT))
		if not existe:
			_peca(g, "cadeado", Vector2(x0 + tw + 5.0, 22))
		var acao: Callable = (func(): pass) if ativa else (abrir.bind(a[1]) if existe else em_breve.bind(str(a[0]).capitalize()))
		if a[1] == "missoes":
			acao = abrir_janela.bind("missoes")
			if diario.ha_premio():
				MenuDiario.ponto(self, g, Vector2(x0 + tw + 1.0, 15))
		_acao(g, acao, "aba_" + str(a[0]).to_lower(), existe and not ativa)
		ax += larguras[i]

func _lado_esquerdo(m: float, H: float, mb: float) -> void:
	# passe (em breve): moldura oficial, estrela e botao COMPRAR PASSE com o texto na propria arte
	var py := roundf(H * 0.371)
	var pg := _grupo(Rect2(m, py, 282, 192))
	_painel(pg, Rect2(0, 0, 282, 192))
	_arte(pg, "estrela", Rect2(10, 8, 62, 66))
	_rotulo(pg, "PASSE DO DESERTO", Rect2(80, 14, 192, 30), 23)
	_rotulo(pg, "EM BREVE", Rect2(80, 40, 180, 20), 16, CINZA_TXT, HORIZONTAL_ALIGNMENT_LEFT, FONTE_MEDIA)
	_rotulo(pg, "PROGRESSO", Rect2(18, 76, 160, 22), 17)
	var trilho := _desenho(pg, Rect2(18, 101, 246, 9), func(d: Control):
		d.draw_rect(Rect2(Vector2.ZERO, d.size), Color(0.07, 0.055, 0.05, 0.6))
		d.draw_rect(Rect2(Vector2.ZERO, d.size), Color("8c8075", 0.7), false, 1.0))
	trilho.name = "TrilhoProgresso"
	_acao(pg, em_breve.bind("Passe"), "passe", false)
	var cp := _grupo(Rect2(m + 11.0, py + 122.0, 260, 57))
	_arte(cp, "comprar_passe", Rect2(0, 0, 260, 57))
	_acao(cp, em_breve.bind("Passe"), "comprar_passe")
	# missoes diarias
	var mg := _grupo(Rect2(m, py + 192.0 + 13.0, 282, 50))
	_painel(mg, Rect2(0, 0, 282, 50))
	_peca(mg, "missoes_ic")
	_rotulo(mg, "MISSÕES DIÁRIAS", Rect2(48, 8, 150, 34), 20)
	if not _online.logado():
		_peca(mg, "cadeado", Vector2(205, 18))
	if diario.ha_premio():
		MenuDiario.ponto(self, mg, Vector2(212, 25))
	_acao(mg, abrir_janela.bind("missoes"), "missoes")
	# garagem, loja e pilotos
	# icones oficiais saindo um pouco por cima da placa (profundidade)
	var nomes := [["GARAGEM", "garagem", "garagem", Rect2(10, -12, 92, 68)], ["LOJA", "", "loja", Rect2(24, -14, 64, 66)], ["PILOTOS", "", "pilotos", Rect2(24, -14, 64, 66)]]
	for i in 3:
		var existe: bool = nomes[i][1] != ""
		var chave := str(nomes[i][0]).to_lower()
		var g := _grupo(Rect2(m + i * 119.0, H - mb - 86.0, 112, 84))
		_painel(g, Rect2(0, 20, 112, 64))
		_arte(g, nomes[i][2], nomes[i][3])
		if not existe:
			_peca(g, "cadeado", Vector2(92, 30))
		_rotulo(g, nomes[i][0], Rect2(2, 53, 105, 26), 19, BRANCO_TXT if existe else Color("ddd4c8"), HORIZONTAL_ALIGNMENT_CENTER)
		_acao(g, abrir.bind(nomes[i][1]) if existe else em_breve.bind(nomes[i][0].capitalize()), chave, existe)

func _lado_direito(W: float, m: float, H: float, mb: float) -> void:
	# JOGAR (partida rapida contra bots)
	var jy := H - mb - 112.0
	var jg := _grupo(Rect2(W - m - 350.0, jy, 350, 110))
	_pulsa = Control.new() # o pulso fica dentro do grupo, que ja tem a escala do toque
	_pulsa.size = jg.size
	_pulsa.pivot_offset = jg.size * 0.5
	_pulsa.mouse_filter = Control.MOUSE_FILTER_IGNORE
	jg.add_child(_pulsa)
	_halo = _desenho(_pulsa, Rect2(Vector2.ZERO, jg.size), func(d: Control):
		for w in [30.0, 21.0, 13.0]:
			d.draw_polyline(_fecha(_poli(Rect2(5, 5, d.size.x - 10, d.size.y - 10), 18)), Color(0.35, 1.0, 0.5, 0.13), w, true))
	_peca(_pulsa, "jogar")
	_rotulo(_pulsa, "JOGAR", Rect2(28, 8, 230, 66), 60, Color("ecffe6"), HORIZONTAL_ALIGNMENT_CENTER, FONTE_TITULO, Color("0a4a1c"))
	_rotulo(_pulsa, "CONTRA BOTS · SEM PRÊMIOS", Rect2(22, 71, 238, 24), 17, Color("eafff0"), HORIZONTAL_ALIGNMENT_CENTER, FONTE_MEDIA)
	_acao(jg, jogar if Salas.Arenas.visiveis().size() == 1 else abrir_janela.bind("arena"), "jogar")
	# CRIAR SALA (partida personalizada com codigo)
	var cy := jy - 13.0 - 72.0
	var cg := _grupo(Rect2(W - m - 326.0, cy, 322, 72))
	_painel(cg, Rect2(0, 0, 322, 72))
	_peca(cg, "criar_ic", Vector2(254, 13))
	_rotulo(cg, "CRIAR SALA", Rect2(26, 9, 200, 34), 27)
	_rotulo(cg, "JOGUE COM AMIGOS", Rect2(26, 40, 200, 20), 16, CINZA_TXT, HORIZONTAL_ALIGNMENT_LEFT, FONTE_MEDIA)
	_acao(cg, abrir_janela.bind("criar"), "criar_sala")
	# JOGAR ONLINE (fila do servidor)
	var og := _grupo(Rect2(W - m - 326.0, cy - 14.0 - 164.0, 326, 164))
	_painel(og, Rect2(0, 0, 326, 164))
	# miniatura oficial no miolo da moldura: cantos chanfrados e gradiente escuro embaixo para o texto ler
	var mini := _arte(og, "online", Rect2(7, 7, 312, 150))
	mini.stretch_mode = TextureRect.STRETCH_SCALE # a arte ja vem cortada em 312:150
	var sm := ShaderMaterial.new()
	sm.shader = RECORTE_UI
	sm.set_shader_parameter("tam", Vector2(312, 150))
	sm.set_shader_parameter("corte", 9.0)
	sm.set_shader_parameter("escuro_de", 0.45)
	mini.material = sm
	_peca(og, "pessoas_ic", Vector2(260, 108))
	_rotulo(og, "JOGAR ONLINE", Rect2(22, 101, 220, 34), 28)
	_rotulo(og, "ARENA MULTIPLAYER" if _online.logado() else "PRECISA DE UMA CONTA", Rect2(22, 130, 220, 20), 16, CINZA_TXT, HORIZONTAL_ALIGNMENT_LEFT, FONTE_MEDIA)
	_acao(og, abrir_janela.bind("salas"), "jogar_online")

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
	if tela == "inicio" and janela == "salas" and not _pede_conta():
		montar.call_deferred()

## O servidor recusou a fila, a sala ou o WebSocket: a sessao nao e de uma conta.
func _ao_precisa_conta(texto: String) -> void:
	if _saindo:
		return
	diario.esquecer()
	abrir_conta(texto)
	salas.fechar()

## So quem tem conta joga online. A sessao pode vencer com a janela ja aberta: volta para a tela de conta.
func _pede_conta() -> bool:
	if _online.logado():
		return false
	abrir_conta.call_deferred("Entre ou crie uma conta para usar o online.")
	return true

## A sala mudou: entrar nela abre o lobby; sair (ou ela fechar) volta para CRIAR SALA, que mostra o motivo.
func _ao_salas() -> void:
	if _saindo:
		return
	if salas.dentro():
		if janela != "editar" or not salas.sou_dono():
			janela = "lobby"
	elif janela in ["lobby", "editar"]:
		janela = "criar"
	if janela in ["criar", "codigo", "lobby", "editar"]:
		montar.call_deferred()

func _sala_iniciou(partida: Dictionary) -> void:
	_online.partida = partida
	entrar_na_arena()

func _janela_controles() -> void:
	var o := _moldura("OPÇÕES · CONTROLES", Vector2(760, 676))
	var linhas := [["W A S D", "dirigir"], ["Espaço", "derrapar"], ["Shift", "nitro"], ["F ou Ctrl", "atirar"], ["E", "trocar entre motorista e atirador"], ["Tab", "segure para ver o placar"],
		["Botão direito", "travar a mira (atirador)"], ["R", "voltar à base"], ["B  /  M", "nível dos bots / métricas"], ["Esc", "soltar o mouse e pausar"]]
	if Tela.toque():
		linhas = [["Analógico", "acelerar, frear e virar"], ["ATIRAR", "segure para disparar"], ["NITRO", "arrancada extra"], ["DERRAPAR", "freio de mão"],
			["AUTO / MANUAL", "mira do jogo ou sua"], ["Arrastar à direita", "mirar (no modo manual)"], ["TRAVAR", "firmar a mira"], ["Tocar no velocímetro", "abrir e fechar o placar"], ["II", "pausa, bots e voltar à base"]]
	for i in linhas.size():
		var y := o.y + 104 + i * 47
		_texto(_ui, linhas[i][0], Rect2(o.x + 50, y, 230, 40), 24, CIANO, HORIZONTAL_ALIGNMENT_LEFT, false)
		_texto(_ui, linhas[i][1], Rect2(o.x + 300, y, 420, 40), 23, CREME, HORIZONTAL_ALIGNMENT_LEFT, false)
	var g := _grupo(Rect2(Vector2(o.x + 380 - ChaveAnimacao.TAM.x * 0.7, o.y + 596), ChaveAnimacao.TAM * 1.4))
	var chave := ChaveAnimacao.new()
	chave.scale = Vector2.ONE * 1.4
	g.add_child(chave)
	_acao(g, func():
		Perfil.mudar_animacao(not Perfil.animacao)
		chave.atualizar()
		if is_instance_valid(_vida):
			_vida.aplicar(), "animacao")

# ---------------------------------------------------------------- garagem
const VIDRO_AZUL := Color(0.06, 0.09, 0.13, 0.82) # faixas de cima e de baixo
const PAINEL_TOM := Color(0.9, 0.95, 1.0, 0.88)
const OURO_NOME := Color("f2bd52")
const CIANO_ARMA := Color("4cc9f0")
const CARTAO := Vector2(146, 118)
const CARTAO_VAO := 14.0
const CTA := Vector2(300, 98)

func _tela_garagem() -> void:
	alvos.clear()
	var W := size.x
	var H := size.y
	var m := _margem()
	var mb := _baixo()
	if _fallback_ok:
		_foto(_ui, _icone(CARROS[vendo].arq), Rect2(W * 0.5 - 220, H * 0.5 - 130, 440, 290))
	var dock := _desenho(_ui, Rect2(0, H - 72, W, 72), func(d: Control):
		d.draw_rect(Rect2(Vector2.ZERO, d.size), VIDRO_AZUL)
		d.draw_rect(Rect2(0, 0, d.size.x, 1.0), Color(0.6, 0.72, 0.85, 0.35)))
	dock.name = "FaixaBaixo"
	_garagem.area = Rect2(m + 130.0, BARRA_ALTO + 6.0, W - 2.0 * m - 438.0, H) # o zoom nao passa daqui
	_barra_garagem(W, m)
	_abas_garagem(m)
	_painel_garagem(W - m - 300.0)
	if aba == "pilotos":
		return
	var cta_x := W - m - CTA.x
	_fileira(W, m + 130.0, cta_x - 24.0, H - mb - CARTAO.y)
	var g := _grupo(Rect2(Vector2(cta_x, H - mb - CTA.y), CTA))
	var sk := Skins.achar(CARROS[vendo].arq, _skin_mostrada())
	if _presa(sk):
		_cta(g, "comprar", int(sk.preco))
	elif vendo == Perfil.escolhido and sk.id == Perfil.skin_de(CARROS[vendo].arq):
		_cta(g, "equipado")
	else:
		_cta(g, "equipar")

const PILULAS := [["moedas_topo", "coins", 0.0], ["gemas", "gems", 82.0]]

## Faixa fina de cima: voltar e titulo a esquerda; moedas, gemas e casa a direita.
func _barra_garagem(W: float, m: float, titulo := "GARAGEM", volta := "inicio") -> void:
	var faixa := _desenho(_ui, Rect2(0, 0, W, BARRA_ALTO), func(d: Control):
		d.draw_rect(Rect2(Vector2.ZERO, d.size), VIDRO_AZUL)
		d.draw_rect(Rect2(0, d.size.y - 1.0, d.size.x, 1.0), Color(0.6, 0.72, 0.85, 0.35)))
	faixa.name = "BarraTopo"
	var x := 0.0 if m < 40.0 else m # no iPhone, fora do entalhe
	var vg := _grupo(Rect2(x, 4, 82, 50))
	_peca(vg, "g_voltar")
	_acao(vg, abrir.bind(volta), "voltar")
	_rotulo(_ui, titulo, Rect2(x + 98, 9, 240, 40), 30, BRANCO_TXT)
	var cg := _grupo(Rect2(W - x - 82.0, 4, 82, 50))
	_peca(cg, "g_casa")
	_acao(cg, abrir.bind("inicio"), "casa")
	var mg := _grupo(Rect2(W - x - 82.0 - 22.0 - 180.0, 12, 180, 34))
	if _online.logado():
		mg.name = "PilulasTopo"
		MenuDiario.pilulas(self, mg, PILULAS)
		_acao(mg, abrir_pacotes, "moedas")

func _abas_garagem(m: float) -> void:
	var x := m - 6.0
	var lista := [["carros", CARROS[Perfil.escolhido].arq, "CARROS"], ["pilotos", "capacete", "PILOTOS"], ["skins", "spray", "SKINS"]]
	for i in 3:
		var ativa: bool = lista[i][0] == aba
		var g := _grupo(Rect2(x, 152.0 + i * 134.0, 128, 126))
		_peca(g, "g_aba_on" if ativa else "g_aba")
		_foto(g, _icone(lista[i][1]), Rect2(14, 10, 100, 78))
		_rotulo(g, lista[i][2], Rect2(4, 90, 120, 28), 20, BRANCO_TXT, HORIZONTAL_ALIGNMENT_CENTER)
		_acao(g, mudar_aba.bind(lista[i][0]), "aba_" + str(lista[i][0]))

## Painel da direita: nome, selo da skin, arma e atributos; embaixo dele, a dica de controle.
func _painel_garagem(x: float) -> void:
	var y0 := 152.0
	var alto := 334.0
	var g := _grupo(Rect2(x, y0, 300, alto))
	_painel(g, Rect2(0, 0, 300, alto)).modulate = PAINEL_TOM
	if aba == "pilotos":
		_rotulo(g, "PILOTOS", Rect2(16, 16, 268, 46), 38, OURO_NOME, HORIZONTAL_ALIGNMENT_CENTER)
		_foto(g, _icone("capacete"), Rect2(60, 74, 180, 176)).modulate = Color(0.62, 0.68, 0.76)
		_rotulo(g, "EM BREVE", Rect2(16, 266, 268, 34), 24, CINZA_TXT, HORIZONTAL_ALIGNMENT_CENTER)
	else:
		var c: Dictionary = CARROS[vendo]
		var sk := Skins.achar(c.arq, _skin_mostrada())
		var selo: bool = aba == "skins" or sk.id != "padrao"
		_rotulo(g, c.nome, Rect2(16, 14, 268, 46), 40, OURO_NOME, HORIZONTAL_ALIGNMENT_CENTER)
		var y := 60.0
		if selo:
			var texto := "SKIN: " + str(sk.nome).to_upper()
			var lg := _largura(texto, 17) + 44.0
			_desenho(g, Rect2(24, y + 1.0, 252, 25), _pinta_selo.bind(lg)).name = "SeloSkin"
			_rotulo(g, texto, Rect2(24, y + 1.0, 252, 24), 17, Color("33220a"), HORIZONTAL_ALIGNMENT_CENTER, FONTE_FORTE).add_theme_color_override("font_shadow_color", Color(1, 0.93, 0.7, 0.5))
			y += 29.0
		var arma := str(c.arma).to_upper()
		var tam := 19
		while tam > 14 and _largura(arma, tam) > 226.0:
			tam -= 1
		var la := _largura(arma, tam)
		_peca(g, "g_arma", Vector2(150.0 - (la + 30.0) * 0.5, y + 4.0))
		_rotulo(g, arma, Rect2(150.0 - (la + 30.0) * 0.5 + 30.0, y, la + 4.0, 26), tam, CIANO_ARMA)
		y += 32.0
		var passo := (alto - 16.0 - y) / 4.0
		var rotulos := ["VIDA", "VELOCIDADE", "ACELERAÇÃO", "CURVA"]
		for i in 4:
			_rotulo(g, rotulos[i], Rect2(24, y + i * passo, 250, 22), 17, BRANCO_TXT)
			_desenho(g, Rect2(22, y + i * passo + 24.0, 256, 18), _pinta_atributo.bind(int(c.b[i])))
	var dica := "arraste para girar · pinça para zoom" if Tela.toque() else "arraste para girar · roda para zoom"
	var dr := Rect2(x + 14, y0 + alto + 2.0, 272, 32)
	_desenho(_ui, dr, func(d: Control): d.draw_colored_polygon(_poli(Rect2(Vector2.ZERO, d.size), 6), Color(0.06, 0.09, 0.13, 0.6)))
	_rotulo(_ui, dica, dr, 16, Color(0.86, 0.89, 0.93, 0.65), HORIZONTAL_ALIGNMENT_CENTER, FONTE_MEDIA)

## Pilula dourada do nome da skin, com um fio de cada lado.
func _pinta_selo(d: Control, largura: float) -> void:
	var w := d.size.x
	var h := d.size.y
	largura = minf(largura, w)
	var x := (w - largura) * 0.5
	for lado in [[0.0, x], [w - x, w]]:
		d.draw_line(Vector2(lado[0], h * 0.5), Vector2(lado[1], h * 0.5), Color(OURO_NOME, 0.45), 1.5)
	var p := PackedVector2Array([Vector2(x, h * 0.5), Vector2(x + 10, 0), Vector2(x + largura - 10, 0), Vector2(x + largura, h * 0.5), Vector2(x + largura - 10, h), Vector2(x + 10, h)])
	_grad(d, p, Color("f7cf73"), Color("c98a24"), 0, h)
	d.draw_polyline(_fecha(p), Color("ffe6a8"), 1.3, true)

## Atributo em 5 segmentos chanfrados dentro de um trilho escuro.
func _pinta_atributo(d: Control, cheios: int) -> void:
	var w := d.size.x
	var h := d.size.y
	var inc := 5.0
	var trilho := PackedVector2Array([Vector2(inc, 0), Vector2(w, 0), Vector2(w - inc, h), Vector2(0, h)])
	d.draw_colored_polygon(trilho, Color(0.03, 0.05, 0.08, 0.85))
	d.draw_polyline(_fecha(trilho), Color(0.55, 0.64, 0.74, 0.55), 1.2, true)
	var passo := (w - inc - 5.0) / 5.0
	for k in 5:
		var x := 2.5 + k * passo
		var y0 := 3.0
		var y1 := h - 3.0
		var i0 := inc * (h - y0) / h
		var i1 := inc * (h - y1) / h
		var q := PackedVector2Array([Vector2(x + i0, y0), Vector2(x + i0 + passo - 2.5, y0), Vector2(x + i1 + passo - 2.5, y1), Vector2(x + i1, y1)])
		if k < cheios:
			_grad(d, q, Color("f5b73b"), Color("d97706"), y0, y1)
			d.draw_line(q[0] + Vector2(1, 0.8), q[1] + Vector2(-1, 0.8), Color(1, 0.93, 0.7, 0.55), 1.2)
		else:
			d.draw_colored_polygon(q, Color("1f2937"))

## Ainda nao ha loja: toda skin com preco fica trancada.
func _presa(sk: Dictionary) -> bool:
	return int(sk.get("preco", 0)) > 0

## Cartoes de baixo: os carros, ou as skins do carro da vez com as setas dos lados.
func _fileira(W: float, x0: float, x1: float, y: float) -> void:
	var lista: Array = []
	var escolhido := vendo
	var arq: String = CARROS[vendo].arq
	if aba == "skins":
		if arq == "razor":
			Skins.preparar_flames()
		lista = Skins.do_carro(arq)
		for i in lista.size():
			if lista[i].id == _skin_mostrada():
				escolhido = i
	else:
		lista = CARROS
	var lado := 92.0 if aba == "skins" else 0.0 # lugar da seta
	var cabem := mini(lista.size(), int((x1 - x0 - lado * 2.0 + CARTAO_VAO) / (CARTAO.x + CARTAO_VAO)))
	var de := clampi(escolhido - cabem / 2, 0, lista.size() - cabem)
	var larg := cabem * (CARTAO.x + CARTAO_VAO) - CARTAO_VAO
	# no meio da plataforma, ate onde o botao da direita deixa
	var x := clampf(W * 0.5 - larg * 0.5, x0 + lado, x1 - lado - larg)
	for k in cabem:
		var i := de + k
		var r := Rect2(Vector2(x + k * (CARTAO.x + CARTAO_VAO), y), CARTAO)
		if aba == "skins":
			_cartao(r, lista[i].nome, lista[i].icone, i == escolhido, _presa(lista[i]), ver_skin.bind(lista[i].id), "skin_" + str(lista[i].id))
		else:
			_cartao(r, lista[i].nome, lista[i].arq, i == escolhido, false, ver_carro.bind(i), "carro_%d" % i)
	if aba != "skins" or lista.size() < 2:
		return
	for s in [-1, 1]:
		var g := _grupo(Rect2(x - lado if s < 0 else x + larg + lado - 84.0, y + CARTAO.y * 0.5 - 42.0, 84, 84))
		_peca(g, "g_seta_e" if s < 0 else "g_seta_d", Vector2(25.5, 16))
		var vai: int = escolhido + s
		if vai < 0 or vai >= lista.size():
			g.modulate.a = 0.3
		else:
			_acao(g, ver_skin.bind(lista[vai].id), "seta_e" if s < 0 else "seta_d")

const CINZENTO := preload("res://menu/garagem/cinzento.gdshader")

func _cartao(r: Rect2, nome: String, icone: String, sel: bool, preso: bool, acao: Callable, alvo: String) -> void:
	if sel:
		r.position.y -= 6.0
	var g := _grupo(r)
	_peca(g, "g_card_on" if sel else "g_card")
	var foto := _foto(g, _icone(icone), Rect2(10, 6, r.size.x - 20, r.size.y - 40))
	if preso:
		var mt := ShaderMaterial.new()
		mt.shader = CINZENTO
		foto.material = mt
		var cad := _peca(g, "cadeado", Vector2(r.size.x * 0.5 - 18, 24) + Vector2.ONE * PECA_FOLGA * 2.0)
		cad.position = Vector2(r.size.x * 0.5 - 18.0 - PECA_FOLGA * 3.0, 24.0 - PECA_FOLGA * 3.0)
		cad.size *= 3.0
	var tam := 19
	while tam > 14 and _largura(nome, tam) > r.size.x - 16.0:
		tam -= 1
	_rotulo(g, nome, Rect2(4, r.size.y - 34, r.size.x - 8, 26), tam, CINZA_TXT if preso else BRANCO_TXT, HORIZONTAL_ALIGNMENT_CENTER)
	_acao(g, acao, alvo)

## Botao principal: EQUIPADO (grafite, parado), EQUIPAR (verde) ou COMPRAR (dourado, com o preco).
func _cta(g: Control, estado: String, preco := 0) -> void:
	g.name = "CTA_" + estado
	_peca(g, "g_" + estado)
	var y := 8.0
	if estado == "equipado":
		_rotulo(g, "EQUIPADO", Rect2(26, y, 200, 80), 40, Color("dfe5ec"), HORIZONTAL_ALIGNMENT_CENTER)
		_peca(g, "g_certo", Vector2(232, 33))
	elif estado == "equipar":
		_rotulo(g, "EQUIPAR", Rect2(20, y, 260, 80), 44, Color("f3fff2"), HORIZONTAL_ALIGNMENT_CENTER)
		_acao(g, equipar, "equipar")
	else:
		_rotulo(g, "COMPRAR", Rect2(20, 10, 260, 46), 36, Color("fffaf0"), HORIZONTAL_ALIGNMENT_CENTER)
		var lp := _largura(str(preco), 24)
		_foto(g, _icone("moeda"), Rect2(150.0 - (lp + 34.0) * 0.5, 54, 28, 28))
		_rotulo(g, str(preco), Rect2(150.0 - (lp + 34.0) * 0.5 + 34.0, 52, lp + 4.0, 32), 24, Color("fffaf0"))
		_acao(g, em_breve.bind("Compra"), "comprar")

## True se o ponto esta sobre um botao real da UI (nao bloqueia em paineis decorativos).
func _sobre_botao(pos: Vector2) -> bool:
	if _ui == null:
		return false
	for filho in _ui.get_children():
		if filho is BaseButton and filho.visible and (filho as Control).get_global_rect().has_point(pos):
			return true
	return false

func _notification(n: int) -> void:
	if n == NOTIFICATION_APPLICATION_RESUMED and diario != null:
		diario.atualizar() # voltou ao app: pode ter virado o dia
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
			_garagem.girar(delta_p.x)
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
			_garagem.dar_zoom(-0.6)
		elif evento.pressed and evento.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_garagem.dar_zoom(0.6)
	elif evento is InputEventMouseMotion:
		if evento.device == InputEvent.DEVICE_ID_EMULATION and _toques.size() > 0:
			return
		if _arrastando or (evento.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
			if not _arrastando and not _sobre_botao(evento.position):
				_arrastando = true
				_garagem.definir_interagindo(true)
			if _arrastando:
				_garagem.girar(evento.relative.x)
