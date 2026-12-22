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
	"comum": ["COMUM", Color("9fb0c0")],
	"rara": ["RARA", Color("4aa3f0")],
	"epica": ["ÉPICA", Color("b06cf2")],
	"lendaria": ["LENDÁRIA", Color("f2a62c")],
}
const FUNDO_ITEM := Color("0b131e")
const VAO := 14.0
const TOPO := 92.0 # abaixo do toque de 84 px do voltar
const ABA_L := 128.0
const FOLGA_ARTE := 48.0 # sombra em volta das placas g_*.png, em px da textura

var menu: Control
var secao := "destaques"
var item := {} # item aberto no detalhe ({} = nenhum)
var area: Rect2 # onde ficam as secoes
var _secoes := {} # nome -> Control
var _abas := {} # nome -> [placa, rotulo]
var _botoes := {} # onde -> {nome: Button}; onde = "abas", uma secao ou "detalhe"
var _barra := {} # alvos da barra de cima
var _prazos: Array = [] # [Label, prazo, texto antes]
var _detalhe: Control
var _brilho: GradientTexture2D

func montar(m: Control) -> void:
	menu = m
	name = "Loja"
	size = menu.size
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	menu._ui.add_child(self)
	menu.alvos.clear()
	var W := size.x
	var margem: float = menu._margem()
	var capa: TextureRect = menu._foto(self, load("res://menu/perfil/capa.jpg"), Rect2(Vector2.ZERO, size))
	capa.name = "CapaLoja"
	capa.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	menu._desenho(self, Rect2(Vector2.ZERO, size), func(d: Control): d.draw_rect(Rect2(Vector2.ZERO, d.size), Color(0.05, 0.05, 0.07, 0.34)))
	area = Rect2(margem + ABA_L + 16.0, TOPO, W - 2.0 * margem - ABA_L - 16.0, size.y - menu._baixo() - TOPO)
	_fazer_abas(margem - 6.0 if margem < 40.0 else margem)
	menu._barra_garagem(W, margem, "LOJA", menu.volta_loja)
	_barra = menu.alvos.duplicate()
	var relogio := Timer.new()
	relogio.wait_time = 1.0
	relogio.autostart = true
	relogio.timeout.connect(_contar)
	add_child(relogio)
	secao = menu.secao_loja
	_mostrar_secao(false)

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
		_abas[a][0].texture = load("res://menu/ui/%s.png" % ("g_aba_on" if a == secao else "g_aba"))
		_abas[a][1].add_theme_color_override("font_color", menu.BRANCO_TXT if a == secao else menu.CINZA_TXT)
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
	MenuDiario.pilulas(menu, g, menu.PILULAS)

func _fazer_abas(x: float) -> void:
	_botoes["abas"] = {}
	var passo := minf((area.size.y + 8.0) / SECOES.size(), 134.0)
	for i in SECOES.size():
		var id: String = SECOES[i][0]
		var g := _grupo(self, Rect2(x, TOPO + i * passo, ABA_L, 126))
		var placa: TextureRect = menu._peca(g, "g_aba")
		var fr := Rect2(18, 12, 92, 74)
		match id:
			"destaques": menu._foto(g, menu._icone("estrela"), fr)
			"skins": menu._foto(g, menu._icone("spray"), fr)
			"pacotes": MenuDiario.icone(menu, g, "gems", fr.grow(-4))
			"passe": menu._foto(g, load("res://menu/ui/arte_estrela.png"), fr)
		var l: Label = menu._rotulo(g, SECOES[i][1], Rect2(4, 90, 120, 28), 20, menu.BRANCO_TXT, HORIZONTAL_ALIGNMENT_CENTER)
		_abas[id] = [placa, l]
		_tocar(self, g, mudar.bind(id), "abas", "secao_" + id)

# ---------------------------------------------------------------- secoes
func _destaques(c: Control) -> void:
	var dir := roundf(c.size.x * 0.43)
	var esq := c.size.x - dir - VAO
	_oferta_do_dia(c, Rect2(0, 0, esq, c.size.y), Exemplo.skin(Exemplo.OFERTA_DO_DIA))
	var n: int = Exemplo.OFERTAS.size()
	var alto := (c.size.y - VAO * (n - 1)) / n
	for i in n:
		_oferta(c, Rect2(esq + VAO, i * (alto + VAO), dir, alto), Exemplo.skin(Exemplo.OFERTAS[i]))

func _oferta_do_dia(c: Control, r: Rect2, it: Dictionary) -> void:
	var cor := _cor(it)
	var g := _cartao(c, r, cor)
	_palco(g, Rect2(9, 9, r.size.x - 18, r.size.y - 18), it, minf(r.size.x * 1.42, r.size.y * 1.34), r.size.y * 0.71)
	_sombra_baixo(g, r.size, 250.0)
	_texto_faixa(g, "OFERTA DO DIA", Vector2(24, 24), menu.DOURADO, 26)
	_prazo(g, it, Rect2(26, 66, 300, 30), 22, "Termina em ")
	_selo(g, it, Vector2(r.size.x - 24, 24), 34)
	var y := r.size.y - 178.0
	_raridade(g, it, Vector2(30, y), 20)
	menu._rotulo(g, _sk(it).nome, Rect2(30, y + 26, r.size.x - 60, 60), 50, menu.BRANCO_TXT, HORIZONTAL_ALIGNMENT_LEFT, menu.FONTE_TITULO).name = "NomeOferta"
	var b := Rect2(r.size.x - 280, r.size.y - 94, 254, 70)
	_placa(g, "g_comprar", b)
	_preco(g, it, b.get_center(), 32, false)
	if it.has("de"):
		_riscado(g, it, Vector2(b.position.x - 24.0, b.get_center().y), 26)
	menu._rotulo(g, _nome_carro(it), Rect2(30, r.size.y - 80, 150, 40), 24, menu.CINZA_TXT, HORIZONTAL_ALIGNMENT_LEFT, menu.FONTE_MEDIA)
	_tocar(c, g, abrir_item.bind(it), "destaques", "oferta_dia")

## Oferta deitada: carro a esquerda, nome, prazo e preco a direita.
func _oferta(c: Control, r: Rect2, it: Dictionary) -> void:
	var g := _cartao(c, r, _cor(it))
	var fl := roundf(r.size.x * 0.46)
	_halo(g, Rect2(-10, 0, fl + 20.0, r.size.y), _cor(it))
	menu._foto(g, menu._icone(_sk(it).icone), Rect2(14, 12, fl - 18, r.size.y - 24))
	var x := fl + 6.0
	var l := r.size.x - x - 20.0
	_raridade(g, it, Vector2(x, 20), 18)
	_nome(g, _sk(it).nome, Rect2(x, 44, l, 36), 30)
	_prazo(g, it, Rect2(x, 80, l, 26), 20, "Termina em ")
	_selo(g, it, Vector2(r.size.x - 18, 18), 24)
	var b := Rect2(x, r.size.y - 68, l, 50)
	_placa(g, "g_equipado", b)
	_preco(g, it, b.get_center(), 26, it.has("de"))
	_tocar(c, g, abrir_item.bind(it), "destaques", "oferta_" + str(it.skin))

func _skins(c: Control) -> void:
	var cols := 4
	var folga := 12.0 # faixa da barrinha de rolagem
	var larg := floorf((c.size.x - folga - VAO * (cols - 1)) / cols)
	var alto := 350.0
	var linhas := ceili(Exemplo.SKINS.size() / float(cols))
	var rolo := ScrollContainer.new()
	rolo.name = "RoloSkins"
	rolo.size = c.size
	rolo.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	rolo.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	rolo.scroll_deadzone = 8
	c.add_child(rolo)
	var dentro := Control.new()
	dentro.custom_minimum_size = Vector2(c.size.x, linhas * (alto + VAO) - VAO + 6.0)
	dentro.mouse_filter = Control.MOUSE_FILTER_PASS
	rolo.add_child(dentro)
	for i in Exemplo.SKINS.size():
		_cartao_skin(dentro, Rect2((i % cols) * (larg + VAO), (i / cols) * (alto + VAO), larg, alto), Exemplo.SKINS[i])
	# barrinha: mostra que ha mais embaixo
	var barra := rolo.get_v_scroll_bar()
	var trilho: Control = menu._desenho(c, Rect2(c.size.x - 5, 4, 5, c.size.y - 8), func(d: Control):
		if dentro.custom_minimum_size.y <= rolo.size.y:
			return
		var parte := rolo.size.y / dentro.custom_minimum_size.y
		d.draw_rect(Rect2(Vector2.ZERO, d.size), Color(0.03, 0.05, 0.08, 0.6))
		d.draw_rect(Rect2(0, d.size.y * (rolo.scroll_vertical / dentro.custom_minimum_size.y), d.size.x, d.size.y * parte), Color(menu.DOURADO, 0.85)))
	trilho.name = "Rolagem"
	barra.value_changed.connect(func(_v: float):
		menu.rolo_loja = rolo.scroll_vertical
		trilho.queue_redraw()
		publicar())
	if menu.rolo_loja > 0:
		(func(): rolo.scroll_vertical = menu.rolo_loja).call_deferred()

func _cartao_skin(c: Control, r: Rect2, it: Dictionary) -> void:
	var cor := _cor(it)
	var g := _cartao(c, r, cor)
	_halo(g, Rect2(0, 20, r.size.x, 190), cor)
	menu._foto(g, menu._icone(_sk(it).icone), Rect2(14, 40, r.size.x - 28, 172))
	_selo(g, it, Vector2(r.size.x - 18, 18), 24)
	_raridade(g, it, Vector2(20, 20), 19)
	_nome(g, _sk(it).nome, Rect2(18, 214, r.size.x - 36, 36), 28, HORIZONTAL_ALIGNMENT_CENTER)
	menu._rotulo(g, _nome_carro(it), Rect2(18, 246, r.size.x - 36, 24), 19, menu.CINZA_TXT, HORIZONTAL_ALIGNMENT_CENTER, menu.FONTE_MEDIA)
	var b := Rect2(18, r.size.y - 70, r.size.x - 36, 52)
	_placa(g, "g_equipado", b)
	_preco(g, it, b.get_center(), 26, it.has("de"))
	_tocar(c, g, abrir_item.bind(it), "skins", "item_" + str(it.skin), true)

func _pacotes(c: Control) -> void:
	var cols := 3
	var linhas := ceili(Exemplo.PACOTES.size() / float(cols))
	var larg := (c.size.x - VAO * (cols - 1)) / cols
	var alto := (c.size.y - VAO * (linhas - 1)) / linhas
	for i in Exemplo.PACOTES.size():
		var it: Dictionary = Exemplo.PACOTES[i]
		var g := _cartao(c, Rect2((i % cols) * (larg + VAO), (i / cols) * (alto + VAO), larg, alto), Color("3fa7e8"))
		_halo(g, Rect2(larg * 0.5 - 150, 0, 300, 190), Color("4fb9ee"))
		_gemas(g, Vector2(larg * 0.5, 98), i, 1.0)
		_selo(g, it, Vector2(larg - 18, 18), 24)
		menu._rotulo(g, "%s GEMAS" % milhar(it.gemas + it.bonus), Rect2(18, alto - 132, larg - 36, 38), 32, menu.BRANCO_TXT, HORIZONTAL_ALIGNMENT_CENTER)
		if it.bonus > 0:
			menu._rotulo(g, "%s de bônus" % milhar(it.bonus), Rect2(18, alto - 98, larg - 36, 24), 19, Color("8fe3ff"), HORIZONTAL_ALIGNMENT_CENTER, menu.FONTE_MEDIA)
		var b := Rect2(larg * 0.5 - 110, alto - 70, 220, 54)
		_placa(g, "g_equipar", b)
		_preco(g, it, b.get_center(), 28, false)
		_tocar(c, g, abrir_item.bind(it), "pacotes", "pacote_%d" % i)

func _passe(c: Control) -> void:
	var p: Dictionary = Exemplo.PASSE
	var trilha := 176.0
	var r := Rect2(0, 0, c.size.x, c.size.y - trilha - VAO)
	var g := _cartao(c, r, menu.DOURADO)
	var px := r.size.x * 0.44
	_palco(g, Rect2(px, 9, r.size.x - px - 9, r.size.y - 18), p, 640.0, r.size.y - 30.0, Color.BLACK, true)
	menu._arte(g, "estrela", Rect2(28, 26, 84, 92))
	menu._rotulo(g, "PASSE DO DESERTO", Rect2(126, 30, px + 40.0, 50), 42, menu.BRANCO_TXT, HORIZONTAL_ALIGNMENT_LEFT, menu.FONTE_TITULO)
	menu._rotulo(g, "%d níveis de prêmios" % p.niveis, Rect2(128, 78, px - 100.0, 30), 23, menu.DOURADO, HORIZONTAL_ALIGNMENT_LEFT, menu.FONTE_MEDIA)
	var linhas := ["Moedas e gemas ao subir de nível", "Skin %s no nível %d" % [_sk(p).nome, p.niveis], "Vale até o fim da temporada"]
	for i in linhas.size():
		var y := 146.0 + i * 42.0
		menu._peca(g, "g_certo", Vector2(32, y + 8.0)).scale = Vector2.ONE * 0.8
		menu._rotulo(g, linhas[i], Rect2(78, y, px - 40.0, 34), 24)
	var bg := _grupo(c, Rect2(28, r.size.y - 104, 366, 80))
	menu._arte(bg, "comprar_passe", Rect2(Vector2.ZERO, bg.size))
	_tocar(c, bg, pagar.bind(p), "passe", "comprar_passe")
	_preco(g, p, Vector2(406 + 74, r.size.y - 64), 34, false)
	# premios: um cartao por etapa
	var n: int = p.premios.size()
	var tg := _grupo(c, Rect2(0, r.end.y + VAO, c.size.x, trilha))
	menu._painel(tg, Rect2(Vector2.ZERO, tg.size)).modulate = menu.PAINEL_TOM
	var passo := (tg.size.x - 40.0) / n
	menu._desenho(tg, Rect2(20, 24, tg.size.x - 40, 4), func(d: Control): d.draw_rect(Rect2(passo * 0.5, 0, d.size.x - passo, 4), Color(menu.DOURADO, 0.5)))
	for i in n:
		var pr: Array = p.premios[i]
		var x := 20.0 + i * passo
		var ultimo: bool = pr[1] == "skin"
		menu._desenho(tg, Rect2(x + passo * 0.5 - 20, 12, 40, 28), func(d: Control):
			d.draw_colored_polygon(menu._poli(Rect2(Vector2.ZERO, d.size), 8), menu.DOURADO.darkened(0.45))
			d.draw_colored_polygon(menu._poli(Rect2(Vector2(2, 2), d.size - Vector2(4, 4)), 7), Color("2a1f12")))
		menu._rotulo(tg, str(pr[0]), Rect2(x + passo * 0.5 - 20, 12, 40, 28), 19, menu.DOURADO, HORIZONTAL_ALIGNMENT_CENTER)
		var l := minf(passo - 10.0, 146.0)
		var q := Rect2(x + (passo - l) * 0.5, 46, l, 116)
		_nove(tg, "g_card_on" if ultimo else "g_card", q, 0.5, 90.0)
		if ultimo:
			menu._foto(tg, menu._icone(_sk(p).icone), q.grow(-8))
		else:
			MenuDiario.icone(menu, tg, pr[1], Rect2(q.position.x + l * 0.5 - 28, q.position.y + 14, 56, 56))
			menu._rotulo(tg, milhar(pr[2]), Rect2(q.position.x, q.end.y - 40, l, 30), 23, menu.BRANCO_TXT, HORIZONTAL_ALIGNMENT_CENTER)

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
	menu._painel(g, Rect2(Vector2.ZERO, tam)).modulate = Color(0.95, 0.97, 1.0, 1.0)
	menu._desenho(g, Rect2(8, 8, tam.x - 16, tam.y - 16), func(d: Control): # o vidro da moldura deixava a tela de tras vazar
		d.draw_colored_polygon(menu._poli(Rect2(Vector2.ZERO, d.size), 12), Color("0f1826")))
	var pl := roundf(tam.x * 0.58)
	var pr := Rect2(9, 9, pl, tam.y - 18)
	if skin:
		_palco(g, pr, it, 840.0, pr.size.y - 34.0, Color.BLACK, true)
	else:
		_palco(g, pr, {}, 0, 0, cor, true)
		_gemas(g, pr.get_center(), Exemplo.PACOTES.find(it), 2.0)
	_selo(g, it, Vector2(pl - 8, 28), 34)
	var x := pl + 34.0
	var l := tam.x - x - 34.0
	var y := 112.0
	if skin:
		_raridade(g, it, Vector2(x, y), 23)
		_nome(g, _sk(it).nome, Rect2(x, y + 28, l, 54), 46)
		menu._rotulo(g, "Skin do " + _nome_carro(it), Rect2(x, y + 82, l, 32), 24, menu.CINZA_TXT, HORIZONTAL_ALIGNMENT_LEFT, menu.FONTE_MEDIA)
		var extra := _extra(it)
		if extra != "":
			menu._rotulo(g, extra, Rect2(x, y + 114, l, 32), 23, menu.BRANCO_TXT, HORIZONTAL_ALIGNMENT_LEFT, menu.FONTE_MEDIA)
		_prazo(g, it, Rect2(x, y + 146, l, 32), 22, "Termina em ")
	else:
		_nome(g, "%s GEMAS" % milhar(it.gemas + it.bonus), Rect2(x, y + 28, l, 54), 46)
		if it.bonus > 0:
			menu._rotulo(g, "%s + %s de bônus" % [milhar(it.gemas), milhar(it.bonus)], Rect2(x, y + 82, l, 32), 24, Color("8fe3ff"), HORIZONTAL_ALIGNMENT_LEFT, menu.FONTE_MEDIA)
	_preco(g, it, Vector2(x + l * 0.5, tam.y - 164), 40, it.has("de"))
	var o := g.position
	var bg := _grupo(_detalhe, Rect2(o + Vector2(x, tam.y - 128), Vector2(l, 98)))
	_placa(bg, "g_comprar", Rect2(Vector2.ZERO, bg.size))
	menu._rotulo(bg, "PAGAR" if it.moeda == "brl" else "COMPRAR", Rect2(0, 0, l, 94), 40, Color("fffaf0"), HORIZONTAL_ALIGNMENT_CENTER)
	_tocar(_detalhe, bg, pagar.bind(it), "detalhe", "pagar")
	var xg := _grupo(_detalhe, Rect2(o + Vector2(tam.x - 92, 12), Vector2(84, 84)))
	menu._chapa(xg, Rect2(14, 14, 56, 56), "vidro", 14.0)
	menu._rotulo(xg, "X", Rect2(Vector2.ZERO, xg.size), 32, menu.BRANCO_TXT, HORIZONTAL_ALIGNMENT_CENTER)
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
		return "Sirene ao acelerar"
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

## Cartao: miolo na cor da raridade e a moldura oficial por cima da borda.
func _cartao(pai: Control, r: Rect2, cor: Color) -> Control:
	var g := _grupo(pai, r)
	menu._painel(g, Rect2(Vector2.ZERO, r.size)).modulate = Color(1.0, 0.98, 0.95, 0.96)
	menu._desenho(g, Rect2(Vector2.ZERO, r.size), func(d: Control):
		var p: PackedVector2Array = menu._poli(Rect2(Vector2(8, 8), d.size - Vector2(16, 16)), 10)
		menu._grad(d, p, cor.lerp(FUNDO_ITEM, 0.45), FUNDO_ITEM, 8, d.size.y * 0.8)
		d.draw_polyline(menu._fecha(p), Color(cor, 0.75), 2.0, true))
	return g

## Luz redonda atras do item.
func _halo(pai: Control, r: Rect2, cor: Color) -> void:
	if _brilho == null:
		_brilho = GradientTexture2D.new()
		_brilho.gradient = Gradient.new()
		_brilho.gradient.set_color(0, Color.WHITE)
		_brilho.gradient.set_color(1, Color(1, 1, 1, 0))
		_brilho.fill = GradientTexture2D.FILL_RADIAL
		_brilho.fill_from = Vector2(0.5, 0.5)
		_brilho.fill_to = Vector2(1.0, 0.5)
		_brilho.width = 128
		_brilho.height = 128
	var t: TextureRect = menu._foto(pai, _brilho, r)
	t.stretch_mode = TextureRect.STRETCH_SCALE
	t.modulate = Color(cor.lightened(0.25), 0.5)

## Palco do item grande: raios, luz e o render de alta do carro com o chao em `chao`.
func _palco(pai: Control, r: Rect2, it: Dictionary, largura: float, chao: float, cor := Color.BLACK, solto := false) -> void:
	if it.has("raridade"):
		cor = _cor(it)
	elif not it.is_empty():
		cor = menu.DOURADO
	var c := _grupo(pai, r)
	c.clip_contents = true
	menu._desenho(c, Rect2(Vector2.ZERO, r.size), func(d: Control):
		var o := d.size * Vector2(0.5, 0.48)
		var raio := d.size.x * 0.52 if solto else d.size.length() * 0.62 # solto: apaga antes da borda, sem emenda
		for i in 14: # raios que somem para fora
			var a := TAU * i / 14.0 + 0.12
			d.draw_polygon(PackedVector2Array([o, o + Vector2.from_angle(a) * raio, o + Vector2.from_angle(a + 0.2) * raio]), PackedColorArray([Color(cor, 0.30), Color(cor, 0.0), Color(cor, 0.0)])))
	_halo(c, Rect2(r.size.x * 0.5 - r.size.y * 0.62, -r.size.y * 0.1, r.size.y * 1.24, r.size.y * 1.1), cor)
	if largura <= 0.0:
		return
	var tex: Texture2D = load("res://menu/perfil/carro_%s_%s.webp" % [it.carro, it.skin])
	var a := largura * tex.get_height() / tex.get_width()
	menu._foto(c, tex, Rect2(r.size.x * 0.5 - largura * 0.5, chao - r.position.y - a, largura, a)).name = "CarroGrande"

## Escurece a base do cartao para o texto ler por cima do carro.
func _sombra_baixo(g: Control, tam: Vector2, alto: float) -> void:
	menu._desenho(g, Rect2(9, tam.y - alto - 9, tam.x - 18, alto), func(d: Control):
		var c := Color(FUNDO_ITEM, 0.0)
		var e := Color(FUNDO_ITEM, 0.94)
		d.draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(d.size.x, 0), Vector2(d.size.x, d.size.y - 9), Vector2(d.size.x - 9, d.size.y), Vector2(9, d.size.y), Vector2(0, d.size.y - 9)]), PackedColorArray([c, c, e, e, e, e])))

## Placa oficial (menu/ui/<nome>.png) em 9-slice; escala = px da tela por px da textura.
func _nove(pai: Control, nome: String, r: Rect2, escala: float, canto: float) -> void:
	var n := NinePatchRect.new()
	n.texture = load("res://menu/ui/%s.png" % nome)
	n.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	n.patch_margin_left = int(canto)
	n.patch_margin_right = int(canto)
	n.patch_margin_top = int(canto)
	n.patch_margin_bottom = int(canto)
	n.mouse_filter = Control.MOUSE_FILTER_IGNORE
	n.position = r.position - Vector2.ONE * FOLGA_ARTE * escala
	n.size = r.size / escala + Vector2.ONE * FOLGA_ARTE * 2.0
	n.scale = Vector2.ONE * escala
	pai.add_child(n)

## Botao oficial (g_comprar, g_equipar, g_equipado) em qualquer largura.
func _placa(pai: Control, nome: String, r: Rect2) -> void:
	_nove(pai, nome, r, r.size.y / 196.0, 140.0)

func _nome(pai: Control, t: String, r: Rect2, tam: int, alinhar := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	while tam > 18 and menu._largura(t, tam) > r.size.x:
		tam -= 1
	menu._rotulo(pai, t, r, tam, menu.BRANCO_TXT, alinhar)

func _raridade(pai: Control, it: Dictionary, pos: Vector2, tam: int) -> void:
	var r: Array = RARIDADES[it.raridade]
	var h := tam + 6.0
	menu._desenho(pai, Rect2(pos, Vector2(12, h)), func(d: Control):
		var o := d.size * 0.5
		d.draw_colored_polygon(PackedVector2Array([o + Vector2(0, -7), o + Vector2(6, 0), o + Vector2(0, 7), o + Vector2(-6, 0)]), r[1]))
	menu._rotulo(pai, r[0], Rect2(pos + Vector2(18, 0), Vector2(menu._largura(r[0], tam) + 4.0, h)), tam, r[1].lightened(0.35))

## Faixa inclinada com texto escuro (titulo da oferta e selos). Devolve a largura.
func _texto_faixa(pai: Control, t: String, pos: Vector2, cor: Color, tam: int) -> float:
	var l: float = menu._largura(t, tam) + tam * 1.1
	var h := tam * 1.4
	menu._desenho(pai, Rect2(pos, Vector2(l, h)), func(d: Control):
		var k := h * 0.22
		var p := PackedVector2Array([Vector2(k, 0), Vector2(l, 0), Vector2(l - k, h), Vector2(0, h)])
		d.draw_colored_polygon(PackedVector2Array([p[0] + Vector2(-2, 1), p[1] + Vector2(3, 1), p[2] + Vector2(2, 4), p[3] + Vector2(-3, 4)]), Color(0, 0, 0, 0.45))
		menu._grad(d, p, cor.lightened(0.18), cor.darkened(0.22), 0, h)
		d.draw_line(p[0] + Vector2(1, 1), p[1] + Vector2(-2, 1), Color(1, 1, 1, 0.45), 1.5, true))
	var claro := cor.get_luminance() > 0.35
	var r: Label = menu._rotulo(pai, t, Rect2(pos, Vector2(l, h - 1.0)), tam, Color("22170a") if claro else Color("fff6ee"), HORIZONTAL_ALIGNMENT_CENTER)
	if claro:
		r.add_theme_color_override("font_shadow_color", Color(1, 1, 1, 0.25))
	return l

## Selo no canto de cima, a direita de `canto`.
func _selo(pai: Control, it: Dictionary, canto: Vector2, tam: int) -> void:
	var t := selo_de(it)
	if t == "":
		return
	var cor := Color("c8372f") if it.has("de") else (Color("45c46a") if it.has("bonus") else Color("45d6ee"))
	_texto_faixa(pai, t, canto - Vector2(menu._largura(t, tam) + tam * 1.1, 0), cor, tam)

func _prazo(pai: Control, it: Dictionary, r: Rect2, tam: int, antes: String) -> void:
	if not it.has("prazo"):
		return
	menu._desenho(pai, Rect2(r.position.x, r.position.y, 22, r.size.y), func(d: Control): # relogio
		var o := Vector2(10, d.size.y * 0.5)
		d.draw_arc(o, 8.0, 0, TAU, 28, Color("ffcf8a"), 2.2, true)
		d.draw_polyline(PackedVector2Array([o + Vector2(0, -5), o, o + Vector2(4, 2)]), Color("ffcf8a"), 2.0, true))
	var l: Label = menu._rotulo(pai, "", Rect2(r.position + Vector2(26, 0), r.size - Vector2(26, 0)), tam, Color("ffcf8a"), HORIZONTAL_ALIGNMENT_LEFT, menu.FONTE_MEDIA)
	l.name = "Prazo"
	_prazos.append([l, it.prazo, antes])

## Icone da moeda e preco, centrados em c; com `antigo`, o preco cheio riscado antes.
func _preco(pai: Control, it: Dictionary, c: Vector2, tam: int, antigo: bool) -> void:
	var t := valor(it)
	var lt: float = menu._largura(t, tam)
	var ic := 0.0 if it.moeda == "brl" else tam * 1.15
	var la: float = menu._largura(valor(it, "de"), int(tam * 0.78)) + 14.0 if antigo else 0.0
	var x := c.x - (lt + ic + (6.0 if ic > 0.0 else 0.0) + la) * 0.5
	if antigo:
		_riscado(pai, it, Vector2(x + la - 14.0, c.y), int(tam * 0.78))
		x += la
	if ic > 0.0:
		MenuDiario.icone(menu, pai, it.moeda, Rect2(x, c.y - ic * 0.5, ic, ic))
		x += ic + 6.0
	menu._rotulo(pai, t, Rect2(x, c.y - tam * 0.75, lt + 4.0, tam * 1.5 - 2.0), tam)

## Preco cheio riscado, terminando em `fim`.
func _riscado(pai: Control, it: Dictionary, fim: Vector2, tam: int) -> void:
	var t := valor(it, "de")
	var l: float = menu._largura(t, tam)
	menu._rotulo(pai, t, Rect2(fim.x - l, fim.y - tam * 0.75, l + 4.0, tam * 1.5 - 2.0), tam, menu.CINZA_TXT, HORIZONTAL_ALIGNMENT_LEFT, menu.FONTE_FORTE)
	menu._desenho(pai, Rect2(fim.x - l - 3.0, fim.y - 8, l + 8.0, 16), func(d: Control): d.draw_line(Vector2(0, 11), Vector2(d.size.x, 4), Color("ff7a68"), 2.5, true))

## Monte de gemas: mais gemas a cada pacote.
func _gemas(pai: Control, c: Vector2, nivel: int, k: float) -> void:
	# x, y e tamanho de cada gema, de tras para a frente
	var montes := [
		[[0, 0, 84]],
		[[-34, 6, 70], [34, 10, 64]],
		[[0, -26, 70], [-42, 20, 66], [42, 20, 66]],
		[[-26, -30, 66], [32, -26, 62], [-62, 22, 62], [62, 24, 60], [0, 24, 78]],
		[[0, -44, 66], [-48, -18, 66], [48, -18, 66], [-80, 30, 60], [80, 30, 60], [-28, 30, 72], [30, 32, 74]],
		[[-24, -50, 62], [30, -48, 64], [-70, -18, 64], [74, -16, 64], [0, -10, 76], [-106, 32, 58], [106, 32, 58], [-58, 34, 68], [58, 34, 68], [0, 38, 82]],
	]
	for g in montes[clampi(nivel, 0, montes.size() - 1)]:
		var l: float = g[2] * k
		MenuDiario.icone(menu, pai, "gems", Rect2(c + Vector2(g[0], g[1]) * k - Vector2(l, l) * 0.5, Vector2(l, l)))
