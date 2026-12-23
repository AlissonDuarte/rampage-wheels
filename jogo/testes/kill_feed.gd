## Kill feed. godot --headless --path jogo --script res://testes/kill_feed.gd  (com -- --foto salva imagens)
extends SceneTree

const Tela := preload("res://scripts/tela.gd")
var falhas := 0
var main: Node3D
var feed: Control

func _initialize() -> void:
	root.size = Vector2i(1280, 720)
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	_rodar.call_deferred()

func ver(ok: bool, texto: String) -> void:
	print("ok    " if ok else "FALHA ", texto)
	if not ok:
		falhas += 1

func _passar(s: float) -> void:
	await create_timer(s).timeout

func foto(nome: String) -> void:
	if not "--foto" in OS.get_cmdline_user_args():
		return
	await process_frame
	await RenderingServer.frame_post_draw
	var pasta := ProjectSettings.globalize_path("res://").path_join("../capturas")
	DirAccess.make_dir_recursive_absolute(pasta)
	root.get_texture().get_image().save_png(pasta.path_join(nome + ".png"))

## Mata o alvo n (revive antes: o teste reaproveita os alvos de treino).
func matar(alvo: Node3D, autor: Node3D, arma := "") -> void:
	alvo.morto = false
	alvo.vida = alvo.vida_max
	main.combate.causar(alvo, 99999.0, autor, 0.7, arma)

func _rodar() -> void:
	for i in 10:
		await physics_frame
	main.mira.sentar(false)
	feed = main.find_child("KillFeed", true, false)
	var combate: Node3D = main.combate
	var carro: CharacterBody3D = main.carro
	ver(feed != null, "kill feed existe na tela")
	var alvos: Array = combate.inimigos
	ver(alvos.size() >= 3, "ha alvos para o teste (%d)" % alvos.size())

	ver(feed.frase(1) == "" and feed.frase(2) == "DOUBLE KILL!" and feed.frase(3) == "TRIPLE KILL!" and feed.frase(4) == "QUADRA KILL!" and feed.frase(5) == "PENTA KILL!" and feed.frase(6) == "UNSTOPPABLE!" and feed.frase(7) == "GODLIKE!" and feed.frase(10) == "LEGENDARY!", "frases mudam conforme a sequencia")

	matar(alvos[0], carro, "missil")
	ver(feed.entradas.size() == 1 and feed.entradas[0].lado == "meu" and feed.entradas[0].arma == "missil" and feed.entradas[0].assassino == "VOCÊ", "abate do jogador entra no feed")
	ver(feed.aviso.is_empty() and feed.entradas[0].tag == "", "primeiro abate: sem frase de sequencia")
	await _passar(0.3)
	await foto("kill_1")

	matar(alvos[1], carro, "metralha")
	ver(feed.entradas.size() == 2 and feed.entradas[0].tag == "DOUBLE KILL!" and feed.aviso.frase == "DOUBLE KILL!", "segundo abate seguido: DOUBLE KILL!")
	matar(alvos[2], carro, "chama")
	ver(feed.aviso.frase == "TRIPLE KILL!" and feed.aviso.n == 3, "terceiro: TRIPLE KILL! e SEQUÊNCIA x3")
	await _passar(0.4)
	await foto("kill_3")
	matar(alvos[0], carro, "granada")
	matar(alvos[1], carro, "batida")
	ver(feed.entradas.size() == 3, "no maximo 3 empilhados (%d)" % feed.entradas.size())
	ver(feed.entradas[0].tag == "PENTA KILL!" and feed.entradas[1].tag == "QUADRA KILL!", "o mais novo fica em cima, com a frase da sua sequencia")
	await _passar(0.4)
	await foto("kill_5")

	# alguem mata o jogador: sequencia zera e o feed mostra em vermelho
	main.mira.sentar(false)
	carro.vida = carro.vida_max
	carro.morto = false
	combate.causar(carro, 99999.0, alvos[0], 0.7, "espingarda")
	ver(feed.aviso.is_empty(), "morrer tira o aviso grande")
	ver(feed.entradas[0].lado == "morri" and feed.entradas[0].arma == "espingarda" and feed.sequencia.get(carro, 0) == 0, "morrer entra no feed e zera a sequencia")
	await _passar(0.3)
	await foto("kill_morri")
	carro.morto = false
	carro.vida = carro.vida_max
	matar(alvos[2], carro, "dentes")
	ver(feed.aviso.is_empty() or feed.aviso.frase != "DOUBLE KILL!", "depois de morrer a sequencia recomeca do 1")

	# bot mata bot: aparece neutro, sem aviso grande
	feed.limpar()
	combate.abatido.emit(alvos[0], alvos[1], "missil") # os alvos de treino nao se ferem: avisa direto
	ver(feed.entradas.size() == 1 and feed.entradas[0].lado == "outros" and feed.aviso.is_empty(), "abate entre outros: neutro, sem aviso grande")

	# some sozinho
	feed.limpar()
	matar(alvos[1], carro, "missil")
	await _passar(5.3)
	ver(feed.entradas.is_empty(), "entradas somem depois de alguns segundos")

	# celular deitado: tudo dentro da tela
	Tela.forcar_toque = true
	root.size = Vector2i(1560, 720)
	await _passar(0.3)
	feed.limpar()
	for i in 3:
		matar(alvos[i], carro, ["missil", "metralha", "chama"][i])
	await _passar(0.4)
	await foto("kill_celular")
	print("FIM falhas=%d" % falhas)
	quit(1 if falhas else 0)
