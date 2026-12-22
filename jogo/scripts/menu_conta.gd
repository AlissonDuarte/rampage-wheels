## Tela de conta, por cima do menu: entrar / criar conta / jogar sem conta, ou (ja logado) sair da conta.
extends Control

const LoginSenha := preload("res://scripts/login_senha.gd")

var menu: Control
var online: Node
var primeira := false # abriu sozinha: so sai entrando ou escolhendo jogar sem conta
var motivo := "" # por que abriu (sessao expirada, recurso que pede conta)
var login: Control
var alvos := {} # nome -> Button

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var veu := ColorRect.new()
	veu.color = Color(0.04, 0.025, 0.02, 0.9)
	veu.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(veu)
	var caixa := Control.new()
	caixa.mouse_filter = Control.MOUSE_FILTER_IGNORE
	caixa.position = Vector2(floorf((menu.size.x - 620.0) * 0.5), floorf(maxf(menu.size.y - 720.0, 0.0) * 0.5))
	add_child(caixa)
	var logado: bool = online.logado()
	_titulo(caixa, "SUA CONTA" if logado else "ENTRE NA SUA CONTA", motivo)
	if logado:
		menu._rotulo(caixa, "Conectado como", Rect2(0, 180, 620, 30), 22, menu.CINZA_TXT, HORIZONTAL_ALIGNMENT_CENTER)
		menu._rotulo(caixa, online.apelido if online.apelido != "" else "Piloto", Rect2(0, 214, 620, 50), 40, menu.DOURADO, HORIZONTAL_ALIGNMENT_CENTER)
		_botao(caixa, "sair", Rect2(120, 320, 380, 92), "cinza", "SAIR DA CONTA", 32, sair)
	else:
		login = LoginSenha.new()
		login.menu = menu
		login.online = online
		login.position = Vector2(0, 90)
		caixa.add_child(login)
		login.entrou.connect(menu.conta_entrou)
		_botao(caixa, "sem_conta", Rect2(120, 546, 380, 84), "vidro", "JOGAR SEM CONTA" if primeira else "CONTINUAR SEM CONTA", 26, sem_conta)
		menu._rotulo(caixa, "Sem conta: só partida local contra bots.", Rect2(0, 640, 620, 26), 19, menu.BRANCO_TXT, HORIZONTAL_ALIGNMENT_CENTER)
		menu._rotulo(caixa, "Sem online, moedas, XP, troféus, missões, bônus diário nem estatísticas.", Rect2(-60, 668, 740, 26), 18, menu.CINZA_TXT, HORIZONTAL_ALIGNMENT_CENTER, menu.FONTE_MEDIA)
	if not primeira:
		_botao(self, "fechar", Rect2(menu.size.x - menu._margem() - 84.0, 14, 84, 84), "vidro", "X", 30, menu.fechar_conta)

func _titulo(caixa: Control, titulo: String, sub: String) -> void:
	menu._rotulo(caixa, titulo, Rect2(0, 14, 620, 44), 36, menu.DOURADO, HORIZONTAL_ALIGNMENT_CENTER, menu.FONTE_TITULO)
	menu._rotulo(caixa, sub, Rect2(-60, 58, 740, 26), 19, menu.CINZA_TXT, HORIZONTAL_ALIGNMENT_CENTER, menu.FONTE_MEDIA)

func _botao(pai: Control, nome: String, r: Rect2, estilo: String, texto: String, tam: int, acao: Callable) -> void:
	menu._chapa(pai, r, estilo, 14.0)
	menu._rotulo(pai, texto, r, tam, menu.BRANCO_TXT, HORIZONTAL_ALIGNMENT_CENTER)
	var b := Button.new()
	b.position = r.position
	b.size = r.size
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	for estado in ["normal", "hover", "pressed", "disabled", "focus"]:
		b.add_theme_stylebox_override(estado, StyleBoxEmpty.new())
	b.pressed.connect(acao)
	pai.add_child(b)
	alvos[nome] = b

func sem_conta() -> void:
	online.jogar_sem_conta()
	menu.fechar_conta()

func sair() -> void:
	await online.sair()
	menu.conta_saiu()
