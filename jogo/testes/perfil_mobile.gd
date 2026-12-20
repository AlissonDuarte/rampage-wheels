## Uma sequencia curta de quatro situacoes, nao uma bateria de partidas.
## --rendering-method mobile --fixed-fps 60 --resolution 1560x720 -- --perfil-mobile --saida=...
extends SceneTree

const Perfil := preload("res://scripts/perfil.gd")
const Tela := preload("res://scripts/tela.gd")
const D := preload("res://scripts/desempenho.gd")
var jogo: Node
var relatorio := {"amostras": []}
var pasta := ""

func argumento(nome: String, padrao: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with(nome + "="):
			return a.get_slice("=", 1)
	return padrao

func _initialize() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	Perfil.arquivo = "user://perfil_benchmark.cfg"
	Perfil.do_menu = true
	Perfil.escolhido = clampi(int(argumento("--modelo", "0")), 0, 3)
	var skin := argumento("--skin", "padrao")
	if skin != "padrao":
		var dados: Dictionary = preload("res://scripts/carro.gd").MODELOS[Perfil.escolhido]
		var arq := str(dados.cena.resource_path.get_file().get_basename())
		Perfil.skins[arq] = skin
	relatorio.skin = skin
	Tela.forcar_toque = true
	seed(20261219)
	pasta = argumento("--saida", "user://perfil_mobile")
	DirAccess.make_dir_recursive_absolute(pasta)
	_rodar.call_deferred()

func quadros(n: int) -> void:
	for i in n:
		await process_frame

func _rodar() -> void:
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	# Mobile properties sao overrides de export; --rendering-method sozinho nao os aplica no PC.
	root.msaa_3d = Viewport.MSAA_2X
	RenderingServer.directional_shadow_atlas_set_size(int(argumento("--sombra", str(ProjectSettings.get_setting("rendering/lights_and_shadows/directional_shadow/size.mobile", 2048)))), true)
	RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_LOW)
	root.scaling_3d_scale = float(argumento("--escala", str(root.scaling_3d_scale)))
	jogo = load("res://main.tscn").instantiate()
	root.add_child(jogo)
	current_scene = jogo
	relatorio.modelo_visual = jogo.carro._visual.get_child(0).scene_file_path
	await quadros(120)
	var bots: Node = jogo.get_node("Bots")
	bots.mudar("treino")
	jogo.combate.remover_alvos()
	jogo.mira.sentar(false)
	await quadros(120)
	await medir("parado")
	# Areia aberta; repete um trecho curto para nao sair da regiao de teste.
	jogo.carro.global_position = Vector3(90, jogo.arena.altura(90, 150) + 2, 150)
	jogo.carro.rotation.y = 0.0
	Input.action_press("acelerar")
	await quadros(60)
	await medir("dirigindo_areia")
	Input.action_release("acelerar")
	jogo.carro.global_transform = jogo.arena.pontos_de_partida()[0]
	jogo.carro.velocity = Vector3.ZERO
	jogo.carro.velocidade = 0.0
	bots.quantos = 4
	bots.mudar("medio")
	# Combate local: quatro bots distintos ao alcance da camera/armas (inclui lanca-chamas).
	for i in jogo.combate.inimigos.size():
		var c: Node3D = jogo.combate.inimigos[i]
		c.global_position = jogo.carro.global_position + Vector3((i - 1.5) * 8, 2, -15 - i * 4)
	Input.action_press("atirar")
	await quadros(120)
	await medir("combate_5_carros")
	jogo.carro.poder.limpar()
	jogo.carro.poder.guardar("cortina_fumaca")
	jogo.carro.usar_poder()
	await medir("poderes")
	Input.action_release("atirar")
	relatorio.merge({"gpu": RenderingServer.get_video_adapter_name(), "renderer": RenderingServer.get_current_rendering_method(),
		"resolucao": str(root.size), "carro": jogo.carro.MODELOS[jogo.carro.modelo].nome, "delta_fixo_hz": 60, "nota": "PC simulado; FPS calculado por relogio real, --fixed-fps 60 so fixa delta. Sem vsync nem cap. 1 partida curta. GPU/CPU render sao medias de consultas assincronas, podem retornar zero sem suporte."})
	var f := FileAccess.open(pasta.path_join("perfil.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify(relatorio, "\t"))
	print("PERFIL ", pasta, " ", JSON.stringify(relatorio))
	quit()

func medir(situacao: String) -> void:
	var d: Node = root.get_node("Desempenho")
	d.manual = situacao
	d._amostras.clear()
	var tempos := PackedFloat64Array()
	var gpu_ms := 0.0
	var render_cpu_ms := 0.0
	var anterior := Time.get_ticks_usec()
	for i in 360:
		await process_frame
		var agora := Time.get_ticks_usec()
		tempos.append((agora - anterior) / 1000.0)
		gpu_ms += RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid())
		render_cpu_ms += RenderingServer.viewport_get_measured_render_time_cpu(root.get_viewport_rid())
		anterior = agora
	var m := D.estatisticas(tempos)
	m.merge({"situacao": situacao, "draw_calls": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		"primitivas": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
		"objetos": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME),
		"video_mem_bytes": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED),
		"cpu_process_ms": Performance.get_monitor(Performance.TIME_PROCESS) * 1000,
		"cpu_physics_ms": Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000, "escala": root.scaling_3d_scale,
		"gpu_render_ms": gpu_ms / tempos.size(), "cpu_render_ms": render_cpu_ms / tempos.size()})
	m.merge(d.contar())
	relatorio.amostras.append(m)
	print(situacao, " ", JSON.stringify(m))
	if "--foto" in OS.get_cmdline_user_args() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(pasta.path_join(situacao + ".png"))
