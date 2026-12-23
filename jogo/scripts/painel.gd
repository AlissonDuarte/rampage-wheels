## Painel da dupla: velocimetro, conta-giros, marcha, barras de vida, pente e nitro.
extends Control

const Tela := preload("res://scripts/tela.gd")
const Poderes := preload("res://scripts/poderes.gd")

# km/h em que cada marcha comeca
const MARCHAS := [0.0, 22.0, 42.0, 63.0, 86.0, 116.0, 165.0]
const RPM_MAX := 8000.0

var carro: CharacterBody3D
var mira: Node
var marcha := 1
var rpm := 900.0
var kmh := 0.0
var _turbo := 0.0 # 0..1, intensidade do efeito
var _tempo := 0.0
var _t_coleta := 99.0
var _cor_coleta := Color.WHITE
var _t_recusa := 99.0

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _process(delta: float) -> void:
	_tempo += delta
	_t_coleta += delta
	_t_recusa += delta
	var plano := Vector2(carro.velocity.x, carro.velocity.z)
	kmh = plano.length() * 3.6
	marcha = carro.marcha
	rpm = carro.rpm
	_turbo = move_toward(_turbo, 1.0 if carro.acelerado() else 0.0, delta * (6.0 if carro.acelerado() else 2.0))
	queue_redraw()

func texto_marcha() -> String:
	if carro.velocidade < -0.5:
		return "R"
	if kmh < 1.0:
		return "N"
	return str(marcha)

const RAIO := 96.0
const ESCALA := 0.74 # menor, para nao cobrir o carro

## Centro do velocimetro na tela: embaixo no centro, entre o volante e os pedais (o anel do placar usa o mesmo ponto).
func centro_velocimetro() -> Vector2:
	return Vector2(size.x * 0.5, size.y - (RAIO + 8) * ESCALA - (16.0 + Tela.margens(self).w if Tela.toque() else 38.0)) # sobra o rodape para o nitro

func _draw() -> void:
	if _turbo > 0.0:
		_riscos()
	var fonte := get_theme_default_font()
	var raio := RAIO
	var escala := ESCALA
	var c := centro_velocimetro()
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

## Vida a esquerda, pente a direita, nitro deitado embaixo e o aviso de destruido.
func _estado(fonte: Font) -> void:
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	var dados: Dictionary = carro.MODELOS[carro.modelo]
	var meio := size.x * 0.5
	var vida: float = carro.vida / dados.vida
	var cor := Color("3ee07a") if vida > 0.5 else (Color("ffc21f") if vida > 0.25 else Color("ff4a3d"))
	if Tela.toque():
		_estado_toque(fonte, vida, cor, meio)
		return
	_barra(fonte, meio - 110.0, vida, cor, "VIDA", str(ceili(carro.vida)))
	# pente: tiros carregados (embaixo, a reserva); enquanto troca, um preenchimento fraco sobe
	var cheio: int = dados.municao * dados.pentes
	var x := meio + 92.0
	_barra(fonte, x, float(carro.municao) / cheio, Color.WHITE, "MINAS" if dados.arma == "mina" else str(carro.reserva_total()), str(carro.municao), cheio if cheio <= 16 else 5)
	var feita: float = carro.recarga_feita()
	if feita > 0.0:
		var alto := 122.0 * feita
		draw_rect(Rect2(x, size.y - 54.0 - alto, 18.0, alto), Color(1, 1, 1, 0.28))
	if mira.ativa and not carro.morto and dados.arma != "mina": # o Tanuki nao mira: solta minas atras
		_mira()
	if mira.aviso > 0.0:
		var lugar := "ATIRADOR" if mira.ativa else "MOTORISTA (mira automática)"
		_texto(fonte, Vector2(meio, 34.0), lugar + ("  ·  botão direito trava a mira" if mira.ativa else "") + "  ·  E troca de lugar  ·  segure Tab: placar", 18, Color(1, 1, 1, minf(mira.aviso, 1.0)))
	_nitro(fonte, meio)
	_poder(fonte)
	if carro.morto:
		_texto(fonte, size * Vector2(0.5, 0.34), "DESTRUÍDO", 52, Color("ff6a4d"))
		_texto(fonte, size * Vector2(0.5, 0.34) + Vector2(0, 46), "volta em %d" % ceili(carro.renasce), 24, Color.WHITE)

## No celular a municao e o nitro ficam nos botoes: aqui so a vida, grande, no topo.
func _estado_toque(fonte: Font, vida: float, cor: Color, meio: float) -> void:
	var topo := Tela.margens(self).y + 6.0
	var r := Rect2(meio - 190.0, topo, 380.0, 26.0)
	draw_style_box(_caixa(Color(0.05, 0.08, 0.14, 0.7), Color(1, 1, 1, 0.35)), r.grow(4.0))
	if vida > 0.0:
		draw_style_box(_caixa(cor.darkened(0.25), cor), Rect2(r.position, Vector2(r.size.x * clampf(vida, 0.03, 1.0), r.size.y)))
	for i in range(1, 10):
		var x := r.position.x + r.size.x * i / 10.0
		draw_line(Vector2(x, r.position.y + 3.0), Vector2(x, r.end.y - 3.0), Color(0, 0, 0, 0.3), 2.0)
	_texto(fonte, r.get_center(), "VIDA  %d" % ceili(carro.vida), 17, Color.WHITE)
	_poder(fonte)
	if mira.ativa and not carro.morto:
		_mira()
	if mira.aviso > 0.0:
		var dica := "MIRA MANUAL  ·  arraste o lado direito para mirar" if mira.ativa else "MIRA AUTOMÁTICA  ·  segure ATIRAR"
		var alfa := minf(mira.aviso, 1.0)
		var larg := fonte.get_string_size(dica, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
		draw_style_box(_caixa(Color(0.05, 0.08, 0.14, 0.6 * alfa), Color(1, 1, 1, 0.0)), Rect2(meio - larg * 0.5 - 14.0, topo + 42.0, larg + 28.0, 30.0))
		_texto(fonte, Vector2(meio, topo + 56.0), dica, 18, Color(1, 1, 1, alfa))
	if carro.morto:
		_texto(fonte, size * Vector2(0.5, 0.34), "DESTRUÍDO", 52, Color("ff6a4d"))
		_texto(fonte, size * Vector2(0.5, 0.34) + Vector2(0, 46), "volta em %d" % ceili(carro.renasce), 24, Color.WHITE)

func _caixa(fundo: Color, borda: Color) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = fundo
	s.border_color = borda
	s.set_border_width_all(2)
	s.set_corner_radius_all(10)
	return s

# ---------------------------------------------------------------- poder guardado (esferas)

## Retangulo do painel de poder na tela: no PC fica no canto de cima a esquerda, abaixo do aviso
## dos bots; no celular fica ao lado do botao de pausa, acima do analogico e longe da vida.
func rect_poder() -> Rect2:
	if Tela.toque():
		var m := Tela.margens(self)
		return Rect2(m.x + 100.0, m.y + 6.0, 290.0, 62.0)
	return Rect2(20.0, 84.0, 280.0, 72.0)

## Mini-slot PROXIMO, a direita do poder: a esfera reserva. No celular o painel do poder cede a largura que faltar
## para nao encostar na barra de vida.
func rect_reserva() -> Rect2:
	var r := rect_poder()
	if Tela.toque():
		return Rect2(minf(r.end.x + 6.0, size.x * 0.5 - 204.0 - 66.0), r.position.y, 66.0, r.size.y)
	return Rect2(r.end.x + 8.0, r.position.y, 72.0, r.size.y)

## O que a HUD esta mostrando agora (usado pelo desenho e pelos testes).
func retrato_poder() -> Dictionary:
	var p: Variant = carro.get("poder") if carro != null else null
	if p == null or p.vazio():
		return {"id": "", "nome": "", "categoria": "", "icone": "", "cor": Color(0.55, 0.61, 0.70), "restante": 0.0, "usos": 0, "ativo": false, "duracao": 0.0, "imediato": false, "reserva": ""}
	var dados: Dictionary = Poderes.PODERES.get(p.id, {})
	var usos: int = int(p.usos)
	var dur := float(dados.get("duracao", 0.0))
	return {"id": str(p.id), "nome": str(dados.get("nome", p.id)), "categoria": str(p.categoria()), "icone": str(dados.get("icone", p.id)),
		"cor": Poderes.cor(str(p.categoria())), "restante": float(p.restante), "usos": usos, "ativo": bool(p.ativo),
		"duracao": maxf(float(p.duracao_total), dur), "imediato": usos <= 0 and dur <= 0.0, "reserva": str(p.reserva)}

func _texto_esq(fonte: Font, base: Vector2, texto: String, tam: int, cor: Color) -> void:
	draw_string(fonte, base, texto, HORIZONTAL_ALIGNMENT_LEFT, -1, tam, cor)

## Dispara pop elastico e anel no selo de poder ao coletar uma esfera.
func animar_coleta(cor: Color) -> void:
	_cor_coleta = cor
	_t_coleta = 0.0
	queue_redraw()

## Dispara tremida horizontal curta quando uma esfera e recusada (ja ha poder guardado).
func animar_recusa() -> void:
	_t_recusa = 0.0
	queue_redraw()

## O painel de poder esta visivel agora? (oculto quando nao ha poder guardado nem ativo)
func poder_visivel() -> bool:
	return str(retrato_poder().id) != ""

## Selo do poder guardado: cor da categoria + icone proprio + nome + estado/tempo restante.
## Sem poder guardado nem ativo, fica totalmente oculto (PC e celular).
func _poder(fonte: Font) -> void:
	if carro == null:
		return
	var t := retrato_poder()
	var tem: bool = str(t.id) != ""
	if not tem:
		return
	var r := rect_poder()
	var tc := _t_coleta if str(t.reserva) == "" else 99.0 # com reserva, quem brilha na coleta e o mini-slot
	if str(t.reserva) != "":
		var rr := rect_reserva()
		r.size.x = minf(r.size.x, rr.position.x - 6.0 - r.position.x)
		_reserva(fonte, rr, str(t.reserva))
	var cor: Color = t.cor
	var toque := Tela.toque()
	var borda := Color(cor, 0.9 if tem else 0.35)
	var larg_borda := 2.0
	if _t_recusa < 0.26:
		var ur := _t_recusa / 0.26
		r.position.x += sin(ur * TAU * 2.0) * 5.0 * (1.0 - ur)
		borda = Color(cor, 1.0)
		larg_borda = 3.0
	if tc < 0.36:
		var uc := tc / 0.36
		borda = _cor_coleta.lightened(0.45)
		larg_borda = lerpf(3.5, 2.0, uc)
	var caixa := _caixa(Color(0.04, 0.06, 0.11, 0.76 if tem else 0.5), borda)
	caixa.set_border_width_all(roundi(larg_borda))
	draw_style_box(caixa, r)
	var raio := 21.0 if toque else 25.0
	var bc := Vector2(r.position.x + (34.0 if toque else 38.0), r.position.y + r.size.y * 0.5)
	if tc < 0.22:
		var ua := tc / 0.22
		draw_arc(bc, lerpf(raio, raio * 1.8, ua), 0, TAU, 36, Color(_cor_coleta.lightened(0.35), 0.85 * (1.0 - ua)), 2.5, true)
	draw_circle(bc, raio, Poderes.FUNDO_ICONE if tem else Color(0.07, 0.09, 0.14, 0.85))
	draw_arc(bc, raio, 0, TAU, 36, Color(cor, 0.95 if tem else 0.4), 2.5, true)
	var x := bc.x + raio + (9.0 if toque else 12.0)
	var base := r.position.y
	var tam_nome := 18 if toque else 20
	draw_string(fonte, Vector2(x, base + (25.0 if toque else 28.0)), str(t.nome), HORIZONTAL_ALIGNMENT_LEFT, -1, tam_nome, Color.WHITE)
	var esc_icone := 1.0
	if tc < 0.32:
		esc_icone = lerpf(0.55, 1.32, tc / 0.12) if tc < 0.12 else lerpf(1.32, 1.0, (tc - 0.12) / 0.20)
	Poderes.desenhar_icone(self, str(t.id), bc, raio * 0.62 * esc_icone, Color.WHITE)
	var estado := "PRONTO"
	if t.ativo:
		estado = "ATIVO  %.1f s" % float(t.restante)
	elif int(t.usos) > 0:
		estado = "%d uso%s" % [int(t.usos), "" if int(t.usos) == 1 else "s"]
	elif t.imediato:
		estado = "USO IMEDIATO"
	var tam_estado := 12 if toque else 14
	var linha := base + (43.0 if toque else 47.0)
	draw_string(fonte, Vector2(x, linha), estado, HORIZONTAL_ALIGNMENT_LEFT, -1, tam_estado, cor.lightened(0.25))
	if not toque and not t.ativo:
		var dica := "[Q]"
		var larg := fonte.get_string_size(dica, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
		draw_string(fonte, Vector2(r.end.x - 12.0 - larg, linha), dica, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1, 1, 1, 0.65))
	if t.ativo and float(t.duracao) > 0.0:
		var fracao := clampf(float(t.restante) / float(t.duracao), 0.0, 1.0)
		var by := base + (49.0 if toque else 56.0)
		var bl := r.end.x - 12.0 - x
		var ba := 4.0 if toque else 5.0
		draw_rect(Rect2(x, by, bl, ba), Color(1, 1, 1, 0.16))
		if fracao > 0.0:
			draw_rect(Rect2(x, by, bl * fracao, ba), cor.lightened(0.18))

## Esfera reserva: icone na cor da categoria e o rotulo PROXIMO.
func _reserva(fonte: Font, r: Rect2, id: String) -> void:
	var cor := Poderes.cor(str(Poderes.PODERES[id].categoria))
	var brilho := clampf(1.0 - _t_coleta / 0.36, 0.0, 1.0)
	draw_style_box(_caixa(Color(0.04, 0.06, 0.11, 0.76), Color(cor.lerp(Color.WHITE, brilho * 0.7), 0.75 + 0.25 * brilho)), r)
	_texto(fonte, Vector2(r.get_center().x, r.position.y + 13.0), "PRÓXIMO", 12, Color(1, 1, 1, 0.9))
	var c := Vector2(r.get_center().x, r.end.y - r.size.y * 0.5 + 8.0)
	var raio := r.size.y * 0.29
	draw_circle(c, raio, Poderes.FUNDO_ICONE)
	draw_arc(c, raio, 0, TAU, 32, Color(cor, 0.95), 2.0, true)
	Poderes.desenhar_icone(self, id, c, raio * 0.62 * (1.0 + 0.35 * brilho), Color.WHITE)

## Mira no centro (so do atirador) e um circulo onde os canos ainda estao.
func _mira() -> void:
	var meio := size * 0.5
	var cor := Color.WHITE
	if mira.sob_mira:
		cor = Color("ffc21f")
	if mira.travado:
		cor = Color("ff4a3d")
		draw_arc(meio, 22.0, 0, TAU, 32, cor, 2.5, true)
	draw_circle(meio, 2.0, cor)
	# os tracos abrem ate a borda do cone de dispersao
	var vao := 7.0
	if carro.MODELOS[carro.modelo].arma != "chama":
		vao = maxf(tan(deg_to_rad(mira.dispersao())) / tan(deg_to_rad(mira.camera.fov * 0.5)) * meio.y, 4.0)
	for d in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		draw_line(meio + d * vao, meio + d * (vao + 8.0), Color(0, 0, 0, 0.6), 4.0)
		draw_line(meio + d * vao, meio + d * (vao + 8.0), cor, 2.0)
	var p: Vector3 = carro.ponto_dos_canos()
	if not mira.camera.is_position_behind(p):
		var tela: Vector2 = mira.camera.unproject_position(p)
		if tela.distance_to(meio) > 24.0:
			draw_arc(tela, 8.0, 0, TAU, 24, Color(1, 1, 1, 0.75), 2.0, true)

func _nitro(fonte: Font, meio: float) -> void:
	var r := Rect2(meio - 110.0, size.y - 23.0, 220.0, 14.0)
	draw_rect(r.grow(3.0), Color(0.07, 0.08, 0.12, 0.6))
	draw_rect(Rect2(r.position, Vector2(r.size.x * carro.nitro / 100.0, r.size.y)), Color("35e0ff"))
	draw_rect(r.grow(3.0), Color(1, 1, 1, 0.3), false, 2.0)
	_texto(fonte, r.get_center(), "NITRO %d" % floori(carro.nitro), 12, Color.WHITE if carro.nitro < 45.0 else Color(0.05, 0.1, 0.15))

func _barra(fonte: Font, x: float, fracao: float, cor: Color, rotulo: String, valor: String, partes := 5) -> void:
	var r := Rect2(x, size.y - 176.0, 18.0, 122.0)
	draw_rect(r.grow(3.0), Color(0.07, 0.08, 0.12, 0.6))
	var alto := r.size.y * clampf(fracao, 0.0, 1.0)
	draw_rect(Rect2(r.position.x, r.end.y - alto, r.size.x, alto), cor)
	for i in range(1, partes):
		var y := r.position.y + r.size.y * i / float(partes)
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
