## Placar final da partida online e o que o jogador ganhou (diferenca no perfil e na carteira do backend).
## A partida local (contra bots) usa mostrar_local: so o desempenho, sem premio e sem falar com o servidor.
extends CanvasLayer

const Online := preload("res://scripts/online.gd")
const Perfil := preload("res://scripts/perfil.gd")
const MenuRank := preload("res://scripts/menu_rank.gd")
const Emblema := preload("res://scripts/emblema.gd")

var url := ""
var _online: Node
var _antes := {}
var _premio := Label.new()
var _trofeus: Label
var _linha_rank: HBoxContainer
var _destaque: Label
var _placar: Dictionary = {}

func _ready() -> void:
	layer = 20
	visible = false
	if url.begins_with("http") and not "127.0.0.1:9" in url:
		_online = Online.new()
		add_child(_online)
		_antes = await _saldos()

## {"xp", "level", "coins", "trophies", "rank"} ou vazio se nao deu para consultar. "rank" vazio = indisponivel.
func _saldos() -> Dictionary:
	if _online == null:
		return {}
	_online.url = url
	if not await _online.entrar():
		return {}
	var p: Dictionary = await _online._http(HTTPClient.METHOD_GET, "/v1/profile")
	var w: Dictionary = await _online._http(HTTPClient.METHOD_GET, "/v1/wallet")
	if not p.ok or not w.ok:
		return {}
	var s := {"xp": int(p.dados.get("xp", 0)), "level": int(p.dados.get("level", 1)), "coins": 0, "trophies": 0}
	for c in w.dados.get("wallets", []):
		s[str(c.get("currency", ""))] = int(c.get("balance", 0))
	var k: Dictionary = await _online._http(HTTPClient.METHOD_GET, "/v1/rank")
	s["rank"] = k.dados if k.ok and MenuRank.valido(k.dados) else {}
	return s

static func titulo(linhas: Array, meu_car: int) -> String:
	for l in linhas:
		if int(l.car) == meu_car:
			if int(l.pos) == 1:
				return "EMPATE" if linhas.filter(func(o): return int(o.pos) == 1).size() > 1 else "VITÓRIA!"
			return "%dº LUGAR" % int(l.pos)
	return "FIM DE PARTIDA"

func mostrar(placar: Dictionary, meu_car: int) -> void:
	if visible:
		return
	_placar = placar
	visible = true
	var motivo := "Alguém chegou a 20 pontos" if str(placar.get("motivo", "")) == "alvo" else "Tempo esgotado"
	var coluna := _tabela(titulo(placar.get("linhas", []), meu_car), motivo, placar.get("linhas", []), meu_car)
	_premio.text = "Gravando o resultado…"
	_premio.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_premio.add_theme_font_size_override("font_size", 18)
	coluna.add_child(_premio)
	_trofeus = _rotulo("", 30, Color.WHITE)
	_trofeus.visible = false
	coluna.add_child(_trofeus)
	MenuRank.ultima_de_sala = bool(Perfil.online.get("custom", false))
	MenuRank.ultima_sem_rank = not (bool(Perfil.online.ranked) if Perfil.online.has("ranked") else MenuRank.valeu(placar))
	if MenuRank.ultima_sem_rank: # ja avisa, mesmo que o registro falhe
		_sem_trofeus()
	_linha_rank = HBoxContainer.new()
	_linha_rank.alignment = BoxContainer.ALIGNMENT_CENTER
	_linha_rank.add_theme_constant_override("separation", 12)
	_linha_rank.visible = false
	coluna.add_child(_linha_rank)
	_destaque = _rotulo("", 28, Color.WHITE)
	_destaque.visible = false
	coluna.add_child(_destaque)
	coluna.add_child(_voltar())

## Resultado da partida local: linhas de metricas.gd. Nada e gravado nem premiado.
func mostrar_local(metricas: Array) -> void:
	if visible:
		return
	visible = true
	process_mode = Node.PROCESS_MODE_ALWAYS # o jogo fica parado atras
	var linhas := []
	for d in metricas:
		linhas.append({"car": 0 if d.nivel == "jogador" else 1, "nome": d.nome, "kills": d.abates, "deaths": d.mortes, "saldo": 2 * int(d.abates) - int(d.mortes), "dano": d.dano_causado})
	linhas.sort_custom(func(a, b): # a mesma ordem do placar e do servidor
		if a.saldo != b.saldo:
			return a.saldo > b.saldo
		return a.deaths < b.deaths if a.deaths != b.deaths else a.dano > b.dano)
	for i in linhas.size():
		linhas[i]["pos"] = i + 1
	var coluna := _tabela("RESULTADO", "Partida local contra bots", linhas, 0)
	coluna.add_child(_rotulo("Sem prêmios: moedas, XP, troféus e missões só nas partidas online.", 18, Color("ffb347")))
	coluna.add_child(_voltar())

func _tabela(nome_da_tela: String, motivo: String, linhas: Array, meu_car: int) -> VBoxContainer:
	var fundo := ColorRect.new()
	fundo.color = Color(0.02, 0.03, 0.06, 0.86)
	fundo.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(fundo)
	var centro := CenterContainer.new()
	centro.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(centro)
	var coluna := VBoxContainer.new()
	coluna.add_theme_constant_override("separation", 8)
	centro.add_child(coluna)
	coluna.add_child(_rotulo(nome_da_tela, 40, Color("ffc21f")))
	coluna.add_child(_rotulo(motivo, 16, Color("9fb3c8")))
	var grade := GridContainer.new()
	grade.columns = 6
	grade.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	grade.add_theme_constant_override("h_separation", 28)
	coluna.add_child(grade)
	for t in ["#", "Jogador", "Saldo", "Abates", "Mortes", "Dano"]:
		grade.add_child(_rotulo(t, 16, Color("9fb3c8")))
	for l in linhas:
		var meu := int(l.car) == meu_car
		var cor := Color("4dff94") if meu else Color.WHITE
		var nome := "Você" if meu else ("Bot %d" if l.get("bot", false) else "Jogador %d") % (int(l.car) + 1)
		if not meu and l.has("nome"):
			nome = l.nome
		for v in [str(int(l.pos)), nome, str(int(l.saldo)), str(int(l.kills)), str(int(l.deaths)), str(int(l.dano))]:
			grade.add_child(_rotulo(v, 20, cor))
	return coluna

func _voltar() -> Button:
	var botao := Button.new()
	botao.text = "Voltar ao menu"
	botao.custom_minimum_size = Vector2(300, 84) # alvo de toque do celular
	botao.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	botao.pressed.connect(func():
		Perfil.online = {}
		get_tree().paused = false
		get_tree().change_scene_to_file("res://menu.tscn"))
	return botao

func _rotulo(texto: String, tam: int, cor: Color) -> Label:
	var r := Label.new()
	r.text = texto
	r.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	r.add_theme_font_size_override("font_size", tam)
	r.add_theme_color_override("font_color", cor)
	return r

## O servidor de partida avisou se o /finish foi aceito.
func registrado(ok: bool) -> void:
	if not ok:
		_premio.text = "Não foi possível gravar o resultado: esta partida não dá recompensas."
		return
	var depois := await _saldos()
	if depois.is_empty() or _antes.is_empty():
		_premio.text = "Resultado gravado. Confira as recompensas no seu perfil."
		return
	_premio.text = "Você ganhou +%d moedas  ·  +%d XP\nSaldo: %d moedas  ·  nível %d" % [depois.coins - _antes.coins, depois.xp - _antes.xp, depois.coins, depois.level]
	_mostrar_rank(depois)

func _sem_trofeus() -> void:
	_trofeus.text = MenuRank.motivo()
	_trofeus.add_theme_font_size_override("font_size", 22)
	_trofeus.add_theme_color_override("font_color", Color("ffb347"))
	_trofeus.visible = true

## Trofeus ganhos ou perdidos, o rank depois da partida e o destaque de promocao ou rebaixamento.
func _mostrar_rank(depois: Dictionary) -> void:
	var dif: int = depois.trophies - _antes.trophies
	_trofeus.text = ("+%d troféus" % dif) if dif > 0 else (("−%d troféus" % -dif) if dif < 0 else "Troféus sem mudança")
	_trofeus.add_theme_color_override("font_color", Color("4dff94") if dif > 0 else (Color("ff7a6b") if dif < 0 else Color("cfc6b9")))
	_trofeus.visible = true
	_trofeus.add_theme_font_size_override("font_size", 30)
	if MenuRank.ultima_sem_rank and dif == 0:
		_sem_trofeus()
	else:
		MenuRank.ultima_sem_rank = false # o servidor mexeu nos trofeus: vale o que ele fez
	var rank: Dictionary = depois.rank
	if rank.is_empty():
		_premio.text += "\n%d troféus  ·  rank indisponível" % depois.trophies
		return
	var caixa := Control.new()
	caixa.custom_minimum_size = Vector2(72, 72)
	caixa.add_child(Emblema.criar(rank.tier, int(rank.get("division", 0)), Rect2(0, 0, 72, 72)))
	_linha_rank.add_child(caixa)
	_linha_rank.add_child(_rotulo("%s  ·  %d troféus" % [MenuRank.nome(rank), int(rank.trophies)], 24, Color("ffd98a")))
	_linha_rank.visible = true
	var antes: Dictionary = _antes.rank
	if antes.is_empty() or MenuRank.degrau(antes) == MenuRank.degrau(rank):
		return
	var subiu := MenuRank.degrau(rank) > MenuRank.degrau(antes)
	_destaque.text = ("▲ PROMOVIDO PARA %s!" if subiu else "▼ REBAIXADO PARA %s") % MenuRank.nome(rank).to_upper()
	_destaque.add_theme_color_override("font_color", Color("ffc21f") if subiu else Color("ff7a6b"))
	_destaque.visible = true
	if subiu: # pulso curto para comemorar
		var t := caixa.create_tween().set_loops(3)
		caixa.pivot_offset = Vector2(36, 36)
		t.tween_property(caixa, "scale", Vector2.ONE * 1.25, 0.22)
		t.tween_property(caixa, "scale", Vector2.ONE, 0.22)
