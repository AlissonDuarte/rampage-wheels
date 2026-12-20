## Teste de aceite dos ajustes do Buggy, Municao extra e Splash (BALANCEAMENTO_BUGGY.md).
## Uso: godot --headless --fixed-fps 60 --path jogo --script res://testes/balanceamento_buggy.gd
extends SceneTree

const Poderes := preload("res://scripts/poderes.gd")
const Carro := preload("res://scripts/carro.gd")
const Bot := preload("res://scripts/bot.gd")
const EfeitosPoder := preload("res://scripts/efeitos_poder.gd")
const Mira := preload("res://scripts/mira.gd")

var falhas := 0
var main: Node3D

func _initialize() -> void:
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	_rodar.call_deferred()

func ver(ok: bool, msg: String) -> void:
	print(("ok    " if ok else "FALHA ") + msg)
	if not ok:
		falhas += 1

func _fis(n: int) -> void:
	for i in n:
		await physics_frame

func _limpar_arena(combate: Node3D) -> void:
	combate.remover_alvos()
	main.carro.morto = true
	main.carro.renasce = 1e9
	main.carro.global_position = Vector3(0, -15, 0)

func _spawn_carro(combate: Node3D, modelo: int, pos: Vector3) -> CharacterBody3D:
	var c := Carro.new()
	c.arena = combate.arena
	c.combate = combate
	c.modelo = modelo
	c.global_position = pos
	combate.add_child(c)
	combate.inimigos.append(c)
	return c

func _rodar() -> void:
	await _fis(8)
	var combate: Node3D = main.combate
	var esf: Node = main.esferas_poder

	# 1) Distribuicao e respawn das esferas (8 vermelhas, 15 s; demais 25 s)
	var cont := {}
	for orb in esf.esferas:
		cont[orb.categoria] = int(cont.get(orb.categoria, 0)) + 1
	ver(esf.esferas.size() == 25 and int(cont.get("vermelho", 0)) == 8 and int(cont.get("azul", 0)) == 5 and int(cont.get("verde", 0)) == 6 and int(cont.get("roxo", 0)) == 5 and int(cont.get("dourado", 0)) == 1,
		"25 esferas: 8 vermelhas, 5 azuis, 6 verdes, 5 roxas, 1 dourada")
	ver(is_equal_approx(esf.ESPERA_VERMELHO, 15.0) and is_equal_approx(esf.ESPERA, 25.0),
		"respawn vermelha 15 s e demais 25 s")

	# 2) Sorteio ponderado da vermelha (50% normal, 85% com piedade)
	var rng := RandomNumberGenerator.new()
	rng.seed = 202612
	var m_norm := 0
	var m_pied := 0
	for _i in 2000:
		if Poderes.sortear(Poderes.VERMELHO, rng, false) == "municao_extra":
			m_norm += 1
		if Poderes.sortear(Poderes.VERMELHO, rng, true) == "municao_extra":
			m_pied += 1
	var p_norm := m_norm / 20.0
	var p_pied := m_pied / 20.0
	print("      sorteio municao_extra: normal=%.1f%% piedade=%.1f%%" % [p_norm, p_pied])
	ver(p_norm > 45.0 and p_norm < 55.0, "vermelha normal ~50%% municao_extra (%.1f%%)" % p_norm)
	ver(p_pied > 80.0 and p_pied < 90.0, "vermelha piedade ~85%% municao_extra (%.1f%%)" % p_pied)

	# 3) Constantes do Buggy, Mira e Bots
	var b_mod: Dictionary = Carro.MODELOS[0]
	ver(is_equal_approx(float(b_mod.tiro_vel), 80.0) and is_equal_approx(float(b_mod.alcance_tiro), 105.0),
		"Buggy tiro_vel=80 m/s e alcance_tiro=105 m")
	ver(is_equal_approx(float(Mira.DISPERSAO.Buggy.solta), 2.4) and is_equal_approx(float(Mira.DISPERSAO.Buggy.travada), 0.8) and is_equal_approx(float(Mira.DISPERSAO.Buggy.balanco), 0.7),
		"DISPERSAO.Buggy = 2,4 / 0,8 / 0,7")
	ver(is_equal_approx(Mira.TEMPO_TRAVA, 0.5) and is_equal_approx(Mira.TOLERANCIA_TRAVA, 0.35),
		"Mira TEMPO_TRAVA=0,5 s e TOLERANCIA_TRAVA=0,35 s")
	ver(is_equal_approx(float(Bot.DISTANCIA.missil), 40.0) and float(Bot.NIVEIS.facil.trava) < 0.0 and is_equal_approx(float(Bot.NIVEIS.medio.trava_t), 0.8) and is_equal_approx(float(Bot.NIVEIS.dificil.trava_t), 0.5) and is_equal_approx(float(Bot.NIVEIS.ultra.trava_t), 0.35),
		"Bot trava justa por nivel e distancia preferida missil 40 m")
	ver(is_equal_approx(EfeitosPoder.GRANADA_DANO, 60.0) and is_equal_approx(EfeitosPoder.GRANADA_RAIO, 6.0) and is_equal_approx(combate.FOGUETE_SPLASH_RAIO, 2.5),
		"Splash foguete raio=2,5 m e granada dano=60 raio=6,0 m")

	# 4) Municao extra restaura todas as armas (pente + reserva + zera recarga)
	_limpar_arena(combate)
	var base := Vector3(120.0, combate.arena.altura(120.0, 115.0) + 0.1, 115.0)
	var ok_mun := true
	for mod_i in 4:
		var c := _spawn_carro(combate, mod_i, base + Vector3(mod_i * 8.0, 0, 0))
		await _fis(2)
		var d: Dictionary = c.MODELOS[mod_i]
		for k in c._pente.size():
			c._pente[k] = 0
			c._reserva[k] = 0
			c._recarga[k] = 2.0
		c.municao = 0
		c.poder.guardar("municao_extra")
		c.usar_poder()
		await _fis(2)
		for k in c._pente.size():
			if c._pente[k] != int(d.municao) or c._reserva[k] != int(d.reserva) or c._recarga[k] != 0.0:
				ok_mun = false
		if c.municao != int(d.municao) * int(d.pentes):
			ok_mun = false
	ver(ok_mun, "municao_extra enche pente+reserva e zera recarga nos 4 carros")

	# 5) Curva de splash: nucleo 100%, borda 70%, fora 0, sem autodano, exclui direto
	_limpar_arena(combate)
	await _fis(2)
	var autor := _spawn_carro(combate, 0, base)
	var r_lat := float(Carro.MODELOS[2].raio_corpo) # Interceptador 1.15
	# pos de explosao a 0 m (nucleo), borda exata (2.5 m da lataria), fora (2.8 m da lataria)
	var c_nuc := _spawn_carro(combate, 2, base + Vector3(15, 0, 0))
	var c_bor := _spawn_carro(combate, 2, base + Vector3(30, 0, 0))
	var c_for := _spawn_carro(combate, 2, base + Vector3(45, 0, 0))
	var c_exc := _spawn_carro(combate, 2, base + Vector3(60, 0, 0))
	var c_fan := _spawn_carro(combate, 2, base + Vector3(75, 0, 0))
	var c_esc := _spawn_carro(combate, 2, base + Vector3(90, 0, 0))
	await _fis(3)
	c_fan.poder.guardar("fantasma")
	c_fan.usar_poder()
	c_esc.poder.guardar("escudo")
	c_esc.usar_poder()
	await _fis(2)
	var v_autor: float = autor.vida
	var v_nuc: float = c_nuc.vida
	var v_bor: float = c_bor.vida
	var v_for: float = c_for.vida
	var v_exc: float = c_exc.vida
	var v_fan: float = c_fan.vida
	var v_esc: float = c_esc.vida
	combate.aplicar_splash(autor.centro(), Vector3.UP, 2.5, 42.0, autor, "missil", null)
	combate.aplicar_splash(c_nuc.centro(), Vector3.UP, 2.5, 42.0, autor, "missil", null)
	combate.aplicar_splash(c_bor.centro() + Vector3(r_lat + 2.5, 0, 0), Vector3.UP, 2.5, 42.0, autor, "missil", null)
	combate.aplicar_splash(c_for.centro() + Vector3(r_lat + 2.9, 0, 0), Vector3.UP, 2.5, 42.0, autor, "missil", null)
	combate.aplicar_splash(c_exc.centro(), Vector3.UP, 2.5, 42.0, autor, "missil", c_exc)
	combate.aplicar_splash(c_fan.centro(), Vector3.UP, 2.5, 42.0, autor, "missil", null)
	combate.aplicar_splash(c_esc.centro(), Vector3.UP, 2.5, 42.0, autor, "missil", null)
	ver(is_equal_approx(autor.vida, v_autor), "splash sem autodano (AUTODANO=0)")
	ver(absf((v_nuc - c_nuc.vida) - 42.0) < 0.5, "splash no nucleo = 100%% (%.1f)" % (v_nuc - c_nuc.vida))
	ver(absf((v_bor - c_bor.vida) - 29.4) < 0.5, "splash na borda = 70%% (%.1f)" % (v_bor - c_bor.vida))
	ver(is_equal_approx(c_for.vida, v_for), "splash fora do raio = 0")
	ver(is_equal_approx(c_exc.vida, v_exc), "alvo de acerto direto nao leva splash em dobro")
	ver(is_equal_approx(c_fan.vida, v_fan), "fantasma ignora splash")
	ver(is_equal_approx(c_esc.vida, v_esc), "escudo absorve splash de 42")

	# 6) Tiro forte: +40% dano e raio x1,16 no splash
	autor.poder.guardar("tiro_forte")
	autor.usar_poder()
	await _fis(2)
	var v_tf: float = c_nuc.vida
	combate.aplicar_splash(c_nuc.centro() + Vector3(r_lat + 2.7, 0, 0), Vector3.UP, 2.5, 42.0, autor, "missil", null)
	ver(c_nuc.vida < v_tf, "tiro_forte aumenta raio do splash (2,5 -> 2,9 m; atingiu a 2,7 m)")
	var dano_tf: float = v_tf - c_nuc.vida
	ver(dano_tf > 40.0 and dano_tf < 45.0, "tiro_forte soma +40%% no splash (%.1f)" % dano_tf)

	# 7) Parede bloqueia splash
	var parede := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = Vector3(0.6, 6.0, 6.0)
	cs.shape = bx
	parede.add_child(cs)
	parede.global_position = c_for.centro() + Vector3(1.8, 0, 0)
	combate.add_child(parede)
	await _fis(3)
	var v_par: float = c_for.vida
	combate.aplicar_splash(c_for.centro() + Vector3(3.0, 0, 0), Vector3.UP, 6.0, 60.0, autor, "granada", null)
	ver(is_equal_approx(c_for.vida, v_par), "parede bloqueia splash")

	print("FIM falhas=%d" % falhas)
	quit(1 if falhas else 0)
