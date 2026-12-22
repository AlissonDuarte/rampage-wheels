## Placar final da partida online e o que o jogador ganhou (diferenca no perfil e na carteira do backend).
extends CanvasLayer

const Online := preload("res://scripts/online.gd")
const Perfil := preload("res://scripts/perfil.gd")

var url := ""
var _online: Node
var _antes := {}
var _premio := Label.new()
var _placar: Dictionary = {}

func _ready() -> void:
	layer = 20
	visible = false
	if url.begins_with("http") and not "127.0.0.1:9" in url:
		_online = Online.new()
		add_child(_online)
		_antes = await _saldos()

## {"xp", "level", "coins", "trophies"} ou vazio se nao deu para consultar.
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
	coluna.add_child(_rotulo(titulo(placar.get("linhas", []), meu_car), 40, Color("ffc21f")))
	var motivo := "Alguém chegou a 20 pontos" if str(placar.get("motivo", "")) == "alvo" else "Tempo esgotado"
	coluna.add_child(_rotulo(motivo, 16, Color("9fb3c8")))
	var grade := GridContainer.new()
	grade.columns = 6
	grade.add_theme_constant_override("h_separation", 28)
	coluna.add_child(grade)
	for t in ["#", "Jogador", "Saldo", "Abates", "Mortes", "Dano"]:
		grade.add_child(_rotulo(t, 16, Color("9fb3c8")))
	for l in placar.get("linhas", []):
		var meu := int(l.car) == meu_car
		var cor := Color("4dff94") if meu else Color.WHITE
		var nome := "Você" if meu else ("Bot %d" if l.get("bot", false) else "Jogador %d") % (int(l.car) + 1)
		for v in [str(int(l.pos)), nome, str(int(l.saldo)), str(int(l.kills)), str(int(l.deaths)), str(int(l.dano))]:
			grade.add_child(_rotulo(v, 20, cor))
	_premio.text = "Gravando o resultado…"
	_premio.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_premio.add_theme_font_size_override("font_size", 18)
	coluna.add_child(_premio)
	var botao := Button.new()
	botao.text = "Voltar ao menu"
	botao.custom_minimum_size = Vector2(260, 52)
	botao.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	botao.pressed.connect(func():
		Perfil.online = {}
		get_tree().change_scene_to_file("res://menu.tscn"))
	coluna.add_child(botao)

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
	_premio.text = "Você ganhou +%d moedas  ·  +%d troféus  ·  +%d XP\nSaldo: %d moedas  ·  %d troféus  ·  nível %d" % [depois.coins - _antes.coins, depois.trophies - _antes.trophies, depois.xp - _antes.xp, depois.coins, depois.trophies, depois.level]
