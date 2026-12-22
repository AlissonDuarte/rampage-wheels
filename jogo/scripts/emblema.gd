## Emblema de cada rank, desenhado por codigo (pecas de carro e do deserto). Cada tier tem silhueta e cor proprias:
## sucata = engrenagem quebrada, ferrugem = porca sextavada, cromo = calota, turbo = turbina, nitro = cilindro,
## inferno = pistao em chamas, lenda = roda alada, rei_da_poeira = coroa sobre a duna. Os riscos embaixo sao a divisao.
extends Control

const TIERS := ["sucata", "ferrugem", "cromo", "turbo", "nitro", "inferno", "lenda", "rei_da_poeira"]
const CORES := {
	"sucata": [Color("a59a8a"), Color("5b5348")], "ferrugem": [Color("e07b3c"), Color("7a3615")],
	"cromo": [Color("eef4fb"), Color("7d8da0")], "turbo": [Color("4fe0c8"), Color("0f6e68")],
	"nitro": [Color("6aa8ff"), Color("1c3f9e")], "inferno": [Color("ff6a3d"), Color("9c1313")],
	"lenda": [Color("ffd766"), Color("a86b0a")], "rei_da_poeira": [Color("d6a6ff"), Color("5a2a8c")],
}
const ESCURO := Color("17110c")

var tier := "sucata"
var divisao := 0

static func criar(t: String, d: int, r: Rect2) -> Control:
	var e: Control = load("res://scripts/emblema.gd").new()
	e.tier = t if CORES.has(t) else "sucata"
	e.divisao = clampi(d, 0, 3)
	e.position = r.position
	e.size = r.size
	e.mouse_filter = Control.MOUSE_FILTER_IGNORE
	e.name = "Emblema_" + e.tier
	return e

func _draw() -> void:
	var k := minf(size.x, size.y) / 100.0
	# desenho numa caixa de 100 x 100 centrada
	draw_set_transform(size * 0.5 - Vector2(50, 50) * k, 0.0, Vector2.ONE * k)
	var claro: Color = CORES[tier][0]
	var fundo: Color = CORES[tier][1]
	match tier:
		"sucata":
			var p := PackedVector2Array()
			for i in 32: # engrenagem com um dente arrancado
				var a := TAU * i / 32.0
				var raio := 42.0 if (i % 4) < 2 and not (i in [4, 5]) else 33.0
				p.append(Vector2(50, 46) + Vector2(cos(a), sin(a)) * raio)
			_forma(p, claro, fundo)
			_disco(Vector2(50, 46), 13, ESCURO)
			draw_polyline(PackedVector2Array([Vector2(58, 14), Vector2(52, 28), Vector2(59, 34)]), ESCURO, 4.0)
		"ferrugem":
			_forma(_regular(Vector2(50, 46), 43, 6, 0.0), claro, fundo)
			_disco(Vector2(50, 46), 19, ESCURO)
			draw_arc(Vector2(50, 46), 14, 0, TAU, 32, claro.darkened(0.2), 3.0, true)
			for p in [Vector2(30, 32), Vector2(70, 58), Vector2(62, 22)]:
				_disco(p, 3.5, fundo.darkened(0.3))
		"cromo":
			_disco(Vector2(50, 46), 43, ESCURO)
			_disco(Vector2(50, 46), 40, fundo)
			_disco(Vector2(50, 46), 34, claro)
			for i in 6:
				var a := TAU * i / 6.0 - PI * 0.5
				_disco(Vector2(50, 46) + Vector2(cos(a), sin(a)) * 21.0, 8.5, fundo.darkened(0.25))
			_disco(Vector2(50, 46), 9, fundo)
			draw_arc(Vector2(50, 46), 37, PI * 1.05, PI * 1.6, 20, Color.WHITE, 4.0, true)
		"turbo":
			_forma(PackedVector2Array([Vector2(50, 0), Vector2(96, 46), Vector2(50, 92), Vector2(4, 46)]), claro, fundo)
			_disco(Vector2(50, 46), 27, ESCURO)
			for i in 7:
				var a := TAU * i / 7.0
				var v := Vector2(cos(a), sin(a))
				draw_colored_polygon(PackedVector2Array([Vector2(50, 46) + v * 6, Vector2(50, 46) + v.rotated(0.15) * 25, Vector2(50, 46) + v.rotated(0.75) * 23]), claro)
			_disco(Vector2(50, 46), 7, Color.WHITE)
		"nitro":
			_forma(PackedVector2Array([Vector2(10, 6), Vector2(90, 6), Vector2(90, 52), Vector2(50, 92), Vector2(10, 52)]), claro, fundo)
			_forma(PackedVector2Array([Vector2(38, 30), Vector2(43, 23), Vector2(57, 23), Vector2(62, 30), Vector2(62, 70), Vector2(38, 70)]), Color.WHITE, Color("9fc4ff"))
			draw_rect(Rect2(44, 13, 12, 10), ESCURO)
			draw_colored_polygon(PackedVector2Array([Vector2(54, 33), Vector2(42, 51), Vector2(49, 51), Vector2(45, 65), Vector2(59, 45), Vector2(51, 45)]), fundo)
		"inferno":
			_forma(PackedVector2Array([Vector2(52, 0), Vector2(62, 22), Vector2(78, 12), Vector2(78, 34), Vector2(92, 46), Vector2(82, 72), Vector2(62, 90),
				Vector2(38, 90), Vector2(18, 72), Vector2(8, 46), Vector2(24, 30), Vector2(24, 12), Vector2(40, 24)]), claro, fundo)
			draw_rect(Rect2(33, 40, 34, 22), Color("ffe9b0"))
			for y in [44, 50]:
				draw_rect(Rect2(33, y, 34, 2.5), ESCURO)
			draw_rect(Rect2(45, 62, 10, 18), Color("ffe9b0"))
			_disco(Vector2(50, 80), 8, Color("ffe9b0"))
			_disco(Vector2(50, 80), 3, ESCURO)
		"lenda":
			for lado in [-1.0, 1.0]:
				for i in 3:
					var y := 24.0 + i * 15.0
					_forma(PackedVector2Array([Vector2(50 + lado * 20, y), Vector2(50 + lado * (50 - i * 6), y - 14), Vector2(50 + lado * (42 - i * 6), y + 8), Vector2(50 + lado * 20, y + 13)]), claro, fundo)
			_disco(Vector2(50, 46), 29, ESCURO)
			_disco(Vector2(50, 46), 25, Color("2d2a28"))
			_disco(Vector2(50, 46), 16, claro)
			_estrela(Vector2(50, 46), 13, fundo)
		"rei_da_poeira":
			_disco(Vector2(50, 46), 45, ESCURO)
			_disco(Vector2(50, 46), 42, fundo)
			_disco(Vector2(50, 46), 36, Color("2c1546"))
			draw_colored_polygon(PackedVector2Array([Vector2(16, 62), Vector2(32, 53), Vector2(46, 62), Vector2(66, 50), Vector2(84, 62), Vector2(74, 74), Vector2(50, 82), Vector2(26, 74)]), Color("e0a85a"))
			_forma(PackedVector2Array([Vector2(24, 52), Vector2(18, 18), Vector2(36, 33), Vector2(50, 8), Vector2(64, 33), Vector2(82, 18), Vector2(76, 52)]), Color("ffe38a"), Color("c8881a"))
			for p in [Vector2(18, 18), Vector2(50, 8), Vector2(82, 18)]:
				_disco(p, 5, claro)
	for i in divisao:
		var x := 50.0 + (i - (divisao - 1) * 0.5) * 19.0
		_forma(PackedVector2Array([Vector2(x, 82), Vector2(x + 8, 91), Vector2(x, 100), Vector2(x - 8, 91)]), Color("fff0b8"), Color("d99a1e"))

## Poligono com contorno escuro e degrade de cima para baixo.
func _forma(p: PackedVector2Array, cima: Color, baixo: Color) -> void:
	var y0 := INF
	var y1 := -INF
	for v in p:
		y0 = minf(y0, v.y)
		y1 = maxf(y1, v.y)
	var cores := PackedColorArray()
	for v in p:
		cores.append(cima.lerp(baixo, (v.y - y0) / maxf(y1 - y0, 1.0)))
	draw_polygon(p, cores)
	var borda := p.duplicate()
	borda.append(p[0])
	draw_polyline(borda, ESCURO, 3.0, true)

func _disco(c: Vector2, r: float, cor: Color) -> void:
	draw_circle(c, r, cor, true, -1.0, true)

func _regular(c: Vector2, r: float, n: int, giro: float) -> PackedVector2Array:
	var p := PackedVector2Array()
	for i in n:
		var a := TAU * i / n + giro
		p.append(c + Vector2(cos(a), sin(a)) * r)
	return p

func _estrela(c: Vector2, r: float, cor: Color) -> void:
	var p := PackedVector2Array()
	for i in 10:
		var a := TAU * i / 10.0 - PI * 0.5
		p.append(c + Vector2(cos(a), sin(a)) * (r if i % 2 == 0 else r * 0.45))
	draw_colored_polygon(p, cor)
