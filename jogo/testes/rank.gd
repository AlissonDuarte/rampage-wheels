## Rank no menu, tela de ranking e resultado da partida (ganho, perda, promocao, rebaixamento) com servidor simulado.
## godot --headless --path jogo --script res://testes/rank.gd [-- --perfil-mobile]   Com janela e --fotos=<pasta> salva as telas.
extends "res://testes/diario.gd"

const DEFINICOES := [["sucata", "Sucata", 0, 3], ["ferrugem", "Ferrugem", 300, 3], ["cromo", "Cromo", 600, 3], ["turbo", "Turbo", 900, 3],
	["nitro", "Nitro", 1200, 3], ["inferno", "Inferno", 1500, 3], ["lenda", "Lenda", 1800, 0], ["rei_da_poeira", "Rei da Poeira", 2200, 0]]

var trofeus := 750

static func rank_de(id: String, divisao: int, qtd: int, piso: int, teto: Variant) -> Dictionary:
	var nome := ""
	var tiers := []
	for d in DEFINICOES:
		tiers.append({"id": d[0], "name": d[1], "min": d[2], "divisions": d[3]})
		if d[0] == id:
			nome = d[1]
	return {"trophies": qtd, "tier": id, "name": nome, "division": divisao, "floor": piso, "next_at": teto, "tiers": tiers}

func _servidor(metodo: int, rota: String) -> Dictionary:
	if rota == "/v1/rank":
		if modo != "ok":
			return {"ok": false, "codigo": 404 if modo == "antigo" else 0, "dados": null}
		return {"ok": true, "codigo": 200, "dados": JSON.parse_string(JSON.stringify(rank_de("cromo", 2, trofeus, 700, 800)))}
	return super(metodo, rota)

class Placar extends Node:
	var url := ""
	var trofeus := 0
	var rank: Variant = null
	func entrar() -> bool:
		return true
	func _http(_metodo: int, rota: String) -> Dictionary:
		if rota == "/v1/profile":
			return {"ok": true, "dados": {"xp": 100, "level": 2}}
		if rota == "/v1/rank":
			return {"ok": rank != null, "dados": rank}
		return {"ok": true, "dados": {"wallets": [{"currency": "coins", "balance": 500}, {"currency": "trophies", "balance": trofeus}]}}

func _partida(nome: String, antes: Array, depois: Array, humanos := 3) -> CanvasLayer:
	var fim: CanvasLayer = load("res://scripts/fim_partida.gd").new()
	root.add_child(fim)
	var p := Placar.new()
	fim.add_child(p)
	fim._online = p
	p.trofeus = antes[0]
	p.rank = antes[1]
	fim._antes = await fim._saldos()
	var linhas := []
	for i in 5:
		linhas.append({"car": i, "pos": i + 1, "saldo": 20 - i * 3, "kills": 10 - i, "deaths": i, "dano": 900 - i * 90, "bot": i >= humanos})
	fim.mostrar({"motivo": "alvo", "linhas": linhas}, 0)
	p.trofeus = depois[0]
	p.rank = depois[1]
	await fim.registrado(true)
	await esperar(100)
	var tela := Rect2(Vector2.ZERO, root.get_visible_rect().size)
	var fora := fim.find_children("*", "Control", true, false).filter(func(c): return (c is Label or c is Button) and c.is_visible_in_tree() and not tela.encloses(c.get_global_rect()))
	ver(fora.is_empty(), "%s: resultado cabe na tela" % nome)
	await _foto_em("resultado_" + nome)
	return fim

func _rodar() -> void:
	if DisplayServer.get_name() == "headless":
		await process_frame
		root.size = Vector2i(1792, 828) if "--perfil-mobile" in OS.get_cmdline_user_args() else Vector2i(1280, 720)
	var Diario: GDScript = load("res://scripts/diario.gd")
	var MenuRank: GDScript = load("res://scripts/menu_rank.gd")
	var Emblema: GDScript = load("res://scripts/emblema.gd")
	Diario.falso = _servidor
	daily.login.claimed = true
	var menu := await _abrir_menu()
	ver("Cromo II" in _textos(menu._ui) and menu._ui.find_child("Emblema_cromo", true, false) != null, "menu mostra emblema, nome e divisao")
	await _foto_em("menu")
	await clicar(menu.alvos["rank"].get_center())
	await esperar()
	var t := _textos(menu._ui)
	ver(menu.janela == "rank" and DEFINICOES.all(func(d): return menu._ui.find_child("Degrau_" + d[0], true, false) != null), "tocar no emblema abre a escada dos 8 tiers")
	ver("VOCÊ" in t and "750 troféus" in t and "Faltam 50 troféus para Cromo III" in t, "posicao atual e quanto falta")
	var barra: Control = menu._ui.find_child("BarraRank", true, false)
	ver(barra != null and absf(float(barra.get_meta("parte")) - 0.5) < 0.001, "barra vai do piso ate a proxima divisao")
	_layout(menu, "ranking")
	await _foto_em("ranking")
	ver(MenuRank.proximo(rank_de("cromo", 3, 850, 800, 900)) == "Turbo I" and MenuRank.proximo(rank_de("inferno", 3, 1750, 1700, 1800)) == "Lenda", "proximo degrau na troca de tier")
	menu.diario.rank = rank_de("rei_da_poeira", 0, 5000, 2200, null)
	menu.montar()
	await esperar()
	ver("Topo da escada alcançado" in _textos(menu._ui) and "Rei da Poeira" in _textos(menu._ui), "topo sem proxima divisao")
	await _foto_em("ranking_topo")
	await clicar(menu.alvos["fechar"].get_center())
	await esperar()
	await clicar(menu.alvos["perfil"].position + Vector2(30, 40))
	await esperar()
	ver(menu.conta != null, "o resto do cartao continua abrindo a conta")
	menu.fechar_conta()
	for m in ["antigo", "sem_rede"]:
		modo = m
		menu = await _abrir_menu()
		ver("Rank indisponível" in _textos(menu._ui) and menu.alvos.has("jogar"), "%s: menu normal, rank indisponivel" % m)
		await clicar(menu.alvos["rank"].get_center())
		await esperar()
		ver("Indisponível no momento" in _textos(menu._ui), "%s: tela de ranking indisponivel" % m)
		await clicar(menu.alvos["fechar"].get_center())
		await esperar()
	# todos os emblemas, lado a lado
	menu.visible = false
	var folha := Control.new()
	root.add_child(folha)
	for i in Emblema.TIERS.size():
		var e: Control = Emblema.criar(Emblema.TIERS[i], 0 if i > 5 else i % 3 + 1, Rect2(20 + i * 155, 260, 150, 150))
		folha.add_child(e)
	await _foto_em("emblemas")
	folha.queue_free()
	var cromo1 := rank_de("cromo", 1, 690, 600, 700)
	var cromo2 := rank_de("cromo", 2, 720, 700, 800)
	var fim := await _partida("promocao", [690, cromo1], [720, cromo2])
	ver(fim._trofeus.text == "+30 troféus" and fim._destaque.visible and fim._destaque.text == "▲ PROMOVIDO PARA CROMO II!", "ganho com promocao")
	fim.queue_free()
	fim = await _partida("rebaixamento", [600, rank_de("cromo", 1, 600, 600, 700)], [580, rank_de("ferrugem", 3, 580, 500, 600)])
	ver(fim._trofeus.text == "−20 troféus" and fim._destaque.text == "▼ REBAIXADO PARA FERRUGEM III", "perda com rebaixamento")
	fim.queue_free()
	fim = await _partida("perda", [760, rank_de("cromo", 2, 760, 700, 800)], [750, rank_de("cromo", 2, 750, 700, 800)])
	ver(fim._trofeus.text == "−10 troféus" and not fim._destaque.visible, "perda sem mudar de divisao")
	fim.queue_free()
	fim = await _partida("sem_rank", [100, null], [100, null])
	ver(fim._trofeus.text == "Troféus sem mudança" and not fim._linha_rank.visible and "rank indisponível" in fim._premio.text, "sem /v1/rank o resultado segue")
	fim.queue_free()
	fim = await _partida("sem_trofeus", [750, cromo2], [750, cromo2], 2)
	ver(fim._trofeus.text == "Sem troféus: menos de 3 carros com jogadores" and MenuRank.ultima_sem_rank, "2 carros com jogador: avisa que nao valeu")
	fim.queue_free()
	var PerfilJogo: GDScript = load("res://scripts/perfil.gd")
	PerfilJogo.online = {"ranked": false, "custom": true}
	fim = await _partida("sala", [750, cromo2], [750, cromo2], 5)
	ver(fim._trofeus.text == "Sem troféus: partida personalizada", "sala personalizada: o motivo certo")
	fim.queue_free()
	PerfilJogo.online = {"ranked": false} # o que o backend disse vale mais que a contagem do placar
	fim = await _partida("backend_nao_vale", [750, cromo2], [750, cromo2], 5)
	ver(fim._trofeus.text.begins_with("Sem troféus"), "partida marcada ranked=false pelo backend")
	fim.queue_free()
	PerfilJogo.online = {}
	var Resultado: GDScript = load("res://servidor/resultado.gd")
	for humanos in [2, 3]:
		var r: Node = Resultado.new()
		r.configurar({}, range(5).map(func(i): return {"car": i, "role": "driver", "bot": i >= humanos}), "")
		ver(r.vale_rank() == (humanos >= 3), "servidor: %d carros com jogador %s" % [humanos, "vale" if humanos >= 3 else "nao vale"])
		r.free()
	modo = "ok"
	menu.visible = true
	menu = await _abrir_menu()
	await clicar(menu.alvos["rank"].get_center())
	await esperar()
	ver("Última partida — Sem troféus: menos de 3 carros com jogadores" in _textos(menu._ui), "ranking diz que a ultima partida nao valeu")
	_layout(menu, "ranking sem trofeus")
	await _foto_em("ranking_sem_trofeus")
	Diario.falso = Callable()
	DirAccess.remove_absolute(Perfil.arquivo)
	print("FIM falhas=%d" % falhas)
	quit(1 if falhas else 0)
