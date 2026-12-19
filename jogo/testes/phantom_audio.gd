## A/B digital do motor/solo em 3 condicoes iguais. Headless + Dummy: nenhum som no desktop.
## Sem --fixed-fps: grava tempo real do thread de audio. -- --perfil-mobile --saida=<absoluto>
extends SceneTree

var pasta := "user://phantom_audio"
var captura := AudioEffectCapture.new()
var resultado := {"tipo": "captura digital Godot, nao microfone/iPhone", "amostras": []}
var motor: Node
var jogo: Node

func _initialize() -> void:
	Engine.max_fps = 60
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--saida="):
			pasta = a.get_slice("=", 1)
	DirAccess.make_dir_recursive_absolute(pasta)
	_rodar.call_deferred()

func _rodar() -> void:
	jogo = load("res://main.tscn").instantiate()
	root.add_child(jogo)
	current_scene = jogo
	jogo.combate.remover_alvos()
	for i in 30:
		await physics_frame
	jogo.carro.set_physics_process(false)
	jogo.set_process(false)
	jogo.carro.modelo = 2
	jogo.carro.global_position = Vector3(90, 1.0, 150)
	jogo.camera.global_position = jogo.carro.global_position + Vector3(0, 2, 8)
	jogo.camera.look_at(jogo.carro.global_position + Vector3.UP)
	for n in jogo.carro.get_children():
		if n.get_script() == preload("res://scripts/motor.gd"):
			motor = n
	motor.set_physics_process(false)
	motor._trocar("metralha")
	captura.buffer_length = 0.5
	AudioServer.add_bus_effect(0, captura)
	for nome in ["motor", "areia", "seta"]:
		await gravar(nome)
	resultado.mobile = preload("res://scripts/mobile.gd").ativo()
	resultado.mix_rate = AudioServer.get_mix_rate()
	resultado.solo = str(preload("res://scripts/superficies.gd").terreno(jogo.carro.global_position, Vector3.UP))
	var f := FileAccess.open(pasta.path_join("audio_ab.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify(resultado, "\t"))
	print("AUDIO_AB ", JSON.stringify(resultado))
	current_scene = null
	jogo.queue_free()
	await process_frame
	quit(0 if resultado.amostras.all(func(d): return d.frames > 0 and d.rms_dbfs > -100) else 1)

func atualizar(nome: String) -> void:
	jogo.carro.rpm = 3500.0
	jogo.carro.carga_motor = 0.8
	jogo.carro.freio_motor = 0.0
	jogo.carro.velocity = Vector3(0, 0, -28)
	jogo.carro.patinando = 0.9 if nome != "motor" else 0.0
	jogo.carro.derrapando = 0.8 if nome != "motor" else 0.0
	jogo.carro.turbo = 2.0 if nome == "seta" else 0.0
	motor._physics_process(1.0 / 60.0)
	if nome == "motor":
		motor._pneu_terra.stop()
		motor._pneu_asfalto.stop()

func gravar(nome: String) -> void:
	# Acomoda pitch, filtro e envelope sem misturar estado anterior.
	for i in 60:
		atualizar(nome)
		await process_frame
	captura.clear_buffer()
	var frames := PackedVector2Array()
	for i in 120:
		atualizar(nome)
		await process_frame
		var n := captura.get_frames_available()
		if n > 0:
			frames.append_array(captura.get_buffer(n))
	var soma := 0.0
	var pico := 0.0
	var pcm := PackedByteArray()
	pcm.resize(frames.size() * 4)
	for i in frames.size():
		var v := frames[i]
		soma += v.length_squared() * 0.5
		pico = maxf(pico, maxf(absf(v.x), absf(v.y)))
		pcm.encode_s16(i * 4, clampi(roundi(v.x * 32767), -32768, 32767))
		pcm.encode_s16(i * 4 + 2, clampi(roundi(v.y * 32767), -32768, 32767))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.stereo = true
	wav.mix_rate = int(AudioServer.get_mix_rate())
	wav.data = pcm
	wav.save_to_wav(pasta.path_join(nome + ".wav"))
	resultado.amostras.append({"situacao": nome, "frames": frames.size(), "rms_dbfs": linear_to_db(maxf(sqrt(soma / maxi(frames.size(), 1)), 0.000001)), "pico_dbfs": linear_to_db(maxf(pico, 0.000001)), "solo_nivel": motor._nivel_terra, "no_chao": jogo.carro.is_on_floor(), "pitch": motor._forte.pitch_scale, "motor_bus": motor._forte.bus, "solo_bus": motor._pneu_terra.bus})
