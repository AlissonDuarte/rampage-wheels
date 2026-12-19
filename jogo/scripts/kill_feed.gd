## Kill feed: no maximo 3 abates empilhados abaixo do minimapa (placas azul x vermelha, como no jogo de referencia) e,
## para o jogador, o aviso de sequencia: painel de metal com asas, raios e a caveira em chamas, mais a placa dourada
## "SEQUENCIA xN". So aparencia: quem avisa e combate.gd.
extends Control

const Poderes := preload("res://scripts/poderes.gd")
const Tela := preload("res://scripts/tela.gd")
const MOLDURA := preload("res://hud/aviso_moldura.png")
const CAVEIRA := preload("res://hud/aviso_caveira.png")
const PLACA := preload("res://hud/seq_moldura.png")
## Retrato de cada carro (indice = carro.modelo): as miniaturas da garagem, recortadas em circulo.
const RETRATOS := [preload("res://menu/carro.png"), preload("res://menu/tanque.png"),
	preload("res://menu/interceptador.png"), preload("res://menu/razor.png")]

const MAXIMO := 3
const DURA := 4.5 # s na tela
const ENTRA := 0.2
const SOME := 0.5
const AVISO_DURA := 2.8
const ESCALA_AVISO := 0.58 # tamanho do aviso de sequencia relativo ao original (ajuste rapido)
const AZUL_A := Color("4a9bff")
const AZUL_B := Color("1b4fb4")
const VERMELHO_A := Color("ff5d4d")
const VERMELHO_B := Color("a91e22")
const OURO := Color("ffd25a")

var combate: Node3D
var carro: CharacterBody3D
var entradas: Array = [] # {assassino, vitima, ini_a, ini_v, arma, lado, tag, idade}
var sequencia := {} # carro -> abates seguidos sem morrer
var aviso := {} # {frase, n, idade}: o grande, so do jogador
var _raios: Array = []
var _relogio := 0.0
var _troca_raio := 0.0

## Frase de cada tamanho de sequencia (1 = abate comum, sem frase).
static func frase(n: int) -> String:
	if n < 2:
		return ""
	return ["", "", "DUPLA!", "TRIPLA!", "QUÁDRUPLA!", "IMPARÁVEL!", "DOMINANDO!", "MASSACRE!", "MASSACRE!", "MASSACRE!"][n] if n < 10 else "LENDÁRIO!"

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func _nome(no: Node) -> String:
	if no == carro:
		return "VOCÊ"
	var n: Variant = no.get("nome")
	if n != null and str(n) != "":
		return str(n).to_upper()
	return "BOT %d" % (combate.inimigos.find(no) + 1)

func _modelo(no: Node) -> int:
	var m: Variant = no.get("modelo")
	return int(m) if m != null else -1

func _inicial(no: Node) -> String:
	if no == carro:
		return "V"
	var n: Variant = no.get("nome")
	if n != null and str(n) != "":
		return str(n).substr(0, 1).to_upper()
	return str(combate.inimigos.find(no) + 1)

## Chamado por combate.abatido: quem matou, quem morreu e com que arma.
func abatido(assassino: Node3D, vitima: Node3D, arma: String) -> void:
	if vitima == null:
		return
	sequencia[vitima] = 0
	if vitima == carro:
		aviso = {} # morreu: o aviso grande sai para nao cobrir o DESTRUIDO
	if assassino == null or assassino == vitima:
		return
	if arma == "":
		var m: Variant = assassino.get("modelo")
		arma = str(assassino.MODELOS[m].arma) if m != null and assassino.get("MODELOS") != null else "batida"
	if arma == "chumbo":
		arma = "espingarda"
	var n: int = sequencia.get(assassino, 0) + 1
	sequencia[assassino] = n
	var lado := "outros"
	if assassino == carro:
		lado = "meu"
	elif vitima == carro:
		lado = "morri"
	entradas.push_front({"assassino": _nome(assassino), "vitima": _nome(vitima), "ini_a": _inicial(assassino), "ini_v": _inicial(vitima), "mod_a": _modelo(assassino), "mod_v": _modelo(vitima),
		"arma": arma, "lado": lado, "tag": frase(n), "idade": 0.0})
	while entradas.size() > MAXIMO:
		entradas.pop_back()
	if assassino == carro and n >= 2:
		aviso = {"frase": frase(n), "n": n, "idade": 0.0}

func limpar() -> void:
	entradas.clear()
	sequencia.clear()
	aviso = {}
	queue_redraw()

func _process(delta: float) -> void:
	var ativo := not entradas.is_empty() or not aviso.is_empty()
	_relogio += delta
	for e in entradas:
		e.idade += delta
	entradas = entradas.filter(func(e): return e.idade < DURA + SOME)
	if not aviso.is_empty():
		aviso.idade += delta
		_troca_raio -= delta
		if _troca_raio <= 0.0:
			_troca_raio = 0.07
			_sortear_raios()
		if aviso.idade > AVISO_DURA:
			aviso = {}
	if ativo:
		queue_redraw()

## Raios azuis que saltam das pontas das asas ate a caveira (em unidades da moldura 1400 x 460).
func _sortear_raios() -> void:
	_raios.clear()
	for lado in [-1.0, 1.0]:
		for k in 2:
			if randf() < 0.28:
				continue
			var pts := PackedVector2Array()
			var x0: float = 700.0 + lado * (600.0 - k * 80.0)
			var y0 := 222.0 - k * 18.0
			var x1: float = 700.0 + lado * 150.0
			var y1 := 168.0 - k * 30.0
			var n := 10
			for i in n + 1:
				var t := float(i) / n
				var folga := 0.0 if i == 0 or i == n else (randf() - 0.5) * 46.0
				pts.append(Vector2(lerpf(x0, x1, t) + (randf() - 0.5) * 10.0, lerpf(y0, y1, t) + folga))
			_raios.append(pts)

# ---------------------------------------------------------------- desenho

func _caixa(fundo: Color, borda: Color, raio := 10) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = fundo
	s.border_color = borda
	s.set_border_width_all(2)
	s.set_corner_radius_all(raio)
	s.anti_aliasing = true
	return s

func _draw() -> void:
	var fonte: Font = ThemeDB.fallback_font
	var toque := Tela.toque()
	var h := 40.0 if toque else 46.0
	var dir := size.x - 12.0 - (Tela.margens(self).z - 12.0 if toque else 0.0)
	var y := 12.0 + 190.0 + 14.0 # abaixo do minimapa (Minimapa.MARGEM + TAM)
	var mini: Variant = get_parent().get_node_or_null("Minimapa")
	if mini != null:
		y = (mini as Control).offset_bottom + 12.0
	for e in entradas:
		_linha(fonte, e, dir, y, h)
		y += h + 14.0
	if not aviso.is_empty():
		_aviso(fonte, toque)

## Uma linha do feed: [retrato] [placa azul: quem matou] [arma] [placa vermelha: quem morreu] [retrato].
func _linha(fonte: Font, e: Dictionary, dir: float, y: float, h: float) -> void:
	var tam := int(h * 0.42)
	var entrada := clampf(e.idade / ENTRA, 0.0, 1.0)
	var alfa := entrada * clampf((DURA + SOME - e.idade) / SOME, 0.0, 1.0)
	var folga := (1.0 - entrada * entrada) * 50.0
	var wa: float = maxf(fonte.get_string_size(e.assassino, HORIZONTAL_ALIGNMENT_LEFT, -1, tam).x, 56.0)
	var wv: float = maxf(fonte.get_string_size(e.vitima, HORIZONTAL_ALIGNMENT_LEFT, -1, tam).x, 56.0)
	var obl := h * 0.28 # inclinacao dos cortes
	var cw := h * 1.05 # miolo da arma
	var pa := wa + 26.0
	var pv := wv + 26.0
	var total := h + pa + cw + pv + h - 8.0
	var x0 := dir - total + folga
	var ca := Vector2(x0 + h * 0.5, y + h * 0.5) # retrato de quem matou
	var xa := x0 + h * 0.78
	var xb := xa + pa # fim da placa azul (alto)
	var xc := xb + cw # comeco da vermelha (alto)
	var xd := xc + pv
	var cv := Vector2(xd + h * 0.28, y + h * 0.5) # retrato da vitima
	var ouro: bool = e.lado == "meu"
	var sangue: bool = e.lado == "morri"
	# brilho de quem importa: dourado se fui eu, vermelho se morri
	if ouro or sangue:
		var cor_g := Color(1.0, 0.8, 0.25, 0.55 * alfa) if ouro else Color(1.0, 0.25, 0.2, 0.5 * alfa)
		var halo := PackedVector2Array([Vector2(xa - 4, y - 3), Vector2(xd + obl + 4, y - 3), Vector2(xd - obl + 4, y + h + 3), Vector2(xa - 4, y + h + 3)])
		draw_polyline(halo + PackedVector2Array([halo[0]]), cor_g, 3.0, true)
	var azul := PackedVector2Array([Vector2(xa, y), Vector2(xb + obl, y), Vector2(xb - obl, y + h), Vector2(xa, y + h)])
	var verm := PackedVector2Array([Vector2(xc + obl + 6, y), Vector2(xd + obl, y), Vector2(xd - obl + 0.0, y + h), Vector2(xc - obl + 6, y + h)])
	draw_polygon(azul, PackedColorArray([Color(AZUL_A, alfa), Color(AZUL_A, alfa), Color(AZUL_B, alfa), Color(AZUL_B, alfa)]))
	draw_polygon(verm, PackedColorArray([Color(VERMELHO_A, alfa), Color(VERMELHO_A, alfa), Color(VERMELHO_B, alfa), Color(VERMELHO_B, alfa)]))
	for placa in [azul, verm]:
		draw_polyline(placa + PackedVector2Array([placa[0]]), Color(0.03, 0.05, 0.1, alfa), 2.2, true)
		draw_line(placa[0] + Vector2(4, 2), placa[1] - Vector2(2, -2), Color(1, 1, 1, 0.38 * alfa), 1.6, true) # brilho de cima
	# retratos
	_retrato(ca, h * 0.5, AZUL_A, e.ini_a, alfa, fonte, e.mod_a)
	_retrato(cv, h * 0.5, VERMELHO_A, e.ini_v, alfa, fonte, e.mod_v)
	# nomes
	var base := y + h * 0.5 + tam * 0.36
	_texto_borda(fonte, Vector2(xa + 14.0, base), e.assassino, tam, Color(1, 1, 1, alfa), alfa)
	_texto_borda(fonte, Vector2(xc + 12.0 + (pv - 26.0 - wv) * 0.0, base), e.vitima, tam, Color(1, 0.93, 0.9, alfa), alfa)
	# miolo da arma: o icone passa por cima das duas placas
	var cm := Vector2((xb + xc) * 0.5 + 3.0, y + h * 0.5)
	draw_circle(cm, h * 0.62, Color(0.8, 0.45, 0.1, 0.35 * alfa))
	draw_circle(cm, h * 0.52, Color(0.04, 0.06, 0.12, 0.92 * alfa))
	draw_arc(cm, h * 0.52, 0.0, TAU, 28, Color(1.0, 0.75, 0.3, 0.9 * alfa), 2.0, true)
	_icone(e.arma, cm, h * 0.3, Color(1.0, 0.7, 0.22, alfa))
	if e.tag != "":
		var tt := int(tam * 0.72)
		var tw: float = fonte.get_string_size(e.tag, HORIZONTAL_ALIGNMENT_LEFT, -1, tt).x + 16.0
		var tr := Rect2(xa - 2.0, y - 11.0, tw, 22.0) # etiqueta sobre a quina da placa, sem invadir a tela
		draw_style_box(_caixa(Color(0.3, 0.17, 0.02, 0.92 * alfa), Color(OURO, alfa), 8), tr)
		draw_string(fonte, Vector2(tr.position.x + 8.0, tr.position.y + 16.0), e.tag, HORIZONTAL_ALIGNMENT_LEFT, -1, tt, Color(1.0, 0.88, 0.45, alfa))

func _retrato(c: Vector2, r: float, cor: Color, ini: String, alfa: float, fonte: Font, modelo := -1) -> void:
	draw_circle(c, r + 2.0, Color(0.02, 0.03, 0.06, alfa))
	draw_circle(c, r, Color(cor, alfa))
	draw_circle(c, r - 3.0, Color(0.09, 0.13, 0.22, alfa))
	draw_circle(c + Vector2(0, -r * 0.35), r * 0.6, Color(cor.r, cor.g, cor.b, 0.18 * alfa))
	if modelo >= 0 and modelo < RETRATOS.size():
		_foto_carro(c, r - 3.0, modelo, alfa)
		return
	var t := int(r * 1.15)
	var l := fonte.get_string_size(ini, HORIZONTAL_ALIGNMENT_LEFT, -1, t).x
	_texto_borda(fonte, c + Vector2(-l * 0.5, t * 0.36), ini, t, Color(1, 1, 1, alfa), alfa)

## Miniatura do carro dentro de um circulo de raio r (poligono com UV).
func _foto_carro(c: Vector2, r: float, modelo: int, alfa: float) -> void:
	var tex: Texture2D = RETRATOS[modelo]
	var ux := 0.5 * minf(tex.get_height() / float(tex.get_width()), 1.0) * 0.98
	var pts := PackedVector2Array()
	var uvs := PackedVector2Array()
	for k in 24:
		var a := TAU * k / 24.0
		pts.append(c + Vector2(cos(a), sin(a)) * r)
		uvs.append(Vector2(0.5 + cos(a) * ux, 0.5 + sin(a) * 0.49))
	draw_colored_polygon(pts, Color(1, 1, 1, alfa), uvs, tex)

func _texto_borda(fonte: Font, base: Vector2, texto: String, tam: int, cor: Color, alfa: float) -> void:
	draw_string_outline(fonte, base, texto, HORIZONTAL_ALIGNMENT_LEFT, -1, tam, maxi(tam / 5, 3), Color(0.02, 0.03, 0.07, 0.95 * alfa))
	draw_string(fonte, base, texto, HORIZONTAL_ALIGNMENT_LEFT, -1, tam, cor)

## Volta com folga (o painel "estoura" e assenta).
static func _pop(t: float) -> float:
	if t >= 0.3:
		return 1.0
	var x := t / 0.3 - 1.0
	var c := 1.9
	return 0.5 + 0.5 * (1.0 + (c + 1.0) * x * x * x + c * x * x)

func _aviso(fonte: Font, toque: bool) -> void:
	var i: float = aviso.idade
	var alfa := clampf((AVISO_DURA - i) / 0.5, 0.0, 1.0)
	var cm := Color(1, 1, 1, alfa)
	var bw := clampf(size.x * (0.42 if toque else 0.44), 340.0, 720.0) * ESCALA_AVISO
	var k := bw / 1400.0
	var topo := size.y * (0.14 if toque else 0.07) # no celular a barra de vida e a dica ficam no topo
	var o := Vector2(700.0, 230.0) # ponto da moldura que fica fixo ao "estourar"
	draw_set_transform(Vector2(size.x * 0.5, topo + 230.0 * k), 0.0, Vector2.ONE * k * _pop(i))
	draw_texture_rect(MOLDURA, Rect2(-o, Vector2(1400, 460)), false, cm)
	for r in _raios:
		var p := PackedVector2Array()
		for q in r:
			p.append(q - o)
		draw_polyline(p, Color(0.25, 0.62, 1.0, 0.22 * alfa), 16.0, true)
		draw_polyline(p, Color(0.5, 0.8, 1.0, 0.75 * alfa), 6.0, true)
		draw_polyline(p, Color(1, 1, 1, 0.95 * alfa), 2.4, true)
	# caveira: pulsa de leve, com brasas subindo
	var pulso := 1.0 + 0.025 * sin(_relogio * 9.0)
	var ce := Vector2(700.0, 214.0) - o
	var lado := 390.0 * pulso
	draw_texture_rect(CAVEIRA, Rect2(ce - Vector2(lado, lado * 0.0 + lado) * 0.5 + Vector2(0, lado * 0.045), Vector2(lado, lado)), false, cm)
	draw_texture_rect(CAVEIRA, Rect2(ce - Vector2(lado, lado) * 0.5 * 1.04 + Vector2(0, lado * 0.045), Vector2(lado, lado) * 1.04), false, Color(1.0, 0.7, 0.4, 0.22 * alfa * (0.5 + 0.5 * sin(_relogio * 13.0))))
	for e in 14:
		var fase := fposmod(_relogio * 0.8 + e * 0.173, 1.0)
		var px := 700.0 + sin(e * 7.3 + _relogio * 2.0) * (60.0 + 80.0 * fase)
		var py := 150.0 - fase * 170.0
		draw_circle(Vector2(px, py) - o, 5.0 * (1.0 - fase) + 1.0, Color(1.0, 0.65 + 0.3 * fase, 0.2, (1.0 - fase) * alfa))
	# frase: ouro com contorno escuro e um reflexo em cima
	var f := 100
	var l := fonte.get_string_size(aviso.frase, HORIZONTAL_ALIGNMENT_LEFT, -1, f).x
	var base := Vector2(700.0 - l * 0.5, 392.0) - o
	draw_string_outline(fonte, base, aviso.frase, HORIZONTAL_ALIGNMENT_LEFT, -1, f, 16, Color(0.08, 0.04, 0.0, alfa))
	draw_string(fonte, base + Vector2(0, 5), aviso.frase, HORIZONTAL_ALIGNMENT_LEFT, -1, f, Color(0.55, 0.25, 0.02, alfa))
	draw_string(fonte, base, aviso.frase, HORIZONTAL_ALIGNMENT_LEFT, -1, f, Color(1.0, 0.72, 0.16, alfa))
	draw_string(fonte, base + Vector2(0, -3), aviso.frase, HORIZONTAL_ALIGNMENT_LEFT, -1, f, Color(1.0, 0.95, 0.6, 0.55 * alfa))
	# placa dourada da sequencia, logo abaixo
	var atraso := maxf(i - 0.14, 0.0)
	if i < 0.14:
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		return
	var sw := bw * 0.8
	var k2 := sw / 1200.0
	draw_set_transform(Vector2(size.x * 0.5, topo + 460.0 * k - 6.0 * k + 120.0 * k2), 0.0, Vector2.ONE * k2 * _pop(atraso))
	var o2 := Vector2(600.0, 120.0)
	draw_texture_rect(PLACA, Rect2(-o2, Vector2(1200, 240)), false, cm)
	var mod: int = _modelo(carro)
	if mod >= 0 and mod < RETRATOS.size():
		draw_circle(Vector2(296.0, 120.0) - o2, 54.0, Color(0.12, 0.2, 0.36, alfa))
		_foto_carro(Vector2(296.0, 120.0) - o2, 54.0, mod, alfa)
	var txt := "SEQUÊNCIA x%d!" % aviso.n
	var ft := 74
	var lt := fonte.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, ft).x
	_texto_ouro(fonte, Vector2(640.0 - lt * 0.5, 120.0 + ft * 0.34) - o2, txt, ft, alfa)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

func _texto_ouro(fonte: Font, base: Vector2, texto: String, tam: int, alfa: float) -> void:
	draw_string_outline(fonte, base, texto, HORIZONTAL_ALIGNMENT_LEFT, -1, tam, 12, Color(0.1, 0.03, 0.0, alfa))
	draw_string(fonte, base, texto, HORIZONTAL_ALIGNMENT_LEFT, -1, tam, Color(1.0, 0.88, 0.45, alfa))
	draw_string(fonte, base + Vector2(0, -2), texto, HORIZONTAL_ALIGNMENT_LEFT, -1, tam, Color(1.0, 1.0, 0.85, 0.5 * alfa))

func _poli(c: Vector2, r: float, pontos: Array, cor: Color) -> void:
	var p := PackedVector2Array()
	for q in pontos:
		p.append(c + Vector2(float(q[0]), float(q[1])) * r)
	draw_colored_polygon(p, cor)

## Icone da arma entre os nomes (vetorial).
func _icone(arma: String, c: Vector2, r: float, cor: Color) -> void:
	match arma:
		"missil":
			_poli(c, r, [[-1.0, -0.3], [0.4, -0.3], [1.0, 0.0], [0.4, 0.3], [-1.0, 0.3]], cor)
			_poli(c, r, [[-1.0, -0.3], [-1.35, -0.8], [-0.55, -0.3]], cor)
			_poli(c, r, [[-1.0, 0.3], [-1.35, 0.8], [-0.55, 0.3]], cor)
			_poli(c, r, [[-1.0, -0.15], [-1.7, 0.0], [-1.0, 0.15]], Color(1.0, 0.95, 0.5, cor.a))
		"espingarda":
			for k in [-0.55, 0.55]:
				draw_rect(Rect2(c + Vector2(-0.9, k - 0.3) * r, Vector2(1.5, 0.6) * r), cor)
				draw_rect(Rect2(c + Vector2(0.6, k - 0.3) * r, Vector2(0.4, 0.6) * r), Color(1.0, 0.95, 0.6, cor.a))
		"metralha":
			for k in [-0.7, 0.0, 0.7]:
				draw_rect(Rect2(c + Vector2(-1.0, k - 0.2) * r, Vector2(1.2, 0.4) * r), cor)
				_poli(c, r, [[0.2, k - 0.2], [0.95, k], [0.2, k + 0.2]], Color(1.0, 0.95, 0.6, cor.a))
		"chama":
			Poderes.desenhar_icone(self, "em_chamas", c, r * 1.1, cor)
		"granada":
			Poderes.desenhar_icone(self, "granadas", c, r * 1.1, cor)
		"dentes":
			_poli(c, r, [[-1.0, -0.6], [-0.7, 0.5], [-0.4, -0.6], [-0.1, 0.5], [0.2, -0.6], [0.5, 0.5], [0.8, -0.6], [1.0, -0.6], [1.0, -0.9], [-1.0, -0.9]], cor)
		_: # batida
			var p := PackedVector2Array()
			for i in 16:
				var a := TAU * i / 16.0
				p.append(c + Vector2(cos(a), sin(a)) * r * (1.05 if i % 2 == 0 else 0.5))
			draw_colored_polygon(p, cor)
