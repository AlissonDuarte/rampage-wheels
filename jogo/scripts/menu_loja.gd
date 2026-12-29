## Tela da LOJA (so layout): DESTAQUES, SKINS, PACOTES e PASSE. O conteudo e de exemplo (loja_exemplo.gd).
## COMPRAR e PAGAR so avisam "em breve": nada e cobrado, debitado ou liberado aqui.
## Cada secao e montada uma vez e depois so aparece e some; trocar de secao ou abrir um item nao refaz a tela.
extends Control

const Exemplo := preload("res://scripts/loja_exemplo.gd")
const MenuDiario := preload("res://scripts/menu_diario.gd")
const Skins := preload("res://scripts/skins.gd")

const SECOES := [["destaques", "DESTAQUES"], ["skins", "SKINS"], ["pacotes", "PACOTES"], ["passe", "PASSE"]]
# nome e cor de cada raridade
const RARIDADES := {
	"comum": ["COMUM", Color("a3afbb")],
	"rara": ["RARA", Color("5fa9f2")],
	"epica": ["ÉPICA", Color("ab78f3")],
	"lendaria": ["LENDÁRIA", Color("e6ae50")],
}
# cartao da skin: cor de cima, cor de baixo e contorno
const TONS := {
	"comum": [Color("515f6d"), Color("192029"), Color("8393a3")],
	"rara": [Color("245482"), Color("111b28"), Color("4c93d8")],
	"epica": [Color("55397d"), Color("151325"), Color("9468cf")],
	"lendaria": [Color("755322"), Color("17181a"), Color("c0913f")],
}
const PLACA := preload("res://menu/loja/placa.gdshader")
const BRANCO := Color("f4f6f8")
const CINZA := Color("a7b0ba")
const VERDE := Color("6fdc93")
const PRAZO := Color("b9b8b4")
const FIO := Color("3f4d5b") # contorno das placas
const OURO := Color("d9a951")
const OURO_VIVO := Color("e9b95c")
# medidas da referencia do usuario (1344 x 756) na tela de 1280 x 720
const VAO := 20.0
const TOPO := 93.0 # abaixo do toque de 84 px do voltar
const BARRA := 57.0

var menu: Control
var secao := "destaques"
var item := {} # item aberto no detalhe ({} = nenhum)
var aba_l := 99.0
var mais := 0 # letra pequena cresce no celular, onde sobra largura
var area: Rect2 # onde ficam as secoes
var _secoes := {} # nome -> Control
var _abas := {} # nome -> [placa, rotulo, barrinha, icone]
var _botoes := {} # onde -> {nome: Button}; onde = "abas", uma secao ou "detalhe"
var _barra := {} # alvos da barra de cima
var _prazos: Array = [] # [Label, prazo, texto antes]
var _detalhe: Control

func montar(m: Control) -> void:
	menu = m
	name = "Loja"
	size = menu.size
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	menu._ui.add_child(self)
	menu.alvos.clear()
	var W := size.x
	var margem := maxf(menu._margem(), 61.0)
	if margem > 61.0:
		aba_l = 118.0
		mais = 3
	var capa: TextureRect = menu._foto(self, load("res://menu/perfil/capa.jpg"), Rect2(Vector2.ZERO, size))
	capa.name = "CapaLoja"
	capa.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	area = Rect2(margem + aba_l + VAO + 7.0, TOPO, W - 2.0 * margem - aba_l - VAO - 7.0, size.y - maxf(menu._baixo(), 34.0) - TOPO)
	menu._desenho(self, Rect2(Vector2.ZERO, size), _pinta_fundo.bind(margem - 40.0))
	_fazer_abas(margem)
	_fazer_barra(margem)
	_barra = menu.alvos.duplicate()
	var relogio := Timer.new()
	relogio.wait_time = 1.0
	relogio.autostart = true
	relogio.timeout.connect(_contar)
	add_child(relogio)
	secao = menu.secao_loja
	_mostrar_secao(false)

## Noite sobre o deserto e a moldura fina, com cantos em colchete, em volta do conteudo.
func _pinta_fundo(d: Control, x: float) -> void:
	var t := d.size
	d.draw_rect(Rect2(Vector2.ZERO, t), Color(0.035, 0.035, 0.05, 0.60))
	var some := Color(0.03, 0.03, 0.045, 0.0)
	var cheio := Color(0.03, 0.03, 0.045, 0.55)
	for lado in [[0.0, 260.0], [t.x, t.x - 260.0]]: # bordas mais escuras
		d.draw_polygon(PackedVector2Array([Vector2(lado[0], 0), Vector2(lado[1], 0), Vector2(lado[1], t.y), Vector2(lado[0], t.y)]), PackedColorArray([cheio, some, some, cheio]))
	d.draw_polygon(PackedVector2Array([Vector2(0, t.y - 200), Vector2(t.x, t.y - 200), t, Vector2(0, t.y)]), PackedColorArray([some, some, cheio, cheio]))
	var r := Rect2(x, TOPO - 15.0, t.x - 2.0 * x, area.end.y + 13.0 - TOPO + 15.0)
	var fio := Color(0.62, 0.70, 0.78, 0.30)
	var forte := Color(0.70, 0.78, 0.86, 0.5)
	d.draw_line(r.position, Vector2(r.position.x, r.end.y), fio, 1.0)
	d.draw_line(Vector2(r.end.x, r.position.y), r.end, fio, 1.0)
	for y in [r.position.y, r.end.y]:
		d.draw_line(Vector2(r.position.x, y), Vector2(r.position.x + 275, y), fio, 1.0)
		d.draw_line(Vector2(r.end.x - 275, y), Vector2(r.end.x, y), fio, 1.0)
		d.draw_circle(Vector2(r.position.x + 275, y), 1.8, fio)
		d.draw_circle(Vector2(r.end.x - 275, y), 1.8, fio)
	for sx in [1.0, -1.0]:
		var cx := r.position.x if sx > 0 else r.end.x
		d.draw_circle(Vector2(cx, r.get_center().y), 2.0, fio)
		for sy in [1.0, -1.0]:
			var q := Vector2(cx, r.position.y if sy > 0 else r.end.y)
			d.draw_polyline(PackedVector2Array([q + Vector2(0, 15 * sy), q, q + Vector2(15 * sx, 0)]), forte, 2.0)
			q += Vector2(7 * sx, 7 * sy)
			d.draw_polyline(PackedVector2Array([q + Vector2(0, 56 * sy), q, q + Vector2(26 * sx, 0)]), fio, 1.0)

## Faixa fina de cima: voltar, LOJA, moedas, gemas e casa.
func _fazer_barra(m: float) -> void:
	var W := size.x
	menu._desenho(menu._ui, Rect2(0, 0, W, BARRA), func(d: Control):
		menu._grad(d, PackedVector2Array([Vector2.ZERO, Vector2(W, 0), Vector2(W, BARRA), Vector2(0, BARRA)]), Color("0b131b"), Color("131d27"), 0, BARRA)
		d.draw_rect(Rect2(0, BARRA - 1.5, W, 1.5), Color("33414e"))
		var x: float = m + 69.0 + menu._largura("LOJA", 30) + 14.0
		d.draw_line(Vector2(x, 12), Vector2(x, 46), Color(FIO, 0.8), 1.0)
		d.draw_circle(Vector2(x, 29), 2.2, Color("6d7b89")))
	var vg: Control = menu._grupo(Rect2(m, 10, 50, 38))
	_placa(vg, "grafite", Rect2(Vector2.ZERO, vg.size))
	menu._foto(vg, _peca("seta"), Rect2(10, 4, 30, 30))
	menu._acao(vg, menu.abrir.bind(menu.volta_loja), "voltar")
	menu._rotulo(menu._ui, "LOJA", Rect2(m + 69, 9, 120, 40), 30, BRANCO)
	var cg: Control = menu._grupo(Rect2(W - m - 50, 10, 50, 38))
	_placa(cg, "grafite", Rect2(Vector2.ZERO, cg.size))
	menu._foto(cg, _peca("casa"), Rect2(10, 4, 30, 30))
	menu._acao(cg, menu.abrir.bind("inicio"), "casa")
	if menu._online.logado():
		var mg: Control = menu._grupo(Rect2(W - m - 50 - 235, 13, 217, 32))
		mg.name = "PilulasTopo"
		_pilulas(mg)
		menu._acao(mg, menu.abrir_pacotes, "moedas")

func _pilulas(g: Control) -> void:
	var saldos_: Dictionary = menu.diario.saldos
	for p in [["coins", 0.0, 98.0, 60.0], ["gems", 113.0, 104.0, 40.0]]:
		_placa(g, "grafite", Rect2(p[1], 0, p[2], 32), 8.0)
		MenuDiario.icone(menu, g, p[0], Rect2(p[1] + 9.0, 5, 22, 22))
		var v := int(saldos_.get(p[0], 0))
		var l: Label = menu._rotulo(g, "—" if not saldos_.has(p[0]) else (milhar(v) if v < 100000 else MenuDiario.curto(v)), Rect2(p[1] + 33.0, 3, p[3], 26), 18, BRANCO, HORIZONTAL_ALIGNMENT_CENTER)
		l.name = "Saldo_" + str(p[0])
	menu._desenho(g, Rect2(189, 5, 22, 22), func(d: Control): # mais
		d.draw_colored_polygon(menu._poli(Rect2(Vector2.ZERO, d.size), 4), Color("2f9e55"))
		d.draw_polyline(menu._fecha(menu._poli(Rect2(Vector2.ZERO, d.size), 4)), Color("6fdc93"), 1.0, true)
		d.draw_rect(Rect2(5, 9.5, 12, 3), Color.WHITE)
		d.draw_rect(Rect2(9.5, 5, 3, 12), Color.WHITE))

# ---------------------------------------------------------------- navegacao
func mudar(nova: String) -> void:
	fechar()
	if nova == secao:
		return
	secao = nova
	menu.secao_loja = nova
	_mostrar_secao(true)

func _mostrar_secao(anima: bool) -> void:
	if not _secoes.has(secao):
		var c := Control.new()
		c.name = "Secao_" + secao
		c.position = area.position
		c.size = area.size
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(c)
		_secoes[secao] = c
		_botoes[secao] = {}
		match secao:
			"destaques": _destaques(c)
			"skins": _skins(c)
			"pacotes": _pacotes(c)
			"passe": _passe(c)
	for s in _secoes:
		_secoes[s].visible = s == secao
	for a in _abas:
		_acender_aba(a, a == secao)
	var atual: Control = _secoes[secao]
	if anima:
		atual.modulate.a = 0.0
		atual.position.y = area.position.y + 14.0
		var t := atual.create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		t.tween_property(atual, "modulate:a", 1.0, 0.16)
		t.tween_property(atual, "position:y", area.position.y, 0.16)
		t.chain().tween_callback(publicar)
	_contar()
	publicar()
	publicar.call_deferred() # a lista com rolagem so se arruma no fim do quadro

## Botoes que respondem agora, para os testes: so os do detalhe quando ele esta aberto; na lista, so a parte a vista.
func publicar() -> void:
	menu.alvos.clear()
	var quais: Dictionary = _botoes.detalhe if _detalhe else {}
	if not _detalhe:
		menu.alvos.merge(_barra)
		quais.merge(_botoes.abas)
		quais.merge(_botoes[secao])
	for nome in quais:
		var b: Button = quais[nome]
		var r := b.get_global_rect()
		var rolo := b.get_parent().get_parent() as ScrollContainer
		if rolo:
			r = r.intersection(rolo.get_global_rect())
			if r.size.y < menu.TOQUE_MIN:
				continue
		menu.alvos[nome] = r

## Chegaram os saldos: so as pilulas da barra mudam.
func saldos() -> void:
	var g: Control = menu._ui.find_child("PilulasTopo", true, false)
	if g == null:
		return
	for f in g.get_children():
		g.remove_child(f)
		f.queue_free()
	_pilulas(g)

func _fazer_abas(x: float) -> void:
	_botoes["abas"] = {}
	for i in SECOES.size():
		var id: String = SECOES[i][0]
		var g := _grupo(self, Rect2(x, TOPO + i * 102.0, aba_l, 92))
		var placa := _chapa(g, Rect2(Vector2.ZERO, g.size), {"cortes": Vector4(10, 0, 10, 0)})
		var faixa := ColorRect.new() # barrinha dourada da aba ativa
		faixa.color = Color("f0b64a")
		faixa.position = Vector2(0, 10)
		faixa.size = Vector2(4, 82)
		faixa.mouse_filter = Control.MOUSE_FILTER_IGNORE
		g.add_child(faixa)
		var ic: TextureRect = null
		if id == "pacotes": # a gema e sempre azul, como na referencia
			MenuDiario.icone(menu, g, "gems", Rect2((aba_l - 47.0) * 0.5, 13, 47, 47))
		else:
			ic = menu._foto(g, _peca("aba_" + id), Rect2((aba_l - 64.0) * 0.5, 8, 64, 56))
		var l: Label = menu._rotulo(g, SECOES[i][1], Rect2(2, 62, aba_l - 4, 24), 16 + mais, BRANCO, HORIZONTAL_ALIGNMENT_CENTER)
		_abas[id] = [placa, l, faixa, ic]
		_tocar(self, g, mudar.bind(id), "abas", "secao_" + id)

func _acender_aba(id: String, on: bool) -> void:
	var a: Array = _abas[id]
	var m: ShaderMaterial = a[0].material
	m.set_shader_parameter("cima", Color("3a3a3c") if on else Color("1b232d"))
	m.set_shader_parameter("baixo", Color("2b2a2a") if on else Color("151b24"))
	m.set_shader_parameter("luz", Color(0.78, 0.53, 0.18, 0.55) if on else Color(0, 0, 0, 0))
	m.set_shader_parameter("luz_o", Vector2(0, 60))
	m.set_shader_parameter("luz_r", Vector2(125, 105))
	m.set_shader_parameter("fio", Color("a98243") if on else FIO)
	m.set_shader_parameter("brilho", Color(0.95, 0.65, 0.2, 0.22) if on else Color(0, 0, 0, 0))
	a[1].add_theme_color_override("font_color", BRANCO if on else Color("8d98a5"))
	a[2].visible = on
	if a[3]:
		a[3].texture = _peca("aba_" + id + ("_on" if on else ""))

# ---------------------------------------------------------------- secoes
func _destaques(c: Control) -> void:
	var dir := roundf(c.size.x * 0.429)
	var esq := c.size.x - dir - VAO
	_oferta_do_dia(c, Rect2(0, 0, esq, c.size.y), Exemplo.skin(Exemplo.OFERTA_DO_DIA))
	var n: int = Exemplo.OFERTAS.size()
	var alto := (c.size.y - VAO * (n - 1)) / n
	for i in n:
		_oferta(c, Rect2(esq + VAO, i * (alto + VAO), dir, alto), Exemplo.skin(Exemplo.OFERTAS[i]))

func _oferta_do_dia(c: Control, r: Rect2, it: Dictionary) -> void:
	var g := _grupo(c, r)
	var t := r.size
	_chapa(g, Rect2(Vector2.ZERO, t), {"cortes": Vector4(16, 0, 16, 0), "cima": Color("49381f"), "baixo": Color("131921"), "luz": Color(0.62, 0.46, 0.17, 0.62), "luz_o": Vector2(t.x * 0.5, t.y * 0.40),
		"luz_r": Vector2(t.x * 0.62, t.y * 0.60), "raios": 0.21, "fio": Color("b0853f"), "canto": OURO_VIVO, "canto_l": 5.0, "trama": 0.05})
	var larg := minf(t.x * 1.27, 800.0)
	_carro(g, it, larg, Vector2(t.x * 0.485, t.y * 0.672))
	_faixa_titulo(g, "OFERTA DO DIA", Vector2(17, 17), 21)
	_prazo(g, it, Rect2(18, 52, 260, 26), 17)
	_selo(g, it, Vector2(t.x - 17, 17), 27)
	_raridade(g, it, Vector2(18, t.y - 128), 20)
	_nome(g, _sk(it).nome, Rect2(17, t.y - 107, t.x - 34, 54), 43).name = "NomeOferta"
	menu._rotulo(g, _nome_carro(it), Rect2(18, t.y - 57, 150, 30), 21, CINZA, HORIZONTAL_ALIGNMENT_LEFT, menu.FONTE_MEDIA)
	var b := Rect2(t.x - 199, t.y - 61, 182, 44)
	_placa(g, "ouro", b)
	_preco(g, it, b.get_center(), 24, false)
	if it.has("de"):
		_riscado(g, it, Vector2(b.position.x - 16.0, b.get_center().y), 21)
	_tocar(c, g, abrir_item.bind(it), "destaques", "oferta_dia")

## Oferta deitada: carro a esquerda, nome, prazo e preco a direita.
func _oferta(c: Control, r: Rect2, it: Dictionary) -> void:
	var g := _grupo(c, r)
	var t := r.size
	var cor := _cor(it)
	var x := roundf(t.x * 0.493)
	var l := t.x - x - 17.0
	_chapa(g, Rect2(Vector2.ZERO, t), {"cortes": Vector4(14, 0, 14, 0), "luz": Color(cor.darkened(0.32), 0.80), "luz_o": Vector2(x * 0.46, t.y * 0.48), "luz_r": Vector2(x * 0.98, t.y * 0.92),
		"fio": FIO, "canto": cor, "canto_l": 4.0, "quais": Vector4(1, 0, 0, 0), "trama": 0.045})
	menu._foto(g, menu._icone(_sk(it).icone), Rect2(12, 12, x - 22, t.y - 24))
	_raridade(g, it, Vector2(x, 25), 19)
	_nome(g, _sk(it).nome, Rect2(x, 47, l, 38), 27)
	_prazo(g, it, Rect2(x, 81, l, 26), 17)
	_selo(g, it, Vector2(t.x - 15, 17), 18)
	var b := Rect2(x, t.y - 58, l, 41)
	_placa(g, "grafite", b)
	_preco(g, it, b.get_center(), 23, it.has("de"))
	_tocar(c, g, abrir_item.bind(it), "destaques", "oferta_" + str(it.skin))

func _skins(c: Control) -> void:
	var cols := 4
	var larg := (c.size.x - VAO * (cols - 1)) / cols
	var alto := (c.size.y - VAO) * 0.5 # duas linhas inteiras; com mais skins a lista rola
	var linhas := ceili(Exemplo.SKINS.size() / float(cols))
	var rolo := ScrollContainer.new()
	rolo.name = "RoloSkins"
	rolo.size = c.size
	rolo.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	rolo.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	rolo.scroll_deadzone = 8
	c.add_child(rolo)
	var dentro := Control.new()
	dentro.custom_minimum_size = Vector2(c.size.x, linhas * (alto + VAO) - VAO)
	dentro.mouse_filter = Control.MOUSE_FILTER_PASS
	rolo.add_child(dentro)
	for i in Exemplo.SKINS.size():
		_cartao_skin(dentro, Rect2((i % cols) * (larg + VAO), (i / cols) * (alto + VAO), larg, alto), Exemplo.SKINS[i])
	# barrinha: mostra que ha mais embaixo
	var barra := rolo.get_v_scroll_bar()
	var trilho: Control = menu._desenho(c, Rect2(c.size.x + 9, 4, 4, c.size.y - 8), func(d: Control):
		if dentro.custom_minimum_size.y <= rolo.size.y + 1.0:
			return
		var parte := rolo.size.y / dentro.custom_minimum_size.y
		d.draw_rect(Rect2(Vector2.ZERO, d.size), Color(0.03, 0.05, 0.08, 0.6))
		d.draw_rect(Rect2(0, d.size.y * (rolo.scroll_vertical / dentro.custom_minimum_size.y), d.size.x, d.size.y * parte), Color(OURO_VIVO, 0.85)))
	trilho.name = "Rolagem"
	barra.value_changed.connect(func(_v: float):
		menu.rolo_loja = rolo.scroll_vertical
		trilho.queue_redraw()
		publicar())
	if menu.rolo_loja > 0:
		(func(): rolo.scroll_vertical = menu.rolo_loja).call_deferred()

func _cartao_skin(c: Control, r: Rect2, it: Dictionary) -> void:
	var g := _grupo(c, r)
	var t := r.size
	var tons: Array = TONS[it.raridade]
	_chapa(g, Rect2(Vector2.ZERO, t), {"folga": 0.0, "cortes": Vector4(14, 0, 14, 0), "cima": tons[0], "baixo": tons[1], "luz": Color(tons[0].lightened(0.12), 0.75), "luz_o": Vector2(t.x * 0.5, t.y * 0.34),
		"luz_r": Vector2(t.x * 0.66, t.y * 0.52), "fio": tons[2], "canto": tons[2].lightened(0.2), "canto_l": 3.0})
	menu._foto(g, menu._icone(_sk(it).icone), Rect2(14, 28, t.x - 28, t.y - 126))
	_raridade(g, it, Vector2(12, 10), 18)
	_selo(g, it, Vector2(t.x - 8, 9), 19)
	_nome(g, _sk(it).nome, Rect2(10, t.y - 104, t.x - 20, 34), 25, HORIZONTAL_ALIGNMENT_CENTER)
	menu._rotulo(g, _nome_carro(it), Rect2(10, t.y - 77, t.x - 20, 24), 17 + mais, CINZA, HORIZONTAL_ALIGNMENT_CENTER, menu.FONTE_MEDIA)
	var b := Rect2(11, t.y - 48, t.x - 22, 37)
	_placa(g, "grafite", b)
	_preco(g, it, b.get_center(), 21, it.has("de"))
	_tocar(c, g, abrir_item.bind(it), "skins", "item_" + str(it.skin), true)

func _pacotes(c: Control) -> void:
	var faixa := 152.0
	_primeira_compra(c, Rect2(0, 0, c.size.x, faixa), Exemplo.PRIMEIRA_COMPRA)
	# seis pacotes em duas linhas; a coluna da direita e maior, com os dois de moldura dourada
	var vao := 14.0
	var topo := faixa + vao
	var alto := (c.size.y - topo - vao) * 0.5
	var larg := roundf((c.size.x - 2.0 * vao) / 3.24)
	for i in Exemplo.PACOTES.size():
		var col := i % 3
		var l := larg if col < 2 else c.size.x - 2.0 * (larg + vao)
		_pacote(c, Rect2(col * (larg + vao), topo + (i / 3) * (alto + vao), l, alto), Exemplo.PACOTES[i], "pacote_%d" % i)

## Faixa larga de cima: gemas em dobro na primeira compra.
func _primeira_compra(c: Control, r: Rect2, it: Dictionary) -> void:
	var g := _grupo(c, r)
	var t := r.size
	var meio := t.x * 0.60
	_chapa(g, Rect2(Vector2.ZERO, t), {"cortes": Vector4(16, 16, 16, 16), "cima": Color("2b2a26"), "baixo": Color("141b24"), "luz": Color(0.14, 0.44, 0.66, 0.95), "luz_o": Vector2(meio, t.y * 0.55), "luz_r": Vector2(320, 190),
		"raios": 0.24, "fio": Color("b0853f"), "canto": OURO_VIVO, "canto_l": 40.0, "quais": Vector4.ONE, "fio_dentro": 6.0, "trama": 0.05})
	_arte_gemas(g, it, Rect2(meio - 172, 5, 344, t.y - 10))
	_faixa_titulo(g, "PRIMEIRA COMPRA", Vector2(20, 16), 19)
	_nome(g, "DOBRO DE GEMAS", Rect2(20, 48, meio - 195, 48), 40)
	menu._rotulo(g, "Vale uma vez por conta", Rect2(21, 91, 300, 24), 17 + mais, CINZA, HORIZONTAL_ALIGNMENT_LEFT, menu.FONTE_MEDIA)
	_prazo(g, it, Rect2(21, 115, 300, 24), 17)
	var l := 212.0
	var x := t.x - l - 22.0
	var q := "%s GEMAS" % milhar(it.gemas + it.bonus)
	menu._rotulo(g, milhar(it.gemas), Rect2(x, 16, l, 26), 19 + mais, CINZA, HORIZONTAL_ALIGNMENT_CENTER, menu.FONTE_MEDIA).name = "Antes"
	var la: float = menu._largura(milhar(it.gemas), 19 + mais) + 8.0
	menu._desenho(g, Rect2(x + (l - la) * 0.5, 29, la, 2), func(d: Control): d.draw_rect(Rect2(Vector2.ZERO, d.size), CINZA))
	_nome(g, q, Rect2(x, 40, l, 42), 32, HORIZONTAL_ALIGNMENT_CENTER)
	var b := Rect2(x, t.y - 62, l, 44)
	_placa(g, "ouro", b)
	_preco(g, it, b.get_center(), 26, false)
	_selo(g, it, Vector2(minf(meio + 206, x + 4), 18), 34)
	_tocar(c, g, abrir_item.bind(it), "pacotes", "pacote_oferta")

## Pacote: arte a esquerda; quantidade, bonus e preco a direita. Com selo, moldura dourada.
func _pacote(c: Control, r: Rect2, it: Dictionary, nome: String) -> void:
	var g := _grupo(c, r)
	var t := r.size
	var ouro := it.has("selo")
	var arte := Rect2(8, 10, t.x * 0.53 - 8, t.y - 20)
	var o := {"cortes": Vector4(14, 0, 14, 0), "luz": Color(0.12, 0.42, 0.66, 0.95), "luz_o": arte.get_center(), "luz_r": Vector2(arte.size.x * 0.72, t.y * 0.66),
		"fio": FIO, "canto": Color("5cc0ee"), "canto_l": 4.0, "quais": Vector4(1, 0, 0, 0), "trama": 0.045}
	if ouro:
		o.merge({"cima": Color("2e2a22"), "baixo": Color("161b22"), "fio": Color("d09c45"), "fio_l": 2.0, "canto": Color("ffd98a"), "canto_l": 22.0, "quais": Vector4(1, 0, 1, 0), "fio_dentro": 6.0,
			"brilho": Color(1.0, 0.68, 0.2, 0.32), "raios": 0.14}, true)
	_chapa(g, Rect2(Vector2.ZERO, t), o)
	_arte_gemas(g, it, arte)
	var x := roundf(t.x * 0.55)
	var l := t.x - x - 14.0
	var y := 44.0 if ouro else 30.0
	_nome(g, milhar(it.gemas), Rect2(x, y, l, 44), 40 if ouro else 36, HORIZONTAL_ALIGNMENT_CENTER)
	menu._rotulo(g, "GEMAS", Rect2(x, y + 39, l, 24), 18 + mais, CINZA, HORIZONTAL_ALIGNMENT_CENTER)
	if it.bonus > 0:
		var ganho := "+%s de bônus" % milhar(it.bonus)
		var tb := 18 + mais
		while menu._largura(ganho, tb) > l:
			tb -= 1
		menu._rotulo(g, ganho, Rect2(x, y + 63, l, 25), tb, VERDE, HORIZONTAL_ALIGNMENT_CENTER)
	var b := Rect2(x, t.y - 56, l, 42)
	_placa(g, "ouro", b)
	_preco(g, it, b.get_center(), 23, false)
	if ouro:
		_selo(g, it, Vector2(t.x - 12, 12), 18)
	_tocar(c, g, abrir_item.bind(it), "pacotes", nome)

func _passe(c: Control) -> void:
	var p: Dictionary = Exemplo.PASSE
	var trilha := 165.0
	var r := Rect2(0, 0, c.size.x, c.size.y - trilha - VAO)
	var g := _grupo(c, r)
	var t := r.size
	var palco := t.x - 280.0 # centro do carro
	_chapa(g, Rect2(Vector2.ZERO, t), {"cortes": Vector4(16, 16, 16, 16), "luz": Color(0.12, 0.29, 0.34, 0.85), "luz_o": Vector2(palco, t.y * 0.44), "luz_r": Vector2(430, t.y * 0.86),
		"fio": FIO, "canto": OURO, "canto_l": 62.0, "quais": Vector4.ONE, "fio_dentro": 7.0, "trama": 0.05})
	menu._foto(g, _peca("plataforma"), Rect2(palco - 287, t.y - 143, 575, 153))
	_carro(g, p, 627.0, Vector2(palco, t.y - 38.0))
	menu._foto(g, _peca("escudo"), Rect2(16, 26, 108, 84))
	_nome(g, "PASSE DO DESERTO", Rect2(130, 28, 420, 54), 42)
	menu._rotulo(g, "%d níveis de prêmios" % p.niveis, Rect2(131, 77, 400, 32), 23, OURO, HORIZONTAL_ALIGNMENT_LEFT, menu.FONTE_MEDIA)
	var linhas := ["Moedas e gemas ao subir de nível", "Skin %s no nível %d" % [_sk(p).nome, p.niveis], "Vale até o fim da temporada"]
	for i in linhas.size():
		var y := 146.0 + i * 41.0
		menu._foto(g, _peca("certo"), Rect2(35, y + 3.0, 28, 28))
		menu._rotulo(g, linhas[i], Rect2(74, y, 400, 34), 23, BRANCO, HORIZONTAL_ALIGNMENT_LEFT, menu.FONTE_MEDIA)
	var bg := _grupo(c, Rect2(34, t.y - 90, 322, 60))
	bg.name = "ComprarPasse"
	_placa(bg, "ouro", Rect2(Vector2.ZERO, bg.size), 16.0)
	var lt: float = menu._largura("COMPRAR PASSE", 30)
	var x0 := (bg.size.x - lt - 58.0) * 0.5
	var rot: Label = menu._rotulo(bg, "COMPRAR PASSE", Rect2(x0, 0, lt + 4.0, 58), 30, Color("3d260a"))
	rot.add_theme_color_override("font_shadow_color", Color(1, 0.93, 0.7, 0.35))
	rot.add_theme_constant_override("shadow_offset_y", 1)
	menu._foto(bg, _peca("ticket"), Rect2(x0 + lt + 12.0, 6, 48, 48))
	_tocar(c, bg, pagar.bind(p), "passe", "comprar_passe")
	menu._rotulo(g, valor(p), Rect2(376, t.y - 85, 150, 50), 34, BRANCO)
	_trilha(c, Rect2(0, r.end.y + VAO, c.size.x, trilha), p)

## Trilha do passe: linha dourada com os niveis e um cartao por premio; o ultimo e a skin.
func _trilha(c: Control, r: Rect2, p: Dictionary) -> void:
	var g := _grupo(c, r)
	_chapa(g, Rect2(Vector2.ZERO, r.size), {"cortes": Vector4(14, 14, 14, 14), "fio": FIO, "canto": Color("71869a"), "canto_l": 22.0, "quais": Vector4(1, 0, 1, 0), "trama": 0.05})
	var n: int = p.premios.size()
	var vao := 13.0
	var l := (r.size.x - 38.0 - vao * (n - 1)) / n
	menu._desenho(g, Rect2(19 + l * 0.5, 14, r.size.x - 38 - l, 20), func(d: Control):
		d.draw_rect(Rect2(0, 4, d.size.x, 12), Color(0.95, 0.68, 0.22, 0.10))
		d.draw_rect(Rect2(0, 7.5, d.size.x, 5), Color("a87a2c"))
		d.draw_rect(Rect2(0, 8, d.size.x, 3), Color("f3cf7c")))
	for i in n:
		var pr: Array = p.premios[i]
		var x := 19.0 + i * (l + vao)
		var ultimo: bool = pr[1] == "skin"
		menu._desenho(g, Rect2(x + l * 0.5 - 22, 11, 44, 26), func(d: Control): # nivel
			var h := PackedVector2Array([Vector2(11, 0), Vector2(33, 0), Vector2(44, 13), Vector2(33, 26), Vector2(11, 26), Vector2(0, 13)])
			d.draw_colored_polygon(h, Color("33270f") if ultimo else Color("1a232d"))
			d.draw_polyline(menu._fecha(h), OURO_VIVO if ultimo else Color("5d6d7c"), 1.6, true))
		menu._rotulo(g, str(pr[0]), Rect2(x + l * 0.5 - 20, 11, 40, 25), 18, Color("f3cf7c") if ultimo else OURO, HORIZONTAL_ALIGNMENT_CENTER)
		var q := Rect2(x, 46, l, r.size.y - 59)
		var o := {"cortes": Vector4(12, 0, 12, 0), "cima": Color("1d2934"), "baixo": Color("212e3a"), "fio": Color("465565"), "sombra": 0.3}
		if ultimo:
			o = {"cortes": Vector4(12, 0, 12, 0), "cima": Color("4a3a1c"), "baixo": Color("3a2d17"), "luz": Color(0.66, 0.48, 0.18, 0.5), "luz_o": q.size * 0.5, "luz_r": q.size * 0.75, "fio": Color("d9a548"),
				"canto": Color("ffd98a"), "canto_l": 14.0, "brilho": Color(1.0, 0.68, 0.2, 0.42), "fio_dentro": 5.0}
		_chapa(g, q, o)
		if ultimo:
			menu._foto(g, menu._icone(_sk(p).icone), q.grow_individual(-12, -8, -12, -8))
		else:
			MenuDiario.icone(menu, g, pr[1], Rect2(x + l * 0.5 - 27, 56, 54, 54))
			menu._rotulo(g, milhar(pr[2]), Rect2(x, r.size.y - 49, l, 30), 22, BRANCO, HORIZONTAL_ALIGNMENT_CENTER)

# ---------------------------------------------------------------- detalhe do item
func abrir_item(it: Dictionary) -> void:
	if _detalhe:
		return
	item = it
	var skin: bool = it.has("skin")
	var cor := _cor(it)
	_botoes["detalhe"] = {}
	_detalhe = Control.new()
	_detalhe.name = "Detalhe"
	_detalhe.size = size
	add_child(_detalhe)
	var veu := ColorRect.new()
	veu.color = Color(0.04, 0.025, 0.02, 0.76)
	veu.size = size
	veu.gui_input.connect(func(e: InputEvent): # tocar fora fecha
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			fechar.call_deferred())
	_detalhe.add_child(veu)
	var tam := Vector2(minf(1000.0, size.x - 2.0 * menu._margem() - 20.0), 520)
	var g := _grupo(_detalhe, Rect2(((size - tam) * 0.5).floor(), tam))
	g.position.y = size.y - menu._baixo() - tam.y - 22.0 # o aviso "em breve" cabe em cima
	g.mouse_filter = Control.MOUSE_FILTER_STOP
	var pl := roundf(tam.x * 0.58)
	var meio := Vector2(pl * 0.5 + 6.0, tam.y * 0.5)
	_chapa(g, Rect2(Vector2.ZERO, tam), {"cortes": Vector4(16, 16, 16, 16), "luz": Color(cor.darkened(0.35), 0.85), "luz_o": meio, "luz_r": Vector2(pl * 0.60, tam.y * 0.62), "raios": 0.16,
		"fio": FIO, "canto": OURO, "canto_l": 62.0, "quais": Vector4.ONE, "fio_dentro": 7.0, "trama": 0.05})
	if skin:
		_carro(g, it, 770.0, meio + Vector2(0, 150))
	else:
		_arte_gemas(g, it, Rect2(meio - Vector2(265, 200), Vector2(530, 400)))
	var x := pl + 34.0
	var l := tam.x - x - 34.0
	var y := 112.0
	_selo(g, it, Vector2(x + menu._largura(selo_de(it), 26) + 30.0, 48), 26)
	if skin:
		_raridade(g, it, Vector2(x, y), 23)
		_nome(g, _sk(it).nome, Rect2(x, y + 28, l, 54), 46)
		menu._rotulo(g, "Skin do " + _nome_carro(it), Rect2(x, y + 82, l, 32), 24, CINZA, HORIZONTAL_ALIGNMENT_LEFT, menu.FONTE_MEDIA)
		var extra := _extra(it)
		if extra != "":
			menu._rotulo(g, extra, Rect2(x, y + 114, l, 32), 23, BRANCO, HORIZONTAL_ALIGNMENT_LEFT, menu.FONTE_MEDIA)
		_prazo(g, it, Rect2(x, y + 148, l, 32), 21)
	else:
		_nome(g, "%s GEMAS" % milhar(it.gemas), Rect2(x, y - 8, l, 54), 46)
		if it.bonus > 0:
			menu._rotulo(g, "+%s de bônus" % milhar(it.bonus), Rect2(x, y + 46, l, 34), 27, VERDE)
			menu._rotulo(g, "Total: %s gemas" % milhar(it.gemas + it.bonus), Rect2(x, y + 82, l, 30), 23, BRANCO, HORIZONTAL_ALIGNMENT_LEFT, menu.FONTE_MEDIA)
		if it.has("primeira"):
			menu._rotulo(g, "Vale uma vez por conta", Rect2(x, y + 114, l, 30), 21, CINZA, HORIZONTAL_ALIGNMENT_LEFT, menu.FONTE_MEDIA)
		_prazo(g, it, Rect2(x, y + 146, l, 30), 20)
	_preco(g, it, Vector2(x + l * 0.5, tam.y - 164), 40, it.has("de"))
	var o := g.position
	var bg := _grupo(_detalhe, Rect2(o + Vector2(x, tam.y - 122), Vector2(l, 88)))
	_placa(bg, "ouro", Rect2(Vector2.ZERO, bg.size), 18.0)
	menu._rotulo(bg, "PAGAR" if it.moeda == "brl" else "COMPRAR", Rect2(0, 0, l, 86), 38, BRANCO, HORIZONTAL_ALIGNMENT_CENTER)
	_tocar(_detalhe, bg, pagar.bind(it), "detalhe", "pagar")
	var xg := _grupo(_detalhe, Rect2(o + Vector2(tam.x - 92, 12), Vector2(84, 84)))
	_placa(xg, "grafite", Rect2(18, 18, 48, 48))
	menu._rotulo(xg, "X", Rect2(Vector2.ZERO, xg.size), 28, BRANCO, HORIZONTAL_ALIGNMENT_CENTER)
	_tocar(_detalhe, xg, fechar, "detalhe", "fechar")
	_detalhe.modulate.a = 0.0
	_detalhe.create_tween().tween_property(_detalhe, "modulate:a", 1.0, 0.12)
	_contar()
	publicar()

func fechar() -> void:
	if _detalhe == null:
		return
	var saindo := _detalhe
	_prazos = _prazos.filter(func(p): return not saindo.is_ancestor_of(p[0]))
	_detalhe.queue_free()
	_detalhe = null
	item = {}
	_botoes.erase("detalhe")
	publicar()

## Ainda nao ha pagamento: so o aviso do jogo.
func pagar(it: Dictionary) -> void:
	menu.em_breve("Pagamento" if it.moeda == "brl" else "Compra")

# ---------------------------------------------------------------- dados
func _sk(it: Dictionary) -> Dictionary:
	return Skins.achar(it.carro, it.skin)

func _nome_carro(it: Dictionary) -> String:
	for c in menu.CARROS:
		if c.arq == it.carro:
			return c.nome
	return ""

func _cor(it: Dictionary) -> Color:
	return RARIDADES[it.raridade][1] if it.has("raridade") else Color("3fa7e8")

## O que a skin tem alem da pintura, lido do catalogo do jogo.
func _extra(it: Dictionary) -> String:
	var sk := _sk(it)
	if sk.has("sirene"):
		return "Sirene em alta velocidade"
	if sk.has("tracer"):
		return "Tiros com rastro violeta"
	return {"neon": "Explosão neon", "gasolina": "Explosão de gasolina"}.get(sk.get("explosao", ""), "")

static func milhar(v: int) -> String:
	var t := str(v)
	return t if v < 1000 else t.left(-3) + "." + t.right(3)

static func valor(it: Dictionary, chave := "preco") -> String:
	return "R$ %d,%02d" % [it[chave] / 100, it[chave] % 100] if it.moeda == "brl" else milhar(it[chave])

## Texto do selo: desconto e bonus saem da conta; "" = sem selo.
static func selo_de(it: Dictionary) -> String:
	if it.has("selo"):
		return it.selo
	if it.has("de"):
		return "-%d%%" % roundi(100.0 * (it.de - it.preco) / it.de)
	if it.get("bonus", 0) > 0:
		return "+%d%%" % roundi(100.0 * it.bonus / it.gemas)
	return "NOVO" if it.get("novo", false) else ""

## Segundos ate o fim do prazo, pelo relogio do aparelho (agora = Time.get_datetime_dict_from_system()).
static func falta(prazo: String, agora: Dictionary) -> int:
	var hoje: int = 86400 - (agora.hour * 3600 + agora.minute * 60 + agora.second)
	if prazo == "dia":
		return hoje
	return hoje + ((8 - int(agora.weekday)) % 7 + 6) % 7 * 86400

static func tempo(s: int) -> String:
	if s >= 86400:
		return "%dd %02dh" % [s / 86400, s % 86400 / 3600]
	return "%02d:%02d:%02d" % [s / 3600, s % 3600 / 60, s % 60]

func _contar() -> void:
	var agora := Time.get_datetime_dict_from_system()
	for p in _prazos:
		p[0].text = p[2] + tempo(falta(p[1], agora))

# ---------------------------------------------------------------- pecas
func _peca(nome: String) -> Texture2D:
	return load("res://menu/loja/%s.png" % nome)

func _grupo(pai: Control, r: Rect2) -> Control:
	var g := Control.new()
	g.position = r.position
	g.size = r.size
	g.pivot_offset = r.size * 0.5
	g.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pai.add_child(g)
	return g

## Area de toque do grupo g, dentro do mesmo pai. Na lista, o arrasto passa para a rolagem e cancela o toque.
func _tocar(pai: Control, g: Control, acao: Callable, onde: String, nome: String, na_lista := false) -> void:
	var b := Button.new()
	b.name = "Toque_" + nome
	var cresce: Vector2 = ((Vector2.ONE * menu.TOQUE_MIN - g.size) * 0.5).max(Vector2.ZERO)
	b.position = g.position - cresce
	b.size = g.size + cresce * 2.0
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	if na_lista:
		b.mouse_filter = Control.MOUSE_FILTER_PASS
	for estado in ["normal", "hover", "pressed", "disabled", "focus"]:
		b.add_theme_stylebox_override(estado, StyleBoxEmpty.new())
	b.pressed.connect(acao)
	b.mouse_entered.connect(menu._mexer.bind(g, 1.012, 0.12, 1.07))
	b.mouse_exited.connect(menu._mexer.bind(g, 1.0, 0.12, 1.0))
	b.button_down.connect(menu._mexer.bind(g, 0.97, 0.06, 1.12))
	b.button_up.connect(menu._mexer.bind(g, 1.0, 0.16, 1.0))
	pai.add_child(b)
	_botoes[onde][nome] = b

## Placa desenhada por menu/loja/placa.gdshader; `o` troca os parametros do padrao grafite.
func _chapa(pai: Control, r: Rect2, o := {}) -> ColorRect:
	var folga: float = o.get("folga", 12.0)
	var m := ShaderMaterial.new()
	m.shader = PLACA
	m.set_shader_parameter("tam", r.size)
	m.set_shader_parameter("folga", folga)
	m.set_shader_parameter("cima", Color("18212b"))
	m.set_shader_parameter("baixo", Color("121922"))
	m.set_shader_parameter("fio", FIO)
	for k in o:
		m.set_shader_parameter(k, o[k])
	var c := ColorRect.new()
	c.material = m
	c.position = r.position - Vector2.ONE * folga
	c.size = r.size + Vector2.ONE * folga * 2.0
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pai.add_child(c)
	return c

## Fundo de botao: "ouro" (comprar) ou "grafite" (preco e barra).
func _placa(pai: Control, estilo: String, r: Rect2, corte := 10.0) -> ColorRect:
	var o := {"folga": 5.0, "cortes": Vector4(corte, 0, corte, 0), "sombra": 0.45}
	if estilo == "ouro":
		o.merge({"cima": Color("e2ae4a"), "baixo": Color("b47d26"), "luz": Color(1.0, 0.84, 0.48, 0.55), "luz_o": Vector2(r.size.x * 0.5, 0), "luz_r": Vector2(r.size.x * 0.62, r.size.y * 1.1), "fio": Color("f6d48a"), "fio_l": 2.0})
	else:
		o.merge({"cima": Color("33404c"), "baixo": Color("232d38"), "fio": Color("5f6f7e")})
	return _chapa(pai, r, o)

## Render de alta do carro (menu/perfil) com a base das rodas em `chao` e o carro centrado nele.
func _carro(pai: Control, it: Dictionary, largura: float, chao: Vector2) -> void:
	var tex: Texture2D = load("res://menu/perfil/carro_%s_%s.webp" % [it.carro, it.skin])
	var a := largura * tex.get_height() / tex.get_width()
	menu._foto(pai, tex, Rect2(chao.x - largura * 0.49, chao.y - a * 0.90, largura, a)).name = "CarroGrande"

func _nome(pai: Control, t: String, r: Rect2, tam: int, alinhar := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	while tam > 18 and menu._largura(t, tam) > r.size.x:
		tam -= 1
	return menu._rotulo(pai, t, r, tam, BRANCO, alinhar)

func _raridade(pai: Control, it: Dictionary, pos: Vector2, tam: int) -> void:
	tam += mais
	var r: Array = RARIDADES[it.raridade]
	var h := tam + 6.0
	menu._desenho(pai, Rect2(pos, Vector2(12, h)), func(d: Control):
		var o := d.size * 0.5
		var p := PackedVector2Array([o + Vector2(0, -5.4), o + Vector2(5.4, 0), o + Vector2(0, 5.4), o + Vector2(-5.4, 0)])
		d.draw_colored_polygon(p, r[1])
		d.draw_polyline(menu._fecha(p), r[1], 1.0, true))
	menu._rotulo(pai, r[0], Rect2(pos + Vector2(18, 0), Vector2(menu._largura(r[0], tam) + 4.0, h)), tam, r[1])

## Placa do titulo da oferta: reta a esquerda e inclinada a direita.
func _faixa_titulo(pai: Control, t: String, pos: Vector2, tam: int) -> void:
	var l: float = menu._largura(t, tam) + 34.0
	var h := tam * 1.5
	menu._desenho(pai, Rect2(pos, Vector2(l, h)), func(d: Control):
		var p := PackedVector2Array([Vector2.ZERO, Vector2(l, 0), Vector2(l - 8, h), Vector2(0, h)])
		menu._grad(d, p, Color("84632c"), Color("5d4420"), 0, h)
		d.draw_polyline(menu._fecha(p), Color("c99a4c"), 1.6, true))
	menu._rotulo(pai, t, Rect2(pos + Vector2(12, 0), Vector2(l - 24, h - 1.0)), tam, BRANCO)

## Selo no canto de cima, a direita de `canto`: desconto, bonus ou NOVO.
func _selo(pai: Control, it: Dictionary, canto: Vector2, tam: int) -> void:
	var t := selo_de(it)
	if t == "":
		return
	var cor := Color("b5312f") if it.has("de") or it.has("primeira") else (Color("a8741f") if it.has("selo") else Color("2c8a4c") if it.has("bonus") else Color("1f8a99"))
	var l: float = menu._largura(t, tam) + tam * 1.15
	var h := tam * 1.42
	var pos := canto - Vector2(l, 0)
	menu._desenho(pai, Rect2(pos, Vector2(l, h)), func(d: Control):
		var k := h * 0.2
		var p := PackedVector2Array([Vector2(k, 0), Vector2(l, 0), Vector2(l - k, h), Vector2(0, h)])
		d.draw_colored_polygon(PackedVector2Array([p[0] + Vector2(-1, 3), p[1] + Vector2(1, 3), p[2] + Vector2(1, 3), p[3] + Vector2(-1, 3)]), Color(0, 0, 0, 0.35))
		menu._grad(d, p, cor.lightened(0.10), cor.darkened(0.22), 0, h)
		d.draw_polyline(menu._fecha(p), cor.lightened(0.32), 1.4, true))
	menu._rotulo(pai, t, Rect2(pos, Vector2(l, h - 1.0)), tam, BRANCO, HORIZONTAL_ALIGNMENT_CENTER)

func _prazo(pai: Control, it: Dictionary, r: Rect2, tam: int) -> void:
	if not it.has("prazo"):
		return
	tam += mais
	menu._desenho(pai, Rect2(r.position, Vector2(18, r.size.y)), func(d: Control): # relogio
		var o := Vector2(8, d.size.y * 0.5 + 0.5)
		d.draw_arc(o, 7.0, 0, TAU, 28, PRAZO, 1.6, true)
		d.draw_polyline(PackedVector2Array([o + Vector2(0, -4.5), o, o + Vector2(3.5, 1.5)]), PRAZO, 1.5, true))
	var l: Label = menu._rotulo(pai, "", Rect2(r.position + Vector2(20, 0), r.size - Vector2(20, 0)), tam, PRAZO, HORIZONTAL_ALIGNMENT_LEFT, menu.FONTE_MEDIA)
	l.name = "Prazo"
	_prazos.append([l, it.prazo, "Termina em "])

## Icone da moeda e preco, centrados em c; com `antigo`, o preco cheio riscado antes.
func _preco(pai: Control, it: Dictionary, c: Vector2, tam: int, antigo: bool) -> void:
	var t := valor(it)
	var ta := int(tam * 0.92)
	var lt: float = menu._largura(t, tam)
	var ic := 0.0 if it.moeda == "brl" else tam * 1.12
	var la: float = menu._largura(valor(it, "de"), ta) + 10.0 if antigo else 0.0
	var x := c.x - (lt + ic + (6.0 if ic > 0.0 else 0.0) + la) * 0.5
	if antigo:
		_riscado(pai, it, Vector2(x + la - 10.0, c.y), ta)
		x += la
	if ic > 0.0:
		MenuDiario.icone(menu, pai, it.moeda, Rect2(x, c.y - ic * 0.5, ic, ic))
		x += ic + 6.0
	menu._rotulo(pai, t, Rect2(x, c.y - tam * 0.75, lt + 4.0, tam * 1.5 - 2.0), tam, BRANCO)

## Preco cheio riscado em vermelho, terminando em `fim`.
func _riscado(pai: Control, it: Dictionary, fim: Vector2, tam: int) -> void:
	var t := valor(it, "de")
	var l: float = menu._largura(t, tam)
	menu._rotulo(pai, t, Rect2(fim.x - l, fim.y - tam * 0.75, l + 4.0, tam * 1.5 - 2.0), tam, Color("c97a72"))
	menu._desenho(pai, Rect2(fim.x - l - 3.0, fim.y - 1.0, l + 6.0, 2.4), func(d: Control): d.draw_rect(Rect2(Vector2.ZERO, d.size), Color("e0554c")))

## Arte do pacote (arte/loja/gemas.py), inteira dentro de r.
func _arte_gemas(pai: Control, it: Dictionary, r: Rect2) -> void:
	var f: TextureRect = menu._foto(pai, _peca("gemas_" + str(it.arte)), r)
	f.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	f.name = "ArteGemas"
