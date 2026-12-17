## Registro de diagnostico (principalmente para o celular). Grava em user://logs/diagnostico.txt:
## aparelho, estado do audio e o que tocou. No iPhone: app Arquivos > No meu iPhone > Rampage Wheels > logs.
extends Node

const ARQ := "user://logs/diagnostico.txt"
const MAX := 200000 # bytes; passou disso, recomeca
var _f: FileAccess
var _t := 0.0
var _passos := [3.0, 10.0, 30.0, 60.0]

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	DirAccess.make_dir_recursive_absolute("user://logs")
	var tam := FileAccess.get_file_as_bytes(ARQ).size() if FileAccess.file_exists(ARQ) else 0
	_f = FileAccess.open(ARQ, FileAccess.READ_WRITE if tam > 0 and tam < MAX else FileAccess.WRITE)
	_f.seek_end()
	var v := Engine.get_version_info()
	anotar("==== nova sessao | jogo %s | Godot %s | %s %s | modelo %s | build %s" % [
		ProjectSettings.get_setting("application/config/version", "?"), v.string, OS.get_name(), OS.get_version(),
		OS.get_model_name(), "debug" if OS.is_debug_build() else "release"])
	anotar("tela %s | janela %s | renderizador %s | toque=%s" % [DisplayServer.screen_get_size(), DisplayServer.window_get_size(),
		RenderingServer.get_video_adapter_name(), DisplayServer.is_touchscreen_available()])
	audio("inicio")
	get_tree().node_added.connect(func(n: Node): if n is AudioStreamPlayer3D and _novos < 3: _novos += 1; anotar("primeiro player de audio: " + str(n.get_path())))

var _novos := 0

func anotar(texto: String) -> void:
	if _f == null:
		return
	_f.store_line("[%8.2f] %s" % [Time.get_ticks_msec() / 1000.0, texto])
	_f.flush()

## Estado do audio: se algum barramento esta mudo, volume, saida e quantos sons tocando.
func audio(motivo: String) -> void:
	var barras := []
	for i in AudioServer.get_bus_count():
		barras.append("%s(vol=%.1fdB mudo=%s)" % [AudioServer.get_bus_name(i), AudioServer.get_bus_volume_db(i), AudioServer.is_bus_mute(i)])
	var tocando := 0
	var total := 0
	for n in get_tree().root.find_children("*", "AudioStreamPlayer3D", true, false):
		total += 1
		if n.playing:
			tocando += 1
	anotar("audio[%s]: saida=%s taxa=%d latencia=%.0fms barramentos=%s players=%d tocando=%d" % [motivo, AudioServer.output_device,
		AudioServer.get_mix_rate(), AudioServer.get_output_latency() * 1000.0, ", ".join(barras), total, tocando])

func _process(delta: float) -> void:
	_t += delta
	if not _passos.is_empty() and _t >= _passos[0]:
		audio("%ds" % int(_passos.pop_front()))
	elif _passos.is_empty() and fmod(_t, 60.0) < delta:
		audio("rotina")

func _notification(quando: int) -> void:
	match quando:
		NOTIFICATION_APPLICATION_PAUSED: anotar("app foi para segundo plano")
		NOTIFICATION_APPLICATION_RESUMED:
			anotar("app voltou")
			audio("voltou")
		NOTIFICATION_WM_CLOSE_REQUEST: anotar("fechando")
		NOTIFICATION_CRASH: anotar("CRASH")
