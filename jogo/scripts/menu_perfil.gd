## Tela de perfil do jogador: visao geral (faixa com foto, elo e ultimas partidas; carro mais usado; radar), historico e
## as abas que ainda nao existem. Tudo vem de diario.perfil / diario.historico (servidor); sem dado aparece "—".
## A capa e a foto sao arte do dono (menu/perfil, feita por arte/perfil/perfil_pos.py). Faixa, bordas por elo, quadros e
## radar sao desenhados aqui.
extends RefCounted

const Emblema := preload("res://scripts/emblema.gd")
const MenuDiario := preload("res://scripts/menu_diario.gd")
const MenuRank := preload("res://scripts/menu_rank.gd")
const Skins := preload("res://scripts/skins.gd")
const Perfil := preload("res://scripts/perfil.gd")

const ABAS := [["geral", "VISÃO GERAL"], ["historico", "HISTÓRICO"], ["ranqueada", "RANQUEADA"], ["conquistas", "CONQUISTAS"]]
const AVATARES := ["piloto", "piloto_azul", "piloto_verde", "piloto_roxo"]
# eixos no sentido horario, a partir do topo (id do servidor -> rotulo)
const EIXOS := [["damage", "DANO"], ["orbs", "ESFERAS"], ["distance", "DISTÂNCIA"], ["heal", "CURA"], ["kills", "ABATES"], ["wins", "VITÓRIAS"]]
const NOTAS := ["E", "D", "C", "B", "A", "S"] # do centro para fora
const MAESTRIAS := ["", "I", "II", "III", "IV", "V"]
const SEM := "—"
const AZUL := Color("1c2b3f")
const AZUL_ESCURO := Color("0d1624")
const METAL := [Color("8fa3b8"), Color("35465a")]
const OURO := [Color("f3cd7c"), Color("8a5a1e")]
const LARANJA := Color("ffa63d")
const CIANO := Color("45d6ee")
const VITORIA := Color("2f8f4e")
const DERROTA := Color("a32f34")
const FAIXA_L := 244.0
const PAINEL_L := 300.0
const TOPO := 102.0 # fim das abas

# ---------------------------------------------------------------- dados
static func avatar(perfil: Dictionary) -> String:
	var a := str(perfil.get("avatar", ""))
	return a if a in AVATARES else AVATARES[0]

static func foto(id: String) -> Texture2D:
	return load("res://menu/perfil/avatar_%s.png" % (id if id in AVATARES else AVATARES[0]))

## Numero do servidor ou null (chave ausente, nula ou de outro tipo).
static func _num(d: Variant, chave: String) -> Variant:
	if d is Dictionary and (d.get(chave) is float or d.get(chave) is int):
		return d[chave]
	return null

## 950, 18,4K, 1,2M. Sem dado: "—".
static func curto(v: Variant) -> String:
	if v == null:
		return SEM
	for u in [[1000000.0, "M"], [1000.0, "K"]]:
		if float(v) >= u[0]:
			var n := floorf(float(v) / u[0] * 10.0) / 10.0
			return ("%d" % int(n) if n >= 100.0 or n == floorf(n) else ("%.1f" % n).replace(".", ",")) + u[1]
	return str(roundi(float(v)))

static func distancia(metros: Variant) -> String:
	if metros == null:
		return SEM
	if float(metros) < 1000.0:
		return "%d M" % int(metros)
	var km := float(metros) / 1000.0
	return ("%d KM" % int(km)) if km >= 100.0 else ("%.1f KM" % km).replace(".", ",")

static func carro(menu: Control, item: Variant) -> Dictionary:
	var i: Variant = _num(item, "car_model" if item is Dictionary and item.has("car_model") else "model")
	return menu.CARROS[int(i)] if i != null and int(i) >= 0 and int(i) < menu.CARROS.size() else {}

static func _lista(d: Dictionary, chave: String) -> Array:
	return d[chave].filter(func(x): return x is Dictionary) if d.get(chave) is Array else []

static func _nota(perfil: Dictionary, eixo: String) -> String:
	for e in _lista(perfil, "radar"):
		if str(e.get("id", "")) == eixo and str(e.get("grade", "")) in NOTAS:
			return str(e.grade)
	return SEM

## Elo do perfil: {} = nunca jogou ranqueada; null = o servidor nao respondeu.
static func elo(menu: Control) -> Variant:
	var p: Dictionary = menu.diario.perfil
	if p.get("rank") is Dictionary:
		return p.rank if bool(p.rank.get("has_elo", false)) and Emblema.TIERS.has(str(p.rank.get("tier", ""))) else {}
	return menu.diario.rank if not menu.diario.rank.is_empty() else null

## "22/12 14:05" no horario do aparelho.
static func quando(iso: String) -> String:
	if iso.length() < 19:
		return SEM
	var fuso := int(Time.get_time_zone_from_system().get("bias", 0)) * 60
	var t := Time.get_datetime_dict_from_unix_time(MenuDiario.unix(iso) + fuso)
	return "%02d/%02d %02d:%02d" % [t.day, t.month, t.hour, t.minute]

# ---------------------------------------------------------------- tela
static func montar(menu: Control) -> void:
	menu.alvos.clear()
	var W: float = menu.size.x
	var m: float = menu._margem()
	var capa: TextureRect = menu._foto(menu._ui, load("res://menu/perfil/capa.jpg"), Rect2(Vector2.ZERO, menu.size))
	capa.name = "CapaPerfil"
	capa.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	capa.clip_contents = true
	if not menu._online.logado() and not menu.diario.falso.is_valid():
		_sem_conta(menu)
	elif menu.aba_perfil == "geral":
		_geral(menu, W, m)
	else:
		menu._desenho(menu._ui, Rect2(Vector2.ZERO, menu.size), func(d: Control): d.draw_rect(Rect2(Vector2.ZERO, d.size), Color(0.03, 0.05, 0.08, 0.45)))
		if menu.aba_perfil == "historico":
			_historico(menu, W, m)
		else:
			_em_breve(menu)
	_abas(menu, W, m)
	menu._barra_garagem(W, m, "PERFIL")

static func _abas(menu: Control, W: float, m: float) -> void:
	menu._desenho(menu._ui, Rect2(0, menu.BARRA_ALTO, W, TOPO - menu.BARRA_ALTO), func(d: Control):
		d.draw_rect(Rect2(Vector2.ZERO, d.size), Color(0.06, 0.09, 0.13, 0.72))
		d.draw_rect(Rect2(0, d.size.y - 1.0, d.size.x, 1.0), Color(0.6, 0.72, 0.85, 0.3)))
	if not menu._online.logado() and not menu.diario.falso.is_valid():
		return
	var larguras := ABAS.map(func(a): return maxf(menu._largura(a[1], 20) + 40.0, 84.0))
	var total: float = larguras.reduce(func(s, l): return s + l, 0.0)
	var x := W * 0.5 - total * 0.5
	for i in ABAS.size():
		var ativa: bool = ABAS[i][0] == menu.aba_perfil
		var fechada: bool = i >= 2
		# o toque desce ate 84 px, por baixo da faixa, para nao pegar a barra de cima
		var g: Control = menu._grupo(Rect2(x, menu.BARRA_ALTO, larguras[i], 84))
		menu._rotulo(g, ABAS[i][1], Rect2(0, 6, larguras[i], 32), 20, menu.DOURADO if ativa else (menu.FECHADO_TXT if fechada else menu.BRANCO_TXT), HORIZONTAL_ALIGNMENT_CENTER)
		if ativa:
			menu._desenho(g, Rect2(8, 40, larguras[i] - 16, 3), func(d: Control): d.draw_rect(Rect2(Vector2.ZERO, d.size), menu.DOURADO)).name = "LinhaAtiva"
		menu._acao(g, menu.mudar_aba_perfil.bind(ABAS[i][0]), "aba_" + ABAS[i][0])
		x += larguras[i]
	var c: Control = menu._grupo(Rect2(W - m - 110.0, menu.BARRA_ALTO, 110, 84))
	_quadro(menu, c, Rect2(6, 6, 98, 32), METAL, 8.0)
	menu._rotulo(c, "CONTA", Rect2(6, 6, 98, 32), 18, menu.BRANCO_TXT, HORIZONTAL_ALIGNMENT_CENTER)
	menu._acao(c, menu.abrir_conta, "conta")

static func _geral(menu: Control, W: float, m: float) -> void:
	var p: Dictionary = menu.diario.perfil
	var bx := m + (16.0 if m < 40.0 else 0.0)
	var px := W - m - PAINEL_L
	var meio := (bx + FAIXA_L + px) * 0.5
	var base: float = menu.size.y - menu._baixo()
	var usados := _lista(p, "top_cars").filter(func(c): return not carro(menu, c).is_empty())
	var c: Dictionary = carro(menu, usados[0]) if not usados.is_empty() else menu.CARROS[Perfil.escolhido]
	_carro_grande(menu, c.arq, meio, base - 172.0)
	_faixa(menu, bx, p)
	_mais_usados(menu, meio, base, usados)
	_painel_radar(menu, Rect2(px, 150, PAINEL_L, base - 150.0), p)
	if p.is_empty():
		_estado(menu, Vector2(meio, 200), menu.diario.estado_perfil, menu.diario.carregar_perfil)

## Carregando, ou o aviso de falha com TENTAR DE NOVO.
static func _estado(menu: Control, centro: Vector2, estado: String, de_novo: Callable, oque := "o perfil") -> void:
	var falhou := estado == "falhou"
	var r := Rect2(centro - Vector2(200, 0), Vector2(400, 148 if falhou else 60))
	_quadro(menu, menu._ui, r, METAL, 14.0)
	menu._rotulo(menu._ui, "Não deu para carregar " + oque if falhou else "Carregando…", Rect2(r.position + Vector2(10, 10), Vector2(380, 40)), 23, menu.BRANCO_TXT, HORIZONTAL_ALIGNMENT_CENTER)
	if falhou:
		MenuDiario._botao(menu, Rect2(centro + Vector2(-130, 54), Vector2(260, 84)), "vidro", "TENTAR DE NOVO", 23, de_novo, "tentar")

static func _sem_conta(menu: Control) -> void:
	var c := Vector2(menu.size.x * 0.5, menu.size.y * 0.5 - 90)
	_quadro(menu, menu._ui, Rect2(c - Vector2(300, 0), Vector2(600, 220)), METAL, 18.0)
	menu._rotulo(menu._ui, "Entre ou crie uma conta para ver seu perfil.", Rect2(c + Vector2(-280, 24), Vector2(560, 40)), 25, menu.BRANCO_TXT, HORIZONTAL_ALIGNMENT_CENTER)
	MenuDiario._botao(menu, Rect2(c + Vector2(-180, 96), Vector2(360, 88)), "ouro", "ENTRAR / CRIAR CONTA", 26, menu.abrir_conta, "entrar")

static func _em_breve(menu: Control) -> void:
	var c := Vector2(menu.size.x * 0.5, menu.size.y * 0.5 - 70)
	_quadro(menu, menu._ui, Rect2(c - Vector2(230, 0), Vector2(460, 170)), METAL, 18.0)
	for a in ABAS:
		if a[0] == menu.aba_perfil:
			menu._rotulo(menu._ui, a[1], Rect2(c + Vector2(-210, 26), Vector2(420, 56)), 40, menu.DOURADO, HORIZONTAL_ALIGNMENT_CENTER, menu.FONTE_TITULO)
	menu._rotulo(menu._ui, "EM BREVE", Rect2(c + Vector2(-210, 92), Vector2(420, 40)), 26, menu.CINZA_TXT, HORIZONTAL_ALIGNMENT_CENTER)

static func _carro_grande(menu: Control, arq: String, x: float, chao: float) -> void:
	var caminho := "res://menu/perfil/carro_%s_%s.webp"
	var c := caminho % [arq, Perfil.skin_de(arq)]
	if not ResourceLoader.exists(c):
		c = caminho % [arq, "padrao"]
	var tex: Texture2D = load(c)
	var l := 710.0 # o carro ocupa 1/1,6 da largura (o resto e sombra)
	var a := l * tex.get_height() / tex.get_width()
	menu._foto(menu._ui, tex, Rect2(x - l * 0.5, chao - a, l, a)).name = "CarroPerfil"

# ---------------------------------------------------------------- faixa da esquerda
static func _faixa(menu: Control, x: float, p: Dictionary) -> void:
	var alto: float = menu.size.y - menu._baixo() - TOPO
	var L := FAIXA_L
	var g: Control = menu._grupo(Rect2(x, TOPO, L, alto))
	g.name = "FaixaPerfil"
	menu._desenho(g, Rect2(0, 0, L, alto), func(d: Control):
		var ombro := alto - 62.0
		for lado in [-1.0, 1.0]: # dobras do pano atras
			var cx := L * 0.5
			d.draw_colored_polygon(PackedVector2Array([Vector2(cx + lado * 112, ombro - 40), Vector2(cx + lado * 112, ombro + 24), Vector2(cx + lado * 62, ombro + 52), Vector2(cx + lado * 62, ombro)]), Color("0b121d"))
		var f := PackedVector2Array([Vector2(0, 0), Vector2(L, 0), Vector2(L, ombro), Vector2(L * 0.5, alto), Vector2(0, ombro)])
		menu._grad(d, f, Color("22344c", 0.97), Color("0f1826", 0.98), 0, alto)
		for i in 3: # vincos do pano
			var vx := 46.0 + i * 76.0
			menu._grad(d, PackedVector2Array([Vector2(vx - 12, 0), Vector2(vx + 12, 0), Vector2(vx + 3, ombro - 30), Vector2(vx - 3, ombro - 30)]), Color(0.75, 0.85, 1.0, 0.07), Color(0.75, 0.85, 1.0, 0.0), 0, ombro)
		for e in [[4.0, 7.0, Color("120c06")], [4.0, 4.0, Color("c08a3c")], [9.0, 1.5, Color("f3cd7c", 0.7)]]:
			var k: float = e[0]
			d.draw_polyline(PackedVector2Array([Vector2(k, 0), Vector2(k, ombro - k * 0.4), Vector2(L * 0.5, alto - k * 1.2), Vector2(L - k, ombro - k * 0.4), Vector2(L - k, 0)]), e[2], e[1], true)
		menu._grad(d, PackedVector2Array([Vector2(L * 0.5 - 34, alto - 32), Vector2(L * 0.5, alto - 18), Vector2(L * 0.5 + 34, alto - 32), Vector2(L * 0.5, alto)]), OURO[0], OURO[1], alto - 32, alto)
		# vara de metal com o nivel
		menu._grad(d, PackedVector2Array([Vector2(-14, 36), Vector2(-4, 31), Vector2(L + 4, 31), Vector2(L + 14, 36), Vector2(L + 4, 41), Vector2(-4, 41)]), METAL[0], METAL[1], 31, 41))
	var nivel: Variant = _num(p, "level")
	_placa(menu, g, Rect2(L * 0.5 - 52, 18, 104, 36), OURO)
	menu._rotulo(g, "NV %s" % (str(int(nivel)) if nivel != null else SEM), Rect2(L * 0.5 - 50, 18, 100, 36), 22, menu.BRANCO_TXT, HORIZONTAL_ALIGNMENT_CENTER)
	# elo
	var e: Variant = elo(menu)
	var tier := str(e.tier) if e is Dictionary and not e.is_empty() else ""
	# foto com a borda do elo; o toque troca
	var fg: Control = menu._grupo(Rect2(x + L * 0.5 - 104, TOPO + 66, 208, 178))
	borda(menu, fg, Vector2(104, 89), 84.0, tier, avatar(p))
	if not p.is_empty():
		_lapis(menu, fg, Vector2(150, 148))
		menu._acao(fg, menu.abrir_janela.bind("avatar"), "avatar")
	var nome: String = str(p.get("nickname", "")) if str(p.get("nickname", "")) != "" else (menu._online.apelido if menu._online.apelido != "" else "PILOTO")
	var tam := 32
	while tam > 15 and menu._largura(nome, tam) > L - 34.0:
		tam -= 1
	menu._rotulo(g, nome, Rect2(14, 250, L - 28, 42), tam, menu.BRANCO_TXT, HORIZONTAL_ALIGNMENT_CENTER).name = "NomePerfil"
	var eg: Control = menu._grupo(Rect2(x + 18, TOPO + 300, L - 36, 62))
	menu._desenho(eg, Rect2(28, 11, L - 66, 40), func(d: Control):
		var w := d.size.x
		var fita := PackedVector2Array([Vector2(0, 0), Vector2(w - 14, 0), Vector2(w, 20), Vector2(w - 14, 40), Vector2(0, 40)])
		menu._grad(d, fita, METAL[0].darkened(0.25), METAL[1].darkened(0.15), 0, 40)
		d.draw_polyline(menu._fecha(fita), Color("c3d2e0", 0.8), 1.6, true)
		d.draw_polyline(PackedVector2Array([Vector2(w - 24, 4), Vector2(w - 12, 20), Vector2(w - 24, 36)]), Color("c3d2e0", 0.7), 3.0, true))
	if tier != "":
		eg.add_child(Emblema.criar(tier, int(e.get("division", 0)), Rect2(0, 0, 62, 62)))
	else:
		_sem_emblema(menu, eg, Rect2(0, 0, 62, 62))
	var texto_elo: String = SEM if e == null else (MenuRank.nome(e) if tier != "" else "SEM ELO")
	var te := texto_elo.to_upper()
	tam = 22
	while tam > 13 and menu._largura(te, tam) > L - 36.0 - 66.0 - 30.0:
		tam -= 1
	menu._rotulo(eg, te, Rect2(66, 11, L - 36 - 66 - 28, 40), tam, menu.BRANCO_TXT, HORIZONTAL_ALIGNMENT_CENTER).name = "EloPerfil"
	if not menu.diario.rank.is_empty():
		menu._acao(eg, menu.abrir_janela.bind("rank"), "rank")
	# taxa de vitorias e as 5 ultimas
	var taxa: Variant = _num(p.get("totals"), "win_rate") # 0 a 1
	_placa(menu, g, Rect2(18, 378, L - 36, 36), METAL)
	menu._rotulo(g, "TAXA DE VITÓRIAS: %s" % ("%d%%" % roundi(float(taxa) * 100.0) if taxa != null else SEM), Rect2(30, 378, L - 60, 36), 18, menu.BRANCO_TXT, HORIZONTAL_ALIGNMENT_CENTER)
	menu._rotulo(g, "HISTÓRICO", Rect2(20, 424, L - 40, 24), 17, menu.CINZA_TXT, HORIZONTAL_ALIGNMENT_CENTER, menu.FONTE_MEDIA)
	var ultimas: Array = p.recent.filter(func(r): return r in ["win", "loss"]).slice(0, 5) if p.get("recent") is Array else []
	ultimas.reverse() # o servidor manda da mais nova para a mais antiga; a mais nova fica a direita
	if ultimas.is_empty():
		menu._rotulo(g, SEM, Rect2(20, 452, L - 40, 30), 24, menu.CINZA_TXT, HORIZONTAL_ALIGNMENT_CENTER)
	for i in ultimas.size():
		_vd(menu, g, Rect2(L * 0.5 - ultimas.size() * 17.0 + i * 34.0 + 2.0, 452, 30, 30), ultimas[i] == "win")

## Quadradinho V (verde) ou D (vermelho).
static func _vd(menu: Control, pai: Control, r: Rect2, venceu: bool) -> void:
	var cor := VITORIA if venceu else DERROTA
	menu._desenho(pai, r, func(d: Control):
		d.draw_colored_polygon(menu._poli(Rect2(Vector2.ZERO, d.size), 4), cor.darkened(0.45))
		d.draw_polyline(menu._fecha(menu._poli(Rect2(Vector2.ONE, d.size - Vector2(2, 2)), 4)), cor.lightened(0.15), 2.0, true)).name = "Vitoria" if venceu else "Derrota"
	menu._rotulo(pai, "V" if venceu else "D", r, 19, cor.lightened(0.6), HORIZONTAL_ALIGNMENT_CENTER)

static func _hex(c: Vector2, r: float) -> PackedVector2Array:
	var q := PackedVector2Array()
	for i in 6:
		q.append(c + Vector2.UP.rotated(TAU * i / 6.0) * r)
	return q

## Foto hexagonal com a borda do elo: a cor e a do emblema e as penas aumentam a cada tier. "" = sem elo, cinza e lisa.
static func borda(menu: Control, pai: Control, c: Vector2, r: float, tier: String, id: String) -> void:
	var n := Emblema.TIERS.find(tier) # -1 = sem elo
	var cores: Array = Emblema.CORES.get(tier, [Color("8b95a1"), Color("3c444e")])
	var claro: Color = cores[0]
	var escuro: Color = cores[1]
	var penas := clampi(int(ceilf(n / 1.5)), 0, 4)
	var tam := pai.size
	menu._desenho(pai, Rect2(Vector2.ZERO, tam), func(d: Control):
		for lado in [-1.0, 1.0]:
			for i in penas:
				var y := c.y - r * 0.46 + i * r * 0.30
				var fora := (r * 1.22 - i * r * 0.07)
				var pena := PackedVector2Array([Vector2(c.x + lado * r * 0.80, y), Vector2(c.x + lado * fora, y - r * 0.24), Vector2(c.x + lado * (fora - r * 0.04), y + r * 0.02), Vector2(c.x + lado * r * 0.80, y + r * 0.26)])
				menu._grad(d, pena, claro, escuro, y - r * 0.24, y + r * 0.26)
				d.draw_polyline(menu._fecha(pena), Color("17110c"), 2.0, true)
		d.draw_colored_polygon(_hex(c, r + 3.0), Color("0a0d12"))
		menu._grad(d, _hex(c, r), claro.lightened(0.15), escuro, c.y - r, c.y + r)
		d.draw_polyline(menu._fecha(_hex(c, r - 2.0)), Color(claro.lightened(0.4), 0.7), 1.5, true)
		d.draw_colored_polygon(_hex(c, r - 11.0), Color("0a0d12"))).name = "Borda_" + (tier if tier != "" else "sem_elo")
	var a := (r - 12.0) * 2.0
	var f: TextureRect = menu._foto(pai, foto(id), Rect2(c.x - a * 0.5, c.y - a * 0.5, a, a))
	f.name = "Foto_" + id
	menu._desenho(pai, Rect2(Vector2.ZERO, tam), func(d: Control):
		d.draw_polyline(menu._fecha(_hex(c, r - 11.0)), Color(escuro.darkened(0.3), 0.9), 2.5, true)
		if n < 2: # rebites nos cantos
			for v in _hex(c, r - 5.5):
				d.draw_circle(v, 3.4, Color("0a0d12"))
				d.draw_circle(v, 2.0, claro.lightened(0.3))
			return
		for y in [-1.0, 1.0]: # cristais em cima e embaixo
			var k := c + Vector2(0, y * (r - 4.0))
			var s := 9.0 + mini(n, 6)
			var gema := PackedVector2Array([k + Vector2(0, -s), k + Vector2(s * 1.25, 0), k + Vector2(0, s), k + Vector2(-s * 1.25, 0)])
			menu._grad(d, gema, claro.lightened(0.55), claro.lerp(escuro, 0.5), k.y - s, k.y + s)
			d.draw_polyline(menu._fecha(gema), Color("0a0d12"), 2.5, true)
			d.draw_line(k + Vector2(-s * 0.5, -s * 0.2), k + Vector2(0, -s * 0.6), Color(1, 1, 1, 0.8), 2.0, true))

static func _lapis(menu: Control, pai: Control, c: Vector2) -> void:
	menu._desenho(pai, Rect2(c - Vector2(15, 15), Vector2(30, 30)), func(d: Control):
		var o := Vector2(15, 15)
		d.draw_circle(o, 15, Color("0a0d12"), true, -1.0, true)
		d.draw_circle(o, 13, Color("35465a"), true, -1.0, true)
		var v := Vector2(1, -1).normalized()
		var n := Vector2(1, 1).normalized() * 3.0
		d.draw_colored_polygon(PackedVector2Array([o - v * 4 - n, o + v * 8 - n, o + v * 8 + n, o - v * 4 + n]), Color("f6eee2"))
		d.draw_colored_polygon(PackedVector2Array([o - v * 4 - n, o - v * 4 + n, o - v * 9]), LARANJA)).name = "Lapis"

static func _sem_emblema(menu: Control, pai: Control, r: Rect2) -> void:
	menu._desenho(pai, r, func(d: Control):
		var k := minf(d.size.x, d.size.y) / 100.0
		var esc := func(p: PackedVector2Array) -> PackedVector2Array: return Transform2D(0.0, Vector2.ONE * k, 0.0, Vector2.ZERO) * p
		var escudo: PackedVector2Array = esc.call(PackedVector2Array([Vector2(50, 6), Vector2(88, 20), Vector2(84, 62), Vector2(50, 94), Vector2(16, 62), Vector2(12, 20)]))
		menu._grad(d, escudo, Color("8b95a1"), Color("3c444e"), 0, 94 * k)
		d.draw_polyline(menu._fecha(escudo), Color("17110c"), 2.5, true)
		d.draw_line(Vector2(34, 48) * k, Vector2(66, 48) * k, Color("cfd6de"), 7.0 * k, true)).name = "Emblema_sem_elo"

# ---------------------------------------------------------------- carros mais usados
static func _mais_usados(menu: Control, meio: float, base: float, usados: Array) -> void:
	var y := base - 146.0
	var g: Control = menu._grupo(Rect2(meio - 280, y, 560, menu.size.y - y + 30.0))
	g.name = "MaisUsados"
	_quadro(menu, g, Rect2(Vector2.ZERO, g.size), METAL, 18.0)
	_placa(menu, g, Rect2(160, -18, 240, 34), OURO)
	menu._rotulo(g, "CARROS MAIS USADOS", Rect2(176, -18, 208, 34), 19, menu.BRANCO_TXT, HORIZONTAL_ALIGNMENT_CENTER)
	for i in 3:
		# o mais usado no meio, um pouco mais alto
		var r := Rect2([208.0, 38.0, 378.0][i], 20.0 if i == 0 else 28.0, 144, 116)
		var item: Dictionary = usados[i] if i < usados.size() else {}
		var c := carro(menu, item)
		_quadro(menu, g, r, OURO if not c.is_empty() else METAL, 12.0)
		if c.is_empty():
			menu._rotulo(g, SEM, r, 30, menu.FECHADO_TXT, HORIZONTAL_ALIGNMENT_CENTER)
			continue
		menu._rotulo(g, c.nome, Rect2(r.position + Vector2(8, 4), Vector2(128, 24)), 18, menu.BRANCO_TXT, HORIZONTAL_ALIGNMENT_CENTER)
		menu._foto(g, menu._icone(Skins.achar(c.arq, Perfil.skin_de(c.arq)).icone), Rect2(r.position + Vector2(18, 26), Vector2(108, 64))).name = "Usado_" + c.arq
		var nivel := clampi(int(_num(item, "mastery") if _num(item, "mastery") != null else 0), 0, 5)
		_placa(menu, g, Rect2(r.position + Vector2(12, 90), Vector2(120, 24)), METAL)
		menu._rotulo(g, "MAESTRIA %s" % (MAESTRIAS[nivel] if nivel > 0 else SEM), Rect2(r.position + Vector2(16, 90), Vector2(112, 24)), 15, menu.BRANCO_TXT, HORIZONTAL_ALIGNMENT_CENTER)

# ---------------------------------------------------------------- radar e numeros
static func _painel_radar(menu: Control, r: Rect2, p: Dictionary) -> void:
	var g: Control = menu._grupo(r)
	g.name = "PainelRadar"
	_quadro(menu, g, Rect2(Vector2.ZERO, r.size), METAL, 20.0)
	var c := Vector2(r.size.x * 0.5, 206)
	var raio := 94.0
	var notas := EIXOS.map(func(e): return _nota(p, e[0]))
	var radar: Control = menu._desenho(g, Rect2(0, 0, r.size.x, 400), func(d: Control):
		d.draw_circle(c, raio + 7.0, Color("0a121d"), true, -1.0, true)
		d.draw_arc(c, raio + 7.0, 0, TAU, 72, Color("e3b765"), 2.0, true)
		d.draw_arc(c, raio + 3.0, 0, TAU, 72, Color("8a5a1e"), 1.2, true)
		for i in 60:
			var v := Vector2.UP.rotated(TAU * i / 60.0)
			d.draw_line(c + v * (raio + 3.0), c + v * (raio + 7.0), Color("e3b765", 0.7), 1.0, true)
		for k in NOTAS.size() - 1:
			d.draw_arc(c, raio * (k + 1) / 6.0, 0, TAU, 60, Color("7f93a8", 0.35), 1.0, true)
		var pts := PackedVector2Array()
		for i in 6:
			var v := Vector2.UP.rotated(TAU * i / 6.0)
			d.draw_line(c, c + v * raio, Color("7f93a8", 0.4), 1.0, true)
			var ponta := c + v * (raio + 7.0)
			var t := v.orthogonal() * 4.0
			d.draw_colored_polygon(PackedVector2Array([ponta - t, ponta + v * 7.0, ponta + t]), Color("e3b765"))
			pts.append(c + v * raio * (NOTAS.find(notas[i]) + 1) / 6.0)
		if notas.all(func(n): return n in NOTAS):
			var cheio := pts.duplicate()
			var cores := PackedColorArray()
			for q in cheio:
				cores.append(Color(CIANO, 0.55))
			for i in 6: # em triangulos: o poligono pode ser concavo
				d.draw_polygon(PackedVector2Array([c, cheio[i], cheio[(i + 1) % 6]]), PackedColorArray([Color(CIANO, 0.30), cores[i], cores[i]]))
			d.draw_polyline(menu._fecha(pts), Color(CIANO, 0.35), 6.0, true)
			d.draw_polyline(menu._fecha(pts), CIANO.lightened(0.25), 2.2, true)
			for q in pts:
				d.draw_circle(q, 3.6, CIANO.lightened(0.5), true, -1.0, true)
		for k in 5: # letras das voltas, no eixo de cima
			d.draw_string(menu.FONTE_MEDIA, c + Vector2(4, -raio * (k + 1) / 6.0 + 5.0), NOTAS[k], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("dfe8f2", 0.75)))
	radar.name = "Radar"
	radar.set_meta("notas", notas)
	# rotulo e nota de cada ponta: [x do meio, y do rotulo, y da nota]
	var lugares := [[c.x, 32, 50], [252.0, 96, 114], [250.0, 288, 258], [c.x, 350, 320], [50.0, 288, 258], [48.0, 96, 114]]
	for i in 6:
		var l: Array = lugares[i]
		menu._rotulo(g, EIXOS[i][1], Rect2(l[0] - 34.0, l[1], 68, 20), 15, menu.CINZA_TXT, HORIZONTAL_ALIGNMENT_CENTER, menu.FONTE_MEDIA)
		menu._rotulo(g, notas[i], Rect2(l[0] - 30.0, l[2], 60, 32), 32, LARANJA if notas[i] != SEM else menu.CINZA_TXT, HORIZONTAL_ALIGNMENT_CENTER).name = "Nota_" + EIXOS[i][0]
	var y0 := 388.0
	var meia := (r.size.y - y0 - 14.0) * 0.5
	menu._desenho(g, Rect2(0, y0, r.size.x, meia * 2.0), func(d: Control):
		var cor := Color("7f93a8", 0.45)
		d.draw_line(Vector2(20, 0), Vector2(d.size.x - 20, 0), cor, 1.2)
		d.draw_line(Vector2(20, meia), Vector2(d.size.x - 20, meia), cor, 1.2)
		d.draw_line(Vector2(d.size.x * 0.5, 0), Vector2(d.size.x * 0.5, meia * 2.0), cor, 1.2))
	var t: Variant = p.get("totals")
	var jogou := int(_num(t, "matches") if _num(t, "matches") != null else 0) > 0
	var numeros := [["DANO MÉDIO", curto(_num(p.get("averages"), "damage"))], ["ESFERAS", curto(_num(t, "orbs"))],
		["DISTÂNCIA", distancia(_num(t, "distance_m"))], ["CURA", curto(_num(t, "damage_healed"))]]
	for i in 4:
		var q := Vector2((i % 2) * r.size.x * 0.5, y0 + (i / 2) * meia + (meia - 56.0) * 0.5)
		menu._rotulo(g, numeros[i][0], Rect2(q + Vector2(12, 0), Vector2(r.size.x * 0.5 - 24, 22)), 16, menu.CINZA_TXT, HORIZONTAL_ALIGNMENT_CENTER, menu.FONTE_MEDIA)
		menu._rotulo(g, numeros[i][1] if jogou else SEM, Rect2(q + Vector2(8, 22), Vector2(r.size.x * 0.5 - 16, 34)), 28, menu.BRANCO_TXT, HORIZONTAL_ALIGNMENT_CENTER).name = "Numero_%d" % i

# ---------------------------------------------------------------- historico
static func _historico(menu: Control, W: float, m: float) -> void:
	var larg := minf(W - 2.0 * m, 1180.0)
	var y := 150.0
	var r := Rect2((W - larg) * 0.5, y, larg, menu.size.y - menu._baixo() - y)
	_quadro(menu, menu._ui, r, METAL, 18.0)
	var lista: Array = menu.diario.historico
	if menu.diario.estado_historico != "ok" and lista.is_empty():
		_estado(menu, Vector2(W * 0.5, r.get_center().y - 70), menu.diario.estado_historico, menu.diario.carregar_historico, "o histórico")
		return
	if lista.is_empty():
		menu._rotulo(menu._ui, "Nenhuma partida online ainda", Rect2(r.position + Vector2(20, r.size.y * 0.5 - 30), Vector2(larg - 40, 44)), 28, menu.CINZA_TXT, HORIZONTAL_ALIGNMENT_CENTER)
		return
	var util := larg - 40.0
	# colunas: [titulo, inicio, largura] em fracao da linha
	var colunas := [["RESULTADO", 0.0, 0.13], ["CARRO", 0.13, 0.27], ["COLOCAÇÃO", 0.40, 0.15], ["ABATES", 0.55, 0.12], ["DANO", 0.67, 0.13], ["DATA", 0.80, 0.20]]
	for c in colunas:
		menu._rotulo(menu._ui, c[0], Rect2(r.position + Vector2(20 + util * c[1], 10), Vector2(util * c[2], 30)), 17, menu.CINZA_TXT, HORIZONTAL_ALIGNMENT_CENTER, menu.FONTE_MEDIA)
	var rolo := ScrollContainer.new()
	rolo.name = "RoloHistorico"
	rolo.position = r.position + Vector2(20, 44)
	rolo.size = Vector2(util, r.size.y - 58.0)
	rolo.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	rolo.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	rolo.scroll_deadzone = 8
	menu._ui.add_child(rolo)
	var alto := 64.0
	var dentro := Control.new()
	dentro.custom_minimum_size = Vector2(util, lista.size() * alto)
	dentro.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rolo.add_child(dentro)
	for i in lista.size():
		var p: Dictionary = lista[i]
		var linha: Control = menu._desenho(dentro, Rect2(0, i * alto, util, alto - 6.0), func(d: Control):
			d.draw_colored_polygon(menu._poli(Rect2(Vector2.ZERO, d.size), 8), Color(0.55, 0.68, 0.85, 0.10 if i % 2 == 0 else 0.05)))
		linha.name = "Partida_%d" % i
		_vd(menu, linha, Rect2(util * 0.065 - 17, 12, 34, 34), str(p.get("result", "")) == "win")
		var c := carro(menu, p)
		if c.is_empty(): # partida antiga: o servidor nao guardava o carro
			menu._rotulo(linha, SEM, Rect2(util * 0.13, 0, util * 0.27, alto - 6), 22, menu.CINZA_TXT, HORIZONTAL_ALIGNMENT_CENTER)
		else:
			var sk := Skins.achar(c.arq, p.get("skin") if p.get("skin") is String else "padrao")
			menu._foto(linha, menu._icone(sk.icone), Rect2(util * 0.15, 3, 76, 52))
			menu._rotulo(linha, c.nome, Rect2(util * 0.15 + 88, 0, util * 0.25 - 88, alto - 6), 21)
		var pos: Variant = _num(p, "placement")
		var textos := ["%dº" % int(pos) if pos != null and int(pos) > 0 else SEM, curto(_num(p, "kills")), curto(_num(p, "damage")), quando(str(p.get("finished_at", "")))]
		for k in 4:
			var col: Array = colunas[k + 2]
			menu._rotulo(linha, textos[k], Rect2(util * col[1], 0, util * col[2], alto - 6), 22 if k < 3 else 19, menu.BRANCO_TXT if k < 3 else menu.CINZA_TXT, HORIZONTAL_ALIGNMENT_CENTER)

# ---------------------------------------------------------------- trocar a foto
static func janela_avatar(menu: Control) -> void:
	var n := AVATARES.size()
	var tam := Vector2(n * 176.0 + 60.0, 380)
	var o := MenuDiario._fundo(menu, tam, "ESCOLHA SUA FOTO", "A borda muda com o seu elo")
	var e: Variant = elo(menu)
	var tier := str(e.tier) if e is Dictionary and not e.is_empty() else ""
	var atual := avatar(menu.diario.perfil)
	for i in n:
		var id: String = AVATARES[i]
		var g: Control = menu._grupo(Rect2(o + Vector2(36 + i * 176.0, 104), Vector2(164, 210)))
		_quadro(menu, g, Rect2(Vector2.ZERO, g.size), OURO if id == atual else METAL, 12.0)
		borda(menu, g, Vector2(82, 88), 62.0, tier, id)
		if menu.diario.trocando_avatar == id:
			menu._rotulo(g, "AGUARDE…", Rect2(6, 164, 152, 34), 19, menu.CINZA_TXT, HORIZONTAL_ALIGNMENT_CENTER)
		elif id == atual:
			menu._rotulo(g, "EM USO", Rect2(6, 164, 152, 34), 20, MenuDiario.VERDE, HORIZONTAL_ALIGNMENT_CENTER)
		else:
			menu._rotulo(g, "USAR", Rect2(6, 164, 152, 34), 20, menu.BRANCO_TXT, HORIZONTAL_ALIGNMENT_CENTER)
			if menu.diario.trocando_avatar == "":
				menu._acao(g, menu.escolher_avatar.bind(id), "foto_" + id)
	if menu.diario.erro != "":
		menu._rotulo(menu._ui, menu.diario.erro, Rect2(o + Vector2(20, 328), Vector2(tam.x - 40, 30)), 20, Color("ff9a8a"), HORIZONTAL_ALIGNMENT_CENTER)

# ---------------------------------------------------------------- pecas
## Quadro azul escuro com moldura de metal ou ouro e parafusos nos cantos.
static func _quadro(menu: Control, pai: Control, r: Rect2, borda_cor: Array, corte: float) -> Control:
	return menu._desenho(pai, r, func(d: Control):
		var t := Rect2(Vector2.ZERO, d.size)
		for k in 3:
			d.draw_colored_polygon(menu._poli(Rect2(Vector2(-k * 2, 4 - k), t.size + Vector2(k * 4, k * 2)), corte + k * 2), Color(0, 0, 0, 0.14))
		d.draw_colored_polygon(menu._poli(t, corte), Color("070b11"))
		menu._grad(d, menu._poli(t.grow(-1.5), corte - 1), borda_cor[0], borda_cor[1], 0, d.size.y)
		d.draw_colored_polygon(menu._poli(t.grow(-5), corte - 3), Color("070b11"))
		menu._grad(d, menu._poli(t.grow(-6), corte - 3), AZUL, AZUL_ESCURO, 6, d.size.y)
		if corte >= 16.0:
			for x in [corte, d.size.x - corte]:
				for y in [corte, d.size.y - corte]:
					d.draw_circle(Vector2(x, y), 3.6, Color("070b11"), true, -1.0, true)
					d.draw_circle(Vector2(x, y), 2.2, borda_cor[0], true, -1.0, true))

## Plaquinha comprida com pontas, para rotulos.
static func _placa(menu: Control, pai: Control, r: Rect2, borda_cor: Array) -> Control:
	return menu._desenho(pai, r, func(d: Control):
		var w := d.size.x
		var h := d.size.y
		var f := func(k: float) -> PackedVector2Array:
			return PackedVector2Array([Vector2(k, h * 0.5), Vector2(h * 0.36 + k * 0.5, k), Vector2(w - h * 0.36 - k * 0.5, k), Vector2(w - k, h * 0.5), Vector2(w - h * 0.36 - k * 0.5, h - k), Vector2(h * 0.36 + k * 0.5, h - k)])
		d.draw_colored_polygon(f.call(-2.0), Color("070b11"))
		menu._grad(d, f.call(0.0), borda_cor[0], borda_cor[1], 0, h)
		menu._grad(d, f.call(3.0), AZUL.lightened(0.06), AZUL_ESCURO, 0, h))
