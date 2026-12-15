## Construcoes das regioes externas da arena. Cada funcao recebe a arena (a).
extends RefCounted

static func canion(a: Node3D) -> void:
	# paredes em coordenadas relativas ao centro do canion
	var paredes := [
		[Vector2(-50, -32), Vector2(-8, -32)], [Vector2(10, -52), Vector2(10, -14)], [Vector2(26, -30), Vector2(52, -30)],
		[Vector2(-32, -12), Vector2(-32, 30)], [Vector2(-14, 0), Vector2(26, 0)], [Vector2(42, -8), Vector2(42, 36)],
		[Vector2(-54, 46), Vector2(-16, 46), Vector2(-16, 20)], [Vector2(2, 20), Vector2(2, 52)],
		[Vector2(18, 20), Vector2(30, 36), Vector2(20, 54)], [Vector2(-52, -6), Vector2(-52, 24)],
	]
	for parede in paredes:
		for i in parede.size() - 1:
			var de: Vector2 = Relevo.CANION + parede[i]
			var ate: Vector2 = Relevo.CANION + parede[i + 1]
			var passos := int(de.distance_to(ate) / 3.6) + 1
			for k in passos + 1:
				var p := de.lerp(ate, float(k) / passos)
				if Relevo.estrada(p) < 5.0:
					continue
				var s: float = a._rng.randf_range(2.5, 3.0)
				a._pedra(Vector3(p.x, -1.5, p.y), Vector3(s, a._rng.randf_range(7.5, 10.5), s))
				a.marca(p, 3.0, Color("9c4a2c"))

static func cidade(a: Node3D) -> void:
	var cores := [Color("e8785a"), Color("5fb3c9"), Color("f2c14e"), Color("c98bd9"), Color("8fc97a"), Color("efe3cc")]
	var telhado := Formas.mat(Color("8a4a3c"))
	var vidro := Formas.mat(Color("35506b"), 0.2)
	var i := 0
	for gx in [-26, 0, 26]:
		for gz in [-26, 0, 26]:
			var p: Vector2 = Relevo.CIDADE + Vector2(gx, gz)
			i += 1
			if gx == 0 and gz == 0:
				continue # praca central
			if Relevo.estrada(p) < 10.0:
				continue
			var parede := Formas.mat(cores[i % cores.size()])
			var alt: float = a._rng.randf_range(7.0, 12.0)
			a.marca(p, 8.0, Color("6d5a66"))
			if gx == 0:
				# galpao atravessavel: esconderijo e atalho
				for lado in [-1.0, 1.0]:
					var pos := Vector3(p.x + lado * 6.5, 3.5, p.y)
					Formas.caixa(a, Vector3(1.0, 7.0, 15), parede, pos)
					Formas.corpo(a, Formas.forma_caixa(Vector3(1.0, 7.0, 15)), pos)
				Formas.caixa(a, Vector3(15, 0.8, 16), telhado, Vector3(p.x, 7.4, p.y))
				Formas.corpo(a, Formas.forma_caixa(Vector3(15, 0.8, 16)), Vector3(p.x, 7.4, p.y))
				continue
			var centro := Vector3(p.x, alt * 0.5, p.y)
			Formas.caixa(a, Vector3(13, alt, 13), parede, centro)
			Formas.corpo(a, Formas.forma_caixa(Vector3(13, alt, 13)), centro)
			Formas.caixa(a, Vector3(14, 0.8, 14), telhado, Vector3(p.x, alt + 0.4, p.y))
			var y := 2.6
			while y < alt - 1.5:
				Formas.caixa(a, Vector3(13.1, 1.2, 9), vidro, Vector3(p.x, y, p.y))
				Formas.caixa(a, Vector3(9, 1.2, 13.1), vidro, Vector3(p.x, y, p.y))
				y += 3.0
	for k in 14:
		var p: Vector2 = Relevo.CIDADE + Vector2(a._rng.randf_range(-7, 7), a._rng.randf_range(-7, 7))
		a.quebravel(p, k % 2 == 0)

static func patio(a: Node3D) -> void:
	var cores := [Color("d8453b"), Color("2c8fb8"), Color("e8a13a"), Color("4c9a6a"), Color("7a62b0")]
	# fileiras de contentores com passagens desencontradas
	var i := 0
	for fx in [-30, -15, 0, 15, 30]:
		for fz in [-30, -17, -4, 9, 22, 35]:
			i += 1
			if (i * 7 + int(fx)) % 4 == 0:
				continue
			var p: Vector2 = Relevo.PATIO + Vector2(fx, fz)
			if Relevo.estrada(p) < 6.0:
				continue
			var andares := 1 + (i * 5) % 3 % 2
			var cor := Formas.mat(cores[i % 5], 0.6)
			for n in andares:
				var pos := Vector3(p.x, 1.5 + n * 3.0, p.y)
				Formas.caixa(a, Vector3(4.2, 3.0, 10), cor, pos)
				for dz in [-3.4, -1.1, 1.1, 3.4]:
					Formas.caixa(a, Vector3(4.32, 2.7, 0.25), cor, pos + Vector3(0, 0, dz))
				Formas.corpo(a, Formas.forma_caixa(Vector3(4.3, 3.0, 10)), pos)
			a.marca(p, 4.0, cores[i % 5])
	for k in 12:
		a.quebravel(Relevo.PATIO + Vector2(-22.5 + (k % 4) * 15.0, a._rng.randf_range(-28, 30)), k % 2 == 0)

static func floresta(a: Node3D) -> void:
	var postos: Array[Vector2] = []
	while postos.size() < 80:
		var p: Vector2 = Relevo.OASIS + Vector2.from_angle(a._rng.randf() * TAU) * sqrt(a._rng.randf()) * 52.0
		if Relevo.estrada(p) < 4.0 or Relevo.rio(p) < 9.0:
			continue
		var livre := true
		for q in postos:
			if p.distance_to(q) < 7.0:
				livre = false
				break
		if livre:
			postos.append(p)
	var verde := [Formas.mat(Color("2e8f55")), Formas.mat(Color("4aa84f"))]
	for i in postos.size():
		var p := postos[i]
		var y := Relevo.altura(p.x, p.y)
		a._palmeira(Vector3(p.x, y - 0.2, p.y), a._rng.randf_range(6.0, 10.0))
		a.marca(p, 2.5, Color("3f8a4c"))
		if i % 2 == 0:
			# moita alta, sem colisao: da para se esconder atras ou dentro
			for k in 3:
				var q := p + Vector2(a._rng.randf_range(-2.5, 2.5), a._rng.randf_range(-2.5, 2.5))
				Formas.esfera(a, a._rng.randf_range(1.0, 1.8), verde[k % 2], Vector3(q.x, y + 0.7, q.y), Vector3(1, 0.85, 1), 8)
	a._capim(postos, 4.5, 10, 2.6, Color("6da04a"))

static func tunel(a: Node3D) -> void:
	var c := Relevo.TUNEL
	for lado in [-1.0, 1.0]:
		var pos := Vector3(c.x, 3.5, c.y + lado * 10.0)
		Formas.caixa(a, Vector3(40, 8, 4), a._mat_rocha, pos)
		Formas.corpo(a, Formas.forma_caixa(Vector3(40, 8, 4)), pos)
		for k in 8:
			a._pedra(Vector3(c.x - 17.5 + k * 5.0, -1.0, c.y + lado * 14.5), Vector3(4.0, a._rng.randf_range(8.0, 11.0), 4.0))
	# pedras nas bocas do tunel
	for x in [-21.0, 21.0]:
		for lado in [-1.0, 1.0]:
			a._pedra(Vector3(c.x + x, -1.0, c.y + lado * 12.0), Vector3(3.2, a._rng.randf_range(10.0, 12.5), 3.4))
			a._pedra(Vector3(c.x + x * 0.9, 9.0, c.y + lado * 8.0), Vector3(3.6, 3.0, 3.6), false)
	Formas.caixa(a, Vector3(40, 2.0, 24), a._mat_rocha, Vector3(c.x, 8.5, c.y))
	Formas.corpo(a, Formas.forma_caixa(Vector3(40, 2.0, 24)), Vector3(c.x, 8.5, c.y))
	for k in 14:
		var x: float = c.x + a._rng.randf_range(-17, 17)
		var z: float = c.y + a._rng.randf_range(-8, 8)
		var s: float = a._rng.randf_range(2.5, 5.0)
		a._pedra(Vector3(x, 9.5, z), Vector3(s, s * 0.9, s), false)
	for k in 5:
		Formas.esfera(a, 0.3, Formas.mat(Color("ffd27a"), 0.4, 3.0), Vector3(c.x - 16 + k * 8.0, 7.1, c.y))
	a.marca(c, 14.0, Color("9c4a2c"))

static func campo_aberto(a: Node3D) -> void:
	# coberturas espalhadas entre as regioes
	var feitas := 0
	while feitas < 75:
		var p: Vector2 = Vector2.from_angle(a._rng.randf() * TAU) * a._rng.randf_range(90.0, 268.0)
		if not a.livre(p, 8.0):
			continue
		feitas += 1
		var grande := feitas % 4 == 0
		for i in 3:
			var q: Vector2 = p + Vector2(a._rng.randf_range(-4, 4), a._rng.randf_range(-4, 4))
			var s: float = a._rng.randf_range(3.0, 4.6) if (grande and i == 0) else a._rng.randf_range(1.0, 2.4)
			a._pedra(Vector3(q.x, Relevo.altura(q.x, q.y) - s * 0.2, q.y), Vector3(s, s * a._rng.randf_range(0.9, 1.8), s))
		a.marca(p, 4.0, Color("b5663d"))
	var cactos := 0
	while cactos < 80:
		var p: Vector2 = Vector2.from_angle(a._rng.randf() * TAU) * a._rng.randf_range(80.0, 272.0)
		if a.livre(p, 3.0):
			cactos += 1
			a._cacto(Vector3(p.x, Relevo.altura(p.x, p.y) - 0.1, p.y), a._rng.randf_range(0.9, 1.7))
	var tufos := []
	while tufos.size() < 420:
		var p: Vector2 = Vector2.from_angle(a._rng.randf() * TAU) * sqrt(a._rng.randf()) * 275.0
		if p.length() > 24.0 and Relevo.estrada(p) > 3.0 and p.distance_to(Relevo.SAL) > 62.0 and p.distance_to(Relevo.LAMA) > 36.0:
			tufos.append(p)
	a._capim(tufos, 0.7, 9, 0.8, Color("8d9a4a"))
	# caixotes e tambores na beira das pistas
	for k in 24:
		var ang := TAU * k / 24.0 + 0.13
		var raio: float = Relevo.ESTRADA_2 + (10.0 if k % 2 == 0 else -10.0)
		var p := Vector2(cos(ang), sin(ang)) * raio
		if a.livre(p, 1.0):
			for i in 3:
				a.quebravel(p + Vector2(i * 2.2, a._rng.randf_range(-1, 1)), k % 3 != 0)

static func dinamica(a: Node3D) -> void:
	# [angulo em graus, raio] das faixas de turbo sobre as pistas
	for d in [[25, 68], [155, 68], [265, 68], [20, 165], [70, 165], [115, 165], [200, 165], [250, 165], [300, 165], [340, 165]]:
		var ang := deg_to_rad(float(d[0]))
		var p := Vector2(cos(ang), sin(ang)) * float(d[1])
		a.turbo(p, ang + PI * 0.5)
	# plataformas de mola: atalhos por cima das paredes
	for p in [Vector2(-138, -112), Vector2(-192, -4), Vector2(120, -152), Vector2(-30, 110), Vector2(105, 60), Vector2(-105, -30)]:
		a.mola(p)
	# saltos novos: [posicao, giro]
	for d in [[Vector2(0, 186), 0], [Vector2(96, 232), 180], [Vector2(36, 212), 90], [Vector2(-36, 224), -90], [Vector2(182, 14), 80], [Vector2(246, -10), -100], [Vector2(140, 118), 135], [Vector2(178, 170), -45], [Vector2(-118, 40), 90], [Vector2(112, -40), -90], [Vector2(-60, 130), 30], [Vector2(-200, 40), 0]]:
		a.salto(d[0], d[1])
