## Placar da partida: anel de saldo em volta do velocimetro (com o saldo e o tempo que falta) e o painel com todas as equipes.
## PC: segurar Tab mostra o painel. Celular: tocar no anel abre e fecha. Online com servidor, tudo vem do snapshot;
## na partida local, de metricas.gd, e e aqui que ela acaba (20 pontos ou 12 minutos). Redesenha so quando algo muda.
extends Control

const Tela := preload("res://scripts/tela.gd")
const Perfil := preload("res://scripts/perfil.gd")
const Musica := preload("res://scripts/musica.gd")
const KillFeed := preload("res://scripts/kill_feed.gd")
const FONTE := preload("res://fontes/RobotoCondensed-Bold.ttf")
const FONTE_FORTE := preload("res://fontes/RobotoCondensed-Black.ttf")

const META := 20 # saldo que encerra a partida local (abate +2, morte -1)
const DURACAO := 720.0 # s da partida local
const PERTO := 4 # pontos que faltam para o destaque
const FINAL := 60.0 # s que faltam para o destaque
const RAIO := 84.0
const GROSSO := 8.0
const VAO := 47.0 # graus livres de cada lado, em cima, onde fica a plaquinha
const PULSO := 0.45

const OURO := Color("ffc21f")
const OURO_CLARO := Color("ffe9a3")
const VERMELHO := Color("ff5548")
const CIANO := Color("35e0ff")
const TRACO := Color("070a0e")
const CINZA := Color("9fb3c8")

var painel: Control # velocimetro
var combate: Node3D
var carro: CharacterBody3D
var mira: Node
var saldo := 0
var alvo := META
var resta := -1.0 # s; -1 = sem limite (treino, relay ou servidor antigo)
var linhas: Array = [] # em ordem: {pos, eu, nomes, modelo, kills, deaths, saldo}
var aberto := false
var quadro := Control.new() # o painel das equipes
var _moldura := NinePatchRect.new()
var _tabela := Control.new()
var _fixo := false # aberto pelo toque
var _t_ler := 0.0
var _t_pulso := 99.0
var _tempo := 0.0
var _visto := "" # o que o anel mostra agora
var _visto_tabela := ""
var _iniciado := false

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	quadro.visible = false
	quadro.mouse_filter = Control.MOUSE_FILTER_IGNORE # o analogico continua valendo por baixo
	add_child(quadro)
	var vidro := Panel.new()
	var s := StyleBoxFlat.new()
	s.bg_color = Color(0.03, 0.055, 0.09, 0.86)
	s.border_color = TRACO
	s.set_border_width_all(3)
	s.set_corner_radius_all(12)
	s.shadow_color = Color(0, 0, 0, 0.45)
	s.shadow_size = 8
	s.shadow_offset = Vector2(0, 4)
	vidro.add_theme_stylebox_override("panel", s)
	vidro.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vidro.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	quadro.add_child(vidro)
	_moldura.texture = load("res://menu/ui/arte_moldura.png") # a mesma moldura de metal do menu
	_moldura.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_moldura.draw_center = false
	_moldura.patch_margin_left = 96
	_moldura.patch_margin_right = 96
	_moldura.patch_margin_top = 38
	_moldura.patch_margin_bottom = 38
	_moldura.scale = Vector2.ONE * 0.5
	_moldura.mouse_filter = Control.MOUSE_FILTER_IGNORE
	quadro.add_child(_moldura)
	_tabela.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_tabela.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tabela.draw.connect(_desenhar_tabela)
	quadro.add_child(_tabela)
	resized.connect(_arrumar)
	_arrumar()

func _rede() -> Node:
	return get_tree().current_scene.get_node_or_null("Rede") if get_tree().current_scene else null

func _process(delta: float) -> void:
	_tempo += delta
	_t_pulso += delta
	_t_ler -= delta
	if _t_ler <= 0.0:
		_t_ler = 0.1
		ler()
	var rede := _rede()
	var acabou: bool = rede != null and rede.acabou
	if acabou:
		_fixo = false
	mostrar(not acabou and (_fixo or Input.is_action_pressed("placar")))
	var agora := "%d/%d %s" % [saldo, alvo, relogio()]
	if agora != _visto or _t_pulso < PULSO + 0.1 or perto() or no_fim():
		_visto = agora
		queue_redraw()
	if aberto and assinatura() != _visto_tabela:
		_visto_tabela = assinatura()
		_arrumar()
		_tabela.queue_redraw()

func assinatura() -> String:
	return "%s %d %s" % [relogio(), alvo, str(linhas)]

# ---------------------------------------------------------------- dados

## Le o placar de quem manda na partida.
func ler() -> void:
	var rede := _rede()
	var novas: Array = []
	if rede != null and rede.modo == "servidor":
		alvo = maxi(rede.alvo_pontos, 1)
		resta = rede.tempo_resta
		for l in rede.placar:
			var car := int(l.get("car", -1))
			var eu: bool = car == rede.meu_car
			var no: Node = carro if eu else (rede.remotos[car].no if rede.remotos.has(car) else null)
			novas.append({"pos": int(l.get("pos", 0)), "car": car, "eu": eu, "nomes": nomes(rede.gente, car, eu, bool(no != null and not eu and str(rede.remotos[car].nome).begins_with("Bot"))),
				"modelo": int(no.modelo) if no else -1, "kills": int(l.get("kills", 0)), "deaths": int(l.get("deaths", 0)), "saldo": int(l.get("saldo", 0)), "dano": 0.0})
	else:
		alvo = META
		var bots: Node = get_tree().current_scene.get_node_or_null("Bots") if get_tree().current_scene else null
		var valendo: bool = rede == null and bots != null and bots.modo != "treino"
		resta = maxf(DURACAO - combate.metricas.tempo, 0.0) if valendo else -1.0
		for id in combate.metricas.dados:
			var d: Dictionary = combate.metricas.dados[id]
			var no: Object = instance_from_id(id)
			if d.nivel == "alvo" or no == null:
				continue
			novas.append({"pos": 0, "car": novas.size(), "eu": no == carro, "nomes": [d.nome], "modelo": int(no.modelo),
				"kills": int(d.abates), "deaths": int(d.mortes), "saldo": 2 * int(d.abates) - int(d.mortes), "dano": float(d.dano_causado)})
	ordenar(novas)
	linhas = novas
	Musica.de(self).progresso(resta, linhas.reduce(func(m, l): return maxi(m, l.saldo), 0), alvo)
	for l in linhas:
		l.erase("dano") # muda a cada tiro e nao aparece
		if l.eu:
			if l.saldo != saldo and _iniciado:
				_t_pulso = 0.0
			saldo = l.saldo
			_iniciado = true
	if rede == null and resta >= 0.0 and Perfil.do_menu and (resta <= 0.0 or linhas.any(func(l): return l.saldo >= META)):
		var pausa: Node = get_tree().current_scene.get_node_or_null("Pausa")
		if pausa:
			mostrar(false)
			pausa.encerrar_local()

## Ordem do servidor (pos) quando ele manda; senao saldo, menos mortes e mais dano. Preenche pos, com empates.
static func ordenar(lista: Array) -> void:
	lista.sort_custom(func(a, b):
		if a.pos != b.pos:
			return a.pos < b.pos
		if a.saldo != b.saldo:
			return a.saldo > b.saldo
		if a.deaths != b.deaths:
			return a.deaths < b.deaths
		if a.dano != b.dano:
			return a.dano > b.dano
		return a.car < b.car)
	for i in lista.size():
		if lista[i].pos <= 0:
			var c: Dictionary = lista[i - 1] if i > 0 else {}
			var igual: bool = i > 0 and c.saldo == lista[i].saldo and c.deaths == lista[i].deaths and c.dano == lista[i].dano
			lista[i]["_p"] = c._p if igual else i + 1
	for l in lista:
		if l.has("_p"):
			l.pos = l._p
			l.erase("_p")

## Quem esta no carro. gente = [carro, papel, e bot, nome] de cada assento, como o servidor manda (vazio se ele for antigo).
static func nomes(gente: Array, car: int, eu: bool, bot := false) -> Array:
	var no_carro := gente.filter(func(g): return g is Array and g.size() >= 4 and int(g[0]) == car)
	no_carro.sort_custom(func(a, b): return str(a[1]) < str(b[1])) # driver antes de gunner
	var lista := []
	for g in no_carro:
		if str(g[3]) != "":
			lista.append(str(g[3]))
		elif g[2]:
			lista.append("Bot %d" % (car + 1))
	if lista.size() == no_carro.size() and not lista.is_empty():
		return lista if not (lista.size() == 2 and lista[0] == lista[1]) else [lista[0]]
	if no_carro.size() > 1: # o backend ainda nao manda os nomes
		return ["Você + parceiro"] if eu else ["Dupla %d" % (car + 1)]
	return ["Você"] if eu else [("Bot %d" if bot else "Jogador %d") % (car + 1)]

func relogio() -> String:
	var s := ceili(resta)
	return "%02d:%02d" % [s / 60, s % 60] if resta >= 0.0 else ""

func perto() -> bool:
	return alvo - saldo <= PERTO

func no_fim() -> bool:
	return resta >= 0.0 and resta <= FINAL

func fracao() -> float:
	return clampf(float(saldo) / alvo, 0.0, 1.0)

# ---------------------------------------------------------------- abrir e fechar

func no_anel(p: Vector2) -> bool:
	return p.distance_to(painel.centro_velocimetro()) <= RAIO + 14.0 or rect_plaquinha().grow(8.0).has_point(p)

func alternar() -> void:
	_fixo = not _fixo

func mostrar(sim: bool) -> void:
	if sim == aberto:
		return
	aberto = sim
	quadro.visible = sim
	if sim:
		_arrumar()
		_visto_tabela = assinatura()
		_tabela.queue_redraw()

func rect_plaquinha() -> Rect2:
	var larg := 128.0 if Tela.toque() else 116.0
	if resta < 0.0:
		larg = 64.0
	var alto := 34.0 if Tela.toque() else 30.0
	return Rect2(painel.centro_velocimetro() + Vector2(-larg * 0.5, -RAIO - alto * 0.5 - 2.0), Vector2(larg, alto))

## A esquerda da mira, abaixo do poder guardado e acima do analogico (celular) ou das barras (PC).
func rect_quadro() -> Rect2:
	var m := Tela.margens(self)
	var x := m.x + (100.0 if Tela.toque() else 8.0) # no celular, a coluna da pausa e do voltar a base fica livre
	var y: float = painel.rect_poder().end.y + 10.0
	var larg := minf(size.x * 0.5 - 44.0 - x, 720.0)
	var baixo := size.y - m.w - 172.0 - 112.0 - 8.0 if Tela.toque() else size.y - 224.0
	var n := maxi(linhas.size(), 1)
	return Rect2(x, y, larg, 84.0 + minf(floorf((baixo - y - 84.0) / n), 52.0) * n)

func _arrumar() -> void:
	if painel == null:
		return
	var r := rect_quadro()
	quadro.position = r.position
	quadro.size = r.size
	_moldura.position = Vector2(-5, -5)
	_moldura.size = (r.size + Vector2(10, 10)) / _moldura.scale
	_visto = ""

# ---------------------------------------------------------------- desenho

func _texto(onde: CanvasItem, fonte: Font, centro: Vector2, texto: String, tam: int, cor: Color, lado := 0, larg := 999.0) -> void:
	while tam > 12 and fonte.get_string_size(texto, HORIZONTAL_ALIGNMENT_LEFT, -1, tam).x > larg:
		tam -= 1
	if fonte.get_string_size(texto, HORIZONTAL_ALIGNMENT_LEFT, -1, tam).x > larg:
		while texto.length() > 1 and fonte.get_string_size(texto + "…", HORIZONTAL_ALIGNMENT_LEFT, -1, tam).x > larg:
			texto = texto.left(-1)
		texto += "…"
	var l := fonte.get_string_size(texto, HORIZONTAL_ALIGNMENT_LEFT, -1, tam).x
	var p := centro + Vector2(-l * 0.5 * (1 + lado) if lado >= 0 else 0.0, tam * 0.36) # lado: -1 esquerda, 0 centro, 1 direita
	onde.draw_string_outline(fonte, p, texto, HORIZONTAL_ALIGNMENT_LEFT, -1, tam, 5 if tam >= 16 else 3, Color(TRACO, cor.a))
	onde.draw_string(fonte, p, texto, HORIZONTAL_ALIGNMENT_LEFT, -1, tam, cor)

## Um pedaco do anel, em graus a partir de cima, no sentido do relogio.
func _arco(c: Vector2, de: float, ate: float, cor: Color, grosso: float, raio := RAIO) -> void:
	draw_arc(c, raio, deg_to_rad(de - 90.0), deg_to_rad(ate - 90.0), maxi(ceili((ate - de) / 4.0), 3), cor, grosso, true)

func _draw() -> void:
	if painel == null:
		return
	var c: Vector2 = painel.centro_velocimetro()
	var onda := 0.5 + 0.5 * sin(_tempo * 7.0)
	var pulso := 1.0 - clampf(_t_pulso / PULSO, 0.0, 1.0)
	var quente := perto() and saldo > 0
	_arco(c, VAO - 3.0, 363.0 - VAO, Color(TRACO, 0.9), GROSSO + 5.0)
	_arco(c, VAO - 1.5, 361.5 - VAO, Color(1, 1, 1, 0.16), 1.5, RAIO + GROSSO * 0.5 + 0.8)
	var gomos := mini(alvo, META) # um gomo por ponto, como uma barra de energia
	var passo := (360.0 - VAO * 2.0) / gomos
	var folga := 1.4
	var acesos := floori(fracao() * gomos + 0.001)
	for i in gomos:
		var de := VAO + passo * i + folga * 0.5
		var ate := de + passo - folga
		if i >= acesos:
			_arco(c, de, ate, Color(1, 1, 1, 0.13), GROSSO - 1.0)
			continue
		var cor := OURO.darkened(0.12).lerp(OURO_CLARO, float(i) / gomos * 0.5)
		if quente:
			cor = cor.lerp(Color.WHITE, onda * 0.55)
		cor = cor.lerp(Color.WHITE, pulso * 0.8)
		_arco(c, de, ate, cor, GROSSO)
		_arco(c, de, ate, Color(1, 1, 1, 0.45), 1.5, RAIO + GROSSO * 0.5 - 1.5)
	if quente and acesos > 0:
		_arco(c, VAO, VAO + passo * acesos, Color(OURO, 0.25 + 0.3 * onda), 3.0, RAIO + GROSSO * 0.5 + 4.0)
	if pulso > 0.0:
		_arco(c, VAO, 360.0 - VAO, Color(OURO_CLARO if saldo >= 0 else VERMELHO, pulso * 0.7), 3.0, RAIO + 6.0 + 10.0 * (1.0 - pulso))
	# plaquinha: saldo a esquerda, tempo a direita
	var r := rect_plaquinha()
	var borda := VERMELHO if saldo < 0 or no_fim() else OURO
	if quente or no_fim():
		borda = borda.lerp(Color.WHITE, onda * 0.5)
	var s := StyleBoxFlat.new()
	s.bg_color = TRACO
	s.set_corner_radius_all(9)
	s.shadow_color = Color(0, 0, 0, 0.4)
	s.shadow_size = 3
	s.shadow_offset = Vector2(0, 2)
	draw_style_box(s, r.grow(2.0))
	var dentro := StyleBoxFlat.new()
	dentro.bg_color = Color("142233")
	dentro.border_color = borda.darkened(0.1)
	dentro.set_border_width_all(2)
	dentro.border_width_bottom = 3
	dentro.set_corner_radius_all(7)
	draw_style_box(dentro, r)
	draw_line(r.position + Vector2(8, 3.5), Vector2(r.end.x - 8, r.position.y + 3.5), Color(1, 1, 1, 0.22), 1.0)
	var meio := r.get_center().y - 0.5
	var tam := (25 if Tela.toque() else 23) + roundi(5.0 * pulso)
	var x := r.position.x + (32.0 if resta >= 0.0 else r.size.x * 0.5)
	_texto(self, FONTE_FORTE, Vector2(x, meio), menos(saldo), tam, VERMELHO if saldo < 0 else (OURO if saldo > 0 else Color.WHITE))
	if resta >= 0.0:
		draw_line(Vector2(r.position.x + 58.0, r.position.y + 7), Vector2(r.position.x + 58.0, r.end.y - 8), Color(1, 1, 1, 0.22), 1.5)
		_texto(self, FONTE, Vector2((r.position.x + 58.0 + r.end.x) * 0.5, meio), relogio(), 20 if Tela.toque() else 18, VERMELHO.lerp(Color.WHITE, onda * 0.6) if no_fim() else Color.WHITE)

## Sinal de menos de verdade: mais largo que o hifen.
static func menos(v: int) -> String:
	return str(v) if v >= 0 else "−%d" % -v

func _desenhar_tabela() -> void:
	var w := _tabela.size.x
	var d := _tabela
	var a := 20.0 # margem
	_texto(d, FONTE_FORTE, Vector2(a, 27), "PLACAR", 25, OURO, -1)
	_texto(d, FONTE, Vector2(w * 0.5, 27), "META: %d PONTOS" % alvo, 17, Color.WHITE, 0)
	if resta >= 0.0:
		_texto(d, FONTE, Vector2(w - a - 64.0, 27), "FALTAM", 16, CINZA, 1)
		_texto(d, FONTE_FORTE, Vector2(w - a, 27), relogio(), 23, VERMELHO if no_fim() else Color.WHITE, 1)
	d.draw_line(Vector2(14, 47), Vector2(w - 14, 47), Color(OURO, 0.35), 2.0)
	var col: Array[float] = [w - a - 128.0, w - a - 72.0, w - a - 20.0] # abates, mortes, saldo
	var x_nome := a + 54.0
	var x_carro: float = x_nome + (col[0] - 30.0 - x_nome) * 0.52
	for t in [["ABATES", col[0]], ["MORTES", col[1]], ["SALDO", col[2]]]:
		_texto(d, FONTE, Vector2(t[1], 60), t[0], 15, CINZA, 0)
	_texto(d, FONTE, Vector2(x_nome, 60), "EQUIPE", 15, CINZA, -1)
	_texto(d, FONTE, Vector2(x_carro, 60), "CARRO", 15, CINZA, -1)
	var alto := (d.size.y - 84.0) / maxi(linhas.size(), 1)
	for i in linhas.size():
		var l: Dictionary = linhas[i]
		var r := Rect2(11.0, 73.0 + alto * i, w - 22.0, alto - 4.0)
		var lider: bool = l.pos == 1 and l.saldo > 0
		var s := StyleBoxFlat.new()
		s.set_corner_radius_all(7)
		s.bg_color = Color(0.09, 0.36, 0.47, 0.85) if l.eu else (Color(0.34, 0.25, 0.05, 0.75) if lider else Color(1, 1, 1, 0.06 if i % 2 == 0 else 0.03))
		s.border_color = CIANO if l.eu else (Color(OURO, 0.7) if lider else Color(TRACO, 0.8))
		s.set_border_width_all(2 if l.eu else 1)
		d.draw_style_box(s, r)
		var y := r.get_center().y
		var cor := OURO if lider else Color.WHITE
		_texto(d, FONTE_FORTE, Vector2(a + 11.0, y), str(l.pos), 21, cor)
		if lider:
			_coroa(Vector2(a + 35.0, y), 11.0)
		var barra := alto >= 30.0
		var yt := y - 4.0 if barra else y
		var larg_nome: float = x_carro - x_nome - 8.0
		if l.nomes.size() > 1 and alto >= 46.0:
			_texto(d, FONTE, Vector2(x_nome, yt - 9.0), l.nomes[0], 16, cor, -1, larg_nome)
			_texto(d, FONTE, Vector2(x_nome, yt + 7.0), l.nomes[1], 16, cor, -1, larg_nome)
		else:
			_texto(d, FONTE, Vector2(x_nome, yt), " + ".join(PackedStringArray(l.nomes)), 19, cor, -1, larg_nome)
		if l.modelo >= 0 and l.modelo < KillFeed.RETRATOS.size():
			var foto: Texture2D = KillFeed.RETRATOS[l.modelo]
			var h := minf(alto - 12.0, 30.0)
			var f := foto.get_size() * minf(h / foto.get_size().y, 44.0 / foto.get_size().x)
			d.draw_texture_rect(foto, Rect2(Vector2(x_carro, yt - f.y * 0.5), f), false)
			_texto(d, FONTE, Vector2(x_carro + 50.0, yt), str(carro.MODELOS[l.modelo].nome), 16, Color("d6e4f2"), -1, col[0] - 30.0 - x_carro - 50.0)
		_texto(d, FONTE, Vector2(col[0], y), str(l.kills), 20, Color.WHITE)
		_texto(d, FONTE, Vector2(col[1], y), str(l.deaths), 20, Color.WHITE)
		_texto(d, FONTE_FORTE, Vector2(col[2], y), menos(l.saldo), 24, VERMELHO if l.saldo < 0 else cor)
		if barra:
			var b := Rect2(x_nome, r.end.y - 9.0, col[0] - 32.0 - x_nome, 5.0)
			d.draw_rect(b.grow(1.0), TRACO)
			d.draw_rect(b, Color(1, 1, 1, 0.14))
			d.draw_rect(Rect2(b.position, Vector2(b.size.x * clampf(float(l.saldo) / alvo, 0.0, 1.0), b.size.y)), CIANO if l.eu else (OURO if lider else Color("b9c7d6")))

func _coroa(c: Vector2, r: float) -> void:
	var p := PackedVector2Array()
	for v in [Vector2(-1, 0.65), Vector2(-1.1, -0.55), Vector2(-0.5, 0.0), Vector2(0, -0.9), Vector2(0.5, 0.0), Vector2(1.1, -0.55), Vector2(1, 0.65)]:
		p.append(c + v * r)
	_tabela.draw_colored_polygon(p, OURO)
	p.append(p[0])
	_tabela.draw_polyline(p, TRACO, 2.0, true)
