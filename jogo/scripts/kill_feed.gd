## Kill feed v3 (SPEC_HUD): ate 3 abates empilhados abaixo do minimapa (barras azul x vermelha com anel e retrato do carro,
## icone da arma no losango central) e, para o jogador, o aviso de sequencia: banner de metal com a caveira em chamas
## (neon pulsando, brilho varrendo e raios) mais a faixa dourada "SEQUENCIA xN" com o retrato do carro.
## Sequencia de adversario (ALERTA_MIN em diante): faixa vermelha com o nome de quem esta matando. Os dois casos tem locutor.
## So aparencia: quem avisa e combate.gd. Arte em hud/kf3 (cortada por arte/kill_feed_v3_assets.py).
extends Control

const Tela := preload("res://scripts/tela.gd")
const KF := "res://hud/kf3/"
const BARRA_AV := preload("res://hud/kf3/barra_azul_vermelha.png") # 760 x 108
const BARRA_VA := preload("res://hud/kf3/barra_vermelha_azul.png") # 760 x 107
const BANNER := preload("res://hud/kf3/banner_equipe.png") # 1000 x 338
const BADGE := preload("res://hud/kf3/badge_sequencia.png") # 900 x 227
const ARMAS := {
	"missil": preload("res://hud/kf3/arma_missil.png"),
	"espingarda": preload("res://hud/kf3/arma_espingarda.png"),
	"metralha": preload("res://hud/kf3/arma_metralha.png"),
	"chama": preload("res://hud/kf3/arma_chama.png"),
	"batida": preload("res://hud/kf3/arma_batida.png"),
	"mina": preload("res://hud/kf3/arma_mina.png"), # arte/tanuki/icones.gd
	"serra": preload("res://hud/kf3/arma_serra.png"), # Tanuki
	"granada": preload("res://hud/kf3/arma_granada.png"),
}
## Retrato de cada carro (indice = carro.modelo): as miniaturas da garagem, recortadas em circulo.
const RETRATOS := [preload("res://menu/carro.png"), preload("res://menu/tanque.png"),
	preload("res://menu/interceptador.png"), preload("res://menu/razor.png"), preload("res://menu/tanuki.png")]

const MAXIMO := 3
const DURA := 4.0 # s na tela
const ENTRA := 0.22
const SOME := 0.25
const AVISO_DURA := 3.0 # entra 0.2 s, fica 2.6 s, recolhe 0.2 s
const BARRA_W := 760.0 # unidades da arte da barra
const ALERTA_MIN := 3 # abates seguidos para anunciar
const ALERTA_DURA := 3.0
## Gravacoes do locutor com efeito de impacto (ElevenLabs): sons/locutor/meu_N.ogg e rival_N.ogg.
const FALAS := [2, 3, 4, 5, 6, 7, 10] # o 2 so tem a versao "meu"
const OURO := Color("ffd25a")
const CIANO := Color("3fbcff")

var combate: Node3D
var carro: CharacterBody3D
var entradas: Array = [] # {assassino, vitima, ini_a, ini_v, arma, lado, tag, idade}
var sequencia := {} # carro -> abates seguidos sem morrer
var aviso := {} # {frase, n, idade}: o grande, so do jogador
var alerta := {} # {quem, nome, mod, frase, n, idade}: sequencia de um adversario
var _voz: AudioStreamPlayer
var _raios: Array = []
var _relogio := 0.0
var _troca_raio := 0.0
var _fonte: Font
var _brilho: Control # camada aditiva (neon, brilho, raios, brasas)

## Frase de cada tamanho de sequencia (1 = abate comum, sem frase).
static func frase(n: int) -> String:
	if n < 2:
		return ""
	return ["", "", "DOUBLE KILL!", "TRIPLE KILL!", "QUADRA KILL!", "PENTA KILL!", "UNSTOPPABLE!", "GODLIKE!", "GODLIKE!", "GODLIKE!"][n] if n < 10 else "LEGENDARY!"

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# fonte arcade: a padrao, em negrito e inclinada
	var f := FontVariation.new()
	f.base_font = ThemeDB.fallback_font
	f.variation_embolden = 0.55
	f.variation_transform = Transform2D(Vector2(1.0, 0.0), Vector2(-0.2, 1.0), Vector2.ZERO)
	_fonte = f
	_brilho = Control.new()
	_brilho.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_brilho.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var m := CanvasItemMaterial.new()
	m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_brilho.material = m
	_brilho.draw.connect(_desenhar_brilho)
	add_child(_brilho)
	_voz = AudioStreamPlayer.new() # no Master: o atordoamento nao abafa o locutor
	add_child(_voz)

## Fala do locutor para o tamanho da sequencia ("" = este abate nao tem fala).
static func fala(n: int, meu: bool) -> String:
	if not FALAS.has(n):
		return ""
	return "res://sons/locutor/%s_%d.ogg" % ["meu" if meu else "rival", n]

## Fala nova substitui a que esta tocando: a sequencia mais recente e a que importa.
func _falar(n: int, meu: bool) -> void:
	var caminho := fala(n, meu)
	if caminho == "" or _voz == null:
		return
	_voz.stream = load(caminho)
	_voz.play()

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
	if not alerta.is_empty() and alerta.quem == vitima:
		alerta = {} # quem estava em sequencia caiu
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
		_falar(n, true)
	elif assassino != carro and n >= ALERTA_MIN:
		alerta = {"quem": assassino, "nome": _nome(assassino), "mod": _modelo(assassino), "frase": frase(n), "n": n, "idade": 0.0}
		_falar(n, false)

func limpar() -> void:
	entradas.clear()
	sequencia.clear()
	aviso = {}
	alerta = {}
	if _voz != null:
		_voz.stop()
	queue_redraw()

func _process(delta: float) -> void:
	var ativo := not entradas.is_empty() or not aviso.is_empty() or not alerta.is_empty()
	_relogio += delta
	for e in entradas:
		e.idade += delta
	entradas = entradas.filter(func(e): return e.idade < DURA + SOME)
	if not aviso.is_empty():
		aviso.idade += delta
		_troca_raio -= delta
		if _troca_raio <= 0.0:
			_troca_raio = 1.0 / 15.0 # 15 quadros por segundo, como pede a spec
			_sortear_raios()
		if aviso.idade > AVISO_DURA:
			aviso = {}
	if not alerta.is_empty():
		alerta.idade += delta
		if alerta.idade > ALERTA_DURA:
			alerta = {}
	if ativo:
		queue_redraw()
		_brilho.queue_redraw()

## Raios ciano que saltam das asas ate a caveira (em unidades do banner 1000 x 338).
func _sortear_raios() -> void:
	_raios.clear()
	for lado in [-1.0, 1.0]:
		for k in 2:
			if randf() < 0.25:
				continue
			var pts := PackedVector2Array()
			var x0: float = 500.0 + lado * (350.0 - k * 60.0)
			var y0 := 128.0 - k * 16.0
			var x1: float = 500.0 + lado * 120.0
			var y1 := 70.0 - k * 6.0
			var n := 9
			for q in n + 1:
				var t := float(q) / n
				var folga := 0.0 if q == 0 or q == n else (randf() - 0.5) * 34.0
				pts.append(Vector2(lerpf(x0, x1, t) + (randf() - 0.5) * 8.0, lerpf(y0, y1, t) + folga))
			_raios.append(pts)

# ---------------------------------------------------------------- desenho

static func _ease_back(t: float) -> float:
	t = clampf(t, 0.0, 1.0) - 1.0
	return 1.0 + 2.70158 * t * t * t + 1.70158 * t * t

## Volta de escala 1.35 -> 1.0 em 0.2 s (TRANS_EXPO, EASE_OUT).
static func _punch(t: float) -> float:
	var u := clampf(t / 0.2, 0.0, 1.0)
	var e := 1.0 if u >= 1.0 else 1.0 - pow(2.0, -10.0 * u)
	return lerpf(1.35, 1.0, e)

func _draw() -> void:
	var toque := Tela.toque()
	var w := 300.0 if toque else 400.0
	var k := w / BARRA_W
	var dir := size.x - 12.0 - (Tela.margens(self).z - 12.0 if toque else 0.0)
	var y := 12.0 + 190.0 + 14.0 # abaixo do minimapa (Minimapa.MARGEM + TAM)
	var mini: Variant = get_parent().get_node_or_null("Minimapa")
	if mini != null:
		y = (mini as Control).offset_bottom + 12.0
	for e in entradas:
		_linha(e, dir, y, k)
		y += 108.0 * k + 6.0
	if not aviso.is_empty():
		_aviso(self, false)
	if not alerta.is_empty():
		_alerta()

## Faixa vermelha "NOME: IMPARAVEL!" no alto da tela; desce quando o aviso do jogador esta na frente.
func _alerta() -> void:
	var toque := Tela.toque()
	var i: float = alerta.idade
	var alfa := clampf((ALERTA_DURA - i) / 0.2, 0.0, 1.0) * clampf(i / 0.1, 0.0, 1.0)
	var bw := clampf(size.x * (0.30 if toque else 0.26), 270.0, 460.0)
	var k := bw / 460.0
	var topo := size.y * (0.15 if toque else 0.07)
	if not aviso.is_empty():
		var g := _geo()
		topo = g.pos2.y - g.tremor.y + 114.0 * g.k2 + 8.0
	draw_set_transform(Vector2(size.x * 0.5, topo + 38.0 * k), 0.0, Vector2.ONE * _punch(i) * k)
	var caixa := Rect2(-230.0, -38.0, 460.0, 76.0)
	draw_rect(caixa, Color(0.36, 0.05, 0.05, 0.9 * alfa))
	draw_rect(caixa, Color(1.0, 0.28, 0.2, (0.7 + 0.3 * sin(_relogio * 9.0)) * alfa), false, 3.0)
	_retrato(Vector2(-188.0, 0.0), 30.0, str(alerta.nome).substr(0, 1), alfa, alerta.mod, Color("5a1414"))
	_nome_txt(self, Vector2(-146.0, -14.0), "%s: %s" % [alerta.nome, alerta.frase], 30, 362.0, false, alfa)
	_nome_txt(self, Vector2(-146.0, 18.0), "%d abates seguidos" % alerta.n, 20, 362.0, false, alfa)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

## Texto com contorno escuro e sombra; cabe na largura `maxw` (reduz a fonte se preciso).
func _nome_txt(ci: CanvasItem, pos: Vector2, texto: String, tam: int, maxw: float, alinhar_dir: bool, alfa: float) -> void:
	var l: float = _fonte.get_string_size(texto, HORIZONTAL_ALIGNMENT_LEFT, -1, tam).x
	if l > maxw:
		tam = maxi(int(tam * maxw / l), 8)
		l = _fonte.get_string_size(texto, HORIZONTAL_ALIGNMENT_LEFT, -1, tam).x
	var base := Vector2(pos.x - l if alinhar_dir else pos.x, pos.y + tam * 0.36)
	ci.draw_string(_fonte, base + Vector2(2, 2), texto, HORIZONTAL_ALIGNMENT_LEFT, -1, tam, Color(0, 0, 0, 0.65 * alfa))
	ci.draw_string_outline(_fonte, base, texto, HORIZONTAL_ALIGNMENT_LEFT, -1, tam, 3, Color("0b0f14", alfa))
	ci.draw_string(_fonte, base, texto, HORIZONTAL_ALIGNMENT_LEFT, -1, tam, Color(1, 1, 1, alfa))

## Uma linha do feed: barra azul x vermelha (a de quem importa para o jogador), retratos nos aneis e a arma no losango.
func _linha(e: Dictionary, dir: float, y: float, k: float) -> void:
	var t: float = e.idade
	var entrada := _ease_back(t / ENTRA)
	var alfa := clampf(t / (ENTRA * 0.6), 0.0, 1.0) * clampf((DURA + SOME - t) / SOME, 0.0, 1.0)
	var sobe := 0.0
	if t > DURA:
		sobe = -(t - DURA) / SOME * 10.0
	var x0 := dir - BARRA_W * k + (1.0 - entrada) * 120.0
	var o := Vector2(x0, y + sobe)
	var barra: Texture2D = BARRA_VA if e.lado == "morri" else BARRA_AV
	var cam := Color(1, 1, 1, alfa)
	draw_texture_rect(barra, Rect2(o, Vector2(BARRA_W, barra.get_height()) * k), false, cam)
	var cy := barra.get_height() * 0.5
	var ca := o + Vector2(85.0, cy) * k
	var cv := o + Vector2(678.0, cy) * k
	_retrato(ca, 38.0 * k, e.ini_a, alfa, e.mod_a, Color("0f2d6b") if e.lado != "morri" else Color("5a1414"))
	_retrato(cv, 38.0 * k, e.ini_v, alfa, e.mod_v, Color("5a1414") if e.lado != "morri" else Color("0f2d6b"))
	var tam := int(40.0 * k)
	_nome_txt(self, o + Vector2(134.0, cy) * k, e.assassino, tam, 186.0 * k, false, alfa)
	_nome_txt(self, o + Vector2(630.0, cy) * k, e.vitima, tam, 186.0 * k, true, alfa)
	# arma no losango central; clarao branco logo que o abate entra (0.08 s)
	var cm := o + Vector2(380.0, cy) * k
	var arma: Texture2D = ARMAS.get(e.arma, ARMAS.batida)
	var lado_i := 92.0 * k
	var clarao := clampf(1.0 - t / 0.08, 0.0, 1.0)
	if clarao > 0.0:
		draw_circle(cm, lado_i * 0.62, Color(1, 1, 1, 0.75 * clarao * alfa))
	var r_i := Vector2(lado_i, lado_i * arma.get_height() / arma.get_width())
	draw_texture_rect(arma, Rect2(cm - r_i * 0.5, r_i), false, cam)

func _retrato(c: Vector2, r: float, ini: String, alfa: float, modelo: int, fundo: Color) -> void:
	draw_circle(c, r, Color(fundo, alfa))
	if modelo >= 0 and modelo < RETRATOS.size():
		_foto_carro(c, r, modelo, alfa)
		return
	var tam := int(r * 1.1)
	var l := _fonte.get_string_size(ini, HORIZONTAL_ALIGNMENT_LEFT, -1, tam).x
	_nome_txt(self, c + Vector2(-l * 0.5, 0.0), ini, tam, r * 1.6, false, alfa)

## Miniatura do carro dentro de um circulo de raio r (poligono com UV).
func _foto_carro(c: Vector2, r: float, modelo: int, alfa: float) -> void:
	var tex: Texture2D = RETRATOS[modelo]
	var ux := 0.5 * minf(tex.get_height() / float(tex.get_width()), 1.0) * 0.98
	var pts := PackedVector2Array()
	var uvs := PackedVector2Array()
	for q in 24:
		var a := TAU * q / 24.0
		pts.append(c + Vector2(cos(a), sin(a)) * r)
		uvs.append(Vector2(0.5 + cos(a) * ux, 0.5 + sin(a) * 0.49))
	draw_colored_polygon(pts, Color(1, 1, 1, alfa), uvs, tex)

## Geometria do aviso (a mesma para a camada normal e para a aditiva).
func _geo() -> Dictionary:
	var toque := Tela.toque()
	var i: float = aviso.idade
	var bw := clampf(size.x * (0.34 if toque else 0.30), 300.0, 520.0)
	var k := bw / 1000.0
	var topo := size.y * (0.15 if toque else 0.07) # no celular a barra de vida e a dica ficam no topo
	var alfa := clampf((AVISO_DURA - i) / 0.2, 0.0, 1.0) * clampf(i / 0.1, 0.0, 1.0)
	var esc := Vector2.ONE * _punch(i)
	if i > AVISO_DURA - 0.2: # recolhe no eixo Y
		esc.y = clampf((AVISO_DURA - i) / 0.2, 0.0, 1.0)
	var tremor := Vector2.ZERO
	if i < 0.15:
		tremor = Vector2(randf() - 0.5, randf() - 0.5) * 8.0 * (1.0 - i / 0.15)
	return {"k": k, "alfa": alfa, "esc": esc, "tremor": tremor,
		"pos": Vector2(size.x * 0.5, topo + 236.0 * k) + tremor, "i": i,
		"k2": bw * 0.74 / 900.0, "pos2": Vector2(size.x * 0.5, topo + (338.0 - 16.0) * k + 114.0 * bw * 0.74 / 900.0) + tremor}

## Camada normal (aditivo falso) ou aditiva (neon, brilho, raios e brasas).
func _aviso(ci: CanvasItem, aditivo: bool) -> void:
	var g := _geo()
	var k: float = g.k
	var alfa: float = g.alfa
	var i: float = g.i
	var cm := Color(1, 1, 1, alfa)
	var o := Vector2(500.0, 236.0) # centro do painel do banner
	ci.draw_set_transform(g.pos, 0.0, g.esc * k)
	if not aditivo:
		ci.draw_texture_rect(BANNER, Rect2(-o, Vector2(1000, 338)), false, cm)
		_frase(ci, aviso.frase, 880.0, 116, Vector2(0.0, 0.0), alfa)
	else:
		# neon: o proprio banner, em ciano, pulsando entre 0.85 e 1.4
		var pulso := 0.85 + 0.55 * (0.5 + 0.5 * sin(_relogio * 4.5))
		ci.draw_texture_rect(BANNER, Rect2(-o, Vector2(1000, 338)), false, Color(0.25, 0.65, 1.0, 0.2 * pulso * alfa))
		# brilho diagonal que varre o painel da esquerda para a direita a cada 2.5 s
		var fase := fposmod(_relogio, 2.5) / 2.5
		var xs := lerpf(-470.0, 470.0, fase)
		var painel := Rect2(-430.0, -64.0, 860.0, 132.0)
		var pts := PackedVector2Array()
		for q in [Vector2(xs - 40, painel.position.y), Vector2(xs + 20, painel.position.y), Vector2(xs - 20, painel.end.y), Vector2(xs - 80, painel.end.y)]:
			pts.append(Vector2(clampf(q.x, painel.position.x, painel.end.x), q.y))
		ci.draw_colored_polygon(pts, Color(0.56, 0.89, 1.0, 0.35 * alfa))
		# raios laterais: nucleo branco com halo ciano
		for r in _raios:
			var p := PackedVector2Array()
			for q in r:
				p.append(q - o)
			ci.draw_polyline(p, Color(CIANO, 0.22 * alfa), 12.0, true)
			ci.draw_polyline(p, Color(0.36, 0.88, 1.0, 0.8 * alfa), 5.0, true)
			ci.draw_polyline(p, Color(1, 1, 1, 0.95 * alfa), 2.0, true)
		# brasas subindo da caveira
		for e in 14:
			var f := fposmod(_relogio * 0.8 + e * 0.173, 1.0)
			var px := 500.0 + sin(e * 7.3 + _relogio * 2.0) * (50.0 + 70.0 * f)
			var py := 120.0 - f * 120.0
			ci.draw_circle(Vector2(px, py) - o, 4.0 * (1.0 - f) + 1.0, Color(1.0, 0.55 + 0.3 * f, 0.1, (1.0 - f) * alfa))
	# faixa dourada da sequencia, logo abaixo (entra um instante depois)
	if i < 0.14:
		ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		return
	var at := i - 0.14
	var k2: float = g.k2
	var esc2 := Vector2.ONE * _punch(at)
	if i > AVISO_DURA - 0.2:
		esc2.y = g.esc.y
	ci.draw_set_transform(g.pos2, 0.0, esc2 * k2)
	var o2 := Vector2(450.0, 114.0)
	if not aditivo:
		ci.draw_texture_rect(BADGE, Rect2(-o2, Vector2(900, 227)), false, cm)
		var mod: int = _modelo(carro)
		if mod >= 0 and mod < RETRATOS.size():
			ci.draw_circle(Vector2(176.0, 113.0) - o2, 72.0, Color(0.12, 0.2, 0.36, alfa))
			_foto_carro(Vector2(176.0, 113.0) - o2, 72.0, mod, alfa)
		_texto_seq(ci, "SEQUÊNCIA x%d!" % aviso.n, Vector2(543.0, 114.0) - o2, 520.0, 82, alfa)
	else:
		for e in 10:
			var f := fposmod(_relogio * 0.9 + e * 0.231, 1.0)
			var px := 250.0 + e * 62.0 + sin(e * 5.1 + _relogio * 2.5) * 20.0
			var py := 100.0 - f * 90.0
			ci.draw_circle(Vector2(px, py) - o2, 4.0 * (1.0 - f) + 1.0, Color(1.0, 0.45 + 0.4 * f, 0.1, (1.0 - f) * alfa))
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if aditivo:
		return

## Titulo do banner: ambar (#FFB01A) com reflexo claro (#FFF4C2) em cima, contorno #12161E e brilho ambar.
func _frase(ci: CanvasItem, txt: String, maxw: float, tam: int, centro: Vector2, alfa: float) -> void:
	var l: float = _fonte.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, tam).x
	if l > maxw:
		tam = int(tam * maxw / l)
		l = _fonte.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, tam).x
	var base := centro + Vector2(-l * 0.5, tam * 0.34)
	ci.draw_string_outline(_fonte, base, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, tam, 26, Color(1.0, 0.55, 0.05, 0.25 * alfa))
	ci.draw_string_outline(_fonte, base, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, tam, 12, Color("12161e", alfa))
	ci.draw_string(_fonte, base, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, tam, Color("ffb01a", alfa))
	ci.draw_string(_fonte, base + Vector2(0, -tam * 0.06), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, tam, Color("fff4c2", 0.6 * alfa))

## Texto da sequencia: #FFF8DC com contorno #5C1D00.
func _texto_seq(ci: CanvasItem, txt: String, centro: Vector2, maxw: float, tam: int, alfa: float) -> void:
	var l: float = _fonte.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, tam).x
	if l > maxw:
		tam = int(tam * maxw / l)
		l = _fonte.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, tam).x
	var base := centro + Vector2(-l * 0.5, tam * 0.34)
	ci.draw_string_outline(_fonte, base, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, tam, 10, Color("5c1d00", alfa))
	ci.draw_string(_fonte, base, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, tam, Color("fff8dc", alfa))

func _desenhar_brilho() -> void:
	if not aviso.is_empty():
		_aviso(_brilho, true)
