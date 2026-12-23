## Sequencia de abates: o jogador e o adversario tem fala e aviso proprios. Roda com --script.
extends SceneTree

const KillFeed := preload("res://scripts/kill_feed.gd")

var falhas := 0

func _ok(cond: bool, nome: String) -> void:
	print(("ok  " if cond else "FALHA ") + nome)
	if not cond:
		falhas += 1

func _initialize() -> void:
	_rodar()

func _rodar() -> void:
	for n in KillFeed.FALAS:
		for meu in ([true] if n < KillFeed.ALERTA_MIN else [true, false]):
			_ok(ResourceLoader.exists(KillFeed.fala(n, meu)), "gravacao %d %s" % [n, "meu" if meu else "rival"])
	var feed := KillFeed.new()
	var combate := FakeCombate.new()
	var eu := CharacterBody3D.new()
	var rival := Node3D.new()
	var alvo := Node3D.new()
	combate.inimigos = [rival, alvo]
	feed.combate = combate
	feed.carro = eu
	for no in [combate, eu, rival, alvo, feed]:
		root.add_child(no)
	await process_frame
	for i in 2:
		feed.abatido(rival, alvo, "missil")
	_ok(feed.alerta.is_empty(), "dois abates nao anunciam")
	feed.abatido(rival, alvo, "missil")
	_ok(not feed.alerta.is_empty() and feed.alerta.n == 3, "tres abates do rival: aviso")
	_ok(feed._voz.stream != null and feed._voz.stream.resource_path.ends_with("rival_3.ogg"), "voz do rival")
	feed.queue_redraw()
	await process_frame
	feed.abatido(eu, rival, "missil")
	_ok(feed.alerta.is_empty(), "rival caiu: aviso some")
	feed.abatido(eu, alvo, "missil")
	_ok(feed._voz.stream.resource_path.ends_with("meu_2.ogg") and feed.aviso.frase == "DOUBLE KILL!", "double kill com voz")
	feed.abatido(eu, alvo, "missil")
	_ok(feed._voz.stream.resource_path.ends_with("meu_3.ogg") and feed.alerta.is_empty(), "minha sequencia tem voz propria")
	for i in 3:
		feed.abatido(rival, alvo, "missil")
	feed.queue_redraw() # os dois avisos juntos
	await process_frame
	await process_frame
	_ok(not feed.aviso.is_empty() and not feed.alerta.is_empty(), "os dois avisos convivem")
	feed.limpar()
	_ok(feed.alerta.is_empty() and not feed._voz.playing, "nova rodada limpa tudo")
	print("FIM falhas=%d" % falhas)
	quit(1 if falhas else 0)

class FakeCombate extends Node3D:
	var inimigos: Array = []
