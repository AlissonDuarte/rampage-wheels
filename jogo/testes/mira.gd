## Mira e dispersao. godot --headless --path jogo --script res://testes/mira.gd
extends SceneTree

var falhas := 0

func _initialize() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	root.add_child(main)
	_rodar.call_deferred(main)

func ver(ok: bool, texto: String) -> void:
	print("ok    " if ok else "FALHA ", texto)
	if not ok:
		falhas += 1

func passos(n: int) -> void:
	for i in n:
		await physics_frame

func _rodar(main: Node3D) -> void:
	await passos(3)
	var carro: CharacterBody3D = main.carro
	var mira: Node = main.mira
	for a in main.combate.inimigos:
		a._espera = 1e9
	mira.sentar(true)
	var solta := {}
	var travada := {}
	var andando := {}
	for vez in carro.MODELOS.size():
		var nome: String = carro.MODELOS[carro.modelo].nome
		carro.velocity = Vector3.ZERO
		await passos(60)
		solta[nome] = mira.dispersao()
		Input.action_press("mirar")
		await passos(5)
		travada[nome] = mira.dispersao()
		for i in 30:
			await process_frame
		ver(main.camera.fov < 46.0, "%s: zoom com a mira travada (fov %.0f)" % [nome, main.camera.fov])
		Input.action_release("mirar")
		carro.velocity = Vector3(25, 0, 0)
		andando[nome] = mira.dispersao()
		carro.velocity = Vector3.ZERO
		carro.trocar_modelo()
		await passos(2)
	print("solta ", solta, "\ntravada ", travada, "\nandando ", andando)
	for nome in solta:
		ver(travada[nome] > 0.0 and travada[nome] < solta[nome], "%s: travar aperta sem zerar" % nome)
	for nome in ["Buggy", "Mini Tanque"]:
		ver(solta.Interceptador < solta[nome] and travada.Interceptador < travada[nome], "sedan espalha menos que %s" % nome)
		ver(andando.Interceptador - solta.Interceptador < (andando[nome] - solta[nome]) * 0.5, "sedan sofre menos com o movimento que %s" % nome)
	# desvio real dos tiros fica dentro do cone
	var cone: float = mira.dispersao()
	var maior := 0.0
	for i in 200:
		mira._coice = 0.0
		mira._quadro_tiro = Engine.get_physics_frames()
		maior = maxf(maior, rad_to_deg(Vector3.FORWARD.angle_to(mira.espalhar(Vector3.FORWARD))))
	ver(maior > cone * 0.7 and maior <= cone + 0.01, "200 tiros: desvio maximo %.2f de %.2f graus" % [maior, cone])
	print("FIM falhas=%d" % falhas)
	quit(1 if falhas else 0)
