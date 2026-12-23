## Desenho do resultado da partida (conceito do dono: fundo do podio, tres carros nos pedestais, cartoes, tabela e rodape).
## So mostra o que recebe; quem calcula colocacao, premios e botoes e o fim_partida.gd.
extends "res://scripts/pecas.gd"

const Perfil := preload("res://scripts/perfil.gd")
const Tela := preload("res://scripts/tela.gd")
const Mobile := preload("res://scripts/mobile.gd")
const PodioCarros := preload("res://scripts/podio_carros.gd")
const FORTE := preload("res://fontes/RobotoCondensed-Bold.ttf")
const MEDIA := preload("res://fontes/RobotoCondensed-Medium.ttf")
const PASTA := "res://menu/fim/"

const ARTE := Vector2(1344, 756)
const SOBRA_CIMA := 0.64 # tela mais larga que a arte: esta parte do corte sai do ceu
const PE := [Vector2(672, 330), Vector2(338, 367), Vector2(1005, 387)] # onde a roda toca em cada pedestal, na arte
const BASE_PEDESTAL := 478.0
const ALTO_CARTAO := [182.0, 240.0, 271.0] # base de cada cartao na arte
const CARRO_MAX := [Vector2(246, 122), Vector2(206, 104), Vector2(206, 104)]
const FAISCAS := [Vector2(150, 398), Vector2(1190, 398)]
const METAL := [[Color("ffe28a"), Color("b9801f")], [Color("e3ebf3"), Color("7c8a99")], [Color("f3b184"), Color("9a5630")]]
const TROFEUS := ["ouro", "prata", "bronze"]
const CIANO_EU := Color("4fe6ea")
const CLARO := Color("f1f4f6")
const FRACO := Color("a9b4bf")
const TITULO := Color("f7dfae")
# colunas da tabela, em fracao da largura
const COL := {"trofeu": 0.041, "pos": 0.071, "nome": 0.109, "saldo": 0.510, "kills": 0.643, "deaths": 0.777, "dano": 0.911}

signal voltar
signal de_novo

var linhas := [] # em ordem: {pos, nome, meu, saldo, kills, deaths, dano, arq, skin, rotulo}
var subtitulo := ""
var local := true
var pode_de_novo := true
var rodape := HBoxContainer.new() # o fim_partida poe o aviso ou os premios aqui
var destaque := Label.new() # promocao ou rebaixamento: toma a placa do subtitulo

var _ui: Control
var _palco: Control # fundo, carros e cartoes
var _k := 1.0
var _o := Vector2.ZERO
var _fotos := []
var _entram := [] # [no, posicao final, de onde vem, atraso]
var _cenas: Array[Tween] = []
var _particulas: Array[CPUParticles2D] = []
var _brilhos: Array[CanvasItem] = []
var _sub: Label
var _chave: Control
var _vao := Rect2()
var _alvo: Variant = null # linha do jogador na lista

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP # nada atras recebe toque
	rodape.add_theme_constant_override("separation", 16)
	rodape.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rodape.minimum_size_changed.connect(_por_rodape)
	destaque.visible = false
	destaque.visibility_changed.connect(func():
		if _sub:
			_sub.visible = not destaque.visible)
	montar()
	resized.connect(montar)
	_fotos = await PodioCarros.fotos(self, linhas.slice(0, 3))
	if is_inside_tree():
		montar()
		if Perfil.animacao:
			_entrada()

func _exit_tree() -> void:
	for n in [rodape, destaque]:
		if is_instance_valid(n) and n.get_parent() == null:
			n.queue_free()

## Ponto da arte do fundo na tela.
func _na(p: Vector2) -> Vector2:
	return _o + p * _k

func _largo() -> bool:
	return size.x / size.y > 1.95 # celular deitado

func margem() -> float:
	var m := Tela.margens(self) if Mobile.ativo() else Vector4.ZERO
	return maxf(88.0 if _largo() else 20.0, maxf(m.x, m.z))

func montar() -> void:
	if size.x < 10.0:
		return
	_parar()
	_entram.clear()
	_particulas.clear()
	_brilhos.clear()
	for n in [rodape, destaque]:
		if n.get_parent():
			n.get_parent().remove_child(n)
	if _ui:
		remove_child(_ui)
		_ui.queue_free()
	_ui = Control.new()
	_ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_ui)
	_k = maxf(size.x / ARTE.x, size.y / ARTE.y)
	_o = (size - ARTE * _k) * Vector2(0.5, SOBRA_CIMA)
	_cenario()
	_barra()
	_rodape_e_tabela()
	_ligar(Perfil.animacao)

# ---------------------------------------------------------------- podio
func _cenario() -> void:
	_palco = Control.new()
	_palco.name = "Palco"
	_palco.size = size
	_palco.pivot_offset = _na(PE[0])
	_palco.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(_palco)
	var f := _foto(_palco, load(PASTA + "fundo_podio.jpg"), Rect2(_o, ARTE * _k))
	f.name = "FundoPodio"
	f.stretch_mode = TextureRect.STRETCH_SCALE
	_desenho(_palco, Rect2(0, size.y - 170, size.x, 170), func(d: Control): # escurece embaixo para o rodape ler
		var c := Color("0b1016")
		d.draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(d.size.x, 0), Vector2(d.size.x, 90), Vector2(0, 90)]), PackedColorArray([Color(c, 0), Color(c, 0), Color(c, 0.86), Color(c, 0.86)]))
		d.draw_rect(Rect2(0, 90, d.size.x, 80), Color(c, 0.86)))
	for i in FAISCAS.size():
		_faisca(_na(FAISCAS[i]))
	for i in [1, 2, 0]: # o vencedor por ultimo, por cima
		if i < linhas.size():
			_carro(i)
	for i in [2, 1, 0]:
		if i < linhas.size():
			_cartao(i)
	_confete()

func _carro(i: int) -> void:
	var tex: Texture2D = _fotos[i] if i < _fotos.size() else null
	if tex == null:
		return
	var limite: Vector2 = CARRO_MAX[i] * minf(_k, 1.0)
	var t := tex.get_size()
	t *= minf(limite.x / t.x, limite.y / t.y)
	var pe := _na(PE[i])
	var g := Control.new()
	g.name = "Carro_%d" % (i + 1)
	g.position = pe - Vector2(t.x * 0.5, t.y)
	g.size = t
	g.pivot_offset = Vector2(t.x * 0.5, t.y)
	g.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var s := _foto(_palco, load(PASTA + "brilho.png"), Rect2(pe - Vector2(t.x * 0.62, 21), Vector2(t.x * 1.24, 30))) # sombra de contato
	s.stretch_mode = TextureRect.STRETCH_SCALE
	s.modulate = Color(0, 0, 0, 0.95)
	_palco.add_child(g)
	var f := _foto(g, tex, Rect2(Vector2.ZERO, t))
	var m := CanvasItemMaterial.new() # a foto ja sai pre-multiplicada
	m.blend_mode = CanvasItemMaterial.BLEND_MODE_PREMULT_ALPHA
	f.material = m
	_entram.append([g, g.position, Vector2(0, -46), 0.25 + [0.36, 0.18, 0.0][i]])

func _cartao(i: int) -> void:
	var l: Dictionary = linhas[i]
	var eu: bool = l.meu
	var cor: Array = METAL[i]
	var t := Vector2(226, 76)
	var c := Control.new()
	c.name = "Cartao_%d" % (i + 1)
	c.size = t
	var y: float = _na(Vector2(0, ALTO_CARTAO[i])).y
	if _largo(): # sobra menos ceu: o cartao encosta no carro
		y = _na(PE[i]).y - CARRO_MAX[i].y - 6.0
	c.position = Vector2(clampf(_na(PE[i]).x - t.x * 0.5, 8.0, size.x - t.x - 8.0), maxf(y - t.y, 78.0)).round()
	c.pivot_offset = t * 0.5
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_palco.add_child(c)
	if eu:
		var b := _desenho(c, Rect2(Vector2.ZERO, t), func(d: Control):
			for w in [16.0, 11.0, 7.0]:
				d.draw_polyline(_fecha(_poli(Rect2(Vector2.ZERO, d.size), 9)), Color(CIANO_EU, 0.16), w, true))
		b.name = "BrilhoVoce"
		_brilhos.append(b)
	_desenho(c, Rect2(Vector2.ZERO, t), _pinta_cartao.bind(cor, eu))
	_rot(c, "%dº" % int(l.pos), Rect2(2, 1, 38, 28), 20, Color("fff6dd") if i == 0 else Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
	var tam := 17
	var rotulo: String = l.rotulo
	var fim_txt := " · " + rotulo
	var cabe := t.x - 58.0
	var lr := _larg(fim_txt, tam)
	while tam > 14 and _larg(str(l.nome).to_upper(), tam) + lr > cabe:
		tam -= 1
		lr = _larg(fim_txt, tam)
	var ln := minf(_larg(str(l.nome).to_upper(), tam) + 1.0, cabe - lr)
	var n := _rot(c, str(l.nome).to_upper(), Rect2(48, 1, ln, 28), tam, CIANO_EU if eu else CLARO)
	n.clip_text = true
	n.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	n.size.x = ln # so encolhe depois do corte ligado
	_rot(c, fim_txt, Rect2(48 + ln, 1, lr + 2, 28), tam, (cor[0] as Color).lerp(Color.WHITE, 0.12))
	var dados := [["SALDO", l.saldo], ["ABATES", l.kills], ["DANO", l.dano]]
	for j in 3:
		var x := 6.0 + j * 71.5
		_rot(c, _num(dados[j][1]), Rect2(x, 31, 71, 25), 21, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
		_rot(c, dados[j][0], Rect2(x, 53, 71, 18), 13, Color("c4ccd4"), HORIZONTAL_ALIGNMENT_CENTER, MEDIA)
	_entram.append([c, c.position, Vector2(0, -18), 0.55 + [0.3, 0.15, 0.0][i]])

func _pinta_cartao(d: Control, cor: Array, eu: bool) -> void:
	var r := Rect2(Vector2.ZERO, d.size)
	var topo := 30.0
	for k in 3:
		d.draw_colored_polygon(_poli(Rect2(Vector2(-k, 3 - k), r.size + Vector2(k * 2, k * 2 + 1)), 9 + k), Color(0, 0, 0, 0.16))
	var fundo := _poli(r, 8)
	_grad(d, fundo, Color("1a222b", 0.95), Color("10161d", 0.93), 0, r.size.y)
	var faixa := PackedVector2Array([Vector2(8, 1), Vector2(r.size.x - 8, 1), Vector2(r.size.x - 1, 8), Vector2(r.size.x - 1, topo), Vector2(1, topo), Vector2(1, 8)])
	var tom: Color = CIANO_EU if eu else cor[0]
	_grad(d, faixa, Color(tom, 0.34).lerp(Color("20303c", 0.4), 0.3), Color(tom, 0.13), 0, topo)
	# etiqueta da colocacao, com a borda direita inclinada
	var e := PackedVector2Array([Vector2(7, -2), Vector2(47, -2), Vector2(38, topo), Vector2(-2, topo), Vector2(-2, 7)])
	_grad(d, e, (cor[0] as Color).lerp(cor[1], 0.35), (cor[1] as Color).darkened(0.35), 0, topo)
	d.draw_polyline(_fecha(e), cor[0], 1.6, true)
	for x in [77.5, 149.0]:
		d.draw_line(Vector2(x, 37), Vector2(x, 68), Color(1, 1, 1, 0.2), 1.0)
	d.draw_line(Vector2(1, topo), Vector2(r.size.x - 1, topo), Color(0, 0, 0, 0.45), 1.0)
	d.draw_polyline(_fecha(fundo), Color(0, 0, 0, 0.8), 3.4, true)
	d.draw_polyline(_fecha(fundo), CIANO_EU if eu else (cor[0] as Color).lerp(cor[1], 0.45), 2.2 if eu else 1.5, true)
	d.draw_polyline(_fecha(e), cor[0], 1.4, true)

# ---------------------------------------------------------------- barra de cima
func _barra() -> void:
	var alto := 48.0
	var m := margem()
	var meio := size.x * 0.5
	_desenho(_ui, Rect2(0, 0, size.x, 80), func(d: Control):
		_grad(d, PackedVector2Array([Vector2.ZERO, Vector2(d.size.x, 0), Vector2(d.size.x, alto), Vector2(0, alto)]), Color("27333f", 0.97), Color("141c25", 0.95), 0, alto)
		d.draw_line(Vector2(0, alto), Vector2(d.size.x, alto), Color(0, 0, 0, 0.7), 3.0)
		d.draw_line(Vector2(0, alto - 2), Vector2(d.size.x, alto - 2), Color("5f7284"), 1.5)
		# placa do subtitulo, depois a do titulo por cima
		var s := PackedVector2Array([Vector2(meio - 156, alto), Vector2(meio + 156, alto), Vector2(meio + 138, 76), Vector2(meio - 138, 76)])
		_grad(d, s, Color("1d2832"), Color("2b3a48"), alto, 76)
		d.draw_polyline(PackedVector2Array([s[1], s[2], s[3], s[0]]), Color("6b8296"), 1.6, true)
		for l in [-1.0, 1.0]: # abas de metal dos lados do titulo
			var aba := PackedVector2Array([Vector2(meio + l * 208, 0), Vector2(meio + l * 230, 0), Vector2(meio + l * 206, 30), Vector2(meio + l * 190, 30)])
			d.draw_colored_polygon(aba, Color("3b4a58"))
			d.draw_polyline(_fecha(aba), Color("70879b"), 1.2, true)
		var t := PackedVector2Array([Vector2(meio - 206, 0), Vector2(meio + 206, 0), Vector2(meio + 176, 47), Vector2(meio - 176, 47)])
		_grad(d, t, Color("33404c"), Color("131a22"), 0, 47)
		d.draw_polyline(PackedVector2Array([t[1], t[2], t[3], t[0]]), Color(0, 0, 0, 0.8), 5.0, true)
		d.draw_polyline(PackedVector2Array([t[1], t[2], t[3], t[0]]), Color("e0a748"), 2.4, true)).name = "BarraFim"
	_rot(_ui, "RESULTADO DA PARTIDA", Rect2(meio - 190, 2, 380, 42), 29, TITULO, HORIZONTAL_ALIGNMENT_CENTER).name = "Titulo"
	_sub = _rot(_ui, subtitulo, Rect2(meio - 142, 49, 284, 25), 17, Color("d5dde4"), HORIZONTAL_ALIGNMENT_CENTER)
	_sub.name = "Subtitulo"
	_ajustar(_sub, 276)
	_sub.visible = not destaque.visible
	_estilo(destaque, 18, destaque.get_theme_color("font_color"), HORIZONTAL_ALIGNMENT_CENTER, FORTE)
	destaque.position = Vector2(meio - 160, 49)
	destaque.size = Vector2(320, 25)
	_ui.add_child(destaque)
	_ajustar(destaque, 280)
	# voltar
	var v := _grupo(Rect2(0, 0, m + 62, alto - 2))
	_desenho(v, Rect2(Vector2.ZERO, v.size), func(d: Control):
		var p := PackedVector2Array([Vector2.ZERO, Vector2(d.size.x, 0), Vector2(d.size.x - 22, d.size.y), Vector2(0, d.size.y)])
		_grad(d, p, Color("4a5b6b"), Color("222d38"), 0, d.size.y)
		d.draw_polyline(PackedVector2Array([p[1], p[2], p[3]]), Color("8ba1b4"), 1.8, true)
		var c := Vector2(d.size.x - 50, d.size.y * 0.5)
		d.draw_polyline(PackedVector2Array([c + Vector2(-2, -10), c + Vector2(-12, 0), c + Vector2(-2, 10)]), CLARO, 3.0, true)
		d.draw_line(c + Vector2(-11, 0), c + Vector2(13, 0), CLARO, 3.0, true))
	_botao_de(v, "VoltarTopo", voltar.emit)
	# animacao
	var a := _grupo(Rect2(size.x - m - 170, 7, 170, 34))
	_chave = _desenho(a, Rect2(Vector2.ZERO, a.size), _pinta_chave)
	_rot(a, "ANIMAÇÃO", Rect2(4, 0, 88, 34), 17, Color("dfe6ec"), HORIZONTAL_ALIGNMENT_RIGHT)
	_rot(a, "", Rect2(100, 0, 34, 34), 15, Color.WHITE).name = "Estado"
	_botao_de(a, "Animacao", trocar_animacao)
	_escrever_chave()

func _pinta_chave(d: Control) -> void:
	var on: bool = Perfil.animacao
	var r := Rect2(100, 4, 66, 26)
	d.draw_colored_polygon(_poli(r.grow(2), 9), Color("05080c"))
	_grad(d, _poli(r, 8), Color("1f9aa3") if on else Color("3a444e"), Color("0e545c") if on else Color("232b33"), r.position.y, r.end.y)
	d.draw_polyline(_fecha(_poli(r, 8)), CIANO_EU if on else Color("7f8d99"), 1.6, true)
	var b := Rect2(r.end.x - 25 if on else r.position.x + 3, r.position.y + 3, 22, 20)
	_grad(d, _poli(b, 6), Color("f4f8fa"), Color("9aa9b5"), b.position.y, b.end.y)

func _escrever_chave() -> void:
	var e: Label = _chave.get_parent().get_node("Estado")
	e.text = "ON" if Perfil.animacao else "OFF"
	e.position.x = 109 if Perfil.animacao else 132
	_chave.queue_redraw()

## Liga ou desliga na hora, sem remontar a tela.
func trocar_animacao() -> void:
	Perfil.mudar_animacao(not Perfil.animacao)
	_escrever_chave()
	_ligar(Perfil.animacao)
	if Perfil.animacao:
		_entrada()

# ---------------------------------------------------------------- tabela e rodape
func _rodape_e_tabela() -> void:
	var toque := _largo() or Tela.toque()
	var m := margem()
	var bh := 54.0 if toque else 40.0
	var by := size.y - bh - (24.0 if _largo() else 12.0)
	var topo := _na(Vector2(0, BASE_PEDESTAL)).y + 12.0
	var w := minf(918.0 * _k, size.x - 2.0 * m)
	var r := Rect2((size.x - w) * 0.5, topo, w, by - 10.0 - topo).abs()
	_tabela(r)
	# botoes a direita
	var bw := Vector2(196 if toque else 164, bh)
	var x := r.end.x
	if pode_de_novo:
		x -= bw.x + 14.0
		var j := _grupo(Rect2(x, by, bw.x + 14.0, bh))
		_desenho(j, Rect2(Vector2.ZERO, j.size), _pinta_botao.bind(true))
		_rot(j, "JOGAR NOVAMENTE", Rect2(0, 0, j.size.x, bh - 2), 19 if toque else 17, Color("fff4e2"), HORIZONTAL_ALIGNMENT_CENTER)
		_botao_de(j, "JogarNovamente", de_novo.emit)
		x -= 14.0
	x -= bw.x
	var v := _grupo(Rect2(x, by, bw.x, bh))
	_desenho(v, Rect2(Vector2.ZERO, v.size), _pinta_botao.bind(false))
	_rot(v, "VOLTAR AO MENU", Rect2(0, 0, v.size.x, bh - 2), 19 if toque else 17, CLARO, HORIZONTAL_ALIGNMENT_CENTER)
	_botao_de(v, "Voltar", voltar.emit)
	# aviso ou premios a esquerda
	_vao = Rect2(r.position.x, by - 4.0, x - 18.0 - r.position.x, bh + 8.0)
	_ui.add_child(rodape)
	_por_rodape()

## Comeca na borda da tabela; premios que nao cabem ali avancam para a esquerda, nunca sobre os botoes.
func _por_rodape() -> void:
	var w := maxf(_vao.size.x, rodape.get_combined_minimum_size().x)
	rodape.position = Vector2(_vao.end.x - w, _vao.position.y)
	rodape.size = Vector2(w, _vao.size.y)

func _tabela(r: Rect2) -> void:
	var t := Control.new()
	t.name = "Tabela"
	t.position = r.position
	t.size = r.size
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(t)
	_desenho(t, Rect2(Vector2.ZERO, r.size), _pinta_tabela)
	var cab := 28.0
	for c in [["pos", "#"], ["nome", "JOGADOR"], ["saldo", "SALDO"], ["kills", "ABATES"], ["deaths", "MORTES"], ["dano", "DANO"]]:
		_celula(t, c[0], c[1], 5.0, cab, 15, FRACO, MEDIA)
	var rolo := ScrollContainer.new()
	rolo.name = "Linhas"
	rolo.position = Vector2(12, cab + 5.0)
	rolo.size = Vector2(r.size.x - 24, r.size.y - cab - 13.0)
	rolo.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	t.add_child(rolo)
	var barra := rolo.get_v_scroll_bar()
	for e in [["scroll", Color(1, 1, 1, 0.07)], ["grabber", Color("8ba1b4")], ["grabber_highlight", Color("c7d5e0")], ["grabber_pressed", Color("c7d5e0")]]:
		var s := StyleBoxFlat.new()
		s.bg_color = e[1]
		s.set_corner_radius_all(3)
		s.content_margin_left = 3
		s.content_margin_right = 3
		barra.add_theme_stylebox_override(e[0], s)
	var lista := VBoxContainer.new()
	lista.add_theme_constant_override("separation", 0)
	lista.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lista.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rolo.add_child(lista)
	var alto := clampf(floorf(rolo.size.y / clampi(linhas.size(), 1, 5)), 24.0, 32.0)
	_alvo = null
	for i in linhas.size():
		var g := _linha(linhas[i], r.size.x, alto, i)
		lista.add_child(g)
		if linhas[i].meu:
			_alvo = g
	if _alvo and linhas.size() > 5: # a linha do jogador ja aparece
		rolo.ensure_control_visible.call_deferred(_alvo)
	_entram.append([t, t.position, Vector2(0, 34), 0.75])

func _linha(l: Dictionary, w: float, alto: float, i: int) -> Control:
	var g := Control.new()
	g.name = "Linha_%d" % (i + 1)
	g.custom_minimum_size = Vector2(0, alto)
	g.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var eu: bool = l.meu
	_desenho(g, Rect2(0, 0, w - 24, alto), _pinta_linha.bind(eu))
	var tam := 19 if alto >= 26.0 else 18
	var p := int(l.pos)
	var medalha: bool = p >= 1 and p <= 3
	if medalha:
		var a := alto - 5.0
		_foto(g, load(PASTA + "trofeu_%s.png" % TROFEUS[p - 1]), Rect2(w * COL.trofeu - 12 - a * 0.5, 2.5, a, a)).name = "Trofeu"
	_celula(g, "pos", "%dº" % p, 0, alto, tam, METAL[p - 1][0] if medalha else FRACO, FORTE, w)
	var n := _celula(g, "nome", str(l.nome), 0, alto, tam, CIANO_EU if eu else CLARO, FORTE, w)
	n.name = "Nome"
	var max_nome: float = w * (COL.saldo - COL.nome) - 60.0 - (62.0 if eu else 0.0)
	n.clip_text = true
	n.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	n.size.x = minf(_larg(n.text, tam) + 2.0, max_nome)
	if eu:
		var s := Rect2(n.position.x + n.size.x + 9.0, alto * 0.5 - 9.5, 46, 19)
		var selo := _desenho(g, s, func(d: Control):
			_grad(d, _poli(Rect2(Vector2.ZERO, d.size), 4), Color("7df3f2"), Color("2bb9c4"), 0, d.size.y))
		selo.name = "SeloVoce"
		_rot(selo, "VOCÊ", Rect2(Vector2.ZERO, s.size), 14, Color("062a30"), HORIZONTAL_ALIGNMENT_CENTER, FORTE, false)
	for c in ["saldo", "kills", "deaths", "dano"]:
		_celula(g, c, _num(l[c]), 0, alto, tam, Color.WHITE if eu else CLARO, FORTE, w)
	return g

## Texto numa coluna da tabela (nome a esquerda, o resto centrado). As linhas ficam 12 px para dentro da moldura.
func _celula(pai: Control, col: String, texto: String, y: float, alto: float, tam: int, cor: Color, f: Font, w := 0.0) -> Label:
	var dentro := 12.0 if w > 0.0 else 0.0
	var x: float = COL[col] * (w if w > 0.0 else pai.size.x) - dentro
	if col == "nome":
		return _rot(pai, texto, Rect2(x, y, 200, alto), tam, cor, HORIZONTAL_ALIGNMENT_LEFT, f)
	return _rot(pai, texto, Rect2(x - 50, y, 100, alto), tam, cor, HORIZONTAL_ALIGNMENT_CENTER, f)

func _pinta_linha(d: Control, eu: bool) -> void:
	var r := Rect2(Vector2.ZERO, d.size)
	if not eu:
		d.draw_line(Vector2(8, r.size.y - 0.5), Vector2(r.size.x - 8, r.size.y - 0.5), Color(0.6, 0.72, 0.82, 0.16), 1.0)
		return
	r = Rect2(3, 1, r.size.x - 6, r.size.y - 2)
	var p := _poli(r, 5)
	d.draw_polyline(_fecha(p), Color("ffb454", 0.22), 5.0, true)
	var cores := PackedColorArray()
	for q in p:
		cores.append(Color("2f8f94", 0.5).lerp(Color("23465a", 0.34), clampf(q.x / r.size.x, 0, 1)))
	d.draw_polygon(p, cores)
	d.draw_polyline(_fecha(p), Color("ffb04a"), 1.8, true)

func _pinta_tabela(d: Control) -> void:
	var r := Rect2(Vector2.ZERO, d.size)
	var c := 16.0
	for k in 4:
		d.draw_colored_polygon(_poli(Rect2(Vector2(-k * 2, 5 - k), r.size + Vector2(k * 4, k * 2)), c + k * 2), Color(0, 0, 0, 0.13))
	for l in [0.0, 1.0]: # orelhas de metal dos lados
		var x := lerpf(-7.0, r.size.x - 5.0, l)
		var o := _poli(Rect2(x, r.size.y * 0.3, 12, r.size.y * 0.42), 5)
		_grad(d, o, Color("5d7083"), Color("27323d"), r.size.y * 0.3, r.size.y * 0.72)
	d.draw_colored_polygon(_poli(r.grow(1.5), c + 1), Color("05080c"))
	_grad(d, _poli(r, c), Color("71879a"), Color("33414e"), 0, r.size.y)
	d.draw_colored_polygon(_poli(r.grow(-3), c - 1.5), Color("070b10"))
	_grad(d, _poli(r.grow(-4.5), c - 2.5), Color("17222d"), Color("0c131b"), 0, r.size.y)
	d.draw_line(Vector2(14, 33), Vector2(r.size.x - 14, 33), Color("6f8598", 0.55), 1.0)
	d.draw_polyline(_fecha(_poli(r, c)), Color("8ba2b6"), 1.3, true)
	# cantoneiras douradas
	for sx in [0.0, 1.0]:
		for sy in [0.0, 1.0]:
			var q := func(px: float, py: float) -> Vector2: return Vector2(lerpf(px, r.size.x - px, sx), lerpf(py, r.size.y - py, sy))
			var ouro := PackedVector2Array([q.call(74, 1), q.call(c, 1), q.call(1, c), q.call(1, 44)])
			d.draw_polyline(ouro, Color(0, 0, 0, 0.7), 6.0, true)
			d.draw_polyline(ouro, Color("c9984a"), 3.4, true)
			d.draw_polyline(ouro, Color("ffe0a0", 0.65), 1.0, true)

func _pinta_botao(d: Control, laranja: bool) -> void:
	var r := Rect2(Vector2.ZERO, d.size)
	var c := 11.0
	if laranja:
		for w in [14.0, 9.0]:
			d.draw_polyline(_fecha(_poli(r, c)), Color("ff9c2a", 0.13), w, true)
	for k in 3:
		d.draw_colored_polygon(_poli(Rect2(Vector2(-k, 4 - k), r.size + Vector2(k * 2, k * 2)), c + k), Color(0, 0, 0, 0.17))
	d.draw_colored_polygon(_poli(r, c), Color("0a0705") if laranja else Color("05080c"))
	_grad(d, _poli(r.grow(-1.5), c - 0.5), Color("ffdf9c") if laranja else Color("b4c5d3"), Color("a65a10") if laranja else Color("47586a"), 0, r.size.y)
	d.draw_colored_polygon(_poli(r.grow(-3.5), c - 1.5), Color("3a1c02") if laranja else Color("0b1117"))
	_grad(d, _poli(r.grow(-4.5), c - 2), Color("f5a02c") if laranja else Color("3f5061"), Color("c2650c") if laranja else Color("1f2a35"), 4, r.size.y - 4)
	_grad(d, _poli(Rect2(5, 5, r.size.x - 10, r.size.y * 0.36), c - 3), Color(1, 1, 1, 0.22), Color(1, 1, 1, 0.03), 5, r.size.y * 0.4)
	d.draw_polyline(_fecha(_poli(r.grow(-0.7), c)), Color("ffe6b4") if laranja else Color("a9bccb"), 1.2, true)

# ---------------------------------------------------------------- animacao
func _ligar(liga: bool) -> void:
	_parar()
	for p in _particulas:
		p.visible = liga
		p.emitting = liga
	for e in _entram: # tudo no lugar
		e[0].position = e[1]
		e[0].modulate = Color.WHITE
		e[0].scale = Vector2.ONE
	_palco.scale = Vector2.ONE
	for b in _brilhos:
		b.modulate = Color.WHITE
		if liga: # respiro ciano no cartao do jogador
			var t := _cena()
			t.set_loops().set_trans(Tween.TRANS_SINE)
			t.tween_property(b, "modulate:a", 0.45, 0.9)
			t.tween_property(b, "modulate:a", 1.0, 0.9)

func _parar() -> void:
	for t in _cenas:
		if t.is_valid():
			t.kill()
	_cenas.clear()

func _cena() -> Tween:
	var t := create_tween()
	_cenas.append(t)
	return t

## Entrada: o fundo assenta, os carros caem nos pedestais (3º, 2º, 1º), os cartoes descem e a tabela sobe.
func _entrada() -> void:
	_palco.scale = Vector2.ONE * 1.05
	_cena().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT).tween_property(_palco, "scale", Vector2.ONE, 1.1)
	for e in _entram:
		var no: Control = e[0]
		var carro := str(no.name).begins_with("Carro")
		no.position = e[1] + e[2]
		no.modulate = Color(0, 0, 0, 0) if carro else Color(1, 1, 1, 0)
		var t := _cena().set_parallel()
		t.tween_property(no, "position", e[1], 0.5).set_delay(e[3]).set_trans(Tween.TRANS_BOUNCE if carro else Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		t.tween_property(no, "modulate", Color.WHITE, 0.22).set_delay(e[3])

func _particula(nome: String, tex: String, pos: Vector2, quantas: int, vida: float) -> CPUParticles2D:
	var p := CPUParticles2D.new()
	p.name = nome
	p.texture = load(PASTA + tex)
	p.position = pos
	p.amount = maxi(4, quantas / 2) if Mobile.ativo() else quantas
	p.lifetime = vida
	p.emitting = false
	_palco.add_child(p)
	_particulas.append(p)
	return p

func _confete() -> void:
	var p := _particula("Confete", "papel.png", Vector2(size.x * 0.5, 40), 44, 7.0)
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	p.emission_rect_extents = Vector2(size.x * 0.52, 10)
	p.direction = Vector2(0.3, 1)
	p.spread = 35.0
	p.gravity = Vector2(4, 12)
	p.initial_velocity_min = 25.0
	p.initial_velocity_max = 70.0
	p.angular_velocity_min = -220.0
	p.angular_velocity_max = 220.0
	p.angle_max = 360.0
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.15
	p.color_initial_ramp = _rampa([Color("ff4d5e"), Color("ffc93c"), Color("3cc4ff"), Color("b06bff"), Color("4fe08a"), Color("ff8a2a")], true)
	p.color_ramp = _rampa([Color.WHITE, Color.WHITE, Color.WHITE, Color(1, 1, 1, 0)])

func _faisca(onde: Vector2) -> void:
	var p := _particula("Faiscas", "brilho.png", onde, 34, 0.95)
	var m := CanvasItemMaterial.new()
	m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	p.material = m
	p.direction = Vector2.UP
	p.spread = 11.0
	p.gravity = Vector2(0, 330)
	p.initial_velocity_min = 190.0 * _k
	p.initial_velocity_max = 350.0 * _k
	p.scale_amount_min = 0.05
	p.scale_amount_max = 0.16
	p.color_ramp = _rampa([Color("fff6d8"), Color("ffc55a"), Color("ff7a1c", 0.0)])

func _rampa(cores: Array, degraus := false) -> Gradient:
	var g := Gradient.new()
	g.colors = PackedColorArray(cores)
	var o := PackedFloat32Array()
	for i in cores.size():
		o.append(float(i) / (cores.size() if degraus else maxi(cores.size() - 1, 1)))
	g.offsets = o
	if degraus:
		g.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
	return g

# ---------------------------------------------------------------- pecas
func _grupo(r: Rect2) -> Control:
	var g := Control.new()
	g.position = r.position
	g.size = r.size
	g.pivot_offset = r.size * 0.5
	g.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(g)
	return g

## Area de toque sobre a peca: 84 de alto no celular (44 pt), do tamanho do desenho no PC.
func _botao_de(g: Control, nome: String, acao: Callable) -> void:
	var r := Rect2(g.position, g.size)
	if _largo() or Tela.toque():
		var falta := maxf(84.0 - r.size.y, 0.0)
		r = r.grow_individual(0, falta * 0.5, 0, falta * 0.5)
		r.position = r.position.clamp(Vector2.ZERO, size - r.size)
	var b := Button.new()
	b.name = nome
	b.position = r.position
	b.size = r.size
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for estado in ["normal", "hover", "pressed", "disabled", "focus"]:
		b.add_theme_stylebox_override(estado, StyleBoxEmpty.new())
	b.pressed.connect(acao)
	b.mouse_entered.connect(_mexer.bind(g, 1.03, 1.1))
	b.mouse_exited.connect(_mexer.bind(g, 1.0, 1.0))
	b.button_down.connect(_mexer.bind(g, 0.96, 1.16))
	b.button_up.connect(_mexer.bind(g, 1.0, 1.0))
	_ui.add_child(b)

func _mexer(g: Control, alvo: float, brilho: float) -> void:
	var t := g.create_tween().set_parallel().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_property(g, "scale", Vector2.ONE * alvo, 0.12)
	t.tween_property(g, "modulate", Color(brilho, brilho, brilho), 0.12)

func _estilo(l: Label, tam: int, cor: Color, alinhar: int, f: Font, sombra := true) -> void:
	l.horizontal_alignment = alinhar as HorizontalAlignment
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_override("font", f)
	l.add_theme_font_size_override("font_size", tam)
	l.add_theme_color_override("font_color", cor)
	if sombra:
		l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.7))
		l.add_theme_constant_override("shadow_offset_x", 0)
		l.add_theme_constant_override("shadow_offset_y", 1)

func _rot(pai: Control, t: String, r: Rect2, tam: int, cor: Color, alinhar := HORIZONTAL_ALIGNMENT_LEFT, f: Font = FORTE, sombra := true) -> Label:
	var l := Label.new()
	_estilo(l, tam, cor, alinhar, f, sombra)
	l.text = t
	l.position = r.position
	l.size = r.size
	pai.add_child(l)
	return l

func _larg(t: String, tam: int, f: Font = FORTE) -> float:
	return f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, tam).x

## Diminui a letra ate o texto caber na placa.
func _ajustar(l: Label, largura: float) -> void:
	var tam := l.get_theme_font_size("font_size")
	while tam > 12 and _larg(l.text, tam) > largura:
		tam -= 1
	l.add_theme_font_size_override("font_size", tam)

func _num(v: Variant) -> String:
	return str(int(v)).replace("-", "−")
