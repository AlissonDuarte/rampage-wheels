## Saldos, missoes diarias, bonus de login e resultado da partida com o servidor simulado.
## godot --headless --path jogo --script res://testes/diario.gd [-- --perfil-mobile]
## Com janela e --fotos=<pasta> salva o menu, as missoes e o popup.
extends "res://testes/menu.gd"

var chamadas := []
var modo := "ok" # "ok", "antigo" (404) ou "sem_rede"
var coins := 1250
var daily := {"date": "2026-12-22", "resets_at": "2099-01-01T00:00:00Z",
	"login": {"day": 3, "claimed": false, "rewards": [{"day": 1, "currency": "coins", "amount": 50}, {"day": 2, "currency": "coins", "amount": 75},
		{"day": 3, "currency": "coins", "amount": 100}, {"day": 4, "currency": "coins", "amount": 125}, {"day": 5, "currency": "coins", "amount": 150},
		{"day": 6, "currency": "coins", "amount": 200}, {"day": 7, "currency": "gems", "amount": 5}]},
	"missions": [{"id": "abates", "title": "Faça 5 abates", "progress": 5, "target": 5, "reward": {"currency": "coins", "amount": 100}, "claimed": false},
		{"id": "partidas", "title": "Jogue 3 partidas online", "progress": 1, "target": 3, "reward": {"currency": "coins", "amount": 80}, "claimed": false},
		{"id": "vencer", "title": "Vença uma partida", "progress": 1, "target": 1, "reward": {"currency": "trophies", "amount": 10}, "claimed": true}]}

func _carteiras() -> Array:
	return [{"currency": "coins", "balance": coins}, {"currency": "trophies", "balance": 87}, {"currency": "gems", "balance": 15}]

func _servidor(metodo: int, rota: String) -> Dictionary:
	chamadas.append(rota)
	if modo == "sem_rede":
		return {"ok": false, "codigo": 0, "dados": null}
	if rota == "/v1/wallet":
		return {"ok": true, "codigo": 200, "dados": {"wallets": _carteiras()}}
	if modo == "antigo":
		return {"ok": false, "codigo": 404, "dados": null}
	if metodo == HTTPClient.METHOD_GET:
		return {"ok": true, "codigo": 200, "dados": JSON.parse_string(JSON.stringify(daily))}
	var premio := 100
	if rota == "/v1/daily/login/claim":
		daily.login.claimed = true
	else:
		daily.missions[0].claimed = true
	coins += premio
	return {"ok": true, "codigo": 200, "dados": {"currency": "coins", "amount": premio, "wallets": _carteiras()}}

func _textos(no: Node) -> Array:
	return no.find_children("*", "Label", true, false).map(func(l): return l.text)

func _foto_em(nome: String) -> void:
	var pasta := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--fotos="):
			pasta = a.substr(8)
	if pasta == "":
		return
	for i in 30:
		await process_frame
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(pasta)
	var sufixo := "_celular" if "--perfil-mobile" in OS.get_cmdline_user_args() else "_pc"
	root.get_texture().get_image().save_png(pasta.path_join(nome + sufixo + ".png"))

## Botoes da janela na tela, com 84 px ou mais, sem textos cortados.
func _layout(menu: Control, nome: String) -> void:
	var tela := Rect2(Vector2.ZERO, menu.size)
	var bons: bool = menu.alvos.values().all(func(r: Rect2): return tela.encloses(r) and r.size.x >= 83.9 and r.size.y >= 83.9)
	var cortados := []
	for l in menu._ui.find_children("*", "Label", true, false):
		var lb := l as Label
		if lb.get_theme_font("font").get_string_size(lb.text, HORIZONTAL_ALIGNMENT_LEFT, -1, lb.get_theme_font_size("font_size")).x > lb.size.x + 1.0:
			cortados.append(lb.text)
	ver(bons and cortados.is_empty(), "%s: botoes grandes na tela e textos inteiros %s" % [nome, cortados])

func _abrir_menu() -> Control:
	change_scene_to_file("res://menu.tscn")
	await esperar(12)
	return current_scene

func _rodar() -> void:
	if DisplayServer.get_name() == "headless":
		await process_frame
		root.size = Vector2i(1792, 828) if "--perfil-mobile" in OS.get_cmdline_user_args() else Vector2i(1280, 720)
	var Diario: GDScript = load("res://scripts/diario.gd")
	Diario.falso = _servidor
	daily.resets_at = Time.get_datetime_string_from_unix_time(int(Time.get_unix_time_from_system()) + 5 * 3600 + 1200) + "Z"
	var menu := await _abrir_menu()
	ver(menu.janela == "bonus", "popup do bonus abre sozinho quando nao resgatado")
	_layout(menu, "bonus")
	await _foto_em("bonus")
	await clicar(menu.alvos["resgatar_bonus"].get_center())
	await esperar()
	ver(coins == 1350 and menu.diario.saldos.coins == 1350 and "VOLTE AMANHÃ" in _textos(menu._ui) and not menu.alvos.has("resgatar_bonus"), "resgatar o bonus soma as moedas e nao deixa resgatar de novo")
	await clicar(menu.alvos["fechar"].get_center())
	await esperar()
	ver("1350" in _textos(menu._ui) and "87" in _textos(menu._ui) and "15" in _textos(menu._ui), "saldos reais na barra, com gemas")
	var MenuDiario: GDScript = load("res://scripts/menu_diario.gd")
	ver(MenuDiario.unix("2026-12-23T00:00:00-03:00") == MenuDiario.unix("2026-12-23T03:00:00Z"), "horario de renovacao respeita o fuso")
	ver(menu._ui.find_child("PontoPremio", true, false) != null, "ponto avisa missao pronta")
	await _foto_em("menu")
	await clicar(menu.alvos["missoes"].get_center())
	await esperar()
	var t := _textos(menu._ui)
	ver("Faça 5 abates" in t and "1/3" in t and "RESGATADA" in t and "EM CURSO" in t and menu.alvos.has("resgatar_abates") and not menu.alvos.has("resgatar_partidas"), "missoes com progresso; so a completa tem RESGATAR")
	_layout(menu, "missoes")
	await _foto_em("missoes")
	await clicar(menu.alvos["resgatar_abates"].get_center())
	await esperar()
	ver(menu.diario.saldos.coins == 1450 and not menu.alvos.has("resgatar_abates"), "resgatar missao atualiza saldo e botao")
	await clicar(menu.alvos["fechar"].get_center())
	await esperar()
	ver(menu._ui.find_child("PontoPremio", true, false) == null, "sem nada a resgatar o ponto some")
	menu.abrir("garagem")
	await esperar(10)
	ver("1450" in _textos(menu._ui), "garagem mostra o saldo")
	daily.login.claimed = false
	menu = await _abrir_menu()
	ver(menu.janela == "" and chamadas.count("/v1/wallet") >= 2, "reabrir o menu atualiza o saldo e nao repete o popup no mesmo dia")
	for m in ["antigo", "sem_rede"]:
		modo = m
		menu = await _abrir_menu()
		await clicar(menu.alvos["missoes"].get_center())
		await esperar()
		ver("Indisponível no momento" in _textos(menu._ui), "%s: missoes indisponiveis, sem travar" % m)
		await clicar(menu.alvos["fechar"].get_center())
		await esperar()
		ver(menu.alvos.has("jogar") and ("—" in _textos(menu._ui)) == (m == "sem_rede"), "%s: menu normal (saldo %s)" % [m, "indisponivel" if m == "sem_rede" else "segue visivel"])
	await _resultado()
	Diario.falso = Callable()
	DirAccess.remove_absolute(Perfil.arquivo)
	print("FIM falhas=%d" % falhas)
	quit(1 if falhas else 0)

class Carteira extends Node:
	var url := ""
	var coins := 100
	func entrar() -> bool:
		return true
	func _http(_metodo: int, rota: String) -> Dictionary:
		if rota == "/v1/profile":
			return {"ok": true, "dados": {"xp": coins, "level": 2}}
		return {"ok": true, "dados": {"wallets": [{"currency": "coins", "balance": coins}, {"currency": "trophies", "balance": coins / 10}]}}

func _resultado() -> void:
	var fim: CanvasLayer = load("res://scripts/fim_partida.gd").new()
	root.add_child(fim)
	var c := Carteira.new()
	fim.add_child(c)
	fim._online = c
	fim._antes = await fim._saldos()
	fim.mostrar({"motivo": "alvo", "linhas": [{"car": 0, "pos": 1, "saldo": 20, "kills": 10, "deaths": 0, "dano": 900}]}, 0)
	c.coins = 120
	await fim.registrado(true)
	ver(fim._premio.text.begins_with("Você ganhou +20 moedas  ·  +20 XP") and "Saldo: 120 moedas" in fim._premio.text and fim._trofeus.text == "+2 troféus", "resultado mostra ganho e saldo")
	await _foto_em("resultado")
	fim.queue_free()
