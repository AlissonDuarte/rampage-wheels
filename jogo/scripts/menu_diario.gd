## Saldos na barra de cima e as janelas de missoes diarias e bonus de login (desenhadas com as pecas do menu).
extends RefCounted

const VERDE := Color("7ee08f")

## Numero curto que cabe na pilula: 9999, 12k, 1,2M.
static func curto(v: int) -> String:
	if v >= 1000000:
		return ("%.1fM" % (v / 1000000.0)).replace(".", ",")
	return "%dk" % (v / 1000) if v >= 10000 else str(v)

## Pilulas de moeda em grupo g. itens: [[peca, moeda, x], ...]. Moeda que o servidor nao manda fica com cadeado (gemas)
## ou, sem rede, com um traco.
static func pilulas(menu: Control, g: Control, itens: Array) -> void:
	var saldos: Dictionary = menu.diario.saldos
	for it in itens:
		var moeda: String = it[1]
		var trancada := moeda == "gems" and not saldos.has("gems")
		menu._peca(g, it[0] if trancada else str(it[0]) + "_ok", Vector2(it[2], 0))
		if not trancada:
			var l: Label = menu._rotulo(g, curto(int(saldos[moeda])) if saldos.has(moeda) else "—", Rect2(it[2] + 36.0, 5, 36, 24), 17, menu.BRANCO_TXT, HORIZONTAL_ALIGNMENT_CENTER)
			l.name = "Saldo_" + moeda

## Ponto dourado: ha premio para resgatar.
static func ponto(menu: Control, pai: Control, centro: Vector2) -> void:
	var d: Control = menu._desenho(pai, Rect2(centro - Vector2(7, 7), Vector2(14, 14)), func(c: Control):
		c.draw_circle(c.size * 0.5, 7.0, Color("20140a"))
		c.draw_circle(c.size * 0.5, 5.0, Color("ffc21f")))
	d.name = "PontoPremio"

static func _fundo(menu: Control, tam: Vector2, titulo: String, sub: String, topo := -1.0, com_x := true) -> Vector2:
	menu.alvos.clear() # so os botoes da janela respondem
	var veu := ColorRect.new()
	veu.color = Color(0.04, 0.025, 0.02, 0.72)
	veu.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	menu._ui.add_child(veu) # segura os toques nos botoes de tras
	var o := ((menu.size - tam) * 0.5).floor()
	if topo >= 0.0:
		o.y = topo
	menu._painel(menu._ui, Rect2(o, tam)).modulate = Color(1.0, 0.955, 0.91, 0.98)
	menu._rotulo(menu._ui, titulo, Rect2(o + Vector2(30, 18), Vector2(tam.x - 130, 44)), 36, menu.DOURADO, HORIZONTAL_ALIGNMENT_LEFT, menu.FONTE_TITULO)
	menu._rotulo(menu._ui, sub, Rect2(o + Vector2(30, 62), Vector2(tam.x - 130, 24)), 17, menu.CINZA_TXT, HORIZONTAL_ALIGNMENT_LEFT, menu.FONTE_MEDIA)
	if com_x:
		_botao(menu, Rect2(o + Vector2(tam.x - 92, 10), Vector2(84, 84)), "vidro", "X", 30, menu.abrir_janela.bind(""), "fechar")
	return o

static func _botao(menu: Control, r: Rect2, estilo: String, texto: String, tam: int, acao: Callable, nome := "") -> void:
	var g: Control = menu._grupo(r)
	var chapa := r.size if r.size.y < 84.0 or r.size.x > 84.0 else Vector2(56, 56)
	menu._chapa(g, Rect2((r.size - chapa) * 0.5, chapa), estilo, 14.0)
	menu._rotulo(g, texto, Rect2(Vector2.ZERO, r.size), tam, menu.BRANCO_TXT, HORIZONTAL_ALIGNMENT_CENTER)
	if acao.is_valid():
		menu._acao(g, acao, nome)

## Icone da moeda em r. A gema e desenhada aqui (as faces de arte/tela_inicial/pecas.py).
static func icone(menu: Control, pai: Control, moeda: String, r: Rect2) -> void:
	if moeda != "gems":
		menu._foto(pai, menu._icone("trofeu" if moeda == "trophies" else "moeda"), r)
		return
	menu._desenho(pai, r, func(c: Control):
		var k := minf(c.size.x / 31.0, c.size.y / 30.5)
		c.draw_set_transform(c.size * 0.5 - Vector2(19.5, 16.75) * k, 0.0, Vector2.ONE * k)
		var faces := [[4, 11, 12, 1.5, 13, 11, "8fe3ff"], [12, 1.5, 27, 1.5, 19.5, 8, "e2faff"], [12, 1.5, 19.5, 8, 13, 11, "b9f1ff"],
			[27, 1.5, 19.5, 8, 26, 11, "7fd6fb"], [13, 11, 19.5, 8, 26, 11, "c9f6ff"], [27, 1.5, 35, 11, 26, 11, "4fb9ee"],
			[4, 11, 13, 11, 19.5, 32, "38a8ea"], [13, 11, 26, 11, 19.5, 32, "64c9fa"], [26, 11, 35, 11, 19.5, 32, "1b78c4"]]
		for f in faces:
			c.draw_colored_polygon(PackedVector2Array([Vector2(f[0], f[1]), Vector2(f[2], f[3]), Vector2(f[4], f[5])]), Color(f[6])))

static func _premio(menu: Control, pai: Control, centro: Vector2, premio: Variant, tam := 22) -> void:
	if not premio is Dictionary:
		return
	var moeda := str(premio.get("currency", ""))
	var texto := str(int(premio.get("amount", 0)))
	var lt: float = menu._largura(texto, tam)
	var x := centro.x - (30.0 + lt) * 0.5
	icone(menu, pai, moeda, Rect2(x, centro.y - 13, 26, 26))
	menu._rotulo(pai, texto, Rect2(x + 30.0, centro.y - 15, lt + 4.0, 30), tam)

## RFC 3339 para segundos unix. O Godot ignora o fuso ("-03:00"), entao ele e descontado aqui.
static func unix(quando: String) -> int:
	var t := int(Time.get_unix_time_from_datetime_string(quando.left(19)))
	var fuso := quando.right(6)
	if quando.length() >= 25 and fuso[0] in ["+", "-"]:
		var s := int(fuso.substr(1, 2)) * 3600 + int(fuso.substr(4, 2)) * 60
		t += -s if fuso[0] == "+" else s
	return t

static func _renova(daily: Dictionary) -> String:
	var fim := str(daily.get("resets_at", ""))
	var falta := unix(fim) - int(Time.get_unix_time_from_system()) if fim != "" else 0
	return "Renovam em %dh %02dmin" % [falta / 3600, falta % 3600 / 60] if falta > 0 else "Renovam todo dia"

static func _indisponivel(menu: Control, o: Vector2, tam: Vector2) -> void:
	var carregando: bool = menu.diario.carregando
	menu._rotulo(menu._ui, "Carregando…" if carregando else "Indisponível no momento", Rect2(o + Vector2(20, tam.y * 0.5 - 50), Vector2(tam.x - 40, 40)), 28, menu.CINZA_TXT, HORIZONTAL_ALIGNMENT_CENTER)
	if not carregando:
		_botao(menu, Rect2(o + Vector2(tam.x * 0.5 - 140, tam.y * 0.5 + 10), Vector2(280, 84)), "vidro", "TENTAR DE NOVO", 24, menu.diario.atualizar, "tentar")

static func missoes(menu: Control) -> void:
	var diario: Node = menu.diario
	var lista: Array = diario.missoes()
	var tam := Vector2(820, 560)
	var o := _fundo(menu, tam, "MISSÕES DIÁRIAS", _renova(diario.daily))
	if diario.daily.is_empty():
		_indisponivel(menu, o, tam)
		return
	var rolo := lista.size() > 4
	var alto := 92.0
	for i in mini(lista.size(), 4):
		var de: int = clampi(menu.pagina_missoes, 0, maxi(lista.size() - 4, 0)) if rolo else 0
		var m: Dictionary = lista[de + i]
		var y := 100.0 + i * (alto + 6.0)
		var linha: Control = menu._grupo(Rect2(o + Vector2(24, y), Vector2(tam.x - 48, alto)))
		menu._chapa(linha, Rect2(Vector2.ZERO, linha.size), "vidro", 12.0)
		var titulo := str(m.get("title", ""))
		var corpo := 23
		while corpo > 15 and menu._largura(titulo, corpo) > 420.0:
			corpo -= 1
		menu._rotulo(linha, titulo, Rect2(20, 14, 424, 32), corpo).clip_text = true
		var alvo := maxi(int(m.get("target", 1)), 1)
		var feito := clampi(int(m.get("progress", 0)), 0, alvo)
		var barra: Control = menu._desenho(linha, Rect2(20, 58, 330, 14), func(c: Control):
			c.draw_rect(Rect2(Vector2.ZERO, c.size), Color(0.03, 0.03, 0.04, 0.9))
			c.draw_rect(Rect2(1, 1, (c.size.x - 2) * feito / alvo, c.size.y - 2), VERDE if feito >= alvo else Color("e3a13a"))
			c.draw_rect(Rect2(Vector2.ZERO, c.size), Color("8c8075", 0.8), false, 1.0))
		barra.name = "Barra_%s" % str(m.get("id", ""))
		menu._rotulo(linha, "%d/%d" % [feito, alvo], Rect2(362, 50, 90, 30), 18, menu.CINZA_TXT)
		_premio(menu, linha, Vector2(510, alto * 0.5), m.get("reward"))
		var br := Rect2(o + Vector2(24 + tam.x - 48 - 184, y + 4), Vector2(172, alto - 8))
		var id := str(m.get("id", ""))
		if bool(m.get("claimed", false)):
			_botao(menu, br, "cinza", "RESGATADA", 21, Callable())
		elif diario.resgatando == id:
			_botao(menu, br, "cinza", "AGUARDE…", 21, Callable())
		elif diario.pronta(m):
			_botao(menu, br, "verde", "RESGATAR", 24, diario.resgatar_missao.bind(id), "resgatar_" + id)
		else:
			_botao(menu, br, "cinza", "EM CURSO", 21, Callable())
	if lista.is_empty():
		menu._rotulo(menu._ui, "Nenhuma missão hoje", Rect2(o + Vector2(0, 230), Vector2(tam.x, 40)), 26, menu.CINZA_TXT, HORIZONTAL_ALIGNMENT_CENTER)
	if diario.erro != "":
		menu._rotulo(menu._ui, diario.erro, Rect2(o + Vector2(30, tam.y - 62), Vector2(480, 30)), 18, Color("ff9a8a"))
	if rolo:
		_botao(menu, Rect2(o + Vector2(280, tam.y - 92), Vector2(180, 84)), "vidro", "MAIS", 22, func():
			menu.pagina_missoes = 0 if menu.pagina_missoes >= lista.size() - 4 else menu.pagina_missoes + 4
			menu.montar.call_deferred(), "mais")
	_botao(menu, Rect2(o + Vector2(tam.x - 304, tam.y - 92), Vector2(280, 84)), "ouro", "BÔNUS DE LOGIN", 23, menu.abrir_janela.bind("bonus"), "bonus")

static func bonus(menu: Control) -> void:
	var diario: Node = menu.diario
	var tam := Vector2(856, 440)
	var o := _fundo(menu, tam, "BÔNUS DE LOGIN", "Entre todo dia: o prêmio cresce até o 7º dia")
	if diario.daily.is_empty():
		_indisponivel(menu, o, tam)
		return
	var login: Dictionary = diario.login()
	var hoje := int(login.get("day", 1))
	var pego := bool(login.get("claimed", false))
	var premios: Array = login.get("rewards", [])
	for i in mini(premios.size(), 7):
		var p: Dictionary = premios[i]
		var dia := int(p.get("day", i + 1))
		var feito := dia < hoje or (dia == hoje and pego)
		var c: Control = menu._grupo(Rect2(o + Vector2(27 + i * 116.0, 112), Vector2(106, 176)))
		c.name = "Dia_%d" % dia
		menu._chapa(c, Rect2(Vector2.ZERO, c.size), "ouro" if dia == hoje else "vidro", 12.0)
		menu._rotulo(c, "DIA %d" % dia, Rect2(0, 14, 106, 28), 20, menu.DOURADO if dia == hoje else menu.BRANCO_TXT, HORIZONTAL_ALIGNMENT_CENTER)
		var moeda := str(p.get("currency", ""))
		if moeda == "coins":
			menu._foto(c, menu._icone("moedas"), Rect2(21, 48, 64, 58))
		else:
			icone(menu, c, moeda, Rect2(21, 48, 64, 58))
		_premio(menu, c, Vector2(53, 130), p, 20)
		if feito:
			c.modulate = Color(0.62, 0.62, 0.62)
			menu._peca(c, "g_certo", Vector2(42, 148))
	var br := Rect2(o + Vector2(tam.x * 0.5 - 170, 312), Vector2(340, 92))
	if pego:
		_botao(menu, br, "cinza", "VOLTE AMANHÃ", 30, Callable())
	elif diario.resgatando == "login":
		_botao(menu, br, "cinza", "AGUARDE…", 30, Callable())
	else:
		_botao(menu, br, "verde", "RESGATAR", 36, diario.resgatar_bonus, "resgatar_bonus")
	if diario.erro != "":
		menu._rotulo(menu._ui, diario.erro, Rect2(o + Vector2(20, 408), Vector2(tam.x - 40, 26)), 18, Color("ff9a8a"), HORIZONTAL_ALIGNMENT_CENTER)
