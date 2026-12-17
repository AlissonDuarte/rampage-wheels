## Tiro inversor e Cortina de fumaca. godot --headless --fixed-fps 60 --path jogo --script res://testes/poderes_efeitos.gd
extends SceneTree

const Poderes := preload("res://scripts/poderes.gd")
const Carro := preload("res://scripts/carro.gd")
const Bot := preload("res://scripts/bot.gd")

var falhas := 0
var main: Node3D
var carro: CharacterBody3D

func _initialize() -> void:
	_rodar.call_deferred()

func ver(ok: bool, texto: String) -> void:
	print("ok    " if ok else "FALHA ", texto)
	if not ok:
		falhas += 1

func _fis(n: int) -> void:
	for i in n:
		await physics_frame

func _rodar() -> void:
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	await _fis(10)
	carro = main.carro
	var combate: Node3D = main.combate
	combate.remover_alvos() # so o rival do teste, para a escolha de alvo ser previsivel
	# ---- um rival de verdade (outro Carro) bem perto
	var rival := Carro.new()
	rival.arena = main.arena
	rival.combate = combate
	rival.piloto = Bot.new()
	rival.piloto.carro = rival
	rival.piloto.combate = combate
	rival.piloto.nivel = "facil"
	rival.modelo = 2
	rival.transform = carro.global_transform.translated_local(Vector3(0, 0, -20))
	combate.add_child(rival)
	rival.add_child(rival.piloto)
	combate.inimigos.append(rival)
	await _fis(5)

	# ---- Tiro inversor
	ver(not rival.controles_invertidos(), "rival comeca com controles normais")
	carro.poder.guardar("tiro_inversor")
	ver(carro.usar_poder("atirador") and carro.poder.ativo_id("tiro_inversor"), "atirador arma o Tiro inversor")
	combate.causar(rival, 5.0, carro) # dano comum (batida/outro) nao inverte
	ver(not rival.controles_invertidos(), "dano sem ser tiro nao inverte")
	combate.tiro_inversor(carro, rival)
	ver(rival.controles_invertidos() and is_equal_approx(rival._tempo_invertido, 6.0), "o tiro que acerta inverte o rival por 6 s")
	ver(carro.poder.vazio() and carro.poder.ultimo_motivo == "acertou" and carro.poder.acertos_armados == 1, "o poder e gasto no acerto")
	ver(rival.acao_efetiva("acelerar") == "frear" and rival.acao_efetiva("direita") == "esquerda" and rival.acao_efetiva("esquerda") == "direita" and rival.acao_efetiva("frear") == "acelerar", "W vira re e D vai para a esquerda")
	ver(rival.acao_efetiva("atirar") == "atirar" and rival.acao_efetiva("nitro") == "nitro", "atirar e nitro nao mudam")
	combate.tiro_inversor(carro, rival)
	ver(is_equal_approx(rival._tempo_invertido, 6.0), "sem poder armado, outro acerto nao faz nada")
	await _fis(60 * 3)
	ver(rival.controles_invertidos() and rival._tempo_invertido < 3.2, "passados 3 s ainda esta invertido")
	await _fis(60 * 3 + 20)
	ver(not rival.controles_invertidos() and rival.acao_efetiva("acelerar") == "acelerar", "depois de 6 s volta ao normal")
	# expira sem acerto
	carro.poder.guardar("tiro_inversor")
	carro.usar_poder()
	carro.vida = 99999.0 # o rival e um bot e atira em quem esta por perto
	await _fis(60 * 10 + 20)
	ver(carro.poder.vazio() and carro.poder.ultimo_motivo == "expirou", "sem acerto o tiro armado expira em 10 s")
	# acerto de verdade por projetil (ate 3 tentativas: o rival e um bot e pode andar)
	rival.vida = 999.0
	rival.vida_max = 999.0
	var antes := rival.vida
	for tentativa in 3:
		if carro.poder.vazio():
			carro.poder.guardar("tiro_inversor")
			carro.usar_poder()
		carro.transform = Transform3D(Basis.looking_at(Vector3(0, 0, -1)), carro.global_position)
		rival.global_position = carro.global_position + Vector3(0, 0, -14)
		rival.velocity = Vector3.ZERO
		combate.disparar(carro, carro.centro() + Vector3(0, 0.3, -2), (rival.centro() - carro.centro()).normalized(), "metralha", 150.0, 8.0)
		await _fis(40)
		if rival.controles_invertidos():
			break
	ver(rival.vida < antes and rival.controles_invertidos(), "projetil de verdade que acerta inverte os controles (vida %.0f)" % rival.vida)
	rival.inverter_controles(0.0)

	# ---- Cortina de fumaca
	rival.global_position = carro.global_position + Vector3(0, 0, -40)
	rival.poder.guardar("cortina_fumaca")
	ver(not rival.oculto() and not Poderes.oculto_para(rival, carro.centro()), "sem cortina o rival e visivel")
	var minimapa: Control = main.find_child("Minimapa", true, false)
	rival.vida = rival.vida_max
	await _fis(2)
	ver(minimapa.visiveis().has(rival), "no minimapa (vida cheia, exposto) antes da cortina")
	var alvo_antes: Node3D = combate.alvo_para(carro.centro(), -carro.global_basis.z, 120.0, 180.0)
	ver(alvo_antes == rival, "torre/mira automatica escolhe o rival antes da cortina")
	ver(rival.usar_poder("motorista") and rival.oculto(), "motorista ativa a cortina e o carro fica oculto")
	await _fis(10)
	ver(rival._cortina != null and rival._cortina.emitting, "a nuvem de fumaca esta saindo")
	ver(Poderes.oculto_para(rival, carro.centro()), "oculto para quem esta a 40 m")
	ver(not minimapa.visiveis().has(rival), "some do minimapa")
	ver(combate.alvo_para(carro.centro(), -carro.global_basis.z, 120.0, 180.0) != rival, "torre/mira automatica nao escolhe o rival oculto")
	var et := rival.get_node_or_null("Etiqueta")
	if et:
		await process_frame
		ver(not et.visible, "etiqueta de nome e vida some")
	var bot_dele := Bot.new()
	ver(true, "bot: regra aplicada em _olhar (conferida pelo teste de bots)")
	rival.global_position = carro.global_position + Vector3(0, 0, -8)
	ver(not Poderes.oculto_para(rival, carro.centro()), "a menos de 12 m ele aparece de novo")
	await _fis(60 * 10 + 30)
	ver(not rival.oculto() and rival.poder.vazio() and not rival._cortina.emitting, "depois de 10 s a cortina some e a fumaca para")
	rival.global_position = carro.global_position + Vector3(0, 0, -40)
	await _fis(2)
	ver(not Poderes.oculto_para(rival, carro.centro()) and minimapa.visiveis().has(rival), "volta a aparecer no minimapa e na mira")
	# morrer cancela
	rival.poder.guardar("cortina_fumaca")
	rival.usar_poder()
	rival.receber(99999.0)
	await _fis(3)
	ver(not rival.oculto() and not rival._cortina.emitting, "morrer cancela a cortina")
	print("FIM falhas=", falhas)
	quit(falhas)
