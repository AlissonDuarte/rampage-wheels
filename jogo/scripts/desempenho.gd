## Telemetria de render, memoria e picos em release. Tempos reais, mesmo com --fixed-fps.
## Arquivos > Rampage Wheels > logs/desempenho.txt, desempenho.jsonl e ultima_partida.jsonl.
extends Node

const Mobile := preload("res://scripts/mobile.gd")
const Online := preload("res://scripts/online.gd")
const Superficies := preload("res://scripts/superficies.gd")
const PASTA := "user://logs"
const ARQUIVO := PASTA + "/desempenho.jsonl"
const RELATORIO := PASTA + "/desempenho.txt"
const ULTIMA_PARTIDA := PASTA + "/ultima_partida.jsonl"
const MAX_AMOSTRAS := 8192
const MAX_PAYLOAD_BYTES := 1887436 # 1.8 MiB
const PICO_FRAME_MS := 50.0
const PICO_COOLDOWN_US := 500000 # 0.5 s entre picos de frame
const PICO_SALTO_RAM_MB := 16.0
const SITUACOES := ["auto", "parado", "dirigindo_areia", "combate_5_carros", "poderes"]

var habilitado := false
var manual := "auto"
var ultimo := {}
var ultimo_pico := {}
var envio_status := ""
## Ganchos opcionais usados somente em testes automatizados (nunca preenchidos em producao).
var transporte_teste: Callable
var token_teste := ""
var monitor_teste := {}

var _amostras := PackedFloat64Array()
var _recentes: Array[Dictionary] = []
var _nos := {} # id -> WeakRef; somente particulas, luzes e players
var _contagem := {}
var _ultimo_us := 0
var _inicio_us := 0
var _censo_us := 0
var _chave := ""
var _cena := ""
var _situacao := ""
var _arquivo: FileAccess
var _buffer_disco := PackedStringArray()
var _painel: PanelContainer
var _texto: Label
var _botao_enviar: Button
var _label_envio: Label
var _dedos := {}
var _gesto_us := 0
var _gesto_cancelado := false
var _primeiro_toque_us := 0
var _suspenso := false
var _meta := {}
# Sessao por partida e picos
var _partida_ativa := false
var _partida_id := ""
var _partida_arena := ""
var _partida_modo := ""
var _partida_inicio_us := 0
var _partida_linhas := PackedStringArray()
var _partida_bytes := 0
var _vertical_bytes := 0
var _partida_payload := ""
var _ultima_ram_mb := -1.0
var _ram_pico_mb := 0.0
var _ultimo_pico_us := -1000000
var _ultimo_evento := ""
var _ultima_zona := ""
var _enviando := false
var _jwt_guest_mem := ""

static func de(no: Node) -> Node:
	return no.get_tree().root.get_node_or_null("Desempenho") if no != null and no.is_inside_tree() else null

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if Mobile.ativo() or "--metricas" in OS.get_cmdline_user_args():
		ativar()
	else:
		set_process(false)
		set_process_input(false)

## Ativa a telemetria (chamado no _ready em mobile/--metricas, ou explicitamente em testes).
func ativar() -> void:
	if habilitado:
		return
	habilitado = true
	set_process(true)
	set_process_input(true)
	DirAccess.make_dir_recursive_absolute(PASTA)
	if FileAccess.file_exists(ARQUIVO) and FileAccess.get_file_as_bytes(ARQUIVO).size() > 2000000:
		DirAccess.remove_absolute(ARQUIVO + ".anterior")
		DirAccess.rename_absolute(ARQUIVO, ARQUIVO + ".anterior")
	_arquivo = FileAccess.open(ARQUIVO, FileAccess.READ_WRITE if FileAccess.file_exists(ARQUIVO) else FileAccess.WRITE)
	if _arquivo:
		_arquivo.seek_end()
	_meta = {"tipo": "sessao", "data": Time.get_datetime_string_from_system(), "sistema": OS.get_name(),
		"modelo": OS.get_model_name(), "versao": str(ProjectSettings.get_setting("application/config/version", "0.1.0")),
		"godot": Engine.get_version_info().string,
		"gpu": RenderingServer.get_video_adapter_name(), "renderer": RenderingServer.get_current_rendering_method(),
		"resolucao": str(get_viewport().get_visible_rect().size), "mobile_real": OS.has_feature("mobile"),
		"simulacao_pc": "--perfil-mobile" in OS.get_cmdline_user_args(), "fixed_fps": "--fixed-fps" in OS.get_cmdline_args(),
		"nota": "tempo de parede entre frames; contagens de nos habilitados, nao particulas individuais vivas nem luzes visiveis na GPU"}
	_gravar(_meta)
	descarregar_disco()
	get_tree().node_added.connect(_registrar)
	get_tree().node_removed.connect(func(n: Node): _nos.erase(n.get_instance_id()))
	_registrar_arvore(get_tree().root)
	_interface()
	_painel.visible = "--metricas" in OS.get_cmdline_user_args()
	_ultimo_us = Time.get_ticks_usec()

func _registrar_arvore(n: Node) -> void:
	_registrar(n)
	for f in n.get_children():
		_registrar_arvore(f)

func _registrar(n: Node) -> void:
	if n is GPUParticles3D or n is CPUParticles3D or n is Light3D or n is AudioStreamPlayer or n is AudioStreamPlayer2D or n is AudioStreamPlayer3D:
		_nos[n.get_instance_id()] = weakref(n)

func contar() -> Dictionary:
	var c := {"emissores_ativos": 0, "particulas_orcadas": 0, "luzes_ativas": 0, "luzes_com_sombra": 0, "audio_players": 0, "audio_tocando": 0}
	for w: WeakRef in _nos.values():
		var n: Node = w.get_ref()
		if not is_instance_valid(n):
			continue
		if n is GPUParticles3D or n is CPUParticles3D:
			if n.emitting and n.is_visible_in_tree():
				c.emissores_ativos += 1
				c.particulas_orcadas += int(n.amount * n.amount_ratio) if n is GPUParticles3D else n.amount
		elif n is Light3D:
			if n.is_visible_in_tree() and n.light_energy > 0.001:
				c.luzes_ativas += 1
				c.luzes_com_sombra += int(n.shadow_enabled)
		else:
			c.audio_players += 1
			c.audio_tocando += int(n.playing)
	return c

## Calcula 1% low como inverso da media do 1% mais lento (inclui pelo menos um frame).
static func estatisticas(ms: PackedFloat64Array) -> Dictionary:
	if ms.is_empty():
		return {}
	var ordenado := ms.duplicate()
	ordenado.sort()
	var soma := 0.0
	for v in ordenado:
		soma += v
	var n_lentos := maxi(1, ceili(ms.size() * 0.01))
	var lentos := 0.0
	for i in n_lentos:
		lentos += ordenado[ordenado.size() - 1 - i]
	return {"frames": ms.size(), "segundos": soma / 1000.0, "fps_medio": ms.size() * 1000.0 / maxf(soma, 0.001),
		"fps_minimo": 1000.0 / maxf(ordenado[-1], 0.001), "fps_1_low": n_lentos * 1000.0 / maxf(lentos, 0.001),
		"frame_medio_ms": soma / ms.size(), "frame_p99_ms": ordenado[mini(ms.size() - 1, ceili(ms.size() * 0.99) - 1)], "frame_max_ms": ordenado[-1]}

func situacao_atual() -> String:
	if manual != "auto":
		return manual
	if get_tree().paused:
		return "pausa"
	var cena := get_tree().current_scene
	if cena == null or cena.get("combate") == null:
		return "menu"
	var combate: Node = cena.get("combate")
	for c in combate.todos():
		var poder: Variant = c.get("poder")
		if poder != null and poder.ativo:
			return "poderes"
	if combate._tiros.size() > 0 or not combate._fogos.is_empty():
		return "combate_5_carros" if combate.todos().size() >= 5 else "combate"
	var carro: Node = combate.carro
	if is_instance_valid(carro) and Vector2(carro.velocity.x, carro.velocity.z).length() > 2.0:
		return "dirigindo_" + str(Superficies.terreno(carro.global_position, carro.get_floor_normal()))
	return "parado"

func _tempo_partida_s(agora_us := 0) -> float:
	if not _partida_ativa or _partida_inicio_us <= 0:
		return 0.0
	var ref := agora_us if agora_us > 0 else Time.get_ticks_usec()
	return snappedf(maxf((ref - _partida_inicio_us) / 1000000.0, 0.0), 0.01)

## Metricas ampliadas de memoria, objetos, fisica e audio. Chamado so em fechamento de janela ou pico.
func _metricas_extras(agora_us := 0) -> Dictionary:
	var video_bytes := float(monitor_teste.get("video_mem_bytes", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED)))
	var ram_mb := float(monitor_teste.get("ram_mb", Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0))
	var ram_max_mb := float(monitor_teste.get("ram_max_mb", Performance.get_monitor(Performance.MEMORY_STATIC_MAX) / 1048576.0))
	_ram_pico_mb = maxf(_ram_pico_mb, maxf(ram_mb, ram_max_mb))
	return {
		"video_mem_bytes": video_bytes,
		"ram_mb": snappedf(ram_mb, 0.01),
		"ram_max_mb": snappedf(ram_max_mb, 0.01),
		"vram_mb": snappedf(video_bytes / 1048576.0, 0.01),
		"tex_mem_mb": snappedf(float(monitor_teste.get("tex_mem_mb", Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0)), 0.01),
		"buf_mem_mb": snappedf(float(monitor_teste.get("buf_mem_mb", Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED) / 1048576.0)), 0.01),
		"obj_total": int(monitor_teste.get("obj_total", Performance.get_monitor(Performance.OBJECT_COUNT))),
		"obj_nos": int(monitor_teste.get("obj_nos", Performance.get_monitor(Performance.OBJECT_NODE_COUNT))),
		"obj_orfaos": int(monitor_teste.get("obj_orfaos", Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))),
		"obj_recursos": int(monitor_teste.get("obj_recursos", Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT))),
		"phys_ativos": int(monitor_teste.get("phys_ativos", Performance.get_monitor(Performance.PHYSICS_3D_ACTIVE_OBJECTS))),
		"phys_colisoes": int(monitor_teste.get("phys_colisoes", Performance.get_monitor(Performance.PHYSICS_3D_COLLISION_PAIRS))),
		"audio_lat_ms": snappedf(float(monitor_teste.get("audio_lat_ms", Performance.get_monitor(Performance.AUDIO_OUTPUT_LATENCY) * 1000.0)), 0.01),
		"t_partida_s": _tempo_partida_s(agora_us),
	}

## Snapshot leve do combate atual (sem varrer a arvore). Chamado apenas quando um pico e detectado.
func _contexto_combate() -> Dictionary:
	var ctx := {
		"carros_ativos": 0, "tiros_ativos": 0, "fogos_ativos": 0,
		"minas_ativas": 0, "poderes_ativos": 0, "pos_jogador": [],
	}
	var cena := get_tree().current_scene if is_inside_tree() else null
	if cena == null or cena.get("combate") == null:
		return ctx
	var combate: Node = cena.get("combate")
	var todos: Array = combate.todos() if combate.has_method("todos") else []
	for c in todos:
		if not is_instance_valid(c):
			continue
		if not bool(c.get("morto")):
			ctx.carros_ativos += 1
		var poder: Variant = c.get("poder")
		if poder != null and bool(poder.get("ativo")):
			ctx.poderes_ativos += 1
	var tiros: Variant = combate.get("_tiros")
	if tiros is Array:
		ctx.tiros_ativos = tiros.size()
	var fogos: Variant = combate.get("_fogos")
	if fogos is Dictionary:
		for f in fogos.values():
			if is_instance_valid(f) and (not (f is GPUParticles3D) or f.emitting):
				ctx.fogos_ativos += 1
	var tanuki: Variant = combate.get("tanuki")
	if tanuki != null and is_instance_valid(tanuki) and tanuki.get("minas") is Array:
		ctx.minas_ativas = tanuki.minas.size()
	var carro: Variant = combate.get("carro")
	if carro != null and is_instance_valid(carro) and carro is Node3D:
		var p: Vector3 = carro.global_position
		ctx.pos_jogador = [snappedf(p.x, 0.1), snappedf(p.y, 0.1), snappedf(p.z, 0.1)]
	return ctx

func _registrar_pico(motivo: String, frame_ms: float, ram_delta_mb: float, agora_us: int, extras_pre: Dictionary = {}) -> Dictionary:
	var extras := extras_pre if not extras_pre.is_empty() else _metricas_extras(agora_us)
	var pico := {
		"tipo": "pico",
		"motivo": motivo,
		"frame_ms": snappedf(frame_ms, 0.01),
		"ram_delta_mb": snappedf(ram_delta_mb, 0.01),
		"cpu_process_ms": snappedf(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, 0.01),
		"cpu_physics_ms": snappedf(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0, 0.01),
		"draw_calls": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		"situacao": _situacao,
		"ultimo_evento": _ultimo_evento,
	}
	pico.merge(extras)
	pico.merge(_contexto_combate())
	ultimo_pico = pico
	_gravar(pico)
	return pico

func _registrar_amostra(dt_ms: float, agora_us: int) -> void:
	if _amostras.size() < MAX_AMOSTRAS:
		_amostras.append(dt_ms)
	if dt_ms > PICO_FRAME_MS and agora_us - _ultimo_pico_us >= PICO_COOLDOWN_US:
		_ultimo_pico_us = agora_us
		var extras := _metricas_extras(agora_us)
		var delta_ram := float(extras.ram_mb) - _ultima_ram_mb if _ultima_ram_mb >= 0.0 else 0.0
		_registrar_pico("frame_alto", dt_ms, delta_ram, agora_us, extras)

## Marca marcos uteis da partida (inicio, explosao grande, poder ativado, troca de zona, fim) sem custo relevante.
func marcar_evento(nome: String, detalhe := "") -> void:
	if not habilitado:
		return
	_ultimo_evento = nome if detalhe == "" else "%s:%s" % [nome, detalhe]
	_gravar({"tipo": "evento", "evento": nome, "detalhe": detalhe, "situacao": _situacao, "t_partida_s": _tempo_partida_s()})

## Amostras pontuais, no mesmo relogio dos picos. Limita o espaco que o diagnostico
## pode ocupar para deixar capacidade para as janelas de desempenho da partida.
func registrar_vertical(amostra: Dictionary) -> void:
	if not habilitado or not _partida_ativa or _vertical_bytes >= 256 * 1024:
		return
	amostra["tipo"] = "vertical"
	amostra["t_partida_s"] = _tempo_partida_s()
	amostra["frame_fisica"] = Engine.get_physics_frames()
	_vertical_bytes += _gravar(amostra)

## Inicia sessao isolada de telemetria para a partida atual.
func iniciar_partida(match_id := "", arena := "", modo := "") -> void:
	if not habilitado:
		return
	if _partida_ativa:
		fechar_janela()
	if match_id == "":
		var stamp := Time.get_datetime_string_from_system().replace(":", "").replace("-", "").replace("T", "_")
		match_id = "local_%s_%d" % [stamp, Time.get_ticks_msec() % 10000]
	_partida_ativa = true
	_partida_id = match_id
	_partida_arena = arena
	_partida_modo = modo
	_partida_inicio_us = Time.get_ticks_usec()
	_partida_linhas = PackedStringArray()
	_partida_bytes = 0
	_vertical_bytes = 0
	_partida_payload = ""
	_ultimo_evento = ""
	_ultima_zona = ""
	envio_status = ""
	var cab := _meta.duplicate()
	cab["data"] = Time.get_datetime_string_from_system()
	cab["match_id"] = _partida_id
	cab["arena"] = _partida_arena
	cab["modo"] = _partida_modo
	_anexar_partida(JSON.stringify(cab))
	marcar_evento("inicio_partida", "%s:%s" % [arena, modo])

## Fecha a ultima janela, monta o payload JSONL somente desta partida (<= 1.8 MiB) e salva em ultima_partida.jsonl.
func encerrar_partida(motivo := "") -> String:
	if not habilitado:
		return ""
	if not _partida_ativa:
		return _partida_payload
	marcar_evento("fim_partida", motivo)
	fechar_janela()
	_partida_ativa = false
	_partida_payload = "\n".join(_partida_linhas) + ("\n" if not _partida_linhas.is_empty() else "")
	descarregar_disco()
	DirAccess.make_dir_recursive_absolute(PASTA)
	var f := FileAccess.open(ULTIMA_PARTIDA, FileAccess.WRITE)
	if f:
		f.store_string(_partida_payload)
	return _partida_payload

func _payload_para_envio(forcar := false) -> String:
	if _partida_ativa:
		fechar_janela()
		return "\n".join(_partida_linhas) + ("\n" if not _partida_linhas.is_empty() else "")
	if _partida_payload != "":
		return _partida_payload
	if not forcar:
		return ""
	fechar_janela()
	var linhas := PackedStringArray([JSON.stringify(_meta)])
	var total := linhas[0].to_utf8_buffer().size() + 1
	for r in _recentes:
		var s := JSON.stringify(r)
		var tam := s.to_utf8_buffer().size() + 1
		if total + tam > MAX_PAYLOAD_BYTES:
			break
		linhas.append(s)
		total += tam
	return "\n".join(linhas) + "\n"

func _anexar_partida(linha: String) -> void:
	if not _partida_ativa:
		return
	var tam := linha.to_utf8_buffer().size() + 1
	if _partida_bytes + tam > MAX_PAYLOAD_BYTES:
		return
	_partida_linhas.append(linha)
	_partida_bytes += tam

func _process(_delta: float) -> void:
	var agora := Time.get_ticks_usec()
	if _suspenso:
		_ultimo_us = agora
		return
	if _gesto_us > 0 and agora - _gesto_us >= 900000 and not _gesto_cancelado:
		_painel.visible = not _painel.visible
		_gesto_cancelado = true
	var cena := get_tree().current_scene.scene_file_path if get_tree().current_scene else "carregando"
	if cena != _cena:
		_gravar({"tipo": "troca_cena", "destino": cena, "intervalo_ms": (agora - _ultimo_us) / 1000.0, "t_partida_s": _tempo_partida_s(agora)})
		# Carregamento sincrono nao deve contaminar o primeiro trecho "parado".
		_ultimo_us = agora
		_chave = "" # força classificacao imediata: registra a troca uma unica vez
	# Classificacao/censo uma vez por segundo, nunca busca a arvore a cada frame.
	if agora - _censo_us >= 1000000 or _chave == "":
		var sit := situacao_atual()
		if sit.begins_with("dirigindo_"):
			var zona := sit.trim_prefix("dirigindo_")
			if _ultima_zona != "" and zona != _ultima_zona:
				marcar_evento("troca_zona", zona)
			_ultima_zona = zona
		if _chave != cena + ":" + sit:
			fechar_janela()
			_cena = cena
			_situacao = sit
			_chave = cena + ":" + sit
		_contagem = contar()
		_censo_us = agora
		if _painel != null and _painel.visible:
			_atualizar_texto()
	if _ultimo_us > 0 and agora > _ultimo_us:
		_registrar_amostra((agora - _ultimo_us) / 1000.0, agora)
	_ultimo_us = agora
	if _inicio_us == 0:
		_inicio_us = agora
	if agora - _inicio_us >= 5000000 or _amostras.size() >= MAX_AMOSTRAS:
		fechar_janela()
		if _painel != null and _painel.visible:
			_atualizar_texto()

func fechar_janela() -> Dictionary:
	if _amostras.is_empty():
		return {}
	var agora := Time.get_ticks_usec()
	var extras := _metricas_extras(agora)
	ultimo = estatisticas(_amostras)
	ultimo.merge({"tipo": "janela", "cena": _cena, "situacao": _situacao, "manual": manual,
		"draw_calls": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		"primitivas": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
		"objetos": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME),
		"cpu_process_ms": Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
		"cpu_physics_ms": Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
		"escala_3d": get_viewport().scaling_3d_scale})
	ultimo.merge(extras)
	ultimo.merge(_contagem)
	_gravar(ultimo)
	if _ultima_ram_mb >= 0.0 and float(extras.ram_mb) - _ultima_ram_mb >= PICO_SALTO_RAM_MB:
		_registrar_pico("salto_ram", float(ultimo.frame_max_ms), float(extras.ram_mb) - _ultima_ram_mb, agora, extras)
	_ultima_ram_mb = float(extras.ram_mb)
	_recentes.append(ultimo.duplicate())
	if _recentes.size() > 48:
		_recentes.pop_front()
	_amostras.clear()
	_inicio_us = 0
	if not _partida_ativa:
		descarregar_disco()
	return ultimo

func _gravar(d: Dictionary) -> int:
	var linha := JSON.stringify(d)
	_buffer_disco.append(linha)
	if _buffer_disco.size() > 2048:
		_buffer_disco.remove_at(0)
	if _partida_ativa:
		_anexar_partida(linha)
	return linha.length() + 1

## Grava em disco o buffer acumulado em memoria e o relatorio TXT (fora do loop quente da partida).
func descarregar_disco() -> void:
	if _arquivo and not _buffer_disco.is_empty():
		if _arquivo.get_position() > 2000000:
			_arquivo.close()
			if FileAccess.file_exists(ARQUIVO + ".anterior"):
				DirAccess.remove_absolute(ARQUIVO + ".anterior")
			DirAccess.rename_absolute(ARQUIVO, ARQUIVO + ".anterior")
			_arquivo = FileAccess.open(ARQUIVO, FileAccess.WRITE)
			if _arquivo != null:
				_arquivo.store_line(JSON.stringify(_meta))
		if _arquivo:
			_arquivo.store_string("\n".join(_buffer_disco) + "\n")
			_arquivo.flush()
		_buffer_disco.clear()
	_escrever_relatorio()

func _escrever_relatorio() -> void:
	var f := FileAccess.open(RELATORIO, FileAccess.WRITE)
	if not f:
		return
	f.store_line("Rampage Wheels - desempenho (ultimas 48 janelas, ate 5 s cada)\n" + JSON.stringify(_meta))
	f.store_line("FPS e frame time reais; 1% low = inverso da media dos frames mais lentos. Draws/primitivas/memoria/CPU = ultimo frame da janela. Contagens = censo de nos habilitados a cada segundo, nao GPU. Valores indisponiveis podem ser zero. PC nao representa iPhone.")
	for d in _recentes:
		f.store_line("%s | %s | %.2fs | media %.1f minimo %.1f 1%% %.1f FPS | %.2fms P99 %.2fms | draws %d prim %d obj %d RAM %.1f(max %.1f) VRAM %.1fMiB | orfaos %d nos %d phys %d/%d | emissores %d particulas (orcamento) %d luzes %d com sombra %d audio %d/%d | CPU %.2f fisica %.2fms escala %.2f" % [d.cena, d.situacao, d.segundos, d.fps_medio, d.fps_minimo, d.fps_1_low, d.frame_medio_ms, d.frame_p99_ms, d.draw_calls, d.primitivas, d.objetos, d.get("ram_mb", 0.0), d.get("ram_max_mb", 0.0), d.video_mem_bytes / 1048576.0, d.get("obj_orfaos", 0), d.get("obj_nos", 0), d.get("phys_ativos", 0), d.get("phys_colisoes", 0), d.get("emissores_ativos", 0), d.get("particulas_orcadas", 0), d.get("luzes_ativas", 0), d.get("luzes_com_sombra", 0), d.get("audio_tocando", 0), d.get("audio_players", 0), d.cpu_process_ms, d.cpu_physics_ms, d.escala_3d])

# ---------------------------------------------------------------- envio R2

## Diz se o fim da partida deve mostrar o loading curto e tentar enviar o log automaticamente.
func deve_enviar_auto(url_base := "") -> bool:
	if not habilitado:
		return false
	if _partida_payload == "" and not _partida_ativa:
		return false
	if transporte_teste.is_valid():
		return true
	if DisplayServer.get_name() == "headless":
		return false
	if Online.arquivo_padrao != "user://online.cfg":
		return false
	if url_base != "" and "127.0.0.1:9" in url_base:
		return false
	return true

func _url_backend(url_base := "") -> String:
	var base := url_base.strip_edges().rstrip("/")
	if base.begins_with("http"):
		return base
	var c := ConfigFile.new()
	if c.load(Online.arquivo_padrao) == OK:
		var salva := str(c.get_value("servidor", "url", "")).strip_edges().rstrip("/")
		if salva.begins_with("http"):
			return salva
	return Online.URL_PADRAO

func _restante_s(prazo_us: int) -> float:
	return (prazo_us - Time.get_ticks_usec()) / 1000000.0

## Requisicao HTTP leve (texto ou bytes) com prazo absoluto e suporte a transporte_teste.
func _http_r2(metodo: int, url_alvo: String, headers: PackedStringArray, corpo: Variant, prazo_us: int) -> Dictionary:
	var resta := _restante_s(prazo_us)
	if resta <= 0.05:
		return {"ok": false, "codigo": 0, "dados": null, "timeout": true}
	if transporte_teste.is_valid():
		var m_nome := "PUT" if metodo == HTTPClient.METHOD_PUT else ("POST" if metodo == HTTPClient.METHOD_POST else "GET")
		var resp: Variant = await transporte_teste.call(m_nome, url_alvo, headers, corpo)
		if resp is Dictionary:
			return resp
		return {"ok": false, "codigo": 0, "dados": null}
	var req := HTTPRequest.new()
	req.process_mode = Node.PROCESS_MODE_ALWAYS
	req.timeout = maxf(resta, 0.2)
	add_child(req)
	var erro := OK
	if corpo is PackedByteArray:
		erro = req.request_raw(url_alvo, headers, metodo, corpo)
	else:
		erro = req.request(url_alvo, headers, metodo, str(corpo) if corpo != null else "")
	if erro != OK:
		req.queue_free()
		return {"ok": false, "codigo": 0, "dados": null}
	var estado := {"feito": false, "resp": []}
	req.request_completed.connect(func(res: int, cod: int, _cab: PackedStringArray, body: PackedByteArray):
		estado.feito = true
		estado.resp = [res, cod, body])
	var timer := get_tree().create_timer(maxf(resta, 0.2), true, false, true)
	while not estado.feito and timer.time_left > 0.0 and is_inside_tree():
		await get_tree().process_frame
	if not estado.feito:
		req.cancel_request()
		req.queue_free()
		return {"ok": false, "codigo": 0, "dados": null, "timeout": true}
	req.queue_free()
	var r: Array = estado.resp
	var codigo: int = r[1]
	if r[0] != HTTPRequest.RESULT_SUCCESS:
		return {"ok": false, "codigo": 0, "dados": null}
	var dados: Variant = null
	var bruto: String = (r[2] as PackedByteArray).get_string_from_utf8()
	if bruto != "" and (bruto.begins_with("{") or bruto.begins_with("[")):
		dados = JSON.parse_string(bruto)
	return {"ok": codigo >= 200 and codigo < 300, "codigo": codigo, "dados": dados}

## Obtem JWT sem nunca sobrescrever nem danificar a conta real do jogador.
func _obter_jwt(base: String, prazo_us: int, forcar_refresh := false) -> String:
	if token_teste != "":
		return token_teste
	var arq := Online.arquivo_padrao
	var sess: Dictionary = Online._sessoes.get(arq, {})
	if not forcar_refresh and not sess.is_empty() and str(sess.get("acesso", "")) != "":
		return str(sess.acesso)
	var refresh := str(sess.get("renovar", ""))
	var device_id := str(sess.get("device_id", ""))
	if refresh == "" or device_id == "":
		var c := ConfigFile.new()
		if c.load(arq) == OK:
			if refresh == "":
				refresh = str(c.get_value("conta", "refresh", ""))
			if device_id == "":
				device_id = str(c.get_value("conta", "device_id", ""))
	# Se existe conta com refresh token e ninguem esta renovando agora, tenta renovar sem apagar em caso de falha.
	if refresh != "" and not bool(sess.get("renovando", false)):
		var r_ref := await _http_r2(HTTPClient.METHOD_POST, base + "/v1/auth/refresh",
			PackedStringArray(["Content-Type: application/json", "Accept: application/json"]),
			JSON.stringify({"refresh_token": refresh}), prazo_us)
		if r_ref.ok and r_ref.dados is Dictionary and str(r_ref.dados.get("access_token", "")) != "":
			var novo_acesso := str(r_ref.dados.get("access_token", ""))
			var novo_refresh := str(r_ref.dados.get("refresh_token", ""))
			if not Online.de_convidado(novo_acesso):
				if not sess.is_empty() and str(sess.get("renovar", "")) == refresh:
					sess.acesso = novo_acesso
					if novo_refresh != "":
						sess.renovar = novo_refresh
					Online._gravar(arq, base, sess)
				elif novo_refresh != "":
					var c2 := ConfigFile.new()
					if c2.load(arq) == OK and str(c2.get_value("conta", "refresh", "")) == refresh:
						c2.set_value("conta", "refresh", novo_refresh)
						c2.save(arq)
			return novo_acesso
		# Conta real existe mas nao deu para renovar agora: nao troca por guest para nunca misturar sessao.
		return ""
	# Sem conta: reutiliza guest em memoria ou pede guest silencioso sem gravar em online.cfg.
	if not forcar_refresh and _jwt_guest_mem != "":
		return _jwt_guest_mem
	if device_id == "":
		device_id = "dev-tel-" + Crypto.new().generate_random_bytes(8).hex_encode()
	var r_guest := await _http_r2(HTTPClient.METHOD_POST, base + "/v1/auth/guest",
		PackedStringArray(["Content-Type: application/json", "Accept: application/json"]),
		JSON.stringify({"device_id": device_id}), prazo_us)
	if r_guest.ok and r_guest.dados is Dictionary:
		var tokens: Variant = r_guest.dados.get("tokens")
		if tokens is Dictionary and str(tokens.get("access_token", "")) != "":
			_jwt_guest_mem = str(tokens.access_token)
			return _jwt_guest_mem
	return ""

static func _truncar_jsonl(bytes: PackedByteArray, limite: int) -> PackedByteArray:
	if bytes.size() <= limite:
		return bytes
	var corte := limite
	while corte > 0 and bytes[corte - 1] != 10: # '\n'
		corte -= 1
	return bytes.slice(0, corte if corte > 0 else limite)

## Envia o JSONL da partida para o Cloudflare R2 via presigned URL do backend.
## Nunca bloqueia alem de timeout_s e mantem o arquivo local em caso de falha.
func enviar_partida_r2(url_base := "", timeout_s := 3.0, forcar := false) -> Dictionary:
	if not habilitado and not forcar:
		return {"ok": false, "motivo": "desabilitado", "key": ""}
	if _enviando:
		return {"ok": false, "motivo": "em_andamento", "key": ""}
	if not transporte_teste.is_valid():
		if Online.arquivo_padrao != "user://online.cfg" and not forcar:
			return {"ok": false, "motivo": "teste_isolado", "key": ""}
		if DisplayServer.get_name() == "headless" and not forcar:
			return {"ok": false, "motivo": "headless", "key": ""}
		if url_base != "" and "127.0.0.1:9" in url_base:
			return {"ok": false, "motivo": "url_teste", "key": ""}
	var payload := _payload_para_envio(forcar)
	if payload == "":
		return {"ok": false, "motivo": "vazio", "key": ""}
	_enviando = true
	_definir_status_envio("Enviando log...")
	var resultado := await _executar_envio_r2(payload, url_base, timeout_s)
	_enviando = false
	_definir_status_envio("Enviado (%s)" % str(resultado.key).get_file() if resultado.ok else "Falha: %s" % str(resultado.motivo))
	return resultado

func _executar_envio_r2(payload: String, url_base: String, timeout_s: float) -> Dictionary:
	var prazo_us := Time.get_ticks_usec() + int(maxf(timeout_s, 0.2) * 1000000.0)
	var base := _url_backend(url_base)
	var jwt := await _obter_jwt(base, prazo_us)
	if jwt == "":
		return {"ok": false, "motivo": "timeout" if _restante_s(prazo_us) <= 0.05 else "sem_autenticacao", "key": ""}
	var bytes := _truncar_jsonl(payload.to_utf8_buffer(), MAX_PAYLOAD_BYTES)
	var pedido := {
		"bytes": bytes.size(),
		"content_type": "application/x-ndjson",
		"version": str(ProjectSettings.get_setting("application/config/version", "0.1.0")),
		"platform": OS.get_name(),
		"model": OS.get_model_name(),
		"match_id": _partida_id if _partida_id != "" else "sessao",
	}
	var cab_api := PackedStringArray([
		"Content-Type: application/json",
		"Accept: application/json",
		"Authorization: Bearer " + jwt,
	])
	var r_url := await _http_r2(HTTPClient.METHOD_POST, base + "/v1/telemetry/upload-url", cab_api, JSON.stringify(pedido), prazo_us)
	if int(r_url.get("codigo", 0)) == 401 and token_teste == "":
		var novo_jwt := await _obter_jwt(base, prazo_us, true)
		if novo_jwt != "" and novo_jwt != jwt:
			jwt = novo_jwt
			cab_api = PackedStringArray([
				"Content-Type: application/json",
				"Accept: application/json",
				"Authorization: Bearer " + jwt,
			])
			r_url = await _http_r2(HTTPClient.METHOD_POST, base + "/v1/telemetry/upload-url", cab_api, JSON.stringify(pedido), prazo_us)
	if bool(r_url.get("timeout", false)):
		return {"ok": false, "motivo": "timeout", "key": ""}
	if int(r_url.get("codigo", 0)) == 503:
		return {"ok": false, "motivo": "r2_indisponivel", "key": ""}
	if not r_url.ok or not (r_url.dados is Dictionary):
		return {"ok": false, "motivo": "erro_url_%d" % int(r_url.get("codigo", 0)), "key": ""}
	var upload_url := str(r_url.dados.get("upload_url", ""))
	var key := str(r_url.dados.get("key", ""))
	var max_bytes := int(r_url.dados.get("max_bytes", 0))
	if upload_url == "":
		return {"ok": false, "motivo": "url_vazia", "key": key}
	if max_bytes > 0 and bytes.size() > max_bytes:
		bytes = _truncar_jsonl(bytes, max_bytes)
	var cab_put := PackedStringArray()
	var tem_ct := false
	var hdrs: Variant = r_url.dados.get("headers")
	if hdrs is Dictionary:
		for k in hdrs:
			var ks := str(k)
			if ks.to_lower() == "content-type":
				tem_ct = true
			cab_put.append("%s: %s" % [ks, str(hdrs[k])])
	if not tem_ct:
		cab_put.append("Content-Type: application/x-ndjson")
	var r_put := await _http_r2(HTTPClient.METHOD_PUT, upload_url, cab_put, bytes, prazo_us)
	if bool(r_put.get("timeout", false)):
		return {"ok": false, "motivo": "timeout", "key": key}
	if not r_put.ok:
		return {"ok": false, "motivo": "erro_upload_%d" % int(r_put.get("codigo", 0)), "key": key}
	return {"ok": true, "motivo": "ok", "key": key}

func _definir_status_envio(texto: String) -> void:
	envio_status = texto
	if _label_envio != null:
		_label_envio.text = "Envio R2: " + (texto if texto != "" else "ocioso")
	if _botao_enviar != null:
		_botao_enviar.disabled = _enviando

func _enviar_manual() -> void:
	if _enviando:
		return
	await enviar_partida_r2("", 10.0, true)

# ---------------------------------------------------------------- overlay de 3 dedos

func _interface() -> void:
	var camada := CanvasLayer.new()
	camada.layer = 100
	add_child(camada)
	_painel = PanelContainer.new()
	_painel.position = Vector2(330, 60)
	camada.add_child(_painel)
	var caixa := VBoxContainer.new()
	_painel.add_child(caixa)
	_texto = Label.new()
	_texto.add_theme_font_size_override("font_size", 15)
	caixa.add_child(_texto)
	var escolha := OptionButton.new()
	for s in SITUACOES:
		escolha.add_item(s)
	escolha.item_selected.connect(func(i: int): fechar_janela(); manual = SITUACOES[i]; _chave = "")
	caixa.add_child(escolha)
	var salvar := Button.new()
	salvar.text = "Salvar relatorio (Arquivos > Rampage Wheels > logs)"
	salvar.pressed.connect(func(): fechar_janela(); descarregar_disco())
	caixa.add_child(salvar)
	_botao_enviar = Button.new()
	_botao_enviar.text = "Enviar log agora"
	_botao_enviar.pressed.connect(_enviar_manual)
	caixa.add_child(_botao_enviar)
	_label_envio = Label.new()
	_label_envio.add_theme_font_size_override("font_size", 13)
	_label_envio.text = "Envio R2: ocioso"
	caixa.add_child(_label_envio)
	var fechar := Button.new()
	fechar.text = "Fechar painel"
	fechar.pressed.connect(func(): _painel.hide())
	caixa.add_child(fechar)

func _atualizar_texto() -> void:
	if _texto == null:
		return
	_texto.text = "%s | %s\nColetando janela de ate 5 s..." % [_cena.get_file(), _situacao]
	if not ultimo.is_empty():
		var ram_atual := float(ultimo.get("ram_mb", Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0))
		var ram_pico := maxf(_ram_pico_mb, float(ultimo.get("ram_max_mb", ram_atual)))
		var orfaos := int(ultimo.get("obj_orfaos", Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)))
		_texto.text += "\nFPS %.1f | min %.1f | 1%% %.1f | %.2f ms\nRAM %.1f MiB | pico %.1f MiB | orfaos %d\nDraws %d | prim %d | obj %d | VRAM %.1f MiB\nParticulas %d (%d emissores) | luzes %d | sombras %d\nAudio %d/%d | escala %.2f" % [ultimo.fps_medio, ultimo.fps_minimo, ultimo.fps_1_low, ultimo.frame_medio_ms, ram_atual, ram_pico, orfaos, ultimo.draw_calls, ultimo.primitivas, ultimo.objetos, ultimo.video_mem_bytes / 1048576.0, ultimo.get("particulas_orcadas", 0), ultimo.get("emissores_ativos", 0), ultimo.get("luzes_ativas", 0), ultimo.get("luzes_com_sombra", 0), ultimo.get("audio_tocando", 0), ultimo.get("audio_players", 0), ultimo.escala_3d]
	else:
		var ram_atual := Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0
		var ram_max := Performance.get_monitor(Performance.MEMORY_STATIC_MAX) / 1048576.0
		var orfaos := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
		_texto.text += "\nRAM %.1f MiB | pico %.1f MiB | orfaos %d" % [ram_atual, maxf(_ram_pico_mb, ram_max), orfaos]

func _input(e: InputEvent) -> void:
	if e is InputEventScreenTouch:
		if e.pressed:
			if _dedos.is_empty():
				_primeiro_toque_us = Time.get_ticks_usec()
				_gesto_cancelado = false
			_dedos[e.index] = e.position
			if _dedos.size() == 3 and Time.get_ticks_usec() - _primeiro_toque_us < 250000:
				_gesto_us = Time.get_ticks_usec()
		else:
			_dedos.erase(e.index)
			_gesto_us = 0
	elif e is InputEventScreenDrag and _dedos.has(e.index) and e.position.distance_to(_dedos[e.index]) > 20:
		_gesto_cancelado = true

func _notification(n: int) -> void:
	if not habilitado:
		return
	if n == NOTIFICATION_APPLICATION_PAUSED or n == NOTIFICATION_WM_CLOSE_REQUEST:
		fechar_janela()
		descarregar_disco()
		_suspenso = true
	elif n == NOTIFICATION_APPLICATION_RESUMED:
		_suspenso = false
		_ultimo_us = Time.get_ticks_usec()
		_inicio_us = 0
		_dedos.clear()
		_gesto_us = 0

func _exit_tree() -> void:
	if habilitado:
		fechar_janela()
		descarregar_disco()
