## Controles do celular: analogico a esquerda (acelera, freia e vira), botoes a direita
## e pausa no canto. Tudo desenhado aqui. No PC quem vale e controles.gd.
extends Control

const Tela := preload("res://scripts/tela.gd")
const Poderes := preload("res://scripts/poderes.gd")

const RAIO_BASE := 112.0
const RAIO_PINO := 48.0
const ZONA_Y := 0.14 # folga no meio do analogico antes de acelerar/frear
const ZONA_X := 0.10
# nome, raio, cor, rotulo; a posicao sai de centro()
const BOTOES := {
	"atirar": [80.0, Color("ff5a3c"), "ATIRAR"],
	"nitro": [54.0, Color("35e0ff"), "NITRO"],
	"derrapar": [50.0, Color("ffc21f"), "DERRAPAR"],
	"lugar": [48.0, Color("8fe36b"), ""],
	"mirar": [42.0, Color("d9a6ff"), "TRAVAR"],
	"poder": [52.0, Color("ffd23f"), "PODER"],
	"pausa": [34.0, Color("cfe2f5"), ""],
}

var mira: Node
var carro: CharacterBody3D
var placar: Control # tocar no anel do velocimetro abre e fecha o placar
var pausa: Node # so existe na partida aberta pelo menu
var _dedos := {} # id do toque -> nome do botao, "direcao" ou "mira"
var _base := Vector2.ZERO # onde o polegar encostou
var _pino := Vector2.ZERO # -1..1
var _redesenho := 0.0

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func repouso() -> Vector2:
	var m := Tela.margens(self)
	return Vector2(m.x + 186.0, size.y - m.w - 172.0)

func centro(nome: String) -> Vector2:
	var m := Tela.margens(self) # esquerda, topo, direita, baixo
	var canto := Vector2(size.x - m.z, size.y - m.w)
	match nome:
		"atirar": return canto + Vector2(-134, -140)
		"nitro": return canto + Vector2(-312, -96)
		"derrapar": return canto + Vector2(-296, -236)
		"lugar": return canto + Vector2(-108, -318)
		"mirar": return canto + Vector2(-226, -368)
		"poder": return canto + Vector2(-448, -168) # entre o velocimetro e o nitro, sem encostar nos outros
		"pausa": return Vector2(m.x + 46.0, m.y + 46.0)
	return Vector2.ZERO

func visivel(nome: String) -> bool:
	if nome == "mirar":
		return mira.ativa
	if nome == "pausa":
		return pausa != null
	if nome == "poder":
		var pc: Variant = carro.get("poder") if carro != null else null
		return pc != null and not pc.vazio()
	return true

func peca_em(p: Vector2) -> String:
	var achou := ""
	var perto := 14.0 # folga em volta de cada botao
	for nome in BOTOES:
		var sobra: float = p.distance_to(centro(nome)) - BOTOES[nome][0]
		if visivel(nome) and sobra < perto:
			achou = nome
			perto = sobra
	return achou

func _input(event: InputEvent) -> void:
	# Soltar sempre chega, mesmo se o dedo terminar em cima de um popup.
	if event is InputEventScreenTouch and (not event.pressed or event.canceled):
		_soltar(event.index)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		_apertar(event.index, event.position, event.pressed and not event.canceled)
	elif event is InputEventScreenDrag:
		_arrastar(event.index, event.position, event.relative)

func _apertar(id: int, pos: Vector2, apertou: bool) -> void:
	queue_redraw()
	if not apertou:
		_soltar(id)
		return
	var peca := peca_em(pos)
	if peca == "pausa":
		pausa.alternar()
	elif peca == "lugar":
		mira.sentar(not mira.ativa)
	elif peca == "mirar": # um toque trava a mira, outro solta
		if Input.is_action_pressed("mirar"):
			Input.action_release("mirar")
		else:
			Input.action_press("mirar")
	elif peca == "poder": # usa na hora o poder guardado (o carro cuida do resto)
		if carro and carro.has_method("usar_poder"):
			carro.usar_poder()
	elif peca != "":
		_dedos[id] = peca
		Input.action_press(peca)
	elif placar and placar.no_anel(pos):
		placar.alternar()
	elif pos.x < size.x * 0.45 and pos.y > size.y * 0.25:
		if _dedos.values().has("direcao"):
			return
		# o analogico nasce debaixo do polegar, sem sair da tela
		_base = pos.clamp(Vector2.ONE * RAIO_BASE, size - Vector2.ONE * RAIO_BASE)
		_dedos[id] = "direcao"
		_dirigir(pos)
	elif mira.ativa and pos.x >= size.x * 0.45:
		_dedos[id] = "mira"

func _soltar(id: int) -> void:
	if not _dedos.has(id):
		return
	var peca: String = _dedos[id]
	_dedos.erase(id)
	if peca == "direcao":
		_pino = Vector2.ZERO
		for acao in ["acelerar", "frear", "esquerda", "direita"]:
			Input.action_release(acao)
	elif peca != "mira" and not _dedos.values().has(peca):
		Input.action_release(peca)
	queue_redraw()

## iOS pode cancelar toques ao abrir Central de Controle/receber chamada.
func limpar_toques() -> void:
	for id in _dedos.keys():
		_soltar(id)
	_pino = Vector2.ZERO
	if InputMap.has_action("mirar"):
		Input.action_release("mirar")
	queue_redraw()

func _notification(n: int) -> void:
	if n == NOTIFICATION_APPLICATION_PAUSED or n == NOTIFICATION_APPLICATION_FOCUS_OUT:
		limpar_toques()

func _exit_tree() -> void:
	limpar_toques()

func _arrastar(id: int, pos: Vector2, andou: Vector2) -> void:
	var peca: String = _dedos.get(id, "")
	if peca == "direcao":
		_dirigir(pos)
	elif mira.ativa and peca in ["mira", "atirar"]: # polegar direito mira, ate atirando
		mira.mover(andou, mira.SENS_TOQUE)
	queue_redraw() # resposta visual no mesmo frame do toque, sem filtro/atraso novo

func _dirigir(pos: Vector2) -> void:
	_pino = ((pos - _base) / (RAIO_BASE * 0.8)).limit_length(1.0)
	_eixo("direita", "esquerda", _pino.x, ZONA_X, 0.9)
	_eixo("frear", "acelerar", _pino.y, ZONA_Y, 0.65)

## Aperta a acao do lado para onde o pino foi, com a forca proporcional.
func _eixo(mais: String, menos: String, v: float, zona: float, cheio: float) -> void:
	var forca := clampf((absf(v) - zona) / (cheio - zona), 0.0, 1.0)
	var vai := mais if v > 0.0 else menos
	Input.action_release(menos if v > 0.0 else mais)
	if forca > 0.0:
		Input.action_press(vai, forca)
	else:
		Input.action_release(vai)

var _t_coleta_poder := 99.0
var _cor_coleta_poder := Color.WHITE
var _t_recusa_poder := 99.0

## Pulso no botao PODER ao coletar esfera (0.28 s).
func animar_coleta(cor: Color) -> void:
	_cor_coleta_poder = cor
	_t_coleta_poder = 0.0
	queue_redraw()

## Tremida horizontal no botao PODER ao recusar esfera (0.26 s).
func animar_recusa() -> void:
	_t_recusa_poder = 0.0
	queue_redraw()

func _process(delta: float) -> void:
	_t_coleta_poder += delta
	_t_recusa_poder += delta
	if not _dedos.values().has("direcao"):
		_pino = Vector2.ZERO
	_redesenho -= delta
	if _redesenho <= 0.0:
		_redesenho = 1.0 / 30.0 # municao/aneis, inclusive sem toque; eventos redesenham imediatamente
		queue_redraw()

# ---------------------------------------------------------------- desenho

func _draw() -> void:
	_analogico()
	for nome in BOTOES:
		if visivel(nome):
			_botao(nome)

func _analogico() -> void:
	var ativo := _dedos.values().has("direcao")
	var c := _base if ativo else repouso()
	var a := 1.0 if ativo else 0.72
	var ciano := Color("35e0ff")
	draw_circle(c, RAIO_BASE, Color(0.05, 0.08, 0.14, 0.42 * a))
	draw_arc(c, RAIO_BASE, 0, TAU, 72, Color(ciano, 0.75 * a), 3.0, true)
	draw_arc(c, RAIO_BASE - 9.0, 0, TAU, 72, Color(1, 1, 1, 0.12 * a), 1.5, true)
	# setas: cima acelera, baixo freia/re, lados viram
	for d in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		var p: Vector2 = c + d * (RAIO_BASE - 24.0)
		var lado := Vector2(-d.y, d.x)
		var aceso := _pino.dot(d) > 0.3
		var cor := Color("ffc21f") if aceso else Color(1, 1, 1, 0.55 * a)
		draw_polyline([p - d * 6.0 + lado * 12.0, p + d * 7.0, p - d * 6.0 - lado * 12.0], cor, 4.0, true)
	var pino := c + _pino * RAIO_BASE * 0.62
	draw_circle(pino + Vector2(0, 4), RAIO_PINO, Color(0, 0, 0, 0.3 * a))
	draw_circle(pino, RAIO_PINO, Color(0.11, 0.17, 0.27, 0.92 * a))
	draw_arc(pino, RAIO_PINO, 0, TAU, 48, Color(ciano, a), 3.0, true)
	draw_circle(pino, RAIO_PINO * 0.42, Color(ciano, 0.35 * a))

func _botao(nome: String) -> void:
	var dado: Array = BOTOES[nome]
	var cor: Color = dado[1]
	var apertado := _dedos.values().has(nome) or (nome == "mirar" and Input.is_action_pressed("mirar"))
	var c := centro(nome)
	var r: float = dado[0] * (0.93 if apertado else 1.0)
	var pc: Variant = carro.get("poder") if carro != null else null
	var tem_poder: bool = pc != null and not pc.vazio()
	if nome == "poder" and tem_poder:
		cor = Poderes.cor(str(pc.categoria()))
	if nome == "poder" and _t_recusa_poder < 0.26:
		var ur := _t_recusa_poder / 0.26
		c.x += sin(ur * TAU * 2.0) * 5.0 * (1.0 - ur)
	if nome == "poder" and _t_coleta_poder < 0.28:
		var uc := _t_coleta_poder / 0.28
		var esc := lerpf(1.0, 1.22, uc / 0.35) if uc < 0.35 else lerpf(1.22, 1.0, (uc - 0.35) / 0.65)
		r *= esc
		draw_arc(c, float(dado[0]) + 18.0 * uc, 0, TAU, 48, Color(_cor_coleta_poder.lightened(0.35), 0.9 * (1.0 - uc)), 3.0, true)
	var apagado: bool = (nome == "nitro" and carro.nitro < 1.0) or (nome == "poder" and not tem_poder)
	if apagado:
		cor = cor.lerp(Color(0.5, 0.55, 0.62), 0.7)
	draw_circle(c + Vector2(0, 5), r, Color(0, 0, 0, 0.28))
	draw_circle(c, r, Color(cor, 0.62) if apertado else Color(0.05, 0.08, 0.14, 0.6))
	draw_circle(c, r - 7.0, Color(cor, 0.16))
	draw_arc(c, r, 0, TAU, 72, Color(cor, 0.9), 3.0, true)
	draw_arc(c, r - 7.0, PI * 1.15, PI * 1.85, 24, Color(1, 1, 1, 0.3), 2.0, true)
	var rotulo: String = dado[2]
	var subiu := Vector2(0, -r * 0.14)
	match nome:
		"atirar":
			_icone_municao(c + Vector2(0, -r * 0.34), r * 0.22)
			_arma(c, r)
			rotulo = ""
		"nitro":
			_icone_raio(c + subiu, r * 0.36, Color.WHITE)
			_medidor(c, r + 8.0, carro.nitro / 100.0, cor)
		"derrapar":
			_icone_derrapa(c + subiu, r * 0.36, Color.WHITE)
		"lugar":
			_icone_alvo(c + Vector2(0, -r * 0.3), r * 0.26, Color.WHITE)
			_texto(c + Vector2(0, r * 0.24), "MIRA", 12, Color.WHITE)
			_texto(c + Vector2(0, r * 0.56), "MANUAL" if mira.ativa else "AUTO", 14, cor)
		"mirar":
			_icone_cadeado(c + subiu, r * 0.36, apertado)
		"poder":
			if tem_poder:
				# Cor da categoria + icone proprio do poder + nome no rotulo (daltonismo).
				Poderes.desenhar_icone(self, str(pc.id), c + Vector2(0, -r * 0.22), r * 0.42, Color.WHITE)
				if pc.ativo:
					rotulo = "%.1f s" % float(pc.restante)
				if pc.reserva != "": # selo da esfera reserva, na beirada do botao
					var cr := Poderes.cor(str(Poderes.PODERES[pc.reserva].categoria))
					var b := c + Vector2(-r, -r) * 0.74
					draw_circle(b, 17.0, Poderes.FUNDO_ICONE)
					draw_arc(b, 17.0, 0, TAU, 32, cr, 2.5, true)
					Poderes.desenhar_icone(self, str(pc.reserva), b, 10.5, Color.WHITE)
			else:
				_texto(c + Vector2(0, -r * 0.1), "?", 30, Color(1, 1, 1, 0.45))
		"pausa":
			for x in [-7.0, 7.0]:
				draw_rect(Rect2(c + Vector2(x - 3.5, -12), Vector2(7, 24)), Color.WHITE)
	if rotulo != "":
		_texto(c + Vector2(0, r * 0.52), rotulo, clampi(int(r * 0.27), 12, 18), Color.WHITE)

## Anel de municao em volta do gatilho, a contagem e a troca de pente.
func _arma(c: Vector2, r: float) -> void:
	var dados: Dictionary = carro.MODELOS[carro.modelo]
	var recarga: float = carro.recarga_feita()
	var cheio: int = dados.municao * dados.pentes
	_medidor(c, r + 9.0, float(carro.municao) / cheio, Color.WHITE)
	if carro.municao <= 0 and recarga > 0.0:
		_medidor(c, r + 9.0, recarga, Color("ffc21f"))
		_texto(c + Vector2(0, r * 0.2), "RECARGA", 19, Color("ffc21f"))
	else:
		_texto(c + Vector2(0, r * 0.2), str(carro.municao), 32, Color.WHITE)
	_texto(c + Vector2(0, r * 0.56), "minas" if dados.arma == "mina" else "reserva %d" % carro.reserva_total(), 13, Color(1, 1, 1, 0.75))

func _medidor(c: Vector2, raio: float, fracao: float, cor: Color) -> void:
	draw_arc(c, raio, 0, TAU, 72, Color(0, 0, 0, 0.4), 6.0, true)
	if fracao > 0.001:
		draw_arc(c, raio, -PI * 0.5, -PI * 0.5 + TAU * clampf(fracao, 0.0, 1.0), 72, cor, 6.0, true)

func _texto(onde: Vector2, texto: String, tam: int, cor: Color) -> void:
	var fonte := get_theme_default_font()
	var larg := fonte.get_string_size(texto, HORIZONTAL_ALIGNMENT_LEFT, -1, tam).x
	var p := onde + Vector2(-larg * 0.5, tam * 0.36)
	draw_string_outline(fonte, p, texto, HORIZONTAL_ALIGNMENT_LEFT, -1, tam, 5, Color(0, 0, 0, 0.7))
	draw_string(fonte, p, texto, HORIZONTAL_ALIGNMENT_LEFT, -1, tam, cor)

func _icone_alvo(c: Vector2, r: float, cor: Color) -> void:
	draw_arc(c, r * 0.72, 0, TAU, 32, cor, 3.0, true)
	draw_circle(c, 3.0, cor)
	for d in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		draw_line(c + d * r * 0.45, c + d * r * 1.15, cor, 3.0, true)

func _icone_raio(c: Vector2, r: float, cor: Color) -> void:
	var pts := PackedVector2Array()
	for v in [Vector2(0.15, -1.1), Vector2(-0.65, 0.15), Vector2(-0.05, 0.15), Vector2(-0.2, 1.1), Vector2(0.65, -0.2), Vector2(0.05, -0.2)]:
		pts.append(c + v * r)
	draw_colored_polygon(pts, cor)

## Duas marcas de pneu em S.
func _icone_derrapa(c: Vector2, r: float, cor: Color) -> void:
	for lado in [-0.45, 0.45]:
		var pts := PackedVector2Array()
		for i in 17:
			var t := i / 16.0
			pts.append(c + Vector2(lado + sin(t * TAU) * 0.35, t * 2.0 - 1.0) * r)
		draw_polyline(pts, cor, 4.0, true)

## Tres projeteis lado a lado.
func _icone_municao(c: Vector2, r: float) -> void:
	for i in [-1, 0, 1]:
		var p := c + Vector2(i * r * 0.85, absf(i) * r * 0.25)
		draw_rect(Rect2(p + Vector2(-r * 0.27, -r * 0.35), Vector2(r * 0.54, r * 1.15)), Color.WHITE)
		draw_circle(p + Vector2(0, -r * 0.35), r * 0.27, Color.WHITE)

func _icone_cadeado(c: Vector2, r: float, fechado: bool) -> void:
	draw_rect(Rect2(c + Vector2(-r * 0.75, -r * 0.1), Vector2(r * 1.5, r * 1.05)), Color.WHITE)
	var alca := c + Vector2(0 if fechado else r * 0.5, -r * 0.15)
	draw_arc(alca, r * 0.5, PI, TAU, 20, Color.WHITE, 3.5, true)
