## A arena do celular tem a mesma fisica que a do PC (e do servidor de partida)? Monta a arena, resume tudo que
## colide ou interage (corpos, formas, caixotes, setas, molas, rampas) e grava/compara a assinatura.
## godot --headless --path jogo --script res://testes/arena_fisica.gd                       (grava a do PC)
## godot --headless --path jogo --script res://testes/arena_fisica.gd -- --perfil-mobile    (compara com a do PC)
## Com --arena=neo_shangai, a mesma conta em Neo Shangai.
extends SceneTree

func _initialize() -> void:
	_rodar.call_deferred()

func _resumo(no: Node, linhas: PackedStringArray) -> void:
	for f in no.get_children():
		if f is CollisionObject3D:
			for s in f.get_children():
				if s is CollisionShape3D and s.shape:
					var forma: Shape3D = s.shape
					var tam := ""
					if forma is BoxShape3D: tam = str(forma.size.snapped(Vector3.ONE * 0.001))
					elif forma is CylinderShape3D: tam = "%.3f %.3f" % [forma.radius, forma.height]
					elif forma is ConvexPolygonShape3D: tam = "%d %s" % [forma.points.size(), str(forma.points[0].snapped(Vector3.ONE * 0.001)) if forma.points.size() > 0 else ""]
					elif forma is ConcavePolygonShape3D: tam = "%d" % forma.get_faces().size()
					linhas.append("%s %s %s" % [forma.get_class(), str(s.global_position.snapped(Vector3.ONE * 0.001)), tam])
		_resumo(f, linhas)

func _rodar() -> void:
	var neo := "--arena=neo_shangai" in OS.get_cmdline_user_args()
	var arena: Node3D = load("res://scripts/arenas.gd").criar("neo_shangai" if neo else "deserto")
	root.add_child(arena)
	await physics_frame
	var linhas := PackedStringArray()
	_resumo(arena, linhas)
	for q in arena._quebraveis:
		linhas.append("caixote %s" % str(q[1].snapped(Vector2.ONE * 0.001)))
	for t in arena._turbos:
		linhas.append("setas %s" % str(t[0].snapped(Vector2.ONE * 0.001)))
	for m in arena._molas:
		linhas.append("mola %s" % str(m.snapped(Vector2.ONE * 0.001)))
	for r in arena._pontas:
		linhas.append("rampa %s" % str(r[0].snapped(Vector2.ONE * 0.001)))
	linhas.sort()
	var texto := "\n".join(linhas)
	var movel := "--perfil-mobile" in OS.get_cmdline_user_args()
	var arq := "user://arena_fisica_neo.txt" if neo else "user://arena_fisica_pc.txt"
	print("%s: %d itens, assinatura %s" % ["celular" if movel else "PC", linhas.size(), texto.md5_text()])
	var falhas := 0
	if not movel:
		var f := FileAccess.open(arq, FileAccess.WRITE)
		f.store_string(texto)
	elif not FileAccess.file_exists(arq):
		print("FALHA rode antes sem --perfil-mobile")
		falhas = 1
	else:
		var pc := FileAccess.get_file_as_string(arq).split("\n")
		var so_pc := 0
		var so_movel := 0
		var conj := {}
		for l in pc:
			conj[l] = true
		for l in linhas:
			if not conj.has(l):
				so_movel += 1
		so_pc = pc.size() - (linhas.size() - so_movel)
		var ok := so_pc == 0 and so_movel == 0
		print("ok    " if ok else "FALHA ", "celular igual ao PC (so no PC: %d, so no celular: %d)" % [so_pc, so_movel])
		falhas = 0 if ok else 1
	print("FIM falhas=%d" % falhas)
	quit(falhas)
