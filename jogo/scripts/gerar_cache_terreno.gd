## Gera o cache binario de malhas e colisores do terreno do Deserto (res://cache/deserto_terreno.res).
extends SceneTree

const Arena := preload("res://scripts/arena.gd")

func _initialize() -> void:
	var t0 := Time.get_ticks_msec()
	DirAccess.make_dir_recursive_absolute("res://cache")
	var blocos := Arena.gerar_blocos_terreno()
	var res := Resource.new()
	res.set_meta("blocos", blocos)
	var err := ResourceSaver.save(res, Arena.CACHE_TERRENO, ResourceSaver.FLAG_COMPRESS)
	print("Cache terreno gerado: err=%d blocos=%d tempo=%dms" % [err, blocos.size(), Time.get_ticks_msec() - t0])
	quit(0 if err == OK else 1)
