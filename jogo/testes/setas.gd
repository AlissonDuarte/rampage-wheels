## Faixas de setas: a favor acelera, contra freia, de lado nada; sair e voltar, de re, derrapando, agua, gelo, nitro e bots.
## godot --headless --fixed-fps 60 --path jogo --script res://testes/setas.gd
## --bots=<semente> [--minutos=3]: uma partida de bots, contando passagens a favor e contra e quem ficou parado.
## Com janela e --fotos=<pasta> salva a faixa avisando e o carro freando.
extends SceneTree

const Perfil := preload("res://scripts/perfil.gd")
const Relevo := preload("res://scripts/relevo.gd")
var main: Node3D
var arena: Node3D
var carro: CharacterBody3D
var falhas := 0

func ver(ok: bool, texto: String) -> void:
	print("ok    " if ok else "FALHA ", texto)
	if not ok:
		falhas += 1

func _arg(nome: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with(nome + "="):
			return a.get_slice("=", 1)
	return ""

func _initialize() -> void:
	Perfil.arquivo = "user://perfil_teste_setas.cfg"
	if _arg("--bots") != "":
		seed(int(_arg("--bots")))
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	_rodar.call_deferred()

func passos(n: int) -> void:
	for i in n:
		await physics_frame

## Poe o carro em p (plano), andando na direcao anda a v m/s e apontando para frente.
func por(p: Vector2, anda: Vector2, v: float, frente := Vector2.ZERO) -> void:
	if frente == Vector2.ZERO:
		frente = anda
	carro._ir_para_base()
	var y: float = arena.altura(p.x, p.y)
	carro.global_transform = Transform3D(Basis.looking_at(Vector3(frente.x, 0, frente.y), Vector3.UP), Vector3(p.x, y + 0.15, p.y))
	carro.velocity = Vector3(anda.x, 0, anda.y) * v
	carro.velocidade = v * anda.dot(frente)
	carro.vida = carro.vida_max
	carro.nitro = 0.0

func plana() -> float:
	return Vector2(carro.velocity.x, carro.velocity.z).length()

## Passa pela faixa e devolve [velocidade antes, menor e maior velocidade em cima, freio maximo, turbo maximo].
func passar(t: Array, anda: Vector2, v: float, frente := Vector2.ZERO, longe := 9.0) -> Dictionary:
	por(t[0] - anda * longe, anda, v, frente)
	await passos(2)
	var r := {"antes": plana(), "menor": INF, "maior": 0.0, "freio": 0.0, "turbo": 0.0, "vida": carro.vida}
	for i in 70:
		await physics_frame
		r.menor = minf(r.menor, plana())
		r.maior = maxf(r.maior, plana())
		r.freio = maxf(r.freio, carro.freio_seta)
		r.turbo = maxf(r.turbo, carro.turbo)
	return r

func _foto(nome: String) -> void:
	if _arg("--fotos") == "":
		return
	await process_frame
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(_arg("--fotos"))
	root.get_texture().get_image().save_png(_arg("--fotos").path_join(nome + ".png"))

func _rodar() -> void:
	await passos(5)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	arena = main.arena
	carro = main.carro
	if _arg("--bots") != "":
		await _bots()
		return
	main.mira.sentar(false)
	for a in main.combate.inimigos:
		a._espera = 1e9
	var t: Array = arena._turbos[4] # reta do anel externo
	var dir: Vector2 = t[1]
	for m in carro.MODELOS.size():
		while carro.modelo != m:
			carro.trocar_modelo()
		var nome: String = carro.MODELOS[m].nome
		var r := await passar(t, dir, 15.0)
		ver(r.turbo > 1.9 and r.maior > 30.0 and r.freio == 0.0, "%s a favor: acelera (%.0f -> %.0f m/s)" % [nome, r.antes, r.maior])
		r = await passar(t, -dir, 28.0)
		ver(r.freio > 1.4 and r.turbo == 0.0 and r.menor < r.antes * 0.6 and r.menor > 3.0, "%s contra: freia (%.0f -> %.0f m/s), sem parar" % [nome, r.antes, r.menor])
		ver(carro.vida == carro.vida_max and not carro.sem_controle() and absf(Vector2(carro.global_position.x - t[0].x, carro.global_position.z - t[0].y).cross(dir)) < 6.0, "%s contra: sem dano e em linha reta" % nome)
		r = await passar(t, dir.orthogonal(), 15.0)
		ver(r.turbo == 0.0 and r.freio == 0.0, "%s de lado: nada muda" % nome)
	while carro.modelo != 0:
		carro.trocar_modelo()
	# limiar: 65 graus ja conta, 80 nao
	for g in [[65.0, true], [80.0, false]]:
		var a := deg_to_rad(float(g[0]))
		var r := await passar(t, dir.rotated(a), 15.0)
		ver((r.turbo > 0.0) == g[1], "%d graus a favor: %s" % [g[0], "acelera" if g[1] else "nada"])
		r = await passar(t, -dir.rotated(a), 15.0)
		ver((r.freio > 0.0) == g[1], "%d graus contra: %s" % [g[0], "freia" if g[1] else "nada"])
	# teto: acelerador (e nitro) no fundo nao passa dele; depois volta ao normal
	var vmax: float = carro.FISICA[carro.MODELOS[0].nome].vmax
	for nitro in [false, true]:
		por(t[0] + dir * 7.0, -dir, 28.0)
		carro.nitro = 100.0 if nitro else 0.0
		Input.action_press("acelerar")
		if nitro:
			Input.action_press("nitro")
		await passos(25)
		var no_freio := 0.0
		while carro.freio_seta > 0.0:
			await physics_frame
			if carro.freio_seta < 0.7:
				no_freio = maxf(no_freio, plana())
		var depois := 0.0
		for i in 80: # a pista faz curva mais adiante: basta o comeco
			await physics_frame
			depois = maxf(depois, plana())
		ver(no_freio > 3.0 and no_freio < (46.0 if nitro else vmax * 1.15) * carro.SETA_FREIO_TETO + 1.5 and depois > no_freio + 3.0, "teto com %s: ate %.0f m/s no freio, depois %.0f" % ["nitro" if nitro else "acelerador", no_freio, depois])
		Input.action_release("acelerar")
		Input.action_release("nitro")
	# sai e volta: contra de novo dentro do freio renova sem novo corte; meia-volta a favor libera
	por(t[0] + dir * 7.0, -dir, 24.0)
	while carro.freio_seta <= 0.0:
		await physics_frame
	var v1 := plana()
	await passos(20)
	por(t[0] + dir * 7.0, -dir, v1)
	carro.freio_seta = 0.8
	var menor := INF
	for i in 20:
		await physics_frame
		menor = minf(menor, plana())
	ver(carro.freio_seta > 1.3 and menor > v1 * 0.75, "volta contra ainda no freio: renova sem cortar outra vez (%.0f -> %.0f)" % [v1, menor])
	por(t[0] - dir * 7.0, dir, 10.0)
	carro.freio_seta = 1.0
	await passos(40)
	ver(carro.freio_seta == 0.0 and carro.turbo > 0.0, "volta a favor: o freio acaba e acelera")
	por(t[0] + dir * 7.0, -dir, 24.0)
	await passos(190)
	por(t[0] + dir * 7.0, -dir, 24.0)
	await passos(30)
	ver(carro.freio_seta > 0.0 and plana() < 24.0 * 0.62, "passado o tempo, entrar de novo freia de novo")
	# turbo ligado e contra: perde o turbo
	por(t[0] + dir * 7.0, -dir, 40.0)
	carro.turbo = 1.5
	await passos(12)
	ver(carro.turbo == 0.0 and plana() < 25.0, "turbo ligado entrando contra: perde o turbo (%.0f m/s)" % plana())
	# derrapando: vale para onde anda. De re contra freia; de re a favor nao leva tranco para tras
	var r := await passar(t, -dir, 22.0, (-dir).rotated(1.2))
	ver(r.freio > 1.4 and r.turbo == 0.0, "derrapando atravessado, indo contra: freia")
	r = await passar(t, -dir, 9.0, dir, 6.0)
	ver(r.freio > 1.4 and r.turbo == 0.0, "de re, indo contra: freia")
	r = await passar(t, dir, 9.0, -dir, 6.0)
	ver(r.turbo == 0.0 and r.freio == 0.0, "de re, indo a favor: nada")
	# parado em cima
	por(t[0], -dir, 0.0)
	await passos(20)
	ver(carro.freio_seta == 0.0, "parado em cima, de frente contra: nada")
	Input.action_press("acelerar")
	await passos(120)
	Input.action_release("acelerar")
	ver(Vector2(carro.global_position.x - t[0].x, carro.global_position.z - t[0].y).dot(-dir) > 8.0, "e consegue sair acelerando")
	# aviso visual: so quem vem de frente, e a cor padrao fica
	por(t[0] + dir * 20.0, -dir, 10.0)
	await passos(8)
	await process_frame
	ver(arena._contra.has(4) and arena._contra[4][0].visible and arena._mat_setas[0].albedo_color.is_equal_approx(Color("35e0ff")), "a faixa pulsa vermelho para quem vem de frente; o ciano nao muda")
	await _foto("aviso")
	por(t[0] + dir * 6.0, -dir, 26.0)
	await passos(9)
	await _foto("freando")
	por(t[0] - dir * 20.0, dir, 10.0)
	await passos(100)
	carro._ir_para_base()
	await passos(100)
	await process_frame
	ver(not arena._contra[4][0].visible and arena._contra.size() < 3, "depois apaga")
	# agua e gelo: faixas de teste nesses pisos
	for lugar in [["gelo", Relevo.NEVE, 3.0], ["agua", Vector2.INF, 6.0]]:
		var p: Vector2 = lugar[1]
		if p == Vector2.INF: # trecho plano de agua funda
			for k in 40000:
				var q := Vector2(randf_range(-250, 250), randf_range(-250, 250))
				if range(8).all(func(i): return arena.altura((q + Vector2(i * 3 - 12, 0)).x, q.y) < -0.45 and arena.terreno_em(Vector3(q.x + i * 3 - 12, -0.6, q.y)) == Vector2(0.62, 6.0)):
					p = q
					break
		if p == Vector2.INF:
			print("      sem trecho de agua para testar")
			continue
		arena.turbo(p, 0.0)
		var tt: Array = arena._turbos[-1]
		for m in [0, 2]:
			while carro.modelo != m:
				carro.trocar_modelo()
			var contra := await passar(tt, Vector2.LEFT, 14.0, Vector2.ZERO, 7.0)
			var favor := await passar(tt, Vector2.RIGHT, 10.0, Vector2.ZERO, 7.0)
			ver(contra.freio > 1.4 and contra.menor < 9.0 and favor.turbo > 1.9 and favor.freio == 0.0, "%s, %s: contra %.0f -> %.0f, a favor ate %.0f" % [lugar[0], carro.MODELOS[m].nome, contra.antes, contra.menor, favor.maior])
		arena._turbos.pop_back()
	await _desvio_do_bot(t)
	DirAccess.remove_absolute(Perfil.arquivo)
	print("FIM falhas=%d" % falhas)
	quit(1 if falhas else 0)

## Bot com destino do outro lado de uma faixa contraria: passa por fora; com a faixa a favor, usa.
func _desvio_do_bot(t: Array) -> void:
	carro._ir_para_base()
	var bots: Node = main.get_node("Bots")
	bots.quantos = 1
	bots.mudar("dificil")
	await passos(5)
	var bot: CharacterBody3D = main.combate.inimigos[0]
	var cerebro: Node = bot.piloto
	carro.morto = true
	carro.renasce = 1e9
	carro.global_position = Vector3(0, -15, 0)
	var dir: Vector2 = t[1]
	for contra in [true, false]:
		var anda := -dir if contra else dir
		var ini: Vector2 = t[0] - anda * 34.0
		var fim: Vector2 = t[0] + anda * 60.0
		bot._ir_para_base()
		bot.global_transform = Transform3D(Basis.looking_at(Vector3(anda.x, 0, anda.y), Vector3.UP), Vector3(ini.x, arena.altura(ini.x, ini.y) + 0.3, ini.y))
		cerebro.alvo = null
		var pisou := false
		var passou := false
		for i in 480:
			cerebro._destino = Vector3(fim.x, 0, fim.y)
			await physics_frame
			pisou = pisou or bot.freio_seta > 0.0 or bot.turbo > 0.0
			if (Vector2(bot.global_position.x, bot.global_position.z) - t[0]).dot(anda) > 14.0:
				passou = true
				break
		ver(passou and pisou != contra, "bot %s: %s" % ["contra a faixa" if contra else "a favor", "passa por fora" if contra else "usa a faixa"])

func _bots() -> void:
	var minutos := float(_arg("--minutos")) if _arg("--minutos") != "" else 3.0
	main.mira.sentar(false)
	carro.morto = true
	carro.renasce = 1e9
	carro.global_position = Vector3(0, -15, 0)
	var bots: Node = main.get_node("Bots")
	bots.mudar(["misto", "medio", "dificil", "ultra"][int(_arg("--bots")) % 4])
	await passos(5)
	var antes := {}
	var favor := 0
	var contra := 0
	var parado := {}
	var pior := 0.0
	var no_freio := 0.0
	for i in int(minutos * 3600.0):
		await physics_frame
		for b in main.combate.inimigos:
			var a: Array = antes.get(b, [0.0, 0.0])
			favor += 1 if b.turbo > 1.95 and a[0] <= 0.0 else 0
			contra += 1 if b.freio_seta > 0.0 and a[1] <= 0.0 else 0
			antes[b] = [b.turbo, b.freio_seta]
			parado[b] = 0.0 if b.morto or b.velocity.length() > 1.5 else parado.get(b, 0.0) + 1.0 / 60.0
			pior = maxf(pior, parado[b])
			if b.freio_seta > 0.0 and b.velocity.length() < 1.0:
				no_freio += 1.0 / 60.0
	var lista: Array = main.combate.metricas.linhas().filter(func(d): return d.nome != "Você")
	print("      semente %s %s: a favor %d, contra %d, maior parada %.1f s, parado no freio %.1f s, abates %d, distancia %.1f km" % [_arg("--bots"), bots.modo if "modo" in bots else "", favor, contra, pior, no_freio,
		lista.reduce(func(s, d): return s + d.abates, 0), lista.reduce(func(s, d): return s + d.distancia, 0.0) / 1000.0])
	ver(lista.all(func(d): return d.distancia > minutos * 250.0) and no_freio < 3.0, "bots rodam, ninguem preso na faixa")
	main.combate.metricas.zerar()
	print("FIM falhas=%d" % falhas)
	quit(1 if falhas else 0)
