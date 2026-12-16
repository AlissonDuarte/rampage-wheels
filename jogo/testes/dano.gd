## Aviso de dano na tela. godot --path jogo --script res://testes/dano.gd  (com -- --foto salva imagens)
extends SceneTree

var falhas := 0
var main: Node3D
var dano: ColorRect
var alvos: Array

func _initialize() -> void:
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	_rodar.call_deferred()

func ver(ok: bool, texto: String) -> void:
	print("ok    " if ok else "FALHA ", texto)
	if not ok:
		falhas += 1

func passar(s: float) -> void:
	await create_timer(s).timeout

## Poe o atacante num rumo (0 = frente, 90 = direita) a tantos metros do jogador.
func por(a: Node3D, graus: float, metros: float) -> void:
	var f: Vector3 = -main.carro.global_basis.z
	a._espera = 1e9
	a.global_position = main.carro.global_position + f.rotated(Vector3.UP, -deg_to_rad(graus)) * metros

func bater(a: Node3D, valor: float) -> void:
	main.carro.vida = maxf(main.carro.vida, valor + 1.0)
	main.combate.causar(main.carro, valor, a)

func foto(nome: String) -> void:
	if not "--foto" in OS.get_cmdline_user_args():
		return
	await process_frame
	await RenderingServer.frame_post_draw
	var pasta := ProjectSettings.globalize_path("res://").path_join("../capturas")
	DirAccess.make_dir_recursive_absolute(pasta)
	root.get_texture().get_image().save_png(pasta.path_join(nome + ".png"))

func _rodar() -> void:
	for i in 10:
		await physics_frame
	main.mira.sentar(false)
	dano = main.find_child("Dano", true, false)
	ver(dano != null and not dano.visible, "sem dano, nada na tela")
	alvos = main.combate.inimigos
	var carro: CharacterBody3D = main.carro
	var max_vida: float = carro.vida_max
	await passar(0.6)

	por(alvos[0], 90, 12)
	bater(alvos[0], 3.0)
	await passar(0.08)
	var l: Array = dano.arcos()
	ver(dano.visible and l.size() == 1 and absf(rad_to_deg(l[0].angulo) - 90.0) < 15.0, "arco aponta para quem atirou (direita)")
	ver(dano.borda < 0.01, "um tiro leve nao acende a borda")
	await foto("dano_1_leve")

	for i in 40: # rajada: continua sendo um arco so
		bater(alvos[0], 0.4)
	ver(dano.arcos().size() == 1, "rajada do mesmo inimigo fica num arco so")
	await passar(0.05)
	var pulso: float = dano.arcos()[0].pulso
	bater(alvos[0], 0.4)
	ver(dano.arcos()[0].pulso <= pulso + 0.001, "bala seguida nao pisca de novo")

	for i in 4:
		por(alvos[i], [-110.0, 0.0, 115.0, 180.0][i], 10.0 + i * 8.0)
		bater(alvos[i], max_vida * 0.02)
	ver(dano.arcos().size() == 3, "no maximo tres arcos")
	await passar(0.08)
	await foto("dano_2_varios")

	await passar(1.9)
	ver(dano.golpes.is_empty() and not dano.visible, "some sozinho")

	ver(dano.cor_da_saude(1.0).g > 0.9 and dano.cor_da_saude(1.0).r < 0.4, "carro inteiro: verde")
	ver(dano.cor_da_saude(0.5).r > 0.9 and dano.cor_da_saude(0.5).g > 0.6, "pela metade: amarelo")
	ver(dano.cor_da_saude(0.15).r > 0.9 and dano.cor_da_saude(0.15).g < 0.2, "no fim: vermelho")

	por(alvos[0], -60, 9)
	carro.vida = max_vida
	bater(alvos[0], max_vida * 0.25)
	await passar(0.3)
	ver(dano.borda > 0.4, "pancada muito grande acende a borda")
	carro.vida = max_vida * 0.5
	await passar(0.05)
	await foto("dano_3_pesado")
	await passar(2.6)
	ver(dano.borda < 0.01, "a borda apaga")

	dano.limpar()
	por(alvos[1], 30, 25)
	carro.vida = max_vida
	var antes := 0.0
	for i in 8:
		bater(alvos[1], max_vida * 0.04)
		await passar(0.18)
		if i == 1:
			antes = dano.borda
	print("      borda no segundo acerto %.2f, no fim %.2f" % [antes, dano.borda])
	ver(antes < 0.05 and dano.borda > 0.3, "dano continuo vai acendendo a borda")
	carro.vida = max_vida * 0.2
	await passar(0.03)
	await foto("dano_4_continuo")

	carro.receber(99999.0)
	await passar(0.1)
	ver(not dano.visible and dano.golpes.is_empty(), "destruido limpa o aviso")
	print("FIM falhas=%d" % falhas)
	quit(1 if falhas else 0)
