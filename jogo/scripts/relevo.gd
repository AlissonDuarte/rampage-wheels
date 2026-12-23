## Mapa da arena 1: onde fica cada regiao, altura do chao e tipo de terreno.
## Coordenadas em metros; norte = -Z.
class_name Relevo
extends RefCounted

const RAIO_PAREDAO := 285.0
const ESTRADA_1 := 68.0
const ESTRADA_2 := 165.0
const ALTURA_MESA := 9.0
const LAGOA := Vector2(-38, 33)
const DUNAS := Vector2(150, 150)
const NEVE := Vector2(215, 0)
const LAMA := Vector2(0, 218)
const OASIS := Vector2(-142, 156)
const PLANALTO := Vector2(82, -218)
const PATIO := Vector2(-218, -10)
const CIDADE := Vector2(170, -139)
const CANION := Vector2(-138, -138)
const TUNEL := Vector2(0, -165)
const RIO := [Vector2(-320, 52), Vector2(-195, 72), Vector2(-128, 96), Vector2(-96, 142), Vector2(-82, 200), Vector2(-66, 320)]
const PARTIDAS := [Vector2(56, 246), Vector2(-232, -78), Vector2(-42, -243), Vector2(232, -82), Vector2(218, 108)]

static var _ruido: FastNoiseLite

static func ruido(x: float, z: float) -> float:
	if _ruido == null:
		_ruido = FastNoiseLite.new()
		_ruido.seed = 7
		_ruido.frequency = 0.02
	return _ruido.get_noise_2d(x, z)

## Distancia ate a beira da pista mais proxima (negativa em cima da pista).
static func estrada(p: Vector2) -> float:
	var r := p.length()
	var d := minf(absf(r - ESTRADA_1) - 5.0, absf(r - ESTRADA_2) - 6.0)
	for dir in [Vector2(1, 0), Vector2(0, 1), Vector2(-1, 0)]:
		d = minf(d, p.distance_to(dir * clampf(p.dot(dir), ESTRADA_1, ESTRADA_2)) - 5.0)
	return d

static func rio(p: Vector2) -> float:
	var d := INF
	for i in RIO.size() - 1:
		d = minf(d, p.distance_to(Geometry2D.get_closest_point_to_segment(p, RIO[i], RIO[i + 1])))
	return d

## Sobe o relevo sem tapar os buracos (agua) onde a elevacao e zero.
static func _erguer(h: float, elevacao: float) -> float:
	return h if elevacao <= 0.0 else maxf(h, elevacao)

static func altura(x: float, z: float) -> float:
	var p := Vector2(x, z)
	var r := p.length()
	var n := ruido(x, z)
	var h := n * 0.5

	# chao liso em volta das bocas do subterraneo
	var fora_x := maxf(maxf(Tuneis.AREA.position.x - x, x - Tuneis.AREA.end.x), 0.0)
	var fora_z := maxf(maxf(Tuneis.AREA.position.y - z, z - Tuneis.AREA.end.y), 0.0)
	h = lerpf(h, 0.0, smoothstep(8.0, 0.0, Vector2(fora_x, fora_z).length()))

	var peso := smoothstep(92.0, 55.0, p.distance_to(DUNAS))
	if peso > 0.0:
		h += peso * (sin((x * 0.6 + z * 0.8) * 0.2 + n * 3.0) * 2.4 + 1.6)

	h -= 1.5 * smoothstep(17.0, 6.0, p.distance_to(LAGOA) + ruido(z * 3.0, x * 3.0) * 4.0)
	h -= 1.6 * smoothstep(12.0, 5.0, rio(p) + ruido(z * 2.0, x * 2.0) * 3.0)
	h = lerpf(h, -0.25, smoothstep(40.0, 28.0, p.distance_to(LAMA)))
	# neve: montes fofos, lisos em volta do lago congelado
	var montes := maxf(ruido(x * 2.2, z * 2.2) + 0.1, 0.0) * 2.6 * smoothstep(17.0, 27.0, p.distance_to(Vector2(232, 24)))
	h = lerpf(h, montes, smoothstep(86.0, 68.0, p.distance_to(NEVE)))
	for plano in [[CIDADE, 88.0], [PATIO, 70.0], [CANION, 68.0]]:
		h = lerpf(h, 0.0, smoothstep(plano[1], plano[1] - 14.0, p.distance_to(plano[0])))

	# montanha central: rampas a leste, sul e oeste
	if r < 48.0:
		var ang := atan2(z, x)
		var rampa := 0.0
		for alvo in [0.0, PI * 0.5, PI]:
			rampa = maxf(rampa, smoothstep(0.55, 0.28, absf(angle_difference(ang, alvo))))
		var largura := lerpf(3.0, 27.0, rampa)
		var borda := 16.0 + ruido(x * 4.0, z * 4.0) * 2.0 * (1.0 - rampa)
		h = _erguer(h, ALTURA_MESA * clampf(1.0 - (r - borda) / largura, 0.0, 1.0))

	# mirante norte, no fim do viaduto, com rampa para leste
	var d_mirante := p.distance_to(Vector2(0, -94))
	h = _erguer(h, ALTURA_MESA * clampf(1.0 - (d_mirante - 9.0) / 3.0, 0.0, 1.0))
	if x >= 0.0 and x <= 42.0:
		var lado := clampf(1.0 - (absf(z + 94.0) - 6.0) / 3.0, 0.0, 1.0)
		h = _erguer(h, ALTURA_MESA * (1.0 - x / 42.0) * lado)

	h = lerpf(h, 0.0, smoothstep(5.0, 0.5, estrada(p)))

	# planalto do norte: rampas leste e oeste, barranco ao sul para saltar
	h = _erguer(h, 8.0 * clampf(1.0 - (p.distance_to(PLANALTO) - 28.0) / 3.0, 0.0, 1.0))
	var dx := absf(x - PLANALTO.x)
	if dx < 60.0:
		var lado := clampf(1.0 - (absf(z - PLANALTO.y) - 7.0) / 3.0, 0.0, 1.0)
		h = _erguer(h, 8.0 * clampf(1.0 - (dx - 24.0) / 34.0, 0.0, 1.0) * lado)

	for s in PARTIDAS:
		h = lerpf(h, 0.0, smoothstep(14.0, 8.0, p.distance_to(s)))

	var rb := r + ruido(x * 2.5, z * 2.5) * 8.0
	var muro := smoothstep(RAIO_PAREDAO - 3.0, RAIO_PAREDAO + 2.0, rb) * 7.0
	muro += smoothstep(RAIO_PAREDAO + 8.0, RAIO_PAREDAO + 13.0, rb) * 8.0
	return _erguer(h, muro)

## 0..1: quanto o ponto e area verde (oasis grande, margens do rio e da lagoa).
static func verde(p: Vector2) -> float:
	var n := ruido(p.x * 3.0, p.y * 3.0)
	var v := smoothstep(106.0, 82.0, p.distance_to(OASIS) + n * 18.0)
	v = maxf(v, smoothstep(36.0, 24.0, rio(p) + n * 9.0))
	return maxf(v, smoothstep(34.0, 24.0, p.distance_to(LAGOA) + n * 7.0))

## Marcas do terreno para o desenho do chao: r = neve, g = lama, b = vegetacao.
static func zona(x: float, z: float) -> Color:
	var p := Vector2(x, z)
	var n := ruido(x * 3.0, z * 3.0)
	var neve := smoothstep(82.0, 68.0, p.distance_to(NEVE) + n * 11.0)
	var lama := smoothstep(36.0, 29.0, p.distance_to(LAMA) + n * 9.0)
	return Color(neve, lama, verde(p), 1.0)

## Material do chao da arena 1 neste ponto, para pneus, tiros e som.
static func superficie(pos: Vector3, normal: Vector3) -> StringName:
	var p := Vector2(pos.x, pos.z)
	if pos.y < -0.5 and not Tuneis.em(p):
		return &"agua"
	if normal.y < 0.75:
		return &"rocha"
	if pos.y < 1.5 and estrada(p) < 0.0:
		return &"asfalto"
	var z := zona(p.x, p.y)
	if z.g > 0.5:
		return &"lama"
	if z.r > 0.5:
		return &"neve"
	return &"grama" if z.b > 0.5 else &"areia"

## Material de uma construcao da arena 1, deduzido pela forma da colisao e pela regiao do mapa.
static func superficie_do_corpo(corpo: Node3D) -> StringName:
	var forma: Shape3D
	for filho in corpo.get_children():
		if filho is CollisionShape3D:
			forma = filho.shape
			break
	var pos := corpo.global_position
	var p := Vector2(pos.x, pos.z)
	var na_neve := p.distance_to(NEVE) < 82.0
	if forma is ConcavePolygonShape3D:
		return &"terreno" if pos.is_zero_approx() else &"madeira" # rampas de salto
	if forma is CylinderShape3D:
		if na_neve and forma.radius >= 1.0:
			return &"neve" # boneco e montes
		return &"rocha" if is_equal_approx(forma.radius, 0.75) else &"madeira" # pilar da ponte; troncos
	if forma is BoxShape3D:
		if na_neve:
			return &"neve" # iglu
		if p.distance_to(PATIO) < 64.0:
			return &"metal" # contentores
		if pos.y < -1.0 and maxf(forma.size.x, forma.size.y) < 2.0:
			return &"madeira" # caixotes do subterraneo
	return &"rocha" # pedras, predios, ponte e tunel
