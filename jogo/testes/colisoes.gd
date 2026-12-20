## Batidas: parede, raspada e outro carro. Uso: godot --headless --path jogo --script res://testes/colisoes.gd
extends SceneTree

var main: Node3D
var c: CharacterBody3D
var falhas := 0

func _initialize() -> void:
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	_rodar.call_deferred()

func ver(ok: bool, texto: String) -> void:
	print("ok    " if ok else "FALHA ", texto)
	if not ok:
		falhas += 1

func por(t: Transform3D, v: float) -> void:
	c._renascer()
	c.global_transform = t
	c.velocity = -t.basis.z * v
	c.velocidade = v
	c._zerar_fisica()

func andar(n: int) -> void:
	Input.action_press("acelerar")
	for i in n:
		await physics_frame
	Input.action_release("acelerar")

func _rodar() -> void:
	for i in 10:
		await physics_frame
	c = main.carro
	main.mira.sentar(false)
	main.combate.remover_alvos()
	while c.MODELOS[c.modelo].nome != "Interceptador":
		c.trocar_modelo()
	var parede := StaticBody3D.new()
	var col := CollisionShape3D.new()
	var caixa := BoxShape3D.new()
	caixa.size = Vector3(60, 6, 1)
	col.shape = caixa
	parede.add_child(col)
	main.add_child(parede)
	var base: Transform3D = main.arena.pontos_de_partida()[0]
	var frente := -base.basis.z
	var vida: float = c.MODELOS[c.modelo].vida
	for d in [[0.0, 10.0, "devagar", false], [0.0, 32.0, "em alta", true]]:
		parede.global_transform = Transform3D(base.basis, base.origin + frente * 12.0 + Vector3.UP * 2)
		por(base, d[1])
		await andar(50)
		var perdeu: float = vida - c.vida
		ver((perdeu > 0.0) == d[3], "parede %s: perdeu %.0f de vida" % [d[2], perdeu])
		ver((c.global_position - base.origin).dot(frente) < 12.0, "nao atravessa a parede")
	# raspada: quase paralelo a parede
	var lado := base.basis.x
	parede.global_transform = Transform3D(Basis(Vector3.UP, atan2(-frente.x, -frente.z) + PI * 0.5), base.origin + lado * 2.6 + frente * 20.0 + Vector3.UP * 2)
	por(Transform3D(base.basis.rotated(Vector3.UP, -0.09), base.origin), 22.0)
	await andar(60)
	ver(c.vida == vida and c.velocidade > 10.0, "raspar nao tira vida nem para o carro (%.0f km/h)" % (c.velocidade * 3.6))
	parede.queue_free()
	for i in 3:
		await physics_frame
	# outro carro parado
	main.combate.criar_alvos()
	for i in 5:
		await physics_frame
	var alvo: Node3D = main.combate.inimigos[1]
	alvo._espera = 1e9
	var y_asfalto: float = main.arena.altura(0.0, 165.0)
	alvo.global_transform = Transform3D(Basis.IDENTITY, Vector3(0.0, y_asfalto + 0.05, 165.0))
	var rumo := Vector3(-1.0, 0.0, 0.0)
	por(Transform3D(Basis.looking_at(rumo), Vector3(12.0, y_asfalto + 0.15, 165.0)), 22.0)
	var antes: float = alvo.vida
	await andar(60)
	ver(alvo.vida < antes and c.vida < vida, "bater no outro carro machuca os dois (%.0f e %.0f)" % [antes - alvo.vida, vida - c.vida])
	print("FIM falhas=", falhas)
	quit(1 if falhas else 0)
