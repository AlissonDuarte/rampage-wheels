## Painel da dupla: velocimetro, conta-giros, marcha, vida, municao e barra de nitro.
extends Control

# km/h em que cada marcha comeca
const MARCHAS := [0.0, 22.0, 42.0, 63.0, 86.0, 116.0, 165.0]
const RPM_MAX := 8000.0

var carro: CharacterBody3D
var combate: Node3D
var camera: Camera3D
var marcha := 1
var rpm := 900.0
var kmh := 0.0
var _turbo := 0.0 # 0..1, intensidade do efeito
var _tempo := 0.0

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _process(delta: float) -> void:
	_tempo += delta
	var plano := Vector2(carro.velocity.x, carro.velocity.z)
	kmh = plano.length() * 3.6
	var re: bool = carro.velocidade < -0.5
	# sobe na hora, reduz com folga para a marcha nao ficar piscando
	while marcha < 6 and kmh >= MARCHAS[marcha]:
		marcha += 1
	while marcha > 1 and kmh < MARCHAS[marcha - 1] - 4.0:
		marcha -= 1
	var fracao := clampf((kmh - MARCHAS[marcha - 1]) / (MARCHAS[marcha] - MARCHAS[marcha - 1]), 0.0, 1.0)
	var alvo := lerpf(900.0 if marcha == 1 else 3200.0, 7400.0, fracao)
	if re:
		alvo = lerpf(900.0, 5000.0, clampf(kmh / 33.0, 0.0, 1.0))
	# no ar o motor gira solto
	if not carro.is_on_floor() and Input.is_action_pressed("acelerar"):
		alvo = 7600.0
	rpm = lerpf(rpm, alvo, 1.0 - exp(-14.0 * delta))
	_turbo = move_toward(_turbo, 1.0 if carro.acelerado() else 0.0, delta * (6.0 if carro.acelerado() else 2.0))
	queue_redraw()

func texto_marcha() -> String:
	if carro.velocidade < -0.5:
		return "R"
	if kmh < 1.0:
		return "N"
	return str(marcha)

func _draw() -> void:
	if _turbo > 0.0:
		_riscos()
	var fonte := get_theme_default_font()
	var raio := 96.0
	# embaixo no centro, entre o volante e os pedais
	var escala := 0.74 # menor, para nao cobrir o carro
	var c := Vector2(size.x * 0.5, size.y - (raio + 8) * escala - 8)
	draw_set_transform(c * (1.0 - escala), 0.0, Vector2.ONE * escala)
	var ini := deg_to_rad(135.0)
	var fim := deg_to_rad(405.0)
	draw_circle(c, raio + 8, Color(0.07, 0.08, 0.12, 0.45))
	draw_arc(c, raio + 8, 0, TAU, 64, Color("35e0ff") if carro.acelerado() else Color(1, 1, 1, 0.35), 3.0, true)
	draw_arc(c, raio - 8, ini, fim, 64, Color(1, 1, 1, 0.14), 9.0, true)
	var f := clampf(rpm / RPM_MAX, 0.0, 1.0)
	var cor := Color("3ee07a")
	if f > 0.85:
		cor = Color("ff4a3d")
	elif f > 0.65:
		cor = Color("ffc21f")
	draw_arc(c, raio - 8, ini, lerpf(ini, fim, f), 64, cor, 9.0, true)
	for i in 9:
		var dir := Vector2.from_angle(lerpf(ini, fim, i / 8.0))
		draw_line(c + dir * (raio - 16), c + dir * (raio - 26), Color(1, 1, 1, 0.8), 2.0, true)
		_texto(fonte, c + dir * (raio - 38), str(i), 14, Color("ff6a5e") if i >= 7 else Color.WHITE)
	var agulha := Vector2.from_angle(lerpf(ini, fim, f))
	draw_line(c + agulha * (raio - 48), c + agulha * (raio - 2), Color("ff4a3d"), 4.0, true)
	_texto(fonte, c + Vector2(0, -8), str(roundi(kmh)), 46, Color("35e0ff") if carro.acelerado() else Color.WHITE)
	_texto(fonte, c + Vector2(0, 22), "km/h", 14, Color(1, 1, 1, 0.7))
	_texto(fonte, c + Vector2(0, 52), texto_marcha(), 32, Color("ffc21f"))
	_texto(fonte, c + Vector2(0, raio - 12), "%d rpm" % (roundi(rpm / 100.0) * 100), 13, Color(1, 1, 1, 0.75))
	if carro.acelerado():
		_texto(fonte, c + Vector2(0, -44), "TURBO", 17, Color("35e0ff"))
	_estado(fonte)

## Vida a esquerda, nitro a direita, municao em cima; barras dos alvos e aviso de destruido.
func _estado(fonte: Font) -> void:
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	var dados: Dictionary = carro.MODELOS[carro.modelo]
	var meio := size.x * 0.5
	var vida: float = carro.vida / dados.vida
	var cor := Color("3ee07a") if vida > 0.5 else (Color("ffc21f") if vida > 0.25 else Color("ff4a3d"))
	_barra(fonte, meio - 110.0, vida, cor, "VIDA", str(ceili(carro.vida)))
	_barra(fonte, meio + 92.0, carro.nitro / 100.0, Color("35e0ff"), "NITRO", str(floori(carro.nitro)))
	var caixa := Rect2(meio + 124.0, size.y - 260.0, 144.0, 30.0) # acima do botao de atirar
	draw_rect(caixa, Color(0.07, 0.08, 0.12, 0.6))
	draw_rect(caixa, Color(1, 1, 1, 0.3), false, 2.0)
	var nomes := {"missil": "MÍSSEIS", "canhao": "CANHÃO", "metralha": "BALAS"}
	if carro.recarregando > 0.0:
		var f: float = 1.0 - carro.recarregando / dados.recarga
		draw_rect(Rect2(caixa.position, Vector2(caixa.size.x * f, caixa.size.y)), Color(1.0, 0.54, 0.12, 0.55))
		_texto(fonte, caixa.get_center(), "RECARREGANDO", 15, Color.WHITE)
	else:
		_texto(fonte, caixa.get_center(), "%s %d/%d" % [nomes[dados.arma], carro.municao, dados.municao], 16, Color.WHITE)
	for a in combate.inimigos:
		var topo: Vector3 = a.global_position + Vector3(0, 3.3, 0)
		if a.morto or camera.is_position_behind(topo) or camera.global_position.distance_to(topo) > 90.0:
			continue
		var p := camera.unproject_position(topo)
		draw_rect(Rect2(p + Vector2(-31, -5), Vector2(62, 9)), Color(0.05, 0.05, 0.08, 0.75))
		draw_rect(Rect2(p + Vector2(-29, -3), Vector2(58.0 * a.vida / a.vida_max, 5)), Color("ff4a3d"))
	if carro.morto:
		_texto(fonte, size * Vector2(0.5, 0.34), "DESTRUÍDO", 52, Color("ff6a4d"))
		_texto(fonte, size * Vector2(0.5, 0.34) + Vector2(0, 46), "volta em %d" % ceili(carro.renasce), 24, Color.WHITE)

func _barra(fonte: Font, x: float, fracao: float, cor: Color, rotulo: String, valor: String) -> void:
	var r := Rect2(x, size.y - 146.0, 18.0, 122.0)
	draw_rect(r.grow(3.0), Color(0.07, 0.08, 0.12, 0.6))
	var alto := r.size.y * clampf(fracao, 0.0, 1.0)
	draw_rect(Rect2(r.position.x, r.end.y - alto, r.size.x, alto), cor)
	for i in range(1, 5):
		var y := r.position.y + r.size.y * i / 5.0
		draw_line(Vector2(r.position.x, y), Vector2(r.end.x, y), Color(0, 0, 0, 0.45), 2.0)
	draw_rect(r.grow(3.0), Color(1, 1, 1, 0.3), false, 2.0)
	_texto(fonte, Vector2(r.get_center().x, r.position.y - 13.0), valor, 14, Color.WHITE)
	_texto(fonte, Vector2(r.get_center().x, r.end.y + 13.0), rotulo, 11, cor.lightened(0.3))

func _texto(fonte: Font, centro: Vector2, texto: String, tam: int, cor: Color) -> void:
	var larg := fonte.get_string_size(texto, HORIZONTAL_ALIGNMENT_LEFT, -1, tam).x
	draw_string(fonte, centro + Vector2(-larg * 0.5, tam * 0.36), texto, HORIZONTAL_ALIGNMENT_LEFT, -1, tam, cor)

## Riscos saindo do centro para as bordas, sensacao de velocidade.
func _riscos() -> void:
	var meio := size * 0.5
	var longe := meio.length()
	for i in 46:
		var ang := TAU * i / 46.0 + sin(i * 12.9) * 0.2
		var fase := fposmod(_tempo * 2.4 + sin(i * 78.2) * 3.0, 1.0)
		var r := longe * (0.55 + fase * 0.5)
		var dir := Vector2.from_angle(ang)
		draw_line(meio + dir * r, meio + dir * (r + longe * 0.16), Color(0.85, 0.97, 1.0, 0.45 * _turbo * sin(fase * PI)), 3.0, true)
