## Loja (so layout) com servidor simulado: abre pela aba, pelo atalho e pelas pilulas, troca de secao, rola, abre o item,
## pagar so avisa "em breve" (nada e gasto nem liberado) e volta.
## godot --headless --path jogo --script res://testes/loja.gd [-- --perfil-mobile --toque]   Com --fotos=<pasta> salva as telas.
extends "res://testes/diario.gd"

var pedidos := []

func _servidor(metodo: int, rota: String) -> Dictionary:
	pedidos.append(rota)
	return super(metodo, rota)

func _tocar_em(menu: Control, nome: String) -> void:
	if not menu.alvos.has(nome):
		ver(false, "falta o botao " + nome)
		return
	await clicar(menu.alvos[nome].get_center())
	await esperar(16)

func _separados(menu: Control, nome: String) -> void:
	_layout(menu, nome)
	var ok := true
	for a in menu.alvos:
		for b in menu.alvos:
			if a < b and menu.alvos[a].grow(-0.5).intersects(menu.alvos[b]):
				ok = false
				print("  encosta: ", a, " em ", b)
	ver(ok, nome + ": botoes separados")

func _arrastar(de: Vector2, dy: float) -> void:
	for passo in 12: # aperta, arrasta e solta
		var e: InputEvent
		if passo == 0 or passo == 11:
			e = InputEventScreenTouch.new()
			e.pressed = passo == 0
		else:
			e = InputEventScreenDrag.new()
			e.relative = Vector2(0, dy / 10.0)
		e.position = de + Vector2(0, dy * minf(passo, 10) / 10.0)
		root.push_input(e, true)
		if e is InputEventScreenTouch: # o mouse que o celular emula aperta o cartao
			var m := InputEventMouseButton.new()
			m.button_index = MOUSE_BUTTON_LEFT
			m.pressed = e.pressed
			m.position = e.position
			root.push_input(m, true)
		await process_frame

func _rodar() -> void:
	var cel := "--perfil-mobile" in OS.get_cmdline_user_args()
	if DisplayServer.get_name() == "headless":
		await process_frame
		root.size = Vector2i(1792, 828) if cel else Vector2i(1280, 720)
	Perfil.arquivo = "user://perfil_teste_loja_%s.cfg" % ("cel" if cel else "pc")
	DirAccess.remove_absolute(Perfil.arquivo)
	Online.arquivo_padrao = "user://online_teste_loja_%s.cfg" % ("cel" if cel else "pc")
	Online._sessoes.clear()
	var c := ConfigFile.new()
	c.set_value("servidor", "url", "http://127.0.0.1:9")
	c.set_value("conta", "refresh", "token-de-teste")
	c.save(Online.arquivo_padrao)
	var ML: GDScript = load("res://scripts/menu_loja.gd")
	var Ex: GDScript = load("res://scripts/loja_exemplo.gd")
	var Skins: GDScript = load("res://scripts/skins.gd")
	load("res://scripts/diario.gd").falso = _servidor
	daily.login.claimed = true
	# contas
	ver(ML.milhar(840) == "840" and ML.milhar(1200) == "1.200" and ML.valor({"moeda": "brl", "preco": 490}) == "R$ 4,90", "precos escritos em portugues")
	var qua := {"weekday": 3, "hour": 22, "minute": 30, "second": 15}
	var seg := {"weekday": 1, "hour": 0, "minute": 0, "second": 0}
	var dom := {"weekday": 0, "hour": 23, "minute": 59, "second": 59}
	ver(ML.tempo(ML.falta("dia", qua)) == "01:29:45" and ML.tempo(ML.falta("semana", qua)) == "4d 01h" and ML.falta("semana", seg) == 7 * 86400 and ML.falta("semana", dom) == 1, "contador vira a meia-noite e na segunda")
	var catalogo := []
	for arq in Skins.LISTA:
		for sk in Skins.LISTA[arq]:
			if sk.id != "padrao":
				catalogo.append(sk.id)
	var na_loja: Array = Ex.SKINS.map(func(i): return i.skin)
	catalogo.sort()
	na_loja.sort()
	ver(catalogo == na_loja and Ex.SKINS.all(func(i): return Skins.achar(i.carro, i.skin).id == i.skin), "toda skin do catalogo esta na loja, uma vez")

	var menu := await _abrir_menu()
	var saldos: Dictionary = menu.diario.saldos.duplicate()
	await _tocar_em(menu, "aba_loja")
	var t := _textos(menu._ui)
	ver(menu.tela == "loja" and menu.loja.secao == "destaques" and "LOJA" in t and "OFERTA DO DIA" in t, "aba LOJA abre nos destaques")
	ver(ML.milhar(int(saldos.coins)) in t, "saldos na barra")
	ver(["voltar", "casa", "moedas", "oferta_dia", "oferta_urutu_x", "oferta_night_city", "oferta_police"].all(func(a): return menu.alvos.has(a)), "oferta do dia e tres ofertas")
	ver("-30%" in t and "NOVO" in t and "840" in t and "1.200" in t and "RAZOR FLAMES" in t, "nome, preco e selos")
	_separados(menu, "destaques")
	await _foto_em("destaques")
	var prazo: Label = menu._ui.find_child("Prazo", true, false)
	var antes := prazo.text
	menu.loja._prazos[0][0].text = ""
	menu.loja._contar()
	ver(antes.begins_with("Termina em ") and prazo.text.begins_with("Termina em "), "contador anda no lugar")

	# detalhe com desconto
	var tela_antes: Control = menu.loja
	await _tocar_em(menu, "oferta_dia")
	t = _textos(menu.loja._detalhe)
	ver("RAZOR FLAMES" in t and "LENDÁRIA" in t and "COMPRAR" in t and "840" in t and menu.alvos.keys().size() == 2, "tocar na oferta abre o detalhe, so com comprar e fechar")
	_separados(menu, "detalhe")
	await _foto_em("detalhe")
	var n := pedidos.size()
	Engine.time_scale = 0.05 # o aviso some em 1,3 s: a foto precisa dele na tela
	await _tocar_em(menu, "pagar")
	ver("Compra: em breve" in _textos(menu._ui) and menu.loja._detalhe != null, "COMPRAR so avisa em breve")
	var aviso: Control = menu._aviso.get_child(0)
	var painel: Control = menu.loja._detalhe.get_child(1)
	ver(aviso.get_global_rect().end.y <= painel.get_global_rect().position.y + 1.0, "aviso nao cobre o item")
	await _foto_em("detalhe_em_breve")
	Engine.time_scale = 1.0
	for i in 4: # toques seguidos
		await clicar(menu.alvos["pagar"].get_center())
	await esperar()
	ver(pedidos.size() == n and menu.diario.saldos == saldos and Perfil.skins.is_empty() and Perfil.escolhido == 0, "nada cobrado, nada liberado, nenhum pedido ao servidor")
	await _tocar_em(menu, "fechar")
	ver(menu.loja == tela_antes and menu.loja._detalhe == null and menu.alvos.has("oferta_dia"), "fechar volta aos destaques, sem refazer a tela")
	await _tocar_em(menu, "oferta_police")
	ver("Sirene em alta velocidade" in _textos(menu.loja._detalhe), "detalhe diz o que a skin tem")
	await clicar(Vector2(menu.size.x * 0.5, 100))
	await esperar()
	ver(menu.loja._detalhe == null and menu.tela == "loja", "tocar fora fecha o detalhe")

	# skins, com rolagem
	await _tocar_em(menu, "secao_skins")
	ver(menu.loja == tela_antes and menu.loja.secao == "skins" and menu.loja._secoes.destaques.visible == false, "troca de secao no lugar")
	t = _textos(menu.loja._secoes.skins)
	ver(["COMUM", "RARA", "ÉPICA", "LENDÁRIA"].all(func(r): return r in t) and catalogo.all(func(id): return menu.loja._botoes.skins.has("item_" + id)), "cartoes de todas as skins e raridades")
	_separados(menu, "skins")
	if is_instance_valid(menu._aviso):
		menu._aviso.hide() # so para a foto
	await _foto_em("skins")
	var rolo: ScrollContainer = menu._ui.find_child("RoloSkins", true, false)
	ver(catalogo.all(func(id): return menu.alvos.has("item_" + id)) and rolo.get_v_scroll_bar().max_value <= rolo.size.y + 1.0, "as skins de hoje cabem inteiras na tela")
	(rolo.get_child(0) as Control).custom_minimum_size.y += 307.0 # como se houvesse mais uma linha
	await esperar()
	var cartao: Rect2 = menu.alvos["item_razor_flames"]
	if DisplayServer.is_touchscreen_available(): # sem tela de toque o ScrollContainer ignora o arrasto
		await _arrastar(cartao.get_center(), -200.0)
	else:
		for i in 6:
			for apertou in [true, false]:
				var e := InputEventMouseButton.new()
				e.button_index = MOUSE_BUTTON_WHEEL_DOWN
				e.pressed = apertou
				e.position = cartao.get_center()
				root.push_input(e, true)
			await process_frame
	await esperar(30)
	ver(rolo.scroll_vertical > 60 and menu.loja._detalhe == null, "lista rola e o arrasto nao abre o item (%d)" % rolo.scroll_vertical)
	await _foto_em("skins_rolada")
	await _tocar_em(menu, "item_ferrugem")
	ver("WASTELAND" in _textos(menu.loja._detalhe) if menu.loja._detalhe else false, "item de baixo abre depois de rolar")
	await _tocar_em(menu, "fechar")
	menu.diario.mudou.emit() # saldo novo com a loja aberta
	await esperar()
	ver(menu.loja == tela_antes and rolo.scroll_vertical > 60, "saldo novo nao refaz a tela nem perde a rolagem")

	# pacotes: pela pilula, ja dentro da loja
	await _tocar_em(menu, "moedas")
	t = _textos(menu.loja._secoes.pacotes)
	ver(menu.loja.secao == "pacotes" and "R$ 4,90" in t and "R$ 549,90" in t and "+3.000 de bônus" in t and "14.000" in t and "MAIS POPULAR" in t and "MELHOR VALOR" in t and "PRIMEIRA COMPRA" in t and "x2" in t, "pilulas levam aos pacotes, em reais")
	var rende: Array = Ex.PACOTES.map(func(i): return float(i.gemas + i.bonus) / i.preco)
	ver(range(1, rende.size()).all(func(i): return rende[i] > rende[i - 1]) and Ex.PACOTES[-1].selo == "MELHOR VALOR", "pacote maior rende mais, e o MELHOR VALOR e verdade")
	if is_instance_valid(menu._aviso):
		menu._aviso.hide() # so para a foto
	_separados(menu, "pacotes")
	await _foto_em("pacotes")
	await _tocar_em(menu, "pacote_4")
	ver("PAGAR" in _textos(menu.loja._detalhe) and "+1.000 de bônus" in _textos(menu.loja._detalhe) and "Total: 7.500 gemas" in _textos(menu.loja._detalhe), "detalhe do pacote")
	_separados(menu, "detalhe do pacote")
	await _foto_em("detalhe_pacote")
	await _tocar_em(menu, "pagar")
	ver("Pagamento: em breve" in _textos(menu._ui) and menu.diario.saldos == saldos, "PAGAR so avisa em breve")
	await _tocar_em(menu, "fechar")
	menu._aviso.hide()
	await _tocar_em(menu, "pacote_oferta")
	ver("Total: 2.400 gemas" in _textos(menu.loja._detalhe) and "Vale uma vez por conta" in _textos(menu.loja._detalhe), "detalhe da primeira compra")
	_separados(menu, "detalhe da primeira compra")
	await _foto_em("detalhe_oferta")
	await _tocar_em(menu, "fechar")

	# passe
	await _tocar_em(menu, "secao_passe")
	ver("PASSE DO DESERTO" in _textos(menu.loja._secoes.passe) and menu.loja._secoes.passe.find_child("ComprarPasse", true, false) != null and "COMPRAR PASSE" in _textos(menu.loja._secoes.passe), "passe com preco e botao")
	_separados(menu, "passe")
	if is_instance_valid(menu._aviso):
		menu._aviso.hide() # so para a foto
	await _foto_em("passe")
	await _tocar_em(menu, "comprar_passe")
	ver("Pagamento: em breve" in _textos(menu._ui), "COMPRAR PASSE so avisa em breve")
	for i in 4: # quatro toques seguidos em abas diferentes
		await clicar(menu.alvos["secao_" + ["skins", "pacotes", "passe", "destaques"][i]].get_center())
	await esperar(16)
	ver(menu.loja.secao == "destaques" and menu.loja._secoes.destaques.visible, "quatro toques rapidos: vale o ultimo")
	menu.montar() # janela mudou de tamanho
	await esperar()
	ver(menu.loja != null and menu.loja.secao == "destaques" and menu.alvos.has("oferta_dia"), "refeita, continua na mesma secao")
	await _tocar_em(menu, "voltar")
	ver(menu.tela == "inicio" and menu.loja == null and menu._vitrine.visible, "voltar vai para a tela inicial")
	await _foto_em("inicio")

	# outras entradas
	await _tocar_em(menu, "loja")
	ver(menu.tela == "loja" and menu.loja.secao == "destaques", "atalho LOJA abre a loja")
	await _tocar_em(menu, "casa")
	ver(menu.tela == "inicio", "casa vai para a tela inicial")
	await _tocar_em(menu, "moedas")
	ver(menu.tela == "loja" and menu.loja.secao == "pacotes", "pilulas da tela inicial abrem os pacotes")
	await _tocar_em(menu, "voltar")
	await _tocar_em(menu, "garagem")
	await _tocar_em(menu, "moedas")
	ver(menu.tela == "loja" and menu.loja.secao == "pacotes", "pilulas da garagem abrem os pacotes")
	await _tocar_em(menu, "voltar")
	ver(menu.tela == "garagem", "voltar leva de volta a garagem")
	menu._cta(menu._grupo(Rect2(500, 300, 300, 98)), "comprar", 100)
	await clicar(Vector2(650, 349))
	await esperar()
	ver(menu.tela == "garagem" and "Compra: em breve" in _textos(menu._ui), "COMPRAR da garagem continua em breve")
	for arq in [Online.arquivo_padrao, Perfil.arquivo]:
		DirAccess.remove_absolute(arq)
	print("FIM falhas=%d" % falhas)
	quit(1 if falhas else 0)
