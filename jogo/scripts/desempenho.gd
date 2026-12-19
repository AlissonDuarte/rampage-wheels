## Telemetria de render em release. Tempos reais, mesmo com --fixed-fps.
## Arquivos > Rampage Wheels > logs/desempenho.txt e desempenho.jsonl.
extends Node

const Mobile := preload("res://scripts/mobile.gd")
const PASTA := "user://logs"
const ARQUIVO := PASTA + "/desempenho.jsonl"
const RELATORIO := PASTA + "/desempenho.txt"
const MAX_AMOSTRAS := 8192
const SITUACOES := ["auto", "parado", "dirigindo_areia", "combate_5_carros", "poderes"]
var habilitado := false
var manual := "auto"
var ultimo := {}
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
var _painel: PanelContainer
var _texto: Label
var _dedos := {}
var _gesto_us := 0
var _gesto_cancelado := false
var _primeiro_toque_us := 0
var _suspenso := false
var _meta := {}

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	habilitado = Mobile.ativo() or "--metricas" in OS.get_cmdline_user_args()
	if not habilitado:
		set_process(false)
		set_process_input(false)
		return
	DirAccess.make_dir_recursive_absolute(PASTA)
	if FileAccess.file_exists(ARQUIVO) and FileAccess.get_file_as_bytes(ARQUIVO).size() > 2000000:
		DirAccess.remove_absolute(ARQUIVO + ".anterior")
		DirAccess.rename_absolute(ARQUIVO, ARQUIVO + ".anterior")
	_arquivo = FileAccess.open(ARQUIVO, FileAccess.READ_WRITE if FileAccess.file_exists(ARQUIVO) else FileAccess.WRITE)
	if _arquivo:
		_arquivo.seek_end()
	_meta = {"tipo": "sessao", "data": Time.get_datetime_string_from_system(), "sistema": OS.get_name(),
		"modelo": OS.get_model_name(), "godot": Engine.get_version_info().string,
		"gpu": RenderingServer.get_video_adapter_name(), "renderer": RenderingServer.get_current_rendering_method(),
		"resolucao": str(get_viewport().get_visible_rect().size), "mobile_real": OS.has_feature("mobile"),
		"simulacao_pc": "--perfil-mobile" in OS.get_cmdline_user_args(), "fixed_fps": "--fixed-fps" in OS.get_cmdline_args(),
		"nota": "tempo de parede entre frames; contagens de nos habilitados, nao particulas individuais vivas nem luzes visiveis na GPU"}
	_gravar(_meta)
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
	if Vector2(carro.velocity.x, carro.velocity.z).length() > 2.0:
		return "dirigindo_" + str(preload("res://scripts/superficies.gd").terreno(carro.global_position, carro.get_floor_normal()))
	return "parado"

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
		_gravar({"tipo": "troca_cena", "destino": cena, "intervalo_ms": (agora - _ultimo_us) / 1000.0})
		# Carregamento sincrono nao deve contaminar o primeiro trecho "parado".
		_ultimo_us = agora
		_chave = "" # força classificacao imediata: registra a troca uma unica vez
	# Classificacao/censo uma vez por segundo, nunca busca a arvore a cada frame.
	if agora - _censo_us >= 1000000 or _chave == "":
		var sit := situacao_atual()
		if _chave != cena + ":" + sit:
			fechar_janela()
			_cena = cena
			_situacao = sit
			_chave = cena + ":" + sit
		_contagem = contar()
		_censo_us = agora
		_atualizar_texto()
	if _ultimo_us > 0 and agora > _ultimo_us and _amostras.size() < MAX_AMOSTRAS:
		_amostras.append((agora - _ultimo_us) / 1000.0)
	_ultimo_us = agora
	if _inicio_us == 0:
		_inicio_us = agora
	if agora - _inicio_us >= 5000000 or _amostras.size() >= MAX_AMOSTRAS:
		fechar_janela()
		_atualizar_texto()

func fechar_janela() -> Dictionary:
	if _amostras.is_empty():
		return {}
	ultimo = estatisticas(_amostras)
	ultimo.merge({"tipo": "janela", "cena": _cena, "situacao": _situacao, "manual": manual,
		"draw_calls": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		"primitivas": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
		"objetos": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME),
		"video_mem_bytes": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED),
		"cpu_process_ms": Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
		"cpu_physics_ms": Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
		"escala_3d": get_viewport().scaling_3d_scale})
	ultimo.merge(_contagem)
	_gravar(ultimo)
	_recentes.append(ultimo.duplicate())
	if _recentes.size() > 48:
		_recentes.pop_front()
	_amostras.clear()
	_inicio_us = 0
	_escrever_relatorio()
	return ultimo

func _gravar(d: Dictionary) -> void:
	if _arquivo:
		if _arquivo.get_position() > 2000000:
			_arquivo.close()
			if FileAccess.file_exists(ARQUIVO + ".anterior"):
				DirAccess.remove_absolute(ARQUIVO + ".anterior")
			DirAccess.rename_absolute(ARQUIVO, ARQUIVO + ".anterior")
			_arquivo = FileAccess.open(ARQUIVO, FileAccess.WRITE)
			if _arquivo == null:
				return
			_arquivo.store_line(JSON.stringify(_meta))
		_arquivo.store_line(JSON.stringify(d))
		_arquivo.flush()

func _escrever_relatorio() -> void:
	var f := FileAccess.open(RELATORIO, FileAccess.WRITE)
	if not f:
		return
	f.store_line("Rampage Wheels - desempenho (ultimas 48 janelas, ate 5 s cada)\n" + JSON.stringify(_meta))
	f.store_line("FPS e frame time reais; 1% low = inverso da media dos frames mais lentos. Draws/primitivas/memoria/CPU = ultimo frame da janela. Contagens = censo de nos habilitados a cada segundo, nao GPU. Valores indisponiveis podem ser zero. PC nao representa iPhone.")
	for d in _recentes:
		f.store_line("%s | %s | %.2fs | media %.1f minimo %.1f 1%% %.1f FPS | %.2fms P99 %.2fms | draws %d prim %d obj %d VRAM %.1fMiB | emissores %d particulas (orcamento) %d luzes %d com sombra %d audio %d/%d | CPU %.2f fisica %.2fms escala %.2f" % [d.cena, d.situacao, d.segundos, d.fps_medio, d.fps_minimo, d.fps_1_low, d.frame_medio_ms, d.frame_p99_ms, d.draw_calls, d.primitivas, d.objetos, d.video_mem_bytes / 1048576.0, d.get("emissores_ativos", 0), d.get("particulas_orcadas", 0), d.get("luzes_ativas", 0), d.get("luzes_com_sombra", 0), d.get("audio_tocando", 0), d.get("audio_players", 0), d.cpu_process_ms, d.cpu_physics_ms, d.escala_3d])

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
	salvar.pressed.connect(func(): fechar_janela(); _escrever_relatorio())
	caixa.add_child(salvar)
	var fechar := Button.new()
	fechar.text = "Fechar painel"
	fechar.pressed.connect(func(): _painel.hide())
	caixa.add_child(fechar)

func _atualizar_texto() -> void:
	if _texto == null:
		return
	_texto.text = "%s | %s\nColetando janela de ate 5 s..." % [_cena.get_file(), _situacao]
	if not ultimo.is_empty():
		_texto.text += "\nFPS %.1f | min %.1f | 1%% %.1f | %.2f ms\nDraws %d | prim %d | obj %d | VRAM %.1f MiB\nParticulas %d (%d emissores) | luzes %d | sombras %d\nAudio %d/%d | escala %.2f" % [ultimo.fps_medio, ultimo.fps_minimo, ultimo.fps_1_low, ultimo.frame_medio_ms, ultimo.draw_calls, ultimo.primitivas, ultimo.objetos, ultimo.video_mem_bytes / 1048576.0, ultimo.get("particulas_orcadas", 0), ultimo.get("emissores_ativos", 0), ultimo.get("luzes_ativas", 0), ultimo.get("luzes_com_sombra", 0), ultimo.get("audio_tocando", 0), ultimo.get("audio_players", 0), ultimo.escala_3d]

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
