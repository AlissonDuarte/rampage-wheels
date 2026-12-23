## Teste do quinto carro, o Tanuki: modelo, rodas, minas e granada da pancada.
## godot --headless --audio-driver Dummy --fixed-fps 60 --path jogo --script res://testes/tanuki.gd
extends SceneTree

const Armas := preload("res://scripts/armas_tanuki.gd")
var main: Node3D
var carro: CharacterBody3D
var combate: Node3D
var tk: Node3D
var falhas := 0

func _initialize() -> void:
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	_rodar.call_deferred()

func ver(ok: bool, texto: String) -> void:
	print("ok    " if ok else "FALHA ", texto)
	if not ok:
		falhas += 1

func passos(n: int) -> void:
	for i in n:
		await physics_frame

func por(no: Node3D, pos: Vector3, giro := 0.0) -> void:
	no.global_transform = Transform3D(Basis(Vector3.UP, giro), pos)
	if no is CharacterBody3D:
		no.velocity = Vector3.ZERO
		no.velocidade = 0.0

func _tris(no: Node) -> int:
	var t := 0
	for mi in no.find_children("*", "MeshInstance3D", true, false):
		var m: Mesh = (mi as MeshInstance3D).mesh
		if m == null or not (mi as MeshInstance3D).visible:
			continue
		for s in m.get_surface_count():
			var a := m.surface_get_arrays(s)
			t += (a[Mesh.ARRAY_INDEX].size() if a[Mesh.ARRAY_INDEX] else a[Mesh.ARRAY_VERTEX].size()) / 3
	return t

func _rodar() -> void:
	await passos(3)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	carro = main.carro
	combate = main.combate
	tk = combate.tanuki
	tk.semear(11)
	main.mira.sentar(false)
	for a in combate.inimigos:
		a._espera = 1e9 # alvos de treino nao atiram
	while carro.MODELOS[carro.modelo].nome != "Tanuki":
		carro.trocar_modelo()
	await passos(5)
	var dados: Dictionary = carro.MODELOS[carro.modelo]
	# ---------- modelo
	ver(carro.modelo == 4 and carro.MODELOS.size() == 5, "Tanuki e o 5o carro (modelo 4)")
	ver(carro.vida == 220.0 and dados.vel == 1.0 and dados.acel == 1.0 and dados.giro == 1.05, "vida 220, vel 1.0, acel 1.0, giro 1.05")
	ver(carro._rodas.size() == 4, "4 rodas separadas encontradas no modelo (%d)" % carro._rodas.size())
	var tris := _tris(carro._visual)
	ver(tris > 60000 and tris < 90000, "malha reduzida: %d triangulos (~80 mil)" % tris)
	var mina_tris := _tris(load("res://modelos/mina.glb").instantiate())
	ver(mina_tris > 100 and mina_tris < 800, "mina low poly: %d triangulos" % mina_tris)
	ver(carro._torre != null and carro._torre.is_inside_tree(), "lancador de serras (torre) existe")
	# rodas giram andando
	var base: Transform3D = main.arena.pontos_de_partida()[0]
	var frente := -base.basis.z
	var giro0 := base.basis.get_euler().y
	por(carro, base.origin + frente * 4.0 + Vector3.UP, giro0)
	await passos(20)
	var r0: float = carro._rodas[0].rotation.x
	Input.action_press("acelerar")
	await passos(40)
	Input.action_release("acelerar")
	ver(carro.velocidade > 3.0 and absf(wrapf(carro._rodas[0].rotation.x - r0, -PI, PI)) > 0.05, "anda (%.1f m/s) e as rodas giram" % carro.velocidade)

	# ---------- serra: o gatilho atira; a que acerta crava, gira, morde por 5 s e atrasa
	por(carro, base.origin + frente * 4.0 + Vector3.UP, giro0)
	await passos(30)
	carro._municiar()
	ver(dados.arma == "serra" and carro.municao == dados.municao, "comeca com %d serras" % carro.municao)
	var cobaia: Node3D = combate.inimigos[0]
	var casa: Transform3D = cobaia.global_transform
	var chao_c: Vector3 = base.origin + frente * 24.0
	chao_c.y = main.arena.altura(chao_c.x, chao_c.z)
	por(cobaia, chao_c, giro0 + PI * 0.5)
	cobaia.vida = cobaia.vida_max
	await passos(30) # a torre vira para o alvo
	Input.action_press("atirar")
	await passos(2)
	Input.action_release("atirar")
	ver(tk.serras.size() == 1 and carro.municao == dados.municao - 1, "o gatilho atira uma serra (restam %d)" % carro.municao)
	for i in 90:
		await physics_frame
		if tk.serras.is_empty() or tk.serras[0].estado != Armas.VOANDO:
			break
	ver(tk.serras.size() == 1 and tk.serras[0].estado == Armas.PRESA and tk.serras[0].vitima == cobaia, "a serra crava no alvo")
	if tk.serras.size() == 1 and tk.serras[0].estado == Armas.PRESA:
		var s: Dictionary = tk.serras[0]
		var lp: Vector3 = s.local.origin
		var fora: float = maxf(absf(lp.x) - Armas.MEIA_LARGURA, absf(lp.z) - cobaia_meio() * 0.93)
		var dentro: float = (Armas.SERRA_RAIO - fora) / (Armas.SERRA_RAIO * 2.0)
		ver(dentro > 0.29 and dentro < 0.41, "%.0f%% do disco dentro da lataria" % (dentro * 100.0))
		ver(s.faisca != null and s.faisca.emitting, "soltando faisca")
		var v0: float = cobaia.vida
		await passos(120)
		var meio: float = v0 - cobaia.vida
		await passos(120)
		ver(s.faisca == null or not is_instance_valid(s.faisca) or not s.faisca.emitting or s.t < Armas.SERRA_GIRA, "faisca durante o giro")
		await passos(90)
		ver(meio > 8.0 and meio < 28.0, "dano aos poucos: %.0f nos primeiros 2 s" % meio)
		ver(is_equal_approx(cobaia.vida_max - cobaia.vida, Armas.SERRA_DANO), "dano total %.0f em 5 s" % (cobaia.vida_max - cobaia.vida))
		ver(tk.serras.is_empty(), "depois a serra sai do carro")
	cobaia.global_transform = casa
	cobaia.vida = cobaia.vida_max
	tk.limpar()

	# ---------- serra que erra: fica no chao, transparente, derruba quem passa e continua la
	var lugar_s: Vector3 = base.origin + frente * 30.0 + base.basis.x * 14.0
	lugar_s.y = main.arena.altura(lugar_s.x, lugar_s.z)
	var sc: Dictionary = tk.nova_serra(cobaia)
	tk.largar(sc, lugar_s)
	ver(sc.estado == Armas.NO_CHAO and alfa(sc) > 0.3 and alfa(sc) < 0.8, "serra no chao meio transparente (%.2f)" % alfa(sc))
	por(carro, sc.no.global_position + Vector3.UP * 0.4, giro0)
	carro.vida = carro.vida_max
	await passos(20)
	ver(carro.vida == carro.vida_max, "parado em cima nao machuca")
	carro.velocity = frente * 15.0
	carro.velocidade = 15.0
	await passos(2)
	ver(is_equal_approx(carro.vida_max - carro.vida, Armas.SERRA_DANO * 0.5), "passando por cima perde %.0f" % (carro.vida_max - carro.vida))
	ver(carro.sem_controle(), "e derrapa")
	await passos(60 * 20)
	ver(tk.serras.has(sc), "20 s depois a serra continua no mapa")
	carro.vida = carro.vida_max
	tk.limpar()

	# ---------- serra que atira para o nada cai e fica no chao
	por(carro, base.origin + frente * 4.0 + Vector3.UP, giro0)
	await passos(30)
	tk.lancar_serra(carro, carro.centro() + Vector3.UP, frente + Vector3.UP * 0.1, dados.tiro_vel)
	await passos(60 * 4)
	ver(tk.serras.size() == 1 and tk.serras[0].estado == Armas.NO_CHAO, "a serra perdida fica no chao")
	tk.limpar()

	# ---------- poder Minas: 5 usos, ficam no mapa
	ver(load("res://scripts/poderes.gd").PODERES.minas.usos == 5 and Armas.MINA_MAX == 5, "esfera de poder: 5 minas")
	por(carro, base.origin + frente * 8.0 + Vector3.UP, giro0)
	await passos(30)
	carro.poder.limpar()
	carro.poder.guardar("minas")
	for i in 5:
		carro.usar_poder()
		por(carro, base.origin + frente * (16.0 + i * 8.0) + Vector3.UP, giro0)
		await passos(6)
	ver(tk.minas_de(carro).size() == 5 and carro.poder.vazio(), "5 usos soltam 5 minas (%d)" % tk.minas_de(carro).size())
	if tk.minas_de(carro).size() > 0:
		var atras: float = (tk.minas_de(carro)[-1].no.global_position - carro.global_position).dot(base.basis.z)
		ver(atras > 2.0, "a mina cai atras do carro")
	tk.limpar()
	por(carro, base.origin + frente * 4.0 + Vector3.UP, giro0)
	await passos(5)
	carro._municiar()
	Input.action_press("atirar")
	await passos(2)
	Input.action_release("atirar")
	var m0: Array = tk.minas_de(carro)
	ver(m0.is_empty(), "o gatilho do Tanuki nao solta mais mina")
	tk.limpar()
	tk.soltar_mina(carro, base.origin + frente * 1.0)
	var minhas: Array = tk.minas_de(carro)

	# o dono passa por cima e nada acontece
	await passos(70)
	var vida0: float = carro.vida
	if minhas.size() == 1:
		por(carro, minhas[0].no.global_position + Vector3.UP * 0.5, giro0)
		await passos(20)
	ver(tk.minas_de(carro).size() == 1 and carro.vida == vida0, "o dono passa por cima e a mina nao detona")
	tk.limpar()
	por(carro, base.origin + frente * 4.0 + Vector3.UP, giro0)
	await passos(5)

	# ---------- 3 m aparece, 2 m detona, entre 2 e 3 e afastou: some de novo
	var alvo: Node3D = combate.inimigos[0]
	var lugar_alvo: Transform3D = alvo.global_transform
	var ponto: Vector3 = alvo.global_position + alvo.global_basis.x * 12.0
	ponto.y = main.arena.altura(ponto.x, ponto.z)
	tk.soltar_mina(carro, ponto)
	var m: Dictionary = tk.minas_de(carro)[0]
	var mpos: Vector3 = m.no.global_position
	var lado := Vector3(1, 0, 0)
	await passos(70) # armada
	por(alvo, mpos + lado * 3.4)
	await passos(3)
	ver(not m.visivel and alfa(m) > 0.3, "inimigo a 3,4 m: continua oculta para ele (dono ve transparente)")
	por(alvo, mpos + lado * 2.8)
	await passos(3)
	ver(m.visivel and m.no.visible and alfa(m) == 0.0 and tk.minas.has(m), "inimigo a 2,8 m: aparece opaca e nao detona")
	por(alvo, mpos + lado * 2.3)
	await passos(3)
	ver(m.visivel and tk.minas.has(m), "inimigo a 2,3 m: visivel, ainda nao detona")
	por(alvo, mpos + lado * 4.0)
	await passos(3)
	ver(not m.visivel and alfa(m) > 0.3 and tk.minas.has(m), "inimigo se afastou: a mina volta a ficar oculta e continua la")
	alvo.vida = alvo.vida_max
	var v_alvo: float = alvo.vida
	por(alvo, mpos + lado * 1.9)
	await passos(3)
	ver(not tk.minas.has(m), "inimigo a 1,9 m: detona")
	ver(is_equal_approx(v_alvo - alvo.vida, Armas.MINA_DANO), "dano da mina: %.0f (esperado %.0f)" % [v_alvo - alvo.vida, Armas.MINA_DANO])
	alvo.global_transform = lugar_alvo

	# ---------- antes de armar (1 s) nao detona
	tk.soltar_mina(carro, ponto)
	m = tk.minas_de(carro)[0]
	por(alvo, m.no.global_position + lado * 1.0)
	alvo.vida = alvo.vida_max
	await passos(30)
	ver(tk.minas.has(m) and alvo.vida == alvo.vida_max, "nos primeiros %.0f s a mina nao detona" % Armas.MINA_ARMA)
	await passos(45)
	ver(not tk.minas.has(m) and alvo.vida < alvo.vida_max, "armada, detona em quem ficou em cima")
	alvo.global_transform = lugar_alvo
	alvo.vida = alvo.vida_max

	# ---------- mina inimiga: o jogador nao a ve ate 3 m; leva dano e fica lento 1,5 s
	por(carro, ponto + Vector3(0, 0.6, 0) + lado * 8.0, giro0)
	await passos(20)
	tk.soltar_mina(alvo, ponto) # dono = um alvo de treino, inimigo do jogador
	m = tk.minas_de(alvo)[0]
	await passos(70)
	ver(not m.no.visible, "mina de inimigo: o jogador nao ve de longe")
	por(carro, m.no.global_position + Vector3(0, 0.6, 0) + lado * 2.7, giro0)
	await passos(2)
	ver(m.no.visible and alfa(m) == 0.0, "mina de inimigo: aparece opaca a 2,7 m do jogador")
	por(carro, m.no.global_position + Vector3(0, 0.6, 0) + lado * 5.0, giro0)
	await passos(2)
	ver(not m.no.visible, "mina de inimigo: some de novo quando o jogador se afasta")
	vida0 = carro.vida
	por(carro, m.no.global_position + Vector3(0, 0.6, 0) + lado * 1.5, giro0)
	await passos(3)
	ver(not tk.minas.has(m) and is_equal_approx(vida0 - carro.vida, Armas.MINA_DANO), "mina inimiga: jogador perde %.0f" % (vida0 - carro.vida))
	ver(carro.esta_lento(), "e fica lento")
	await passos(int(Armas.MINA_LENTIDAO * 60) + 6)
	ver(not carro.esta_lento(), "a lentidao passa em %.1f s" % Armas.MINA_LENTIDAO)
	carro.vida = carro.vida_max

	# ---------- no maximo 4 por dono; a mais antiga some
	var primeira: Node3D = null
	for i in 6:
		tk.soltar_mina(carro, ponto + Vector3(i * 6.0, 0, 30.0))
		if i == 0:
			primeira = tk.minas_de(carro)[0].no
	await passos(2)
	ver(tk.minas_de(carro).size() == Armas.MINA_MAX, "no mapa ficam %d minas do mesmo dono" % tk.minas_de(carro).size())
	ver(not is_instance_valid(primeira) or primeira.is_queued_for_deletion(), "a mais antiga sumiu")
	tk.limpar()

	# ---------- granada: 90% de acerto
	var acertos := 0
	for i in 2000:
		if tk.sorteio():
			acertos += 1
	ver(absf(acertos / 2000.0 - Armas.GRANADA_ACERTO) < 0.03, "granada acerta %.1f%% das vezes" % (acertos / 20.0))
	alvo.vida = alvo.vida_max
	por(carro, alvo.global_position - alvo.global_basis.z * 14.0 + Vector3.UP, alvo.global_basis.get_euler().y)
	await passos(20)
	tk.lancar_granada(carro, alvo, 1)
	await passos(int(Armas.GRANADA_VOO * 60) + 4)
	ver(is_equal_approx(alvo.vida_max - alvo.vida, Armas.GRANADA_DANO), "granada certeira: %.0f de dano" % (alvo.vida_max - alvo.vida))
	alvo.vida = alvo.vida_max
	tk.lancar_granada(carro, alvo, 0)
	await passos(int(Armas.GRANADA_VOO * 60) + 4)
	ver(alvo.vida == alvo.vida_max, "granada que erra cai ao lado e nao machuca")

	# ---------- pancada: batida de verdade empurra e lanca granada; encostao nao
	await passos(60)
	var para: Vector3 = (alvo.global_position - carro.global_position)
	para.y = 0
	para = para.normalized()
	carro.velocity = para * 2.0
	combate.batida(alvo, 6.0, -para, alvo.global_position, 1.0, carro)
	await passos(2)
	ver(tk.granadas.is_empty(), "encostao (6 m/s) nao lanca granada")
	await passos(60)
	carro.velocity = para * 16.0
	alvo.vida = alvo.vida_max
	combate.batida(alvo, 16.0, -para, alvo.global_position, 1.0, carro)
	await passos(1)
	ver(tk.granadas.size() == 1, "batida a 16 m/s lanca a granada")
	ver(alvo.sem_controle(), "e empurra o alvo")
	await passos(60)
	carro.velocity = para * 16.0
	combate.batida(alvo, 16.0, -para, alvo.global_position, 1.0, carro)
	await passos(1)
	ver(tk.granadas.is_empty(), "outra batida antes de %.0f s nao lanca outra granada" % Armas.GRANADA_ESPERA)
	await passos(int(Armas.GRANADA_ESPERA * 60))
	carro.velocity = para * 16.0
	combate.batida(alvo, 16.0, -para, alvo.global_position, 1.0, carro)
	await passos(1)
	ver(tk.granadas.size() == 1, "passada a recarga de %.0f s, lanca de novo" % Armas.GRANADA_ESPERA)
	# o outro bate no Tanuki parado: nao e pancada do Tanuki
	tk.limpar()
	await passos(60)
	carro.velocity = Vector3.ZERO
	combate.batida(carro, 16.0, para, carro.global_position, 1.0, alvo)
	await passos(1)
	ver(tk.granadas.is_empty(), "quando o outro bate no Tanuki parado, nao sai granada")
	ver(Armas.aliado(carro, carro) and not Armas.aliado(carro, alvo), "aliado: o proprio carro sim, o alvo nao")
	# ---------- bot com o Tanuki atira serras
	tk.limpar()
	var bots: Node = main.get_node("Bots")
	bots.quantos = 1
	bots.carro_unico = 4
	bots.mudar("dificil")
	await passos(3)
	var bot_c: CharacterBody3D = combate.inimigos[0]
	ver(bot_c.modelo == 4, "bot dirige o Tanuki")
	var arena_c: Vector3 = base.origin + frente * 30.0
	bot_c.global_transform = Transform3D(base.basis, arena_c + Vector3.UP * 0.5)
	bot_c.velocity = Vector3.ZERO
	por(carro, arena_c - base.basis.z * 22.0 + Vector3.UP * 0.5, giro0)
	var antes_s: int = tk.contagem.serras
	for i in 900:
		await physics_frame
		carro.vida = 1e6
		if tk.contagem.serras > antes_s:
			break
	ver(tk.contagem.serras > antes_s, "bot atira serra")
	bots.quantos = 0
	bots.mudar("treino")
	var kf := preload("res://scripts/kill_feed.gd")
	ver(kf.ARMAS.has("mina") and kf.ARMAS.has("serra") and kf.ARMAS.has("granada") and kf.RETRATOS.size() == 5, "kill feed: icones da serra, mina e granada e retrato do Tanuki")
	print("FIM falhas=%d" % falhas)
	quit(1 if falhas > 0 else 0)

func cobaia_meio() -> float:
	return Armas._comprimento(combate.inimigos[0]) * 0.5

## Transparencia da malha (0 = opaca).
func alfa(m: Dictionary) -> float:
	for mi in m.no.find_children("*", "MeshInstance3D", true, false):
		return (mi as GeometryInstance3D).transparency
	return -1.0
