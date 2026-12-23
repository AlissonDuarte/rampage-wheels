## Animacao leve da tela inicial: palco, poeira, brasas e pulso do JOGAR, e o botao que desliga nas opcoes.
## godot --headless --path jogo --script res://testes/vida_inicio.gd [-- --perfil-mobile --toque]   Com janela e --fotos=<pasta> salva as telas.
extends "res://testes/diario.gd"

func _rodar() -> void:
	var movel := "--perfil-mobile" in OS.get_cmdline_user_args()
	if DisplayServer.get_name() == "headless":
		await process_frame
		root.size = Vector2i(1792, 828) if movel else Vector2i(1280, 720)
	var P: GDScript = load("res://scripts/perfil.gd")
	var V: GDScript = load("res://scripts/vida_inicio.gd")
	P.arquivo = "user://perfil_teste_vida_%d.cfg" % OS.get_process_id()
	DirAccess.remove_absolute(P.arquivo)
	P.animacao = true
	P.salvar()
	change_scene_to_file("res://menu.tscn")
	await esperar(10)
	var menu: Control = current_scene
	var tela := Rect2(Vector2.ZERO, menu.size)
	var vida: Control = menu._vida
	var palco: Control = menu._vitrine
	ver(vida.is_processing() and vida._particulas.size() == 2 and vida._particulas.all(func(p): return p.emitting and p.visible), "liga com poeira e brasas")
	var total: int = vida._particulas.reduce(func(s, p): return s + p.amount, 0)
	ver(total <= (17 if movel else 34), "poucas particulas (%d)" % total)
	ver(vida.get_index() == palco.get_index() + 1, "particulas entre o palco e os botoes")
	ver(vida.find_children("*", "Control", true, false).is_empty() and vida.mouse_filter == Control.MOUSE_FILTER_IGNORE, "nao segura toques")
	V.fase = 0.0
	vida._por()
	var parado := palco.get_global_rect()
	V.fase = V.RESPIRO * 0.5
	vida._por()
	var cheio := palco.get_global_rect()
	ver(cheio.size.x > parado.size.x * 1.015 and cheio.size.x < parado.size.x * 1.03 and cheio.grow(0.5).encloses(tela), "o palco respira pouco e sempre cobre a tela")
	V.fase = V.PULSO * 0.5
	vida._por()
	ver(menu._pulsa.scale.x > 1.01 and menu._pulsa.scale.x < 1.03 and menu._halo.modulate.a > 0.95, "JOGAR pulsa")
	ver(tela.encloses(menu.alvos.jogar), "o alvo do toque nao se move")
	await _foto_em("inicio_animado")
	# remontar nao da salto
	var antes: float = V.fase
	menu.montar()
	await esperar(2)
	ver(menu._vida != vida and menu._vitrine == palco and absf(V.fase - antes) < 0.4 and palco.scale.x > 1.0, "remontar a tela continua do mesmo ponto")
	# desliga pelas opcoes
	menu.abrir_janela("opcoes")
	await esperar(4)
	ver(tela.encloses(menu.alvos.animacao) and menu.alvos.animacao.size.y >= 84.0, "botao ANIMACAO nas opcoes, com tamanho de toque")
	await clicar(menu.alvos.animacao.get_center())
	await esperar(4)
	vida = menu._vida
	var estado: Label = menu._ui.find_child("Estado", true, false)
	ver(not P.animacao and menu.janela == "opcoes" and estado.text == "OFF", "um toque desliga")
	ver(not vida.is_processing() and palco.scale == Vector2.ONE and menu._pulsa.scale == Vector2.ONE and not menu._halo.visible and vida._particulas.all(func(p): return not p.visible and not p.emitting), "e a tela fica parada")
	await _foto_em("inicio_opcoes")
	menu.abrir_janela("")
	await esperar(10)
	ver(not menu._vida.is_processing() and palco.scale == Vector2.ONE, "segue parada depois de fechar")
	await _foto_em("inicio_parado")
	P.animacao = true
	P.carregar()
	ver(not P.animacao, "guardado para a proxima vez")
	menu.abrir_janela("opcoes")
	await esperar(4)
	await clicar(menu.alvos.animacao.get_center())
	await esperar(4)
	ver(P.animacao and menu._vida.is_processing(), "outro toque liga")
	# sair do inicio solta a animacao e a volta liga de novo
	menu.abrir_janela("")
	menu.abrir("loja")
	await esperar(4)
	ver(not is_instance_valid(menu._vida), "na loja nao sobra animacao")
	menu.abrir("inicio")
	await esperar(4)
	ver(menu._vida.is_processing() and menu._vitrine.visible, "e volta no inicio")
	DirAccess.remove_absolute(P.arquivo)
	print("FIM falhas=%d" % falhas)
	quit(1 if falhas else 0)
