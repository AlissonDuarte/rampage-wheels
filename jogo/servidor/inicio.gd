## Cena principal do build exportado de servidor dedicado (o template de release nao aceita cena na linha de comando).
##   ./servidor.x86_64 --headless -- --cena=partida --config=partida.json
##   ./servidor.x86_64 --headless -- --cena=anfitriao --vagas=2
## No editor continua valendo passar a cena direto (res://servidor/partida.tscn).
extends Node

const CENAS := {"partida": "res://servidor/partida.tscn", "anfitriao": "res://servidor/anfitriao.tscn"}

func _ready() -> void:
	var cena := "partida"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--cena="):
			cena = a.get_slice("=", 1)
	if not CENAS.has(cena):
		printerr("SERVIDOR_ERRO cena desconhecida: ", cena)
		get_tree().quit(2)
		return
	get_tree().change_scene_to_file.call_deferred(CENAS[cena])
