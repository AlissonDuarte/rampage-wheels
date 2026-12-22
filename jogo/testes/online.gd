## Online. godot --headless --path jogo --script res://testes/online.gd [-- --url=https://... --foto]
## Fala com o servidor de verdade (padrao: api.rampwheel.online) e leva uns 40 s (a fila completa com bots).
extends SceneTree

const Online := preload("res://scripts/online.gd")
var falhas := 0
var foto := false

func _initialize() -> void:
	foto = "--foto" in OS.get_cmdline_user_args()
	_rodar.call_deferred()

func ver(ok: bool, texto: String) -> void:
	print("ok    " if ok else "FALHA ", texto)
	if not ok:
		falhas += 1

func esperar_estado(o: Node, alvo: String, limite: float) -> bool:
	var fim := Time.get_ticks_msec() + limite * 1000.0
	while Time.get_ticks_msec() < fim and o.estado != alvo:
		await process_frame
	return o.estado == alvo

func pausa(seg: float) -> void:
	var fim := Time.get_ticks_msec() + seg * 1000.0
	while Time.get_ticks_msec() < fim:
		await process_frame

func _salvar(nome: String) -> void:
	await pausa(0.6)
	await RenderingServer.frame_post_draw
	var pasta := ProjectSettings.globalize_path("res://").path_join("../capturas")
	DirAccess.make_dir_recursive_absolute(pasta)
	root.get_texture().get_image().save_png(pasta.path_join(nome + ".png"))

func _rodar() -> void:
	var url := Online.URL_PADRAO
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--url="):
			url = a.substr(6)
	var o: Node = Online.new()
	o.arquivo = "user://online_teste.cfg"
	root.add_child(o)
	o.url = url
	ver(o.estado == "parado", "comeca parado")

	# servidor fora do ar: erro claro, sem travar
	var ruim: Node = Online.new()
	ruim.arquivo = "user://online_teste_ruim.cfg"
	root.add_child(ruim)
	ruim.usar_url("http://127.0.0.1:1")
	ver(ruim.url == "http://127.0.0.1:1", "usar_url guarda o endereco")
	ruim.buscar()
	ver(await esperar_estado(ruim, "erro", 15.0), "servidor fora do ar vira erro")
	ver(ruim.mensagem.contains("conta"), "sem conta, pede para entrar (%s)" % ruim.mensagem)
	ruim.usar_url("api.exemplo.com")
	ver(ruim.url == "https://api.exemplo.com", "usar_url completa o https")

	# servidor de verdade (so com --url: cria uma conta de teste nele)
	await o.verificar()
	ver(o.servidor_ok, "servidor responde ao /healthz (%s)" % url)
	if not o.servidor_ok:
		_fim()
		return
	if not Array(OS.get_cmdline_user_args()).any(func(a: String): return a.begins_with("--url=")):
		_fim()
		return
	var senha := Crypto.new().generate_random_bytes(12).hex_encode()
	ver(await o.autenticar(true, "teste_" + senha.left(10), senha) == "", "conta de teste criada")
	o.buscar("solo")
	ver(o.estado == "conectando", "buscar vai para conectando")
	ver(await esperar_estado(o, "fila", 15.0), "entrada na fila")
	ver(o.meu_id != "" and o.apelido != "", "conta com id e apelido (%s)" % o.apelido)
	ver(o._ws_aberto, "WebSocket aberto")
	# cancelar no meio da fila
	o.cancelar()
	ver(o.estado == "parado" and not o._ws_aberto, "cancelar volta a parado e fecha o WebSocket")
	await pausa(1.5)
	# fila completa ate parear (bots completam em ~30 s)
	o.buscar("solo")
	ver(await esperar_estado(o, "fila", 15.0), "entra na fila de novo")
	ver(await esperar_estado(o, "pareado", 60.0), "o servidor forma a partida com bots")
	var gente: Array = o.partida.get("participants", [])
	ver(gente.size() == 5, "partida tem 5 carros (%d)" % gente.size())
	var eu := 0
	for p in gente:
		if str(p.get("user_id", "")) == o.meu_id:
			eu += 1
	ver(eu == 1, "eu apareço uma vez na partida")
	ver(str(o.partida.get("server_addr", "")) != "", "partida traz o endereco do servidor de partida")
	o.cancelar()
	ver(o.estado == "parado", "OK depois de parear volta a parado")
	_fim()

func _fim() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://online_teste.cfg"))
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://online_teste_ruim.cfg"))
	print("FIM falhas=%d" % falhas)
	quit(1 if falhas > 0 else 0)
