## Janelas da sala personalizada (criar, entrar com codigo e lobby), desenhadas com as pecas do menu. Regras em salas.gd.
extends RefCounted

const Salas := preload("res://scripts/salas.gd")
const MenuDiario := preload("res://scripts/menu_diario.gd")
const VERMELHO := Color("ff9a8a")
const ACESO := Color(2.1, 1.5, 0.72, 1.0) # moldura da opcao escolhida
const Arenas := Salas.Arenas
const LINHA := 86.0 # um pouco mais que o alvo de toque

## Botao verde do modelo (o mesmo EQUIPAR da garagem); apagado quando nao pode.
static func _principal(menu: Control, pos: Vector2, texto: String, acao: Callable, nome: String, ativo := true) -> void:
	var g: Control = menu._grupo(Rect2(pos, menu.CTA))
	menu._peca(g, "g_equipar" if ativo else "g_equipado")
	menu._rotulo(g, texto, Rect2(16, 8, 268, 80), 40 if texto.length() < 9 else 30, Color("f3fff2") if ativo else menu.FECHADO_TXT, HORIZONTAL_ALIGNMENT_CENTER)
	if ativo:
		menu._acao(g, acao, nome)

## Botao de moldura. aceso = opcao escolhida; sem acao = so leitura.
static func _placa(menu: Control, r: Rect2, texto: String, tam: int, acao: Callable, nome: String, aceso := false, apagado := false) -> void:
	var g: Control = menu._grupo(r)
	var p: Control = menu._painel(g, Rect2(Vector2.ZERO, r.size))
	p.modulate = ACESO if aceso else Color(1.0, 0.955, 0.91, 0.95)
	menu._rotulo(g, texto, Rect2(Vector2.ZERO, r.size), tam, menu.DOURADO if aceso else menu.BRANCO_TXT, HORIZONTAL_ALIGNMENT_CENTER)
	if apagado:
		g.modulate = Color(0.55, 0.55, 0.55, 0.6)
	elif acao.is_valid():
		menu._acao(g, acao, nome)

static func _aviso(menu: Control, texto: String, r: Rect2, cor := VERMELHO) -> void:
	if texto == "":
		return
	var tam := 20
	while tam > 14 and menu._largura(texto, tam) > r.size.x:
		tam -= 1
	menu._rotulo(menu._ui, texto, r, tam, cor, HORIZONTAL_ALIGNMENT_CENTER).name = "Aviso"

static func _escolher(menu: Control, chave: String, valor: Variant) -> void:
	if chave == "arena":
		Salas.escolher_arena(valor)
	else:
		Salas.opcoes[chave] = valor
	menu.montar.call_deferred()

static func criar(menu: Control) -> void:
	var salas: Node = menu.salas
	var tam := _tamanho()
	var o: Vector2 = MenuDiario._fundo(menu, tam, "PARTIDA PERSONALIZADA", "Escolha as regras e chame os amigos pelo código")
	_regras(menu, o, Salas.opcoes, func(chave, v): _escolher(menu, chave, v))
	_aviso(menu, salas.erro, Rect2(o + Vector2(30, 528), Vector2(tam.x - 60, 28)))
	_placa(menu, Rect2(o + Vector2(64, 565), Vector2(340, 84)), "ENTRAR COM CÓDIGO", 26, menu.abrir_janela.bind("codigo"), "codigo")
	_principal(menu, o + Vector2(496, 558), "AGUARDE…" if salas.ocupado != "" else "CRIAR", salas.criar, "criar", salas.ocupado == "")

## O dono muda as regras da sala aberta; o que nao cabe com quem ja entrou fica apagado.
static func editar(menu: Control) -> void:
	var salas: Node = menu.salas
	var tam := _tamanho()
	var o: Vector2 = MenuDiario._fundo(menu, tam, "EDITAR SALA", "As mudanças valem na hora para todos", -1.0, false)
	var s: Dictionary = salas.sala
	var n: int = salas.jogadores().size()
	_regras(menu, o, s, salas.editar, func(chave, v): return Salas.bloqueio(s, n, chave, v))
	var bots: int = salas.bots_previstos()
	var texto := "%d na sala  ·  %s" % [n, "%d bot(s) completam a partida" % bots if bots > 0 else "sem bots"]
	if s.get("fill_bots", false) and Salas.carros_de_gente(n, str(s.get("mode", ""))) >= int(s.get("max_cars", 0)):
		texto = "Sala cheia: não há vaga para bot"
	_aviso(menu, texto, Rect2(o + Vector2(30, 528), Vector2(tam.x - 60, 28)), menu.CINZA_TXT)
	_principal(menu, o + Vector2((tam.x - 300) * 0.5, 558), "PRONTO", menu.abrir_janela.bind("lobby"), "pronto")

static func _tamanho() -> Vector2:
	return Vector2(maxf(860.0, 366.0 + Arenas.visiveis().size() * 245.0), 664) # cresce com o numero de arenas

static func _regras(menu: Control, o: Vector2, op: Dictionary, escolher: Callable, bloqueio := Callable()) -> void:
	var arenas := Arenas.visiveis()
	var carros := Salas.opcoes_carros(str(op.get("arena", "")))
	var linhas := [
		["PREENCHER COM BOTS", "fill_bots", [[true, "SIM"], [false, "NÃO"]], 150.0],
		["DIFICULDADE", "bot_difficulty", Salas.DIFICULDADES, 150.0],
		["MÍNIMO DE CARROS", "min_cars", carros.map(func(n): return [n, str(n)]), 110.0 if carros.size() < 5 else 88.0],
		["MODO", "mode", Salas.MODOS, 150.0],
		["ARENA", "arena", arenas.map(func(a): return [a, Arenas.nome(a).to_upper()]), 320.0 if arenas.size() == 1 else 235.0]]
	for i in linhas.size():
		var l: Array = linhas[i]
		var y := 98.0 + i * LINHA
		var apagada: bool = l[1] == "bot_difficulty" and not op.get("fill_bots", false)
		menu._rotulo(menu._ui, l[0], Rect2(o + Vector2(36, y), Vector2(290, LINHA)), 25, menu.FECHADO_TXT if apagada else menu.BRANCO_TXT)
		for k in l[2].size():
			var v: Variant = l[2][k][0]
			var atual: Variant = op.get(l[1])
			var ligada: bool = (int(atual) if l[1] == "min_cars" else atual) == v # pela rede os numeros chegam como float
			var presa: bool = apagada or (not ligada and bloqueio.is_valid() and bloqueio.call(l[1], v) != "")
			_placa(menu, Rect2(o + Vector2(340 + k * (l[3] + 10.0), y + 12), Vector2(l[3], 62)), l[2][k][1], 25 if l[1] != "arena" or arenas.size() == 1 else 21,
				escolher.bind(l[1], v), "%s_%s" % [l[1], v], ligada and not apagada, presa)

## Fica no alto da tela: o teclado do celular cobre a metade de baixo.
static func entrar(menu: Control) -> void:
	var salas: Node = menu.salas
	var tam := Vector2(640, 352)
	var o: Vector2 = MenuDiario._fundo(menu, tam, "ENTRAR COM CÓDIGO", "Peça o código para quem criou a sala", 14.0)
	var cr := Rect2(o + Vector2(110, 104), Vector2(420, 84))
	menu._painel(menu._ui, cr).modulate = Color(1.35, 1.15, 0.85, 1.0)
	var c := LineEdit.new()
	c.name = "CampoCodigo"
	c.position = cr.position
	c.size = cr.size
	c.text = salas.digitado
	c.placeholder_text = "CÓDIGO"
	c.alignment = HORIZONTAL_ALIGNMENT_CENTER
	c.context_menu_enabled = false
	c.add_theme_font_override("font", menu.FONTE_FORTE)
	c.add_theme_font_size_override("font_size", 46)
	c.add_theme_color_override("font_color", menu.DOURADO)
	for estado in ["normal", "focus", "read_only"]:
		c.add_theme_stylebox_override(estado, StyleBoxEmpty.new())
	c.text_changed.connect(func(t: String):
		var limpo: String = Salas.limpar_codigo(t)
		salas.digitado = limpo
		if limpo != t:
			var onde := c.caret_column
			c.text = limpo
			c.caret_column = mini(onde, limpo.length()))
	c.text_submitted.connect(func(t: String): salas.entrar(t))
	menu._ui.add_child(c)
	if not menu.Tela.toque(): # no celular o teclado so sobe quando a pessoa toca no campo
		c.grab_focus.call_deferred()
		c.caret_column = c.text.length()
	_aviso(menu, salas.erro, Rect2(o + Vector2(20, 196), Vector2(tam.x - 40, 30)))
	_principal(menu, o + Vector2((tam.x - 300) * 0.5, 236), "AGUARDE…" if salas.ocupado != "" else "ENTRAR", func(): salas.entrar(c.text), "entrar", salas.ocupado == "")

static func _nome(pares: Array, id: String) -> String:
	for p in pares:
		if p[0] == id:
			return p[1]
	return id.to_upper()

static func lobby(menu: Control) -> void:
	var salas: Node = menu.salas
	var s: Dictionary = salas.sala
	var tam := Vector2(1000, 640)
	var o: Vector2 = MenuDiario._fundo(menu, tam, "PARTIDA PERSONALIZADA", "Passe o código para os amigos entrarem", -1.0, false)
	# codigo
	menu._painel(menu._ui, Rect2(o + Vector2(28, 98), Vector2(456, 186)))
	menu._rotulo(menu._ui, "CÓDIGO DA SALA", Rect2(o + Vector2(28, 108), Vector2(456, 26)), 20, menu.CINZA_TXT, HORIZONTAL_ALIGNMENT_CENTER, menu.FONTE_MEDIA)
	menu._rotulo(menu._ui, " ".join(salas.codigo().split("")), Rect2(o + Vector2(28, 132), Vector2(456, 70)), 62, menu.DOURADO, HORIZONTAL_ALIGNMENT_CENTER, menu.FONTE_TITULO).name = "Codigo"
	var dono_aqui: bool = salas.sou_dono()
	if dono_aqui:
		_placa(menu, Rect2(o + Vector2(264, 208), Vector2(200, 62)), "EDITAR SALA", 25, menu.abrir_janela.bind("editar"), "editar", false, salas.comecando())
	_placa(menu, Rect2(o + (Vector2(48, 208) if dono_aqui else Vector2(146, 208)), Vector2(200 if dono_aqui else 220, 62)), "COPIADO" if menu.copiado == salas.codigo() else "COPIAR", 25, func():
		DisplayServer.clipboard_set(salas.codigo())
		menu.copiado = salas.codigo()
		menu.montar.call_deferred(), "copiar", menu.copiado == salas.codigo())
	# opcoes, so leitura
	var bots: bool = bool(s.get("fill_bots", false))
	var linhas := [["PREENCHER COM BOTS", "SIM" if bots else "NÃO"], ["DIFICULDADE", _nome(Salas.DIFICULDADES, str(s.get("bot_difficulty", "")))],
		["MÍNIMO DE CARROS", str(int(s.get("min_cars", 2)))], ["MODO", _nome(Salas.MODOS, str(s.get("mode", "")))], ["ARENA", Arenas.nome(str(s.get("arena", ""))).to_upper()]]
	if not bots:
		linhas.remove_at(1)
	menu._painel(menu._ui, Rect2(o + Vector2(28, 296), Vector2(456, 204)))
	for i in linhas.size():
		var y := 308.0 + i * 36.0 + (5 - linhas.size()) * 18.0
		menu._rotulo(menu._ui, linhas[i][0], Rect2(o + Vector2(54, y), Vector2(220, 36)), 20, menu.CINZA_TXT, HORIZONTAL_ALIGNMENT_LEFT, menu.FONTE_MEDIA)
		menu._rotulo(menu._ui, linhas[i][1], Rect2(o + Vector2(264, y), Vector2(194, 36)), 21, menu.BRANCO_TXT, HORIZONTAL_ALIGNMENT_RIGHT)
	# jogadores (em duo, cada linha e uma dupla)
	var gente: Array = salas.jogadores()
	var colunas := 2 if salas.duo() else 1
	menu._painel(menu._ui, Rect2(o + Vector2(498, 98), Vector2(474, 402)))
	menu._rotulo(menu._ui, "JOGADORES", Rect2(o + Vector2(524, 108), Vector2(250, 34)), 24)
	menu._rotulo(menu._ui, "%d/%d" % [gente.size(), salas.vagas()], Rect2(o + Vector2(846, 108), Vector2(100, 34)), 24, menu.DOURADO, HORIZONTAL_ALIGNMENT_RIGHT)
	if not salas.duo() and salas.vagas() > 5: # arena grande: duas colunas; em duo, linhas baixas de um texto so
		colunas = 2
	var passo := minf(68.0, floorf(345.0 / ceilf(float(salas.vagas()) / colunas)))
	var baixa := passo < 50.0
	var alta := passo - (3.0 if baixa else 6.0)
	var largo := 430.0 / colunas
	for i in salas.vagas():
		var r := Rect2(o + Vector2(520 + (i % colunas) * largo, 146 + (i / colunas) * passo), Vector2(largo - (6 if colunas > 1 else 0), alta))
		var g: Control = menu._grupo(r)
		var p: Control = menu._painel(g, Rect2(Vector2.ZERO, r.size), 0.36 if baixa else 0.5)
		if i >= gente.size():
			p.modulate = Color(0.8, 0.8, 0.8, 0.4)
			menu._rotulo(g, "BOT OU JOGADOR" if bots and (i / 2 if salas.duo() else i) < int(s.get("min_cars", 2)) else "VAGA LIVRE", Rect2(22, 0, r.size.x - 40, r.size.y), 15 if baixa else 18, menu.FECHADO_TXT, HORIZONTAL_ALIGNMENT_LEFT, menu.FONTE_MEDIA)
			continue
		var j: Dictionary = gente[i]
		var id := str(j.get("id", ""))
		var eu: bool = id == str(salas.meu_id()) or id == str(menu._online.meu_id)
		var dono: bool = id == str(s.get("host_id", ""))
		var sinal := "  ·  ".join(PackedStringArray((["VOCÊ"] if eu else []) + (["DONO"] if dono else [])))
		var nome := str(j.get("name", ""))
		var estreito := colunas > 1
		if baixa and dono:
			menu._rotulo(g, "DONO", Rect2(r.size.x - 72, 0, 56, alta), 14, menu.CINZA_TXT, HORIZONTAL_ALIGNMENT_RIGHT, menu.FONTE_MEDIA)
		if baixa: # sem lugar para a segunda linha: voce ja aparece em dourado
			sinal = ""
		var l: Label = menu._rotulo(g, nome if nome != "" else "Jogador", Rect2(22, 6 if estreito and sinal != "" else 0, r.size.x - ((98 if baixa and dono else 40) if estreito else 200), 30 if estreito and sinal != "" else alta), (17 if baixa else 20) if estreito else 25, menu.DOURADO if eu else menu.BRANCO_TXT)
		l.clip_text = true
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		var tira: bool = salas.sou_dono() and not dono and not salas.comecando()
		if sinal != "":
			menu._rotulo(g, sinal, Rect2(22, 32, r.size.x - 40, 22) if estreito else Rect2(r.size.x - 172 - (110 if tira else 0), 0, 150, alta), 15 if estreito else 18, menu.CINZA_TXT, HORIZONTAL_ALIGNMENT_LEFT if estreito else HORIZONTAL_ALIGNMENT_RIGHT, menu.FONTE_MEDIA)
		if tira: # dois toques para nao tirar ninguem sem querer
			var pid := int(j.get("peer_id", 0))
			var certeza: bool = menu.expulsar_quem == pid
			var larg := 112.0 if certeza else 54.0
			l.size.x = minf(l.size.x, r.size.x - 30 - larg)
			MenuDiario._botao(menu, Rect2(r.position + Vector2(r.size.x - larg - 6, 4), Vector2(larg, alta - 8)), "vidro", "TIRAR?" if certeza else "X", 17 if baixa else 20, func():
				if menu.expulsar_quem == pid:
					menu.expulsar_quem = 0
					salas.expulsar(pid)
				else:
					menu.expulsar_quem = pid
				menu.montar.call_deferred(), "expulsar_%d" % pid)
	# rodape
	_placa(menu, Rect2(o + Vector2(28, 528), Vector2(260, 84)), "SAIR DA SALA", 27, salas.sair, "sair")
	var falta: String = salas.falta()
	var meio := Rect2(o + Vector2(300, 552), Vector2(360 if salas.sou_dono() else 660, 36))
	if salas.sem_rede:
		_aviso(menu, "Sem conexão. Tentando de novo…", meio)
	elif salas.comecando():
		_aviso(menu, "Começando a partida…", meio, menu.DOURADO)
	elif salas.erro != "":
		_aviso(menu, salas.erro, meio)
	elif salas.sou_dono():
		_aviso(menu, falta, meio, menu.CINZA_TXT)
	else:
		_aviso(menu, "Esperando o dono iniciar a partida", meio, menu.CINZA_TXT)
	if salas.sou_dono():
		_principal(menu, o + Vector2(672, 520), "AGUARDE…" if salas.comecando() else "INICIAR", salas.iniciar, "iniciar", falta == "" and not salas.comecando() and not salas.sem_rede)

## PARTIDA ONLINE: fila do servidor ou codigo de uma sala.
static func fila(menu: Control) -> void:
	var on: Node = menu._online
	var tam := Vector2(760, 584)
	var st: String = on.estado
	var o: Vector2 = MenuDiario._fundo(menu, tam, "PARTIDA ONLINE", ("Servidor no ar" if on.servidor_ok else "Servidor sem resposta") + "  ·  " + String(on.url).replace("https://", "").replace("http://", ""))
	var titulo := "Pronto para jogar online"
	var sub := "Você entra na fila e o servidor forma a partida."
	var cor: Color = menu.BRANCO_TXT
	match st:
		"conectando":
			titulo = "Conectando…"
			sub = ""
		"fila":
			titulo = "Procurando jogadores…"
			sub = "Se faltar gente, bots completam a partida em cerca de 30 s."
		"pareado":
			titulo = "Partida encontrada!"
			sub = ""
			cor = MenuDiario.VERDE
		"erro":
			titulo = "Não deu para entrar"
			sub = String(on.mensagem)
			cor = VERMELHO
	if st == "parado" and String(on.mensagem) != "":
		sub = String(on.mensagem)
	if menu.salas.erro != "" and st == "parado": # a sala em que a pessoa estava acabou
		sub = menu.salas.erro
	menu._rotulo(menu._ui, titulo, Rect2(o + Vector2(0, 112), Vector2(tam.x, 46)), 34, cor, HORIZONTAL_ALIGNMENT_CENTER)
	menu._rotulo(menu._ui, sub, Rect2(o + Vector2(20, 160), Vector2(tam.x - 40, 30)), 20, menu.CINZA_TXT, HORIZONTAL_ALIGNMENT_CENTER, menu.FONTE_MEDIA)
	var meio := (tam.x - 300.0) * 0.5
	if st == "pareado":
		var gente: Array = on.partida.get("participants", [])
		for i in mini(gente.size(), 5):
			var p: Dictionary = gente[i]
			var quem := "você" if str(p.get("user_id", "")) == String(on.meu_id) else ("bot" if p.get("is_bot", false) else "jogador")
			var papel := "MOTORISTA" if str(p.get("role", "")) == "driver" else "ATIRADOR"
			menu._rotulo(menu._ui, "Carro %d  ·  %s  ·  %s" % [int(p.get("car_index", i)) + 1, papel, quem], Rect2(o + Vector2(0, 200 + i * 32), Vector2(tam.x, 32)), 22, menu.DOURADO if quem == "você" else menu.CINZA_TXT, HORIZONTAL_ALIGNMENT_CENTER, menu.FONTE_MEDIA)
		menu._rotulo(menu._ui, "Fase de teste: você vê os outros jogadores, mas ainda não dá para atirar neles.", Rect2(o + Vector2(20, 376), Vector2(tam.x - 40, 28)), 18, menu.CINZA_TXT, HORIZONTAL_ALIGNMENT_CENTER, menu.FONTE_MEDIA)
		_principal(menu, o + Vector2(396, 430), "ENTRAR NA ARENA", menu.entrar_na_arena, "arena")
		_placa(menu, Rect2(o + Vector2(64, 437), Vector2(300, 84)), "BUSCAR OUTRA", 28, func():
			on.cancelar()
			on.buscar(on.modo_fila), "outra")
	elif st == "conectando" or st == "fila":
		_placa(menu, Rect2(o + Vector2(meio, 400), Vector2(300, 84)), "CANCELAR", 30, on.cancelar, "cancelar")
	else:
		_principal(menu, o + Vector2(meio, 200), "BUSCAR PARTIDA", func():
			menu.salas.erro = ""
			on.buscar(on.modo_fila), "buscar")
		var modos := [["solo", "SOLO +20%", 40.0], ["duo", "DUO", 540.0]]
		for md in modos:
			_placa(menu, Rect2(o + Vector2(md[2], 206), Vector2(180, 74)), md[1], 25, func():
				on.modo_fila = md[0]
				menu.montar.call_deferred(), "fila_" + str(md[0]), on.modo_fila == md[0])
		var varias := Arenas.visiveis().size() > 1
		var xc := 380.0 if varias else meio - 20.0
		if varias: # a fila e uma por arena: toque para trocar
			menu._rotulo(menu._ui, "ARENA", Rect2(o + Vector2(40, 306), Vector2(320, 26)), 19, menu.CINZA_TXT, HORIZONTAL_ALIGNMENT_CENTER, menu.FONTE_MEDIA)
			_placa(menu, Rect2(o + Vector2(40, 338), Vector2(320, 84)), Arenas.nome(Arenas.escolhida()).to_upper(), 24, menu.trocar_arena, "trocar_arena", true)
		menu._rotulo(menu._ui, "ou jogue com os amigos", Rect2(o + Vector2(xc, 306), Vector2(340, 26)), 19, menu.CINZA_TXT, HORIZONTAL_ALIGNMENT_CENTER, menu.FONTE_MEDIA)
		_placa(menu, Rect2(o + Vector2(xc, 338), Vector2(340, 84)), "ENTRAR COM CÓDIGO", 28, menu.abrir_janela.bind("codigo"), "codigo")
		var cr := Rect2(o + Vector2(40, 468), Vector2(500, 84))
		menu._painel(menu._ui, cr)
		var campo := LineEdit.new()
		campo.name = "CampoServidor"
		campo.text = String(on.url)
		campo.position = cr.position + Vector2(24, 0)
		campo.size = cr.size - Vector2(48, 0)
		campo.add_theme_font_override("font", menu.FONTE_MEDIA)
		campo.add_theme_font_size_override("font_size", 22)
		campo.placeholder_text = "endereço do servidor"
		for estado in ["normal", "focus"]:
			campo.add_theme_stylebox_override(estado, StyleBoxEmpty.new())
		campo.text_submitted.connect(func(t: String): on.usar_url(t))
		menu._ui.add_child(campo)
		_placa(menu, Rect2(o + Vector2(556, 468), Vector2(164, 84)), "USAR", 25, func(): on.usar_url(campo.text), "usar")

## Escolha da arena da partida rapida (so abre quando ha mais de uma).
static func arena(menu: Control) -> void:
	var ids := Arenas.visiveis()
	var tam := Vector2(40 + ids.size() * 340, 300)
	var o: Vector2 = MenuDiario._fundo(menu, tam, "ESCOLHA A ARENA", "Partida rápida contra bots")
	for i in ids.size():
		_placa(menu, Rect2(o + Vector2(30 + i * 340, 130), Vector2(320, 110)), Arenas.nome(ids[i]).to_upper(), 28, menu.jogar_em.bind(ids[i]), "arena_" + ids[i], ids[i] == Arenas.escolhida())
