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
	ver(carro._torre != null and carro._torre.is_inside_tree(), "ponto do cano traseiro (granada) existe")
	ver(carro._lancador_torreta != null and carro._lancador_boca != null and carro._lancador_boca.is_inside_tree(), "lancador fisico de minas montado no teto com boca externa")
	var chassi_mi: MeshInstance3D = carro._visual.find_child("chassi", true, false)
	var aabb_chassi: AABB = chassi_mi.get_aabb()
	var fora_todos := true
	for ang in [0.0, PI * 0.5, PI, -PI * 0.5]:
		carro._lancador_torreta.rotation.y = ang
		var boca_loc: Vector3 = chassi_mi.global_transform.affine_inverse() * carro.boca_lancador_mina()
		if aabb_chassi.has_point(boca_loc) or boca_loc.y <= aabb_chassi.end.y:
			fora_todos = false
	carro._lancador_torreta.rotation.y = 0.0
	ver(fora_todos, "boca do lancador fica fora e acima do chassi em qualquer angulo (y=%.2f > %.2f)" % [(chassi_mi.global_transform.affine_inverse() * carro.boca_lancador_mina()).y, aabb_chassi.end.y])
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

	# ---------- mina grudenta: o gatilho lanca pela boca externa do lancador
	por(carro, base.origin + frente * 4.0 + Vector3.UP, giro0)
	await passos(30)
	carro._municiar()
	ver(carro.municao == 3, "comeca com 3 cargas de mina")
	var boca_antes: Vector3 = carro.boca_lancador_mina()
	Input.action_press("atirar")
	await passos(1)
	Input.action_release("atirar")
	var minhas: Array = tk.minas_de(carro)
	ver(minhas.size() == 1 and carro.municao == 2, "o gatilho lanca uma mina (cargas %d)" % carro.municao)
	ver(carro._recuo_lancador > 0.05, "lancador tem recuo ao disparar (%.2f)" % carro._recuo_lancador)
	if minhas.size() == 1:
		var m0: Dictionary = minhas[0]
		var dist_boca: float = m0.no.global_position.distance_to(boca_antes)
		ver(dist_boca < 1.2, "a mina sai da boca externa do lancador (%.2f m da boca)" % dist_boca)
		var na_frente: float = (m0.no.global_position - carro.global_position).dot(-carro.global_basis.z)
		ver(na_frente > 0.5, "a mina sai para a frente do carro (%.1f m)" % na_frente)
		ver(m0.no.visible and m0.no.get_node_or_null("AvisoLuz") != null, "mina grudenta visivel com indicador pulsante")
		ver(not combate.todos().has(m0.no), "a mina nao entra na lista de alvos")
	tk.limpar()
	por(carro, base.origin + frente * 4.0 + Vector3.UP, giro0)
	await passos(35) # espera cadencia zerar

	# ---------- gruda no carro inimigo, acompanha movimento/rotacao e explode em ~1,5 s
	var alvo: Node3D = combate.inimigos[0]
	var lugar_alvo: Transform3D = alvo.global_transform
	var pos_t := base.origin + frente * 8.0 + Vector3.UP * 0.5
	por(carro, pos_t, giro0)
	var pos_a := base.origin + frente * 28.0
	pos_a.y = main.arena.altura(pos_a.x, pos_a.z)
	por(alvo, pos_a, giro0)
	alvo.vida = alvo.vida_max
	await passos(5)
	carro._municiar()
	Input.action_press("atirar")
	await passos(2)
	Input.action_release("atirar")
	var m_grud: Dictionary = {}
	for i in 90:
		await physics_frame
		var ms: Array = tk.minas_de(carro)
		if ms.size() == 1 and ms[0].estado == "grudada":
			m_grud = ms[0]
			break
	ver(not m_grud.is_empty() and m_grud.grudado == alvo, "mina lancada pelo gatilho gruda no carro inimigo")
	if not m_grud.is_empty() and m_grud.grudado == alvo:
		ver(is_equal_approx(alfa_mina(m_grud), 0.0), "mina grudada no carro e totalmente visivel (alfa 0.0)")
		var local_antes: Vector3 = alvo.global_transform.affine_inverse() * m_grud.no.global_position
		# move e gira o carro alvo: a mina precisa acompanhar na mesma posicao local
		var novo_p := pos_a + carro.global_basis.x * 6.0
		novo_p.y = main.arena.altura(novo_p.x, novo_p.z)
		por(alvo, novo_p, giro0 + 1.1)
		await passos(2)
		var esperado_mundo: Vector3 = alvo.global_transform * local_antes
		var erro_mov: float = m_grud.no.global_position.distance_to(esperado_mundo)
		ver(erro_mov < 0.08, "mina acompanha posicao e rotacao do carro (erro %.3f m)" % erro_mov)
		# antes dos 1,5 s ainda nao explodiu
		await passos(30)
		ver(tk.minas.has(m_grud) and alvo.vida == alvo.vida_max, "antes de %.1f s ainda pisca sem explodir" % Armas.MINA_FUSIVEL)
		# completa o fusivel (~1,5 s) e explode
		await passos(int(Armas.MINA_FUSIVEL * 60) - 20)
		ver(not tk.minas.has(m_grud), "explode apos ~%.1f s grudada" % Armas.MINA_FUSIVEL)
		ver(is_equal_approx(alvo.vida_max - alvo.vida, Armas.MINA_DANO), "dano da mina grudada: %.0f (esperado %.0f)" % [alvo.vida_max - alvo.vida, Armas.MINA_DANO])
	alvo.global_transform = lugar_alvo
	alvo.vida = alvo.vida_max
	tk.limpar()

	# ---------- se o carro grudado morrer antes de 1,5 s, limpa/explode sem erro
	por(alvo, pos_a, giro0)
	alvo.vida = alvo.vida_max
	var m_morte: Dictionary = tk.lancar_mina(carro, carro.boca_lancador_mina(), alvo.centro())
	for i in 90:
		await physics_frame
		if m_morte.estado == "grudada":
			break
	ver(m_morte.grudado == alvo, "mina gruda antes da morte do alvo")
	alvo.receber(9999.0)
	await passos(5)
	ver(alvo.morto and not tk.minas.has(m_morte), "quando o alvo morre antes de %.1f s, a mina detona/limpa sem erro" % Armas.MINA_FUSIVEL)
	alvo.morto = false
	alvo._visual.visible = true
	alvo._colisao.disabled = false
	alvo.vida = alvo.vida_max
	alvo.global_transform = lugar_alvo
	tk.limpar()

	# ---------- mina inimiga grudada no jogador: causa dano e lentidao por 1,5 s
	por(carro, pos_t, giro0)
	carro.vida = carro.vida_max
	await passos(5)
	var m_ini: Dictionary = tk.lancar_mina(alvo, pos_t + frente * 14.0 + Vector3.UP * 2.5, carro.centro())
	for i in 90:
		await physics_frame
		if m_ini.estado == "grudada":
			break
	ver(m_ini.grudado == carro, "mina inimiga gruda no carro do jogador")
	var vida0: float = carro.vida
	await passos(int(Armas.MINA_FUSIVEL * 60) + 8)
	ver(not tk.minas.has(m_ini) and is_equal_approx(vida0 - carro.vida, Armas.MINA_DANO), "mina inimiga: jogador perde %.0f" % (vida0 - carro.vida))
	ver(carro.esta_lento(), "e fica lento")
	await passos(int(Armas.MINA_LENTIDAO * 60) + 6)
	ver(not carro.esta_lento(), "a lentidao passa em %.1f s" % Armas.MINA_LENTIDAO)
	carro.vida = carro.vida_max
	tk.limpar()

	# ---------- mina plantada no ambiente: 2 Tanukis (opaca so para o dono, 50% para outros), detonacao imediata e duracao 60 s
	var ponto_chao := base.origin + frente * 18.0 + base.basis.x * 10.0
	ponto_chao.y = main.arena.altura(ponto_chao.x, ponto_chao.z)
	por(carro, ponto_chao - Vector3(8.0, 0.0, 0.0) + Vector3.UP * 0.5, giro0)
	carro.vida = carro.vida_max
	await passos(3)
	var m_chao: Dictionary = tk.lancar_mina(carro, ponto_chao + Vector3(0.0, 2.8, 6.0), ponto_chao)
	for i in 90:
		await physics_frame
		if m_chao.estado == "plantada":
			break
	ver(m_chao.estado == "plantada" and m_chao.grudado == null, "mina que erra o carro fica plantada no ambiente")
	# espera > 1,5 s: mina plantada NAO explode sozinha, espera inimigo ou 60 s
	await passos(105)
	ver(tk.minas.has(m_chao), "mina plantada no ambiente continua ativa apos 1,5 s sem inimigo")
	# dono passa por cima: nada acontece
	por(carro, m_chao.no.global_position + Vector3.UP * 0.5, giro0)
	await passos(8)
	ver(tk.minas.has(m_chao) and carro.vida == carro.vida_max, "dono passa por cima da propria mina plantada e nao detona")
	por(carro, ponto_chao - Vector3(10.0, 0.0, 0.0) + Vector3.UP * 0.5, giro0)
	await passos(3)
	# inimigo entra no raio MINA_DETONA: explode imediatamente na hora (sem esperar 1,5 s!)
	alvo.vida = alvo.vida_max
	por(alvo, m_chao.no.global_position + Vector3(2.2, 0.0, 0.0), giro0)
	await passos(2)
	ver(not tk.minas.has(m_chao), "mina plantada explode instantaneamente quando inimigo entra no raio")
	ver(is_equal_approx(alvo.vida_max - alvo.vida, Armas.MINA_DANO), "detonacao imediata no ambiente causa %.0f de dano" % (alvo.vida_max - alvo.vida))
	alvo.global_transform = lugar_alvo
	alvo.vida = alvo.vida_max
	# mina inimiga plantada: jogador pisa e leva dano + lentidao imediatos
	var m_ini_p: Dictionary = tk.soltar_mina(alvo, ponto_chao)
	await passos(2)
	ver(is_equal_approx(alfa_mina(m_ini_p), 0.5), "mina plantada de outro jogador fica a 50%% de transparencia (%.2f)" % alfa_mina(m_ini_p))
	carro.vida = carro.vida_max
	por(carro, m_ini_p.no.global_position + Vector3(1.5, 0.5, 0.0), giro0)
	await passos(2)
	ver(not tk.minas.has(m_ini_p) and is_equal_approx(carro.vida_max - carro.vida, Armas.MINA_DANO) and carro.esta_lento(), "mina plantada inimiga detona na hora com dano e lentidao no jogador")
	carro._lento = 0.0
	carro.vida = carro.vida_max
	por(carro, pos_t, giro0)
	await passos(2)
	# expiracao em 60 s: some sem explodir
	var m_exp: Dictionary = tk.soltar_mina(carro, ponto_chao)
	var det_antes: int = tk.contagem.detonadas
	var exp_antes: int = tk.contagem.expiradas
	tk._minas_passo(Armas.MINA_DURACAO - 0.5)
	ver(tk.minas.has(m_exp), "mina plantada ainda existe aos 59,5 s")
	tk._minas_passo(0.6)
	ver(not tk.minas.has(m_exp) and tk.contagem.detonadas == det_antes and tk.contagem.expiradas == exp_antes + 1, "mina plantada some sem explodir apos %.0f s" % Armas.MINA_DURACAO)
	tk.limpar()

	# ---------- sem limite maximo de minas (> 4 simultaneas sem apagar as antigas)
	var ponto := base.origin + frente * 24.0
	ponto.y = main.arena.altura(ponto.x, ponto.z)
	var primeira: Node3D = null
	for i in 7:
		tk.soltar_mina(carro, ponto + Vector3(i * 4.5, 0, 30.0))
		if i == 0:
			primeira = tk.minas_de(carro)[0].no
	await passos(2)
	ver(tk.minas_de(carro).size() == 7, "sem limite maximo: %d minas simultaneas do mesmo dono continuam no mapa" % tk.minas_de(carro).size())
	ver(is_instance_valid(primeira) and not primeira.is_queued_for_deletion(), "a mina mais antiga nao foi apagada")
	tk.limpar()

	# ---------- cargas: uma nova a cada 8 s
	carro._municiar()
	por(carro, base.origin + frente * 4.0 + Vector3.UP, giro0)
	await passos(5)
	for i in 3:
		Input.action_press("atirar")
		await passos(1)
		Input.action_release("atirar")
		await passos(int(dados.intervalo * 60) + 2)
	ver(carro.municao == 0, "3 minas soltas, 0 cargas")
	await passos(int(dados.recarga * 60) + 10)
	ver(carro.municao == 1, "%.0f s depois volta uma carga (%d)" % [dados.recarga, carro.municao])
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
	# ---------- bot com o Tanuki (cena montada, nao e partida): lanca mina grudenta no alvo em alcance e faz pancada
	tk.limpar()
	var bots: Node = main.get_node("Bots")
	bots.quantos = 1
	bots.carro_unico = 4
	bots.mudar("dificil")
	await passos(3)
	var bot_c: CharacterBody3D = combate.inimigos[0]
	ver(bot_c.modelo == 4, "bot dirige o Tanuki")
	# ---------- 2 Tanukis na mesma partida: cada um ve so as proprias minas plantadas opacas e as do outro a 50%
	var p_2tk := base.origin + frente * 22.0 + base.basis.x * 14.0
	p_2tk.y = main.arena.altura(p_2tk.x, p_2tk.z)
	por(carro, p_2tk - Vector3(12.0, 0.0, 0.0) + Vector3.UP * 0.5, giro0)
	por(bot_c, p_2tk + Vector3(12.0, 0.0, 0.0) + Vector3.UP * 0.5, giro0)
	await passos(2)
	var m_tk1: Dictionary = tk.soltar_mina(carro, p_2tk - Vector3(3.0, 0.0, 0.0))
	var m_tk2: Dictionary = tk.soltar_mina(bot_c, p_2tk + Vector3(3.0, 0.0, 0.0))
	await passos(2)
	ver(is_equal_approx(alfa_mina(m_tk1), 0.0) and is_equal_approx(alfa_mina(m_tk2), 0.5), "Tanuki 1 ve propria mina opaca (%.2f) e do Tanuki 2 a 50%% (%.2f)" % [alfa_mina(m_tk1), alfa_mina(m_tk2)])
	combate.carro = bot_c
	tk.atualizar_visibilidades()
	ver(is_equal_approx(alfa_mina(m_tk2), 0.0) and is_equal_approx(alfa_mina(m_tk1), 0.5), "Tanuki 2 ve propria mina opaca (%.2f) e do Tanuki 1 a 50%% (%.2f)" % [alfa_mina(m_tk2), alfa_mina(m_tk1)])
	combate.carro = carro
	tk.atualizar_visibilidades()
	tk.limpar()
	var arena_c: Vector3 = base.origin + frente * 30.0
	bot_c.global_transform = Transform3D(base.basis, arena_c + Vector3.UP * 0.5)
	bot_c.velocity = Vector3.ZERO
	por(carro, arena_c - base.basis.z * 20.0 + Vector3.UP * 0.5, giro0) # na frente do bot, dentro do alcance da mina grudenta
	carro.vida = 1e6
	var lancou := false
	for i in 180:
		await physics_frame
		if not tk.minas_de(bot_c).is_empty():
			lancou = true
			break
	ver(lancou, "bot mira e lanca mina grudenta no rival em alcance")
	tk.limpar()
	# agora o rival parado na frente, longe: o bot tem de vir bater e lancar a granada
	bot_c.global_transform = Transform3D(base.basis, arena_c + Vector3.UP * 0.5)
	bot_c.velocity = Vector3.ZERO
	por(carro, arena_c - base.basis.z * 30.0 + Vector3.UP * 0.5, giro0)
	var antes_g: int = tk.contagem.granadas
	var bateu := false
	for i in 900:
		await physics_frame
		carro.vida = 1e6
		if i % 30 == 0 and "--depurar" in OS.get_cmdline_user_args():
			var pil: Node = bot_c.piloto
			print("  t=%.1f dist=%.1f vel=%.1f alvo=%s ve=%s batidas=%d" % [i / 60.0, bot_c.global_position.distance_to(carro.global_position), bot_c.velocity.length(), pil.alvo, pil._ve, combate._batida.size()])
		if tk.contagem.granadas > antes_g:
			bateu = true
			break
	ver(bateu, "bot vem para a pancada e lanca a granada (%.1f s)" % (0.0 if not bateu else 1.0))
	bots.quantos = 0
	bots.mudar("treino")
	var kf := preload("res://scripts/kill_feed.gd")
	ver(kf.ARMAS.has("mina") and kf.ARMAS.has("granada") and kf.RETRATOS.size() == 5, "kill feed: icones da mina e da granada e retrato do Tanuki")
	var MenuScript := preload("res://scripts/menu.gd")
	ver("grudenta" in str(MenuScript.CARROS[4].arma).to_lower(), "menu descreve a mina grudenta (%s)" % MenuScript.CARROS[4].arma)
	print("FIM falhas=%d" % falhas)
	quit(1 if falhas > 0 else 0)

## Transparencia da malha da mina (0 = opaca, 0.5 = 50% transparente).
func alfa_mina(m: Dictionary) -> float:
	for mi in m.no.find_children("*", "MeshInstance3D", true, false):
		return (mi as GeometryInstance3D).transparency
	return -1.0
