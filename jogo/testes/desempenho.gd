## Testes de telemetria ampliada (RAM/VRAM/objetos/fisica/picos), isolamento por partida e upload R2 com mock.
## godot46 --headless --path jogo --script res://testes/desempenho.gd [-- --metricas]
extends SceneTree

const D := preload("res://scripts/desempenho.gd")
const Online := preload("res://scripts/online.gd")
const FimPartida := preload("res://scripts/fim_partida.gd")
var falhas := 0

func ver(ok: bool, texto: String) -> void:
	print("ok " if ok else "FALHA ", texto)
	falhas += int(not ok)

func _initialize() -> void:
	_rodar.call_deferred()

static func _parse_jsonl(txt: String) -> Array:
	var itens := []
	for linha in txt.split("\n", false):
		var obj: Variant = JSON.parse_string(linha)
		if obj is Dictionary:
			itens.append(obj)
	return itens

func _rodar() -> void:
	# 1) Estatisticas basicas de frame time
	var amostras := PackedFloat64Array()
	amostras.resize(100)
	amostras.fill(10.0)
	amostras[99] = 100.0
	var s := D.estatisticas(amostras)
	ver(is_equal_approx(s.fps_medio, 100000.0 / 1090.0), "FPS medio ponderado pelo tempo real")
	ver(s.fps_minimo == 10.0 and s.fps_1_low == 10.0, "pior frame e cauda 1% incluem engasgo")
	ver(D.estatisticas(PackedFloat64Array()).is_empty(), "janela vazia sem divisao por zero")

	var d: Node = root.get_node("Desempenho")
	if "--metricas" in OS.get_cmdline_user_args() or "--perfil-mobile" in OS.get_cmdline_user_args():
		ver(d.habilitado, "telemetria habilitada com --metricas em release/debug")
	else:
		ver(not d.habilitado, "telemetria desabilitada no PC sem --metricas")
		d.ativar()
		ver(d.habilitado, "ativacao explicita para suite de testes")

	# 2) Censo de nos
	var p := GPUParticles3D.new()
	p.amount = 8
	root.add_child(p)
	var audio := AudioStreamPlayer.new()
	root.add_child(audio)
	var luz := OmniLight3D.new()
	luz.shadow_enabled = true
	root.add_child(luz)
	var c: Dictionary = d.contar()
	ver(c.emissores_ativos >= 1 and c.particulas_orcadas >= 8 and c.audio_players >= 1 and c.luzes_com_sombra >= 1, "censo inclui GPU particles, audio 2D e luz com sombra")
	p.free()
	audio.free()
	luz.free()
	ver(d.contar().emissores_ativos == c.emissores_ativos - 1, "remove emissores sem referencia morta")

	# 3) Coleta ampliada em janela (RAM, VRAM/tex/buf, objetos, orfaos, fisica, audio, t_partida_s)
	var orfao_antes := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var orfao := Node.new()
	for i in 6:
		await process_frame
	var janela: Dictionary = d.fechar_janela()
	orfao.free()
	var campos_janela := ["ram_mb", "ram_max_mb", "vram_mb", "tex_mem_mb", "buf_mem_mb",
		"obj_total", "obj_nos", "obj_orfaos", "obj_recursos", "phys_ativos", "phys_colisoes", "audio_lat_ms", "t_partida_s"]
	var tem_todos := campos_janela.all(func(k): return janela.has(k))
	ver(janela.frames > 0 and janela.fps_medio > 0 and tem_todos, "janela traz todas as metricas ampliadas")
	ver(float(janela.ram_mb) > 0.0 and float(janela.ram_max_mb) >= float(janela.ram_mb) and int(janela.obj_total) > 0 and int(janela.obj_nos) > 0, "RAM e objetos com valores reais positivos")
	ver(int(janela.obj_orfaos) >= orfao_antes + 1, "deteccao de no orfao refletida em obj_orfaos")
	ver(FileAccess.file_exists(D.RELATORIO) and FileAccess.file_exists(D.ARQUIVO), "relatorios TXT/JSONL acessiveis")

	# 4) Painel de 3 dedos: RAM / pico / orfaos + botao de envio + gesto
	d.manual = "poderes"
	ver(d.situacao_atual() == "poderes", "marcador manual independente da cena")
	d._atualizar_texto()
	ver("RAM " in d._texto.text and "pico " in d._texto.text and "orfaos " in d._texto.text, "painel exibe RAM, pico e orfaos")
	ver(d._botao_enviar != null and d._botao_enviar.text == "Enviar log agora" and d._label_envio != null, "painel tem botao Enviar log agora e status")
	var antes: bool = d._painel.visible
	while Time.get_ticks_usec() < 1100000:
		await process_frame
	for i in 3:
		var e := InputEventScreenTouch.new()
		e.index = i
		e.position = Vector2(100 + i * 30, 300)
		e.pressed = true
		d._input(e)
	d._gesto_us = Time.get_ticks_usec() - 950000
	d._process(0.95)
	ver(d._painel.visible != antes, "tres dedos parados abrem ou fecham overlay")
	for i in 3:
		var e := InputEventScreenTouch.new()
		e.index = i
		e.pressed = false
		d._input(e)
	ver(d._dedos.is_empty() and d._gesto_us == 0, "soltar limpa gesto")
	d._notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	ver(d._suspenso and d._amostras.is_empty(), "suspender fecha janela")
	d._notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	ver(not d._suspenso and Time.get_ticks_usec() - d._ultimo_us < 100000, "retomar nao inclui tempo em segundo plano")

	# 5) Picos (frame > 50 ms com cooldown 0.5 s + salto de RAM >= 16 MiB) e buffer por partida
	d.iniciar_partida("match-pico-1", "deserto", "local")
	d.marcar_evento("poder", "escudo")
	d.monitor_teste = {"ram_mb": 100.0, "ram_max_mb": 105.0}
	d._ultima_ram_mb = 100.0
	var t0 := Time.get_ticks_usec()
	d._ultimo_pico_us = t0 - 1000000
	d._registrar_amostra(68.5, t0)
	var pico1: Dictionary = d.ultimo_pico.duplicate()
	d._registrar_amostra(92.0, t0 + 200000) # 0.2 s: bloqueado pelo cooldown
	var pico_apos_cd: Dictionary = d.ultimo_pico.duplicate()
	d._registrar_amostra(74.0, t0 + 600000) # 0.6 s: liberado
	var pico2: Dictionary = d.ultimo_pico.duplicate()
	var campos_pico := ["tipo", "motivo", "frame_ms", "ram_mb", "ram_max_mb", "ram_delta_mb", "vram_mb",
		"tex_mem_mb", "buf_mem_mb", "obj_total", "obj_nos", "obj_orfaos", "obj_recursos", "phys_ativos",
		"phys_colisoes", "audio_lat_ms", "t_partida_s", "cpu_process_ms", "cpu_physics_ms", "draw_calls",
		"situacao", "carros_ativos", "tiros_ativos", "fogos_ativos", "minas_ativas", "poderes_ativos",
		"ultimo_evento", "pos_jogador"]
	ver(pico1.get("tipo") == "pico" and pico1.get("motivo") == "frame_alto" and is_equal_approx(float(pico1.get("frame_ms", 0.0)), 68.5), "pico de frame > 50 ms detectado")
	ver(campos_pico.all(func(k): return pico1.has(k)) and pico1.get("ultimo_evento") == "poder:escudo", "pico traz todos os campos e ultimo evento")
	ver(is_equal_approx(float(pico_apos_cd.get("frame_ms", 0.0)), 68.5) and is_equal_approx(float(pico2.get("frame_ms", 0.0)), 74.0), "cooldown de 0.5 s impede inundacao e libera depois")

	# Salto de RAM >= 16 MiB numa janela
	d._registrar_amostra(16.0, t0 + 700000)
	d.monitor_teste = {"ram_mb": 122.5, "ram_max_mb": 124.0}
	d.fechar_janela()
	ver(d.ultimo_pico.get("motivo") == "salto_ram" and is_equal_approx(float(d.ultimo_pico.get("ram_delta_mb", 0.0)), 22.5), "pico de salto de RAM >= 16 MiB detectado na janela")
	d.monitor_teste = {}

	var payload1: String = d.encerrar_partida("alvo")
	ver(FileAccess.file_exists(D.ULTIMA_PARTIDA) and FileAccess.get_file_as_string(D.ULTIMA_PARTIDA) == payload1, "ultima_partida.jsonl gravado com o payload da partida")
	var itens1 := _parse_jsonl(payload1)
	var tipos1 := itens1.map(func(x): return str(x.get("tipo", "")))
	ver(itens1.size() >= 5 and itens1[0].get("tipo") == "sessao" and itens1[0].get("match_id") == "match-pico-1", "JSONL inicia com cabecalho sessao da partida")
	ver("evento" in tipos1 and "janela" in tipos1 and "pico" in tipos1, "JSONL contem sessao, eventos, janelas e picos")
	var motivos_pico := itens1.filter(func(x): return x.get("tipo") == "pico").map(func(x): return str(x.get("motivo", "")))
	ver(motivos_pico.count("frame_alto") == 2 and motivos_pico.count("salto_ram") == 1, "contagem exata de picos (2 frame_alto, 1 salto_ram)")

	# 6) Isolamento entre partidas
	d.iniciar_partida("match-isolada-2", "neo_shangai", "online")
	d.marcar_evento("explosao", "2.4")
	d._registrar_amostra(16.5, Time.get_ticks_usec())
	var payload2: String = d.encerrar_partida("tempo")
	var itens2 := _parse_jsonl(payload2)
	ver(not ("match-pico-1" in payload2) and not ("escudo" in payload2) and "match-isolada-2" in payload2 and "explosao" in payload2, "buffer de partida isola dados da partida anterior")
	ver(itens2[0].get("arena") == "neo_shangai" and itens2[0].get("modo") == "online" and payload2.to_utf8_buffer().size() <= D.MAX_PAYLOAD_BYTES, "metadados da partida 2 corretos e dentro de 1.8 MiB")

	# 7) Protecao de rede em headless / teste isolado
	var r_bloqueado: Dictionary = await d.enviar_partida_r2()
	ver(not r_bloqueado.ok and r_bloqueado.motivo in ["headless", "teste_isolado"], "sem mock em headless nao fala com a rede")

	# 8) Fluxo completo de upload R2 com mock (POST upload-url -> PUT R2)
	var chamadas := []
	d.token_teste = "jwt-conta-mock"
	d.transporte_teste = func(metodo: String, url_alvo: String, headers: PackedStringArray, corpo: Variant) -> Dictionary:
		chamadas.append({"metodo": metodo, "url": url_alvo, "headers": headers, "corpo": corpo})
		if metodo == "POST" and url_alvo.ends_with("/v1/telemetry/upload-url"):
			return {"ok": true, "codigo": 200, "dados": {
				"upload_url": "https://r2.mock.local/upload/match-isolada-2",
				"key": "telemetry/2026/match-isolada-2.jsonl",
				"method": "PUT",
				"headers": {"Content-Type": "application/x-ndjson"},
				"expires_in_seconds": 300,
				"max_bytes": 2097152,
			}}
		if metodo == "PUT" and url_alvo == "https://r2.mock.local/upload/match-isolada-2":
			return {"ok": true, "codigo": 200, "dados": null}
		return {"ok": false, "codigo": 404, "dados": null}
	var r_ok: Dictionary = await d.enviar_partida_r2("https://api.mock.local", 3.0)
	var req_post: Dictionary = chamadas[0] if chamadas.size() > 0 else {}
	var req_put: Dictionary = chamadas[1] if chamadas.size() > 1 else {}
	var body_post: Variant = JSON.parse_string(str(req_post.get("corpo", "")))
	ver(r_ok.ok and r_ok.key == "telemetry/2026/match-isolada-2.jsonl", "upload R2 concluido com sucesso via mock")
	ver(chamadas.size() == 2 and req_post.get("metodo") == "POST" and "Authorization: Bearer jwt-conta-mock" in req_post.get("headers", PackedStringArray()), "POST upload-url envia Bearer JWT")
	ver(body_post is Dictionary and int(body_post.get("bytes", 0)) == payload2.to_utf8_buffer().size() and body_post.get("content_type") == "application/x-ndjson" and body_post.get("match_id") == "match-isolada-2", "POST upload-url envia metadados esperados")
	ver(req_put.get("metodo") == "PUT" and "Content-Type: application/x-ndjson" in req_put.get("headers", PackedStringArray()) and (req_put.get("corpo") as PackedByteArray) == payload2.to_utf8_buffer(), "PUT envia bytes JSONL brutos com Content-Type correto")

	# 9) Tratamento de 503 (R2 nao configurado) mantem log local
	d.transporte_teste = func(_m: String, _u: String, _h: PackedStringArray, _c: Variant) -> Dictionary:
		return {"ok": false, "codigo": 503, "dados": {"error": "r2 nao configurado"}}
	var r_503: Dictionary = await d.enviar_partida_r2("https://api.mock.local", 3.0)
	ver(not r_503.ok and r_503.motivo == "r2_indisponivel" and FileAccess.file_exists(D.ULTIMA_PARTIDA), "503 retorna r2_indisponivel e mantem log local")

	# 10) Fallback guest silencioso nao sobrescreve arquivo de conta
	var arq_orig := Online.arquivo_padrao
	var arq_tmp := "user://online_teste_tel_%d.cfg" % OS.get_process_id()
	DirAccess.remove_absolute(arq_tmp)
	Online.arquivo_padrao = arq_tmp
	d.token_teste = ""
	d._jwt_guest_mem = ""
	var estado_guest := {"pediu": false, "bearer_ok": false}
	d.transporte_teste = func(metodo: String, url_alvo: String, headers: PackedStringArray, _c: Variant) -> Dictionary:
		if metodo == "POST" and url_alvo.ends_with("/v1/auth/guest"):
			estado_guest.pediu = true
			return {"ok": true, "codigo": 201, "dados": {"tokens": {"access_token": "jwt-guest-efemero"}}}
		if metodo == "POST" and url_alvo.ends_with("/v1/telemetry/upload-url"):
			estado_guest.bearer_ok = "Authorization: Bearer jwt-guest-efemero" in headers
			return {"ok": true, "codigo": 200, "dados": {"upload_url": "https://r2.mock.local/g", "key": "telemetry/g.jsonl", "headers": {"Content-Type": "application/x-ndjson"}}}
		if metodo == "PUT":
			return {"ok": true, "codigo": 200, "dados": null}
		return {"ok": false, "codigo": 500, "dados": null}
	var r_guest: Dictionary = await d.enviar_partida_r2("https://api.mock.local", 3.0)
	ver(estado_guest.pediu and estado_guest.bearer_ok and r_guest.ok and not FileAccess.file_exists(arq_tmp), "fallback guest funciona em memoria sem gravar/sobrescrever online.cfg")
	Online.arquivo_padrao = arq_orig

	# 11) Integracao fim_partida.gd: loading "Calculando estatisticas..." aparece e libera apos envio
	d.iniciar_partida("match-fim-3", "deserto", "local")
	d._registrar_amostra(16.0, Time.get_ticks_usec())
	d.token_teste = "jwt-fim-mock"
	var liberado := {"ir": false, "enviou": false}
	d.transporte_teste = func(metodo: String, url_alvo: String, _h: PackedStringArray, _c: Variant) -> Dictionary:
		while not liberado.ir:
			await process_frame
		if metodo == "POST" and url_alvo.ends_with("/v1/telemetry/upload-url"):
			return {"ok": true, "codigo": 200, "dados": {"upload_url": "https://r2.mock.local/f3", "key": "telemetry/f3.jsonl", "headers": {"Content-Type": "application/x-ndjson"}}}
		if metodo == "PUT":
			liberado.enviou = true
			return {"ok": true, "codigo": 200, "dados": null}
		return {"ok": false, "codigo": 500, "dados": null}
	var fim: CanvasLayer = FimPartida.new()
	root.add_child(fim)
	fim.mostrar_local([{"nome": "Você", "carro": "Buggy", "nivel": "jogador", "abates": 3, "mortes": 1, "dano_causado": 420}])
	await process_frame
	var overlay: Control = fim.find_child("CarregandoEstatisticas", true, false)
	var lbl_carregando: Label = fim.find_child("TextoCarregando", true, false)
	ver(overlay != null and overlay.visible and lbl_carregando != null and "Calculando estatísticas" in lbl_carregando.text, "fim_partida mostra loading 'Calculando estatisticas...' durante envio R2")
	liberado.ir = true
	for i in 12:
		await process_frame
		if not is_instance_valid(fim._carregando):
			break
	ver(liberado.enviou and not is_instance_valid(fim._carregando) and fim._painel != null and fim._painel.visible, "loading some apos envio e libera tela de premiacao")
	fim.free()
	d.transporte_teste = Callable()
	d.token_teste = ""

	print("FIM falhas=", falhas)
	quit(falhas)
