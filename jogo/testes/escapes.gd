## Abertura dos escapes. godot --headless --path jogo --script res://testes/escapes.gd
extends SceneTree

const Perfil := preload("res://scripts/perfil.gd")
const Escapes := preload("res://scripts/escapes.gd")

var falhas := 0

func _initialize() -> void:
	Perfil.arquivo = "user://perfil_teste_escapes.cfg"
	DirAccess.remove_absolute(Perfil.arquivo)
	_rodar.call_deferred()

func ver(ok: bool, texto: String) -> void:
	print("ok    " if ok else "FALHA ", texto)
	if not ok:
		falhas += 1

func esperar(n := 4) -> void:
	for i in n:
		await process_frame

func _aberturas(no: Node) -> Array:
	return no.find_children("AberturaEscape_*", "Node3D", true, false)

func _rodar() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await esperar(20)
	var carro: CharacterBody3D = main.carro
	ver(carro.modelo == 0 and _aberturas(carro._visual).size() == 2, "partida: Buggy tem 2 aberturas de escape")
	var d: Node3D = carro._visual.find_child("AberturaEscape_D", true, false)
	var e: Node3D = carro._visual.find_child("AberturaEscape_E", true, false)
	ver(d != null and e != null and absf(d.position.x + e.position.x) < 0.001 and d.position.x > 0.0, "uma de cada lado, espelhadas")
	ver(d.get_child_count() == 2, "cada abertura tem aro e miolo escuro")
	carro.trocar_modelo()
	await esperar(5)
	ver(_aberturas(carro._visual).is_empty(), "outros carros nao ganham abertura")
	for k in carro.MODELOS.size() - 1:
		carro.trocar_modelo()
	await esperar(5)
	ver(carro.modelo == 0 and _aberturas(carro._visual).size() == 2, "voltando ao Buggy as aberturas continuam (sem duplicar)")
	# a abertura nao duplica se chamada de novo
	Escapes.abrir(carro._visual.get_child(0), "carro")
	ver(_aberturas(carro._visual).size() == 2, "chamar de novo nao duplica")
	DirAccess.remove_absolute(Perfil.arquivo)
	print("FIM falhas=%d" % falhas)
	quit(1 if falhas > 0 else 0)
