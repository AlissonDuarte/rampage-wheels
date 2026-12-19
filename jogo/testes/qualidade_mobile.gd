extends SceneTree

const Q := preload("res://scripts/qualidade_mobile.gd")
var falhas := 0

func ver(ok: bool, texto: String) -> void:
	print("ok " if ok else "FALHA ", texto)
	falhas += int(not ok)

func _initialize() -> void:
	_rodar.call_deferred()

func _rodar() -> void:
	var q := Q.new()
	ver(q.avaliar(22.0, 0.85) == 0.85, "um pico nao reduz resolucao")
	ver(is_equal_approx(q.avaliar(22.0, 0.85), 0.8), "duas janelas lentas reduzem um passo")
	for i in 8:
		q.avaliar(25.0, 0.75)
	ver(q.avaliar(25.0, 0.75) >= 0.75, "piso protege legibilidade")
	for i in 5:
		ver(q.avaliar(16.6, 0.75) == 0.75, "espera seis janelas folgadas para subir")
	ver(is_equal_approx(q.avaliar(16.6, 0.75), 0.8), "recupera resolucao com folga sustentada")
	for i in 6:
		q.avaliar(16.0, 0.85)
	ver(q.avaliar(16.0, 0.85) <= 0.85, "teto limita custo mobile")
	q.free()
	var real: Node = root.get_node_or_null("QualidadeMobile")
	if preload("res://scripts/mobile.gd").ativo():
		var camera := Camera3D.new()
		root.add_child(camera)
		camera.current = true
		var p := GPUParticles3D.new()
		p.add_to_group("particulas_decorativas")
		p.position = Vector3(300, 0, 0)
		root.add_child(p)
		real._censo = 0.0
		real._physics_process(0.25)
		ver(not p.emitting, "decoracao distante para de simular")
		p.position = Vector3(10, 0, 0)
		real._censo = 0.0
		real._physics_process(0.25)
		ver(p.emitting, "decoracao proxima retoma emissao")
		p.hide()
		real._censo = 0.0
		real._physics_process(0.25)
		ver(not p.emitting, "esfera escondida nao emite")
		p.free()
		camera.free()
	print("FIM falhas=", falhas)
	quit(falhas)
