extends SceneTree

const D := preload("res://scripts/desempenho.gd")
var falhas := 0

func ver(ok: bool, texto: String) -> void:
	print("ok " if ok else "FALHA ", texto)
	falhas += int(not ok)

func _initialize() -> void:
	_rodar.call_deferred()

func _rodar() -> void:
	var amostras := PackedFloat64Array()
	amostras.resize(100)
	amostras.fill(10.0)
	amostras[99] = 100.0
	var s := D.estatisticas(amostras)
	ver(is_equal_approx(s.fps_medio, 100000.0 / 1090.0), "FPS medio ponderado pelo tempo real")
	ver(s.fps_minimo == 10.0 and s.fps_1_low == 10.0, "pior frame e cauda 1% incluem engasgo")
	ver(D.estatisticas(PackedFloat64Array()).is_empty(), "janela vazia sem divisao por zero")
	var d: Node = root.get_node("Desempenho")
	ver(d.habilitado, "telemetria habilitada com --metricas em release/debug")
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
	for i in 6:
		await process_frame
	var janela: Dictionary = d.fechar_janela()
	ver(janela.frames > 0 and janela.fps_medio > 0, "amostra frames reais")
	ver(FileAccess.file_exists(D.RELATORIO) and FileAccess.file_exists(D.ARQUIVO), "relatorios TXT/JSONL acessiveis")
	d.manual = "poderes"
	ver(d.situacao_atual() == "poderes", "marcador manual independente da cena")
	var antes: bool = d._painel.visible
	# O relogio real precisa ter ao menos 0.95 s antes de simular o inicio no passado.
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
	print("FIM falhas=", falhas)
	quit(falhas)
