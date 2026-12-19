## Kill feed: no maximo 3 abates empilhados abaixo do minimapa e, para o jogador, um aviso grande
## com frases que mudam conforme a sequencia de abates (sem morrer) cresce. So aparencia: quem avisa e combate.gd.
extends Control

const Poderes := preload("res://scripts/poderes.gd")
const Tela := preload("res://scripts/tela.gd")

const MAXIMO := 3
const DURA := 4.5 # s na tela
const ENTRA := 0.2
const SOME := 0.5
const AVISO_DURA := 2.6

var combate: Node3D
var carro: CharacterBody3D
var entradas: Array = [] # {assassino, vitima, arma, lado, tag, idade}
var sequencia := {} # carro -> abates seguidos sem morrer
var aviso := {} # {frase, sub, idade}: o grande, so do jogador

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
	entradas.push_front({"assassino": _nome(assassino), "vitima": _nome(vitima), "arma": arma, "lado": lado, "tag": frase(n), "idade": 0.0})
	while entradas.size() > MAXIMO:
		entradas.pop_back()
	if assassino == carro and n >= 2:
		aviso = {"frase": frase(n), "sub": "SEQUÊNCIA x%d" % n, "idade": 0.0}

func limpar() -> void:
	entradas.clear()
	sequencia.clear()
	aviso = {}
	queue_redraw()

func _process(delta: float) -> void:
	var ativo := not entradas.is_empty() or not aviso.is_empty()
	for e in entradas:
		e.idade += delta
	entradas = entradas.filter(func(e): return e.idade < DURA + SOME)
	if not aviso.is_empty():
		aviso.idade += delta
		if aviso.idade > AVISO_DURA:
			aviso = {}
	if ativo:
		queue_redraw()

# ---------------------------------------------------------------- desenho

func _cores(lado: String) -> Array:
	match lado:
		"meu":
			return [Color("5ab8ff"), Color("ff7a66"), Color("2f8fe0")]
		"morri":
			return [Color("ff8a70"), Color("ffd0c8"), Color("e0402f")]
	return [Color("d8e2ee"), Color("b6c2d0"), Color("6f7f92")]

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
	var tam := 16 if toque else 18
	var alto := 34.0 if toque else 38.0
	var dir := size.x - 12.0 - (Tela.margens(self).z - 12.0 if toque else 0.0)
	var y := 12.0 + 190.0 + 14.0 # abaixo do minimapa (Minimapa.MARGEM + TAM)
	var mini: Variant = get_parent().get_node_or_null("Minimapa")
	if mini != null:
		y = (mini as Control).offset_bottom + 12.0
	for e in entradas:
		var cores := _cores(e.lado)
		var entrada := clampf(e.idade / ENTRA, 0.0, 1.0)
		var alfa := entrada * clampf((DURA + SOME - e.idade) / SOME, 0.0, 1.0)
		var folga := (1.0 - entrada * entrada) * 46.0
		var a_larg: float = fonte.get_string_size(e.assassino, HORIZONTAL_ALIGNMENT_LEFT, -1, tam).x
		var v_larg: float = fonte.get_string_size(e.vitima, HORIZONTAL_ALIGNMENT_LEFT, -1, tam).x
		var tag_larg: float = fonte.get_string_size(e.tag, HORIZONTAL_ALIGNMENT_LEFT, -1, tam - 4).x + 12.0 if e.tag != "" else 0.0
		var larg: float = 16.0 + a_larg + 16.0 + alto * 0.9 + 16.0 + v_larg + 16.0
		var x0: float = dir - larg + folga
		var r := Rect2(x0, y, larg, alto)
		draw_style_box(_caixa(Color(0.05, 0.08, 0.14, 0.82 * alfa), Color(cores[2].r, cores[2].g, cores[2].b, alfa)), r)
		# faixa na cor de quem matou
		draw_rect(Rect2(r.position + Vector2(5, 6), Vector2(4, alto - 12)), Color(cores[0].r, cores[0].g, cores[0].b, alfa))
		var base := Vector2(r.position.x + 16.0, y + alto * 0.5 + tam * 0.36)
		draw_string(fonte, base, e.assassino, HORIZONTAL_ALIGNMENT_LEFT, -1, tam, Color(cores[0].r, cores[0].g, cores[0].b, alfa))
		var centro := Vector2(r.position.x + 16.0 + a_larg + 16.0 + alto * 0.45, y + alto * 0.5)
		_icone(e.arma, centro, alto * 0.34, Color(1, 0.93, 0.8, alfa))
		draw_string(fonte, Vector2(centro.x + alto * 0.45 + 16.0, base.y), e.vitima, HORIZONTAL_ALIGNMENT_LEFT, -1, tam, Color(cores[1].r, cores[1].g, cores[1].b, alfa))
		if e.tag != "":
			var tr := Rect2(r.position.x - tag_larg - 6.0, y + 5.0, tag_larg, alto - 10.0)
			draw_style_box(_caixa(Color(0.35, 0.22, 0.02, 0.9 * alfa), Color(1.0, 0.78, 0.2, alfa), 8), tr)
			draw_string(fonte, Vector2(tr.position.x + 6.0, base.y), e.tag, HORIZONTAL_ALIGNMENT_LEFT, -1, tam - 4, Color(1.0, 0.86, 0.4, alfa))
		y += alto + 7.0
	if not aviso.is_empty():
		_aviso(fonte, toque)

func _aviso(fonte: Font, toque: bool) -> void:
	var i: float = aviso.idade
	var alfa := clampf((AVISO_DURA - i) / 0.5, 0.0, 1.0)
	var pop := 1.0 + 0.35 * maxf(1.0 - i / 0.22, 0.0) # entra "estourando"
	var f := 34 if toque else 44
	var larg: float = maxf(fonte.get_string_size(aviso.frase, HORIZONTAL_ALIGNMENT_LEFT, -1, f).x + 96.0, 250.0)
	var centro := Vector2(size.x * 0.5, size.y * (0.2 if toque else 0.22))
	draw_set_transform(centro, 0.0, Vector2(pop, pop))
	var r := Rect2(Vector2(-larg * 0.5, -f * 0.95), Vector2(larg, f * 1.95))
	draw_style_box(_caixa(Color(0.2, 0.09, 0.02, 0.88 * alfa), Color(1.0, 0.72, 0.18, alfa), 14), r)
	draw_style_box(_caixa(Color(0, 0, 0, 0), Color(1.0, 0.9, 0.5, 0.35 * alfa), 12), r.grow(-5.0))
	_icone("chama", Vector2(r.position.x + 34.0, 0), f * 0.5, Color(1.0, 0.7, 0.2, alfa))
	_icone("chama", Vector2(r.end.x - 34.0, 0), f * 0.5, Color(1.0, 0.7, 0.2, alfa))
	var l := fonte.get_string_size(aviso.frase, HORIZONTAL_ALIGNMENT_LEFT, -1, f).x
	draw_string_outline(fonte, Vector2(-l * 0.5, f * 0.12), aviso.frase, HORIZONTAL_ALIGNMENT_LEFT, -1, f, 6, Color(0.1, 0.04, 0, alfa))
	draw_string(fonte, Vector2(-l * 0.5, f * 0.12), aviso.frase, HORIZONTAL_ALIGNMENT_LEFT, -1, f, Color(1.0, 0.86, 0.35, alfa))
	var s := fonte.get_string_size(aviso.sub, HORIZONTAL_ALIGNMENT_LEFT, -1, f / 2.4).x
	draw_string(fonte, Vector2(-s * 0.5, f * 0.72), aviso.sub, HORIZONTAL_ALIGNMENT_LEFT, -1, int(f / 2.4), Color(1, 0.95, 0.85, 0.9 * alfa))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

func _poli(c: Vector2, r: float, pontos: Array, cor: Color) -> void:
	var p := PackedVector2Array()
	for q in pontos:
		p.append(c + Vector2(float(q[0]), float(q[1])) * r)
	draw_colored_polygon(p, cor)

## Icone da arma entre os nomes (vetorial, sem arestas serrilhadas pesadas).
func _icone(arma: String, c: Vector2, r: float, cor: Color) -> void:
	match arma:
		"missil":
			_poli(c, r, [[-1.0, -0.3], [0.4, -0.3], [1.0, 0.0], [0.4, 0.3], [-1.0, 0.3]], cor)
			_poli(c, r, [[-1.0, -0.3], [-1.35, -0.8], [-0.55, -0.3]], cor)
			_poli(c, r, [[-1.0, 0.3], [-1.35, 0.8], [-0.55, 0.3]], cor)
			_poli(c, r, [[-1.0, -0.15], [-1.6, 0.0], [-1.0, 0.15]], Color(1.0, 0.55, 0.15, cor.a))
		"espingarda":
			for k in [-0.55, 0.55]:
				draw_rect(Rect2(c + Vector2(-0.9, k - 0.3) * r, Vector2(1.5, 0.6) * r), cor)
				draw_rect(Rect2(c + Vector2(0.6, k - 0.3) * r, Vector2(0.4, 0.6) * r), Color(0.9, 0.35, 0.25, cor.a))
		"metralha":
			for k in [-0.7, 0.0, 0.7]:
				draw_rect(Rect2(c + Vector2(-1.0, k - 0.2) * r, Vector2(1.2, 0.4) * r), cor)
				_poli(c, r, [[0.2, k - 0.2], [0.95, k], [0.2, k + 0.2]], cor)
		"chama":
			Poderes.desenhar_icone(self, "em_chamas", c, r * 1.05, Color(1.0, 0.62, 0.15, cor.a))
		"granada":
			Poderes.desenhar_icone(self, "granadas", c, r * 1.05, cor)
		"dentes":
			_poli(c, r, [[-1.0, -0.6], [-0.7, 0.5], [-0.4, -0.6], [-0.1, 0.5], [0.2, -0.6], [0.5, 0.5], [0.8, -0.6], [1.0, -0.6], [1.0, -0.9], [-1.0, -0.9]], cor)
		_: # batida
			var p := PackedVector2Array()
			for i in 16:
				var a := TAU * i / 16.0
				p.append(c + Vector2(cos(a), sin(a)) * r * (1.05 if i % 2 == 0 else 0.5))
			draw_colored_polygon(p, cor)
