## Neo Shangai: os carros sobem e descem todas as rampas, usam os saltos e dao a volta no viaduto, na arena de verdade.
## godot --headless --fixed-fps 60 --path jogo --script res://testes/neo_fisica.gd -- --carro=0 --parte=rampas|saltos|viaduto|mapa
extends SceneTree

const L := preload("res://scripts/neo_shangai_layout.gd")
const Rede := preload("res://scripts/neo_shangai_rede.gd")
const Poderes := preload("res://scripts/poderes.gd")
const Superficies := preload("res://scripts/superficies.gd")

class Combate extends Node3D:
	var inimigos := []
	func eh_carro(_n: Object) -> bool: return false
	func alvo_para(_a, _b, _c, _d, _e = null) -> Node3D: return null

class Piloto extends Node:
	var t := {}
	func forca(q: String) -> float: return t.get(q, 0.0)

var arena: Node3D
var comb := Combate.new()
var modelo := 0
var falhas := 0

func _initialize() -> void:
	_rodar.call_deferred()

func ver(ok: bool, texto: String) -> void:
	print("ok    " if ok else "FALHA ", texto)
	falhas += 0 if ok else 1

func _carro(p: Vector3, d: Vector3, v: float) -> CharacterBody3D:
	var c: CharacterBody3D = load("res://scripts/carro.gd").new()
	c.arena = arena
	c.combate = comb
	c.piloto = Piloto.new()
	c.modelo = modelo
	c.position = p + Vector3.UP * 0.05
	c.rotation.y = atan2(-d.x, -d.z)
	root.add_child(c)
	c.velocity = d * v
	c.velocidade = v
	c.piloto.t["acelerar"] = 1.0
	return c

func _rumo(c: Node3D, alvo: Vector3) -> void:
	var l: Vector3 = c.global_transform.affine_inverse() * alvo
	var g := clampf(atan2(l.x, -l.z) * 3.0, -1.0, 1.0)
	c.piloto.t["direita"] = maxf(g, 0.0)
	c.piloto.t["esquerda"] = maxf(-g, 0.0)

## Todos de uma vez, cada um na sua linha reta a->d; acaba ao passar de "ate" ou, se freia, ao parar depois do pulo.
func _correr(ts: Array, quadros: int) -> void:
	for i in quadros:
		if ts.all(func(t): return t.ok):
			break
		await physics_frame
		for t in ts:
			if t.ok:
				continue
			var c: CharacterBody3D = t.c
			t.n += 1
			var s: float = (c.global_position - t.a).dot(t.d)
			t.lado = maxf(t.lado, absf((c.global_position - t.a).cross(t.d).y))
			if c.is_on_floor():
				if t.ar > t.armax:
					t.armax = t.ar
					t.pouso = c.global_position
				t.ar = 0.0
			else:
				t.ar += 1.0 / 60.0
			_rumo(c, t.a + t.d * (s + 12.0))
			if t.freia and t.armax > 0.35 and c.is_on_floor():
				c.piloto.t["acelerar"] = 0.0
				c.piloto.t["frear"] = 1.0
				t.ok = c.velocity.length() < 1.0
			elif s > t.ate:
				t.ok = true
	for t in ts:
		t.y = t.c.global_position.y
		t.fim = t.c.global_position
		t.c.queue_free()
	for i in 3:
		await physics_frame

func _corrida(id: String, a: Vector3, d: Vector3, v: float, ate: float, freia := false) -> Dictionary:
	return {"id": id, "c": _carro(a, d, v), "a": a, "d": d, "ate": ate, "n": 0, "ar": 0.0, "armax": 0.0, "lado": 0.0, "pouso": Vector3.ZERO, "freia": freia, "ok": false}

func _rodar() -> void:
	var parte := "mapa"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--carro="):
			modelo = int(a.get_slice("=", 1))
		elif a.begins_with("--parte="):
			parte = a.get_slice("=", 1)
	arena = load("res://scripts/arena_neo_shangai.gd").new()
	arena.so_fisica = true
	root.add_child(arena)
	root.add_child(comb)
	await physics_frame
	await physics_frame
	await call("_" + parte)
	print("FIM falhas=%d" % falhas)
	quit(1 if falhas else 0)

func _rampas() -> void:
	var nome: String = load("res://scripts/carro.gd").MODELOS[modelo].nome
	for modo in ["parado", "embalado", "desce"]:
		var ts := []
		for r in L.RAMPAS:
			var a := Vector3(r.de[0], r.de[2], r.de[1])
			var e := Vector3(r.ate[0], r.ate[2], r.ate[1])
			var d := Vector3(e.x - a.x, 0, e.z - a.z).normalized()
			match modo:
				"parado": ts.append(_corrida(r.id, a + d * 3.0 + Vector3.UP * 0.4, d, 0.0, r.comp + 6.0))
				"embalado": ts.append(_corrida(r.id, a - d * 2.0, d, 28.0, r.comp + 8.0))
				"desce": ts.append(_corrida(r.id, e - d * 2.0, -d, 5.0, r.comp + 4.0))
		await _correr(ts, 900)
		var ruins := []
		for i in ts.size():
			var t: Dictionary = ts[i]
			var quer: float = L.RAMPAS[i].de[2] if modo == "desce" else L.RAMPAS[i].ate[2]
			if not t.ok or absf(t.y - quer) > 1.5 or t.lado > 3.0:
				ruins.append("%s y=%.1f lado=%.1f t=%.1f fim=%s" % [t.id, t.y, t.lado, t.n / 60.0, t.fim])
		var pior: float = ts.map(func(t): return t.n / 60.0).max()
		var ar: float = ts.map(func(t): return t.armax).max()
		ver(ruins.is_empty(), "%s, 14 rampas, %s: ate %.1f s, no ar ate %.2f s %s" % [nome, modo, pior, ar, ruins])

func _saltos() -> void:
	var nome: String = load("res://scripts/carro.gd").MODELOS[modelo].nome
	for v in [15.0, 20.0, 30.0, 45.0]:
		var ts := []
		for s in L.SALTOS:
			var d := Vector3(s.dir[0], 0, s.dir[1])
			ts.append(_corrida(s.id, Vector3(s.centro[0], s.y, s.centro[1]) - d * 14.0, d, v, 200.0, true))
		await _correr(ts, 700)
		var ruins := []
		for i in ts.size():
			var s: Dictionary = L.SALTOS[i]
			var t: Dictionary = ts[i]
			var p := Vector2(t.pouso.x, t.pouso.z)
			var c: Array = s.corredor
			var folga := 4.0
			var dentro: bool = p.x >= c[0] - folga and p.x <= c[1] + folga and p.y >= c[2] - folga and p.y <= c[3] + folga
			var sobe: bool = s.id in ["J1", "J4"] and v >= 20.0
			if not t.ok or not dentro or (sobe and absf(t.pouso.y - 8.0) > 0.6):
				ruins.append("%s ok=%s pouso=%s fim=%s ar=%.2f" % [s.id, t.ok, t.pouso, t.fim, t.armax])
		ver(ruins.is_empty(), "%s, saltos e quedas a %d m/s: no ar ate %.1f s %s" % [nome, v, ts.map(func(t): return t.armax).max(), ruins])

func _viaduto() -> void:
	var nome: String = load("res://scripts/carro.gd").MODELOS[modelo].nome
	for lado in [1, -1]:
		var c := _carro(Rede.ponto_do_anel(0.0), Vector3(lado, 0, 0), 25.0)
		await physics_frame
		var andou := 0.0
		var antes := atan2(c.global_position.z, c.global_position.x)
		var desvio := 0.0
		var n := 0
		var k0 := 0
		while n < 6000 and andou < TAU and c.global_position.y > 14.0:
			await physics_frame
			n += 1
			var p := c.global_position
			var h := atan2(p.z, p.x)
			andou += absf(angle_difference(antes, h))
			antes = h
			desvio = maxf(desvio, absf(Rede.dist_anel(Vector2(p.x, p.z))))
			# 18 m adiante sobre a linha central
			var melhor := INF
			var perto := k0
			for k in range(perto - 8, perto + 9):
				var q := Rede.ponto_do_anel(k / 400.0)
				var dd := q.distance_squared_to(p)
				if dd < melhor:
					melhor = dd
					k0 = k
			_rumo(c, Rede.ponto_do_anel(k0 / 400.0 + lado * 18.0 / 2210.0))
		ver(andou >= TAU and desvio < 7.5, "%s, volta no viaduto (%s): %.0f s, desvio %.1f m" % [nome, "horario" if lado > 0 else "contra", n / 60.0, desvio])
		c.queue_free()
		for i in 3:
			await physics_frame

func _bate(de: Vector3, ate: Vector3) -> Dictionary:
	return arena.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(de, ate))

func _por_baixo(p: Vector3) -> bool:
	return arena._pecas.any(func(q): return arena._dentro(q, Vector2(p.x, p.z)) >= 0.0 and absf(arena._topo(q, Vector2(p.x, p.z)) - q.esp - p.y) < 0.02)

## Contas da arena (altura_em, abrigo, niveis) contra a colisao de verdade, e a rede de caminhos dos bots.
func _mapa() -> void:
	var ruins := []
	var testes := 0
	for x in range(-420, 421, 12):
		for z in range(-420, 421, 12):
			if absi(x) + absi(z) > 680:
				continue
			for y in [0.5, 8.5, 16.5]:
				var bate := _bate(Vector3(x + 0.37, y + 0.4, z + 0.41), Vector3(x + 0.37, -1.0, z + 0.41))
				if bate.is_empty() or bate.normal.y < 0.9 or bate.collider.get_meta("superficie", &"") == &"rocha":
					continue
				var corpo: Node3D = bate.collider
				if Superficies.de(bate, false) == &"metal" and corpo.get_meta("superficie", &"") == &"" or bate.normal.dot(Vector3.UP) > 0.9 and _por_baixo(bate.position):
					continue # rampa de salto ou o fundo de uma laje
				if corpo.get_meta("superficie", &"") == &"metal" and not arena._pecas.any(func(q): return absf(arena._topo(q, Vector2(x + 0.37, z + 0.41)) - bate.position.y) < 0.05):
					continue # conteiner, salto
				var conta: float = arena.altura_em(x + 0.37, z + 0.41, bate.position.y)
				if conta > y + 0.35: # o raio nasceu dentro da rampa
					continue
				testes += 1
				if absf(conta - bate.position.y) > 0.12:
					ruins.append([bate.position, conta])
	ver(ruins.is_empty() and testes > 5000, "altura_em bate com o chao em %d pontos %s" % [testes, ruins.slice(0, 4)])
	ver(arena.terreno_em(Vector3(0, 0, 100)) == Superficies.PISO_MOLHADO and arena.terreno_em(Vector3(300, 16, 60)) == Superficies.PISO_MOLHADO, "rua e viaduto molhados")
	ver(arena.terreno_em(Vector3(300, 0, 60)).y == 11.0 and arena.superficie(Vector3(300, 0, 60), Vector3.UP) == &"asfalto", "embaixo do viaduto: seco")
	ver(arena.terreno_em(Vector3(292, 0, 60)).y > 10.4 and arena.terreno_em(Vector3(292, 0, 60)).y < 10.9, "a beira do teto mistura os dois")
	ver(Superficies.de(_bate(Vector3(-100, 9, -50), Vector3(-100, 7, -50)), false) == &"metal", "passarela de metal")
	# largadas
	var bases: Array = arena.pontos_de_partida()
	var perto := INF
	var no_chao := 0
	for i in bases.size():
		for j in i:
			perto = minf(perto, bases[i].origin.distance_to(bases[j].origin))
		var b := _bate(bases[i].origin + Vector3.UP * 0.3, bases[i].origin + Vector3.DOWN * 4.0)
		var livre := _bate(bases[i].origin, bases[i].origin - bases[i].basis.z * 20.0).is_empty()
		no_chao += 1 if not b.is_empty() and absf(bases[i].origin.y - b.position.y - 1.0) < 0.2 and livre else 0
	ver(bases.size() == 10 and no_chao == 10 and perto > 40.0, "10 largadas no chao com a frente livre, a %.0f m ou mais" % perto)
	var orbes: Array = arena.esferas_de_poder()
	var ouro := orbes.filter(func(o): return o.categoria == Poderes.DOURADO).size()
	var ar := 0
	for o in orbes:
		var h: float = o.base.y - arena.altura_em(o.base.x, o.base.z, o.base.y)
		ar += 1 if h > 1.5 and h < 3.6 else 0
	ver(orbes.size() == 30 and ar == 30, "30 esferas ao alcance do carro (%d douradas)" % ouro)
	# caminhos
	var rede: RefCounted = Rede.pegar()
	var t0 := Time.get_ticks_msec()
	var n := 0
	var sem := []
	for i in range(0, rede.pontos.size(), 23):
		for alvo in [Vector3(0, 0, 60), Vector3(300, 16, 0), Vector3(-180, 8, 100), Vector3(420, 0, 0), Vector3(-34, 0, 207.75)]:
			if not rede.salto[i]:
				n += 1
				if rede.caminho(rede.pontos[i], alvo, false).is_empty() or rede.caminho(alvo, rede.pontos[i], false).is_empty():
					sem.append([rede.pontos[i], alvo])
	ver(sem.is_empty() and n > 100, "rede de %d pontos ligada nos dois sentidos sem saltos: %d rotas, %.1f ms cada %s" % [rede.pontos.size(), n * 2, (Time.get_ticks_msec() - t0) / (n * 2.0), sem.slice(0, 5)])
	var preso := []
	for i in rede.pontos.size():
		for j in rede.astar.get_point_connections(i):
			if j < i and rede.astar.are_points_connected(j, i, false) and not rede.salto[i] and not rede.salto[j]:
				var a: Vector3 = rede.pontos[i] + Vector3.UP * 1.3
				var b: Vector3 = rede.pontos[j] + Vector3.UP * 1.3
				var lado := (b - a).normalized().cross(Vector3.UP) * 1.6
				for s in [-lado, lado]:
					var bate := _bate(a + s, b + s)
					if bate and bate.normal.y < 0.6:
						preso.append([rede.pontos[i], rede.pontos[j]])
						break
	ver(preso.is_empty(), "nenhuma ligacao atravessa parede %s" % [preso.slice(0, 6)])
