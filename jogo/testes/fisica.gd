## Medidas de direcao dos quatro carros num plano liso. Uso: godot --headless --path jogo --script res://testes/fisica.gd
extends SceneTree

class Pista extends Node3D:
	var piso := Vector2(1.15, 11.0)
	func terreno_em(_p: Vector3) -> Vector2:
		return piso
	func interagir(_c) -> void:
		pass

class Combate extends Node3D:
	var inimigos := []
	func eh_carro(_no: Object) -> bool:
		return false
	func alvo_para(_a, _b, _c, _d, _e = null) -> Node3D:
		return null

var carro: CharacterBody3D
var pista := Pista.new()
var falhas := 0
var dados_carros := {}

func _initialize() -> void:
	_rodar.call_deferred()

func ver(ok: bool, texto: String) -> void:
	print("ok    " if ok else "FALHA ", texto)
	if not ok:
		falhas += 1

func passos(n: int) -> void:
	for i in n:
		await physics_frame

func rapidez() -> float:
	return Vector2(carro.velocity.x, carro.velocity.z).length()

func por(vel := 0.0) -> void:
	for a in ["acelerar", "frear", "esquerda", "direita", "derrapar"]:
		Input.action_release(a)
	carro.global_transform = Transform3D(Basis(), Vector3(0, 0.05, 0))
	carro.velocity = Vector3(0, 0, -vel)
	carro.velocidade = vel
	carro._zerar_fisica()
	await passos(2)

func _rodar() -> void:
	for a in ["acelerar", "frear", "esquerda", "direita", "derrapar", "reiniciar", "trocar", "atirar", "nitro", "lugar"]:
		if not InputMap.has_action(a):
			InputMap.add_action(a)
	var chao := StaticBody3D.new()
	var col := CollisionShape3D.new()
	var caixa := BoxShape3D.new()
	caixa.size = Vector3(20000, 2, 20000)
	col.shape = caixa
	col.position.y = -1
	chao.add_child(col)
	root.add_child(chao)
	root.add_child(pista)
	var combate := Combate.new()
	root.add_child(combate)
	carro = load("res://scripts/carro.gd").new()
	carro.arena = pista
	carro.combate = combate
	root.add_child(carro)
	await passos(5)
	for vez in 4:
		await _medir()
		carro.trocar_modelo()
		await passos(3)
	_comparar()
	print("falhas: ", falhas)
	quit(1 if falhas else 0)

func _medir() -> void:
	var nome: String = carro.MODELOS[carro.modelo].nome
	pista.piso = Vector2(1.15, 11.0)
	await por()
	Input.action_press("acelerar")
	var t80 := 0.0
	for i in 900:
		await physics_frame
		if t80 == 0.0 and rapidez() * 3.6 >= 70.0:
			t80 = i / 60.0
	var topo := rapidez()
	var reto := absf(carro.global_position.x)
	# frenagem a partir de 25 m/s (ou do topo, se menor)
	var v0 := minf(topo, 25.0)
	await por(v0)
	var de := carro.global_position
	Input.action_press("frear")
	var n := 0
	while rapidez() > 0.7 and n < 600:
		await physics_frame
		n += 1
	var frenagem := de.distance_to(carro.global_position)
	for i in 90:
		await physics_frame
	var re: float = carro.velocidade
	# curva cheia a 20 m/s segurando o acelerador
	await por(20.0)
	Input.action_press("acelerar")
	Input.action_press("direita")
	await passos(90)
	var a := carro.velocity
	await passos(30)
	var giro := rad_to_deg(Vector2(a.x, a.z).angle_to(Vector2(carro.velocity.x, carro.velocity.z))) / 0.5
	var lateral := deg_to_rad(absf(giro)) * rapidez()
	var deriva := rad_to_deg((-carro.global_transform.basis.z).angle_to(carro.velocity))
	var lado := giro
	# freio de mao no meio da curva e depois solta: tem de voltar ao controle
	await por(22.0)
	Input.action_press("acelerar")
	Input.action_press("direita")
	Input.action_press("derrapar")
	var maior := 0.0
	for i in 45:
		await physics_frame
		maior = maxf(maior, rad_to_deg((-carro.global_transform.basis.z).angle_to(carro.velocity)))
	Input.action_release("derrapar")
	Input.action_release("direita")
	await passos(90)
	var sobra := rad_to_deg((-carro.global_transform.basis.z).angle_to(carro.velocity))
	# parado
	await por()
	await passos(60)
	var parado := rapidez()
	# gelo
	pista.piso = Vector2(1.0, 3.0)
	await por(v0)
	de = carro.global_position
	Input.action_press("frear")
	n = 0
	while carro.velocidade > 0.7 and n < 900:
		await physics_frame
		n += 1
	var gelo := de.distance_to(carro.global_position)
	Input.action_release("frear")
	# chao irregular (dunas), curva fechada e obstaculo
	var d := {"topo": topo, "gelo": gelo}
	pista.piso = Vector2(1.0, 11.0)
	await por(12.0)
	Input.action_press("direita")
	var antes_v := carro.velocity
	Input.action_press("acelerar")
	await passos(40)
	antes_v = carro.velocity
	await passos(30)
	var g := absf(Vector2(antes_v.x, antes_v.z).angle_to(Vector2(carro.velocity.x, carro.velocity.z))) / 0.5
	d["raio"] = rapidez() / maxf(g, 0.001)
	d["graus"] = rad_to_deg(g)
	pista.piso = Vector2(0.88, 6.0)
	await por()
	Input.action_press("acelerar")
	await passos(900)
	d["dunas"] = rapidez()
	pista.piso = Vector2(0.55, 3.5)
	await por()
	Input.action_press("acelerar")
	await passos(900)
	d["lama"] = rapidez()
	await por(20.0)
	carro.tropecar()
	d["obstaculo"] = 1.0 - rapidez() / 20.0
	await passos(2)
	d["arranque"] = t80
	dados_carros[nome] = d
	print("%s: dunas %.0f km/h, lama %.0f km/h, curva a 43 km/h: raio %.1f m, obstaculo tira %.0f%%" % [
		nome, d.dunas * 3.6, d.lama * 3.6, d.raio, d.obstaculo * 100.0])
	print("%s: 0-70 %.1f s, topo %.0f km/h, freio %.0f->0 em %.1f m (gelo %.1f m), curva %.0f graus/s %.1f m/s2 deriva %.0f, freio de mao %.0f graus e sobra %.0f, re %.1f" % [
		nome, t80, topo * 3.6, v0 * 3.6, frenagem, gelo, lado, lateral, deriva, maior, sobra, re])
	if nome == "Mini Tanque":
		ver(frenagem < 16.0, "tanque para de 90 km/h em menos de 16 m (%.1f m)" % frenagem)
		pista.piso = Vector2(1.0, 0.0)
		await por(32.0)
		var de_alto := carro.global_position
		var travou := 0.0
		Input.action_press("frear")
		var k := 0
		while carro.velocidade > 0.7 and k < 900:
			await physics_frame
			travou = maxf(travou, carro._desliza.max())
			k += 1
		Input.action_release("frear")
		var longe := de_alto.distance_to(carro.global_position)
		ver(travou > 0.8 and longe > frenagem * 1.8, "a 115 km/h as esteiras travam e o tanque escorrega (%.1f m)" % longe)
	ver(t80 > 2.0 and t80 < 7.0, nome + " arranca entre 2 e 7 s")
	ver(reto < 0.5, nome + " anda reto sem volante")
	var patina := nome == "Interceptador" or nome == "Razor" # so esses sofrem no gelo
	ver(frenagem < 45.0 and (gelo > frenagem * 1.5 if patina else gelo < frenagem * 1.3), nome + " freia, e no gelo so demora mais quem derrapa")
	ver(re < -2.0, nome + " engata a re")
	ver(lado > 10.0, nome + " vira para a direita")
	ver(sobra < 8.0, nome + " recupera depois do freio de mao")
	ver(parado < 0.05, nome + " fica parado")

## Cada carro tem de ser o melhor no que promete.
func _comparar() -> void:
	var b: Dictionary = dados_carros["Buggy"]
	var t: Dictionary = dados_carros["Mini Tanque"]
	var s: Dictionary = dados_carros["Interceptador"]
	var r: Dictionary = dados_carros["Razor"]
	ver(t.obstaculo < minf(b.obstaculo, minf(s.obstaculo, r.obstaculo)) * 0.5, "tanque e o que menos perde em obstaculo")
	ver(b.dunas > maxf(t.dunas, maxf(s.dunas, r.dunas)), "buggy e o mais rapido nas dunas")
	ver(b.lama > maxf(t.lama, maxf(s.lama, r.lama)), "buggy e o mais rapido na lama")
	# ordem pedida pelo dono, com diferencas pequenas
	ver(r.raio < b.raio and b.raio < s.raio and s.raio < t.raio, "curva: razor, buggy, seda, tanque")
	ver(r.topo > s.topo and s.topo > b.topo and b.topo > t.topo, "velocidade: razor, seda, buggy, tanque")
	ver(r.arranque < s.arranque and s.arranque < t.arranque and t.arranque < b.arranque, "aceleracao: razor, seda, tanque, buggy")
	ver(r.topo < t.topo * 1.2 and b.arranque < r.arranque * 1.4 and t.raio < r.raio * 1.35, "nenhum carro fica muito atras")
