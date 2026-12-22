## Bloco de usuario e senha (entrar ou criar conta). Isolado de proposito: quando vier o login do Google e da Apple,
## troca-se so este arquivo; a tela (menu_conta.gd) escuta o sinal "entrou".
extends Control

signal entrou

const TAM := Vector2(620, 410)

var menu: Control # para desenhar com as pecas do menu
var online: Node
var criar := false
var ocupado := false
var usuario := LineEdit.new()
var senha := LineEdit.new()
var erro := Label.new()
var alvos := {} # nome -> Button
var _pinturas: Array = []

func _ready() -> void:
	size = TAM
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for i in 2:
		var b := _botao(Rect2(i * 314, 0, 306, 84), "vidro", ["ENTRAR", "CRIAR CONTA"][i], 28, mudar.bind(i == 1))
		alvos[["aba_entrar", "aba_criar"][i]] = b
	_campo(usuario, 94, "usuário")
	usuario.max_length = 20
	usuario.text_submitted.connect(func(_t): senha.grab_focus())
	_campo(senha, 174, "senha")
	senha.secret = true
	senha.max_length = 72
	senha.text_submitted.connect(func(_t): enviar())
	menu._rotulo(self, "Usuário: 3 a 20 letras, números ou _   ·   Senha: 8 caracteres ou mais", Rect2(0, 250, TAM.x, 24), 16, menu.CINZA_TXT, HORIZONTAL_ALIGNMENT_CENTER, menu.FONTE_MEDIA)
	erro = menu._rotulo(self, "", Rect2(0, 276, TAM.x, 28), 19, Color("ff9a8a"), HORIZONTAL_ALIGNMENT_CENTER)
	erro.clip_text = true
	alvos["enviar"] = _botao(Rect2(120, 312, 380, 92), "verde", "ENTRAR", 36, enviar)
	mudar(false)

func _campo(c: LineEdit, y: float, dica: String) -> void:
	c.position = Vector2(60, y)
	c.size = Vector2(500, 70)
	c.placeholder_text = dica
	c.context_menu_enabled = false
	c.add_theme_font_override("font", menu.FONTE_FORTE)
	c.add_theme_font_size_override("font_size", 28)
	for estado in ["normal", "focus"]:
		var s := StyleBoxFlat.new()
		s.bg_color = Color(0.04, 0.05, 0.07, 0.95)
		s.set_border_width_all(2)
		s.border_color = menu.DOURADO if estado == "focus" else Color("8c8075")
		s.set_corner_radius_all(6)
		s.content_margin_left = 20
		s.content_margin_right = 20
		c.add_theme_stylebox_override(estado, s)
	add_child(c)

## Botao com a chapa do menu; o Button por cima e o alvo de toque.
func _botao(r: Rect2, estilo: String, texto: String, tam: int, acao: Callable) -> Button:
	var chapa: Control = menu._chapa(self, r, estilo, 14.0)
	var rotulo: Label = menu._rotulo(self, texto, r, tam, menu.BRANCO_TXT, HORIZONTAL_ALIGNMENT_CENTER)
	var b := Button.new()
	b.position = r.position
	b.size = r.size
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	for estado in ["normal", "hover", "pressed", "disabled", "focus"]:
		b.add_theme_stylebox_override(estado, StyleBoxEmpty.new())
	b.pressed.connect(acao)
	b.set_meta("chapa", chapa)
	b.set_meta("rotulo", rotulo)
	add_child(b)
	return b

func mudar(para_criar: bool) -> void:
	if ocupado:
		return
	criar = para_criar
	erro.text = ""
	for nome in ["aba_entrar", "aba_criar"]:
		var ativa: bool = (nome == "aba_criar") == criar
		alvos[nome].get_meta("chapa").modulate = Color(1.5, 1.25, 0.8) if ativa else Color.WHITE
		alvos[nome].get_meta("rotulo").add_theme_color_override("font_color", menu.DOURADO if ativa else menu.CINZA_TXT)
	alvos.enviar.get_meta("rotulo").text = "CRIAR CONTA" if criar else "ENTRAR"

static func problema(nome: String, chave: String) -> String:
	if not RegEx.create_from_string("^[A-Za-z0-9_]{3,20}$").search(nome):
		return "Usuário: 3 a 20 letras, números ou _ (sem espaços nem acentos)."
	var n := chave.to_utf8_buffer().size()
	if n < 8 or n > 72:
		return "A senha precisa ter de 8 a 72 caracteres."
	return ""

func enviar() -> void:
	if ocupado:
		return
	var nome := usuario.text.strip_edges()
	erro.text = problema(nome, senha.text)
	if erro.text != "":
		return
	ocupado = true
	alvos.enviar.get_meta("rotulo").text = "AGUARDE…"
	var falha: String = await online.autenticar(criar, nome, senha.text)
	ocupado = false
	alvos.enviar.get_meta("rotulo").text = "CRIAR CONTA" if criar else "ENTRAR"
	erro.text = falha
	if falha == "":
		senha.text = ""
		entrou.emit()
