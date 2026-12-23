@tool
## Arena 2, "Fábrica Colapsada": fábrica militar em ruínas dentro de um paredão octogonal. Montada por codigo, como a
## arena 1, de quem herda o que e comum (esferas, rampas, caixotes, setas, luz). Norte = -z. Chao plano em y = 0.
extends "res://scripts/arena.gd"

const APOTEMA := 125.0 # centro ate o meio de cada lado do paredao
const ANGULOS_RAMPA := [30.0, 90.0, 150.0, 225.0, 315.0] # graus; 90 = sul, 270 = torre ao norte
const RAIO_RAMPA := 86.0
const RAIO_PARTIDA := 115.0
const ALTURA_TORRE := 6.0
const FOLGA := 2.6 # m: meia largura de um carro, para as rotas dos bots

var _blocos: Array = [] # obstaculos no chao: [centro, meio tamanho, giro]
var _rotas := AStar2D.new()

var _m := {}

func _ready() -> void:
	_rng.seed = 2027
	_mat_rocha = _material("rocha", {"rocha_t": "rocha_cor", "rocha_n": "rocha_normal", "cascalho": "cascalho_cor"})
	for i in 6:
		var m := Formas.rocha(100 + i)
		_rochas.append(m)
		_formas_rocha.append(m.create_convex_shape())
	_veg = Vegetacao.new(self)
	_m = {
		"concreto": Formas.mat(Color("b9a58c")), "concreto2": Formas.mat(Color("8f7f6d")),
		"ferrugem": Formas.mat(Color("a2562f"), 0.7), "tijolo": Formas.mat(Color("9c6347")),
		"metal": Formas.mat(Color("5d6068"), 0.5), "escuro": Formas.mat(Color("34343a"), 0.6),
		"amarelo": Formas.mat(Color("e0a92a"), 0.6), "queimado": Formas.mat(Color("2a2523"), 0.9),
		"fogo": Formas.mat(Color("ff8a2a"), 0.5, 2.4),
	}
	_ambiente()
	_terreno()
	_estrada()
	_paredao()
	_torre_de_controle()
	_predios()
	_obstaculos()
	_centro()
	_saltos()
	_fora()
	_bases()
	_baloes_magicos()
	_veg.fechar()
	_montar_rotas()
	_juntar_malhas(self, 75.0)
	_limitar_visao(self)

# ---------------------------------------------------------------- o que o jogo pergunta a arena

func altura(_x: float, _z: float) -> float:
	return 0.0

func raio() -> float:
	return APOTEMA + 3.0

func tocaias() -> Array[Vector3]:
	return []

func raios_de_ronda() -> Array:
	return [42.0, 80.0]

func superficie_do_corpo(_corpo: Node3D) -> StringName:
	return &"rocha"

func terreno_em(pos: Vector3) -> Vector2:
	var r := Vector2(pos.x, pos.z).length()
	return Vector2(1.15, 11.0) if pos.y < 0.6 and absf(r - 74.0) < 6.0 else Vector2(1.0, 9.0)

func superficie(pos: Vector3, normal: Vector3) -> StringName:
	if normal.y < 0.75:
		return &"rocha"
	return &"asfalto" if pos.y > 0.6 or absf(Vector2(pos.x, pos.z).length() - 74.0) < 6.0 else &"areia"

func pontos_de_partida() -> Array[Transform3D]:
	var lista: Array[Transform3D] = []
	for a in ANGULOS_RAMPA:
		var p := _polar(a, RAIO_PARTIDA)
		lista.append(Transform3D(Basis(Vector3.UP, atan2(p.x, p.y)), Vector3(p.x, 1.0, p.y)))
	return lista

func _cor_mapa(p: Vector2) -> Color:
	if _fora_do_octogono(p, 0.0):
		return Color(0, 0, 0, 0)
	for b in _blocos:
		var q := _local(b, p)
		if absf(q.x) <= b[1].x and absf(q.y) <= b[1].y:
			return Color("6b4436")
	return Color("4a4652") if absf(p.length() - 74.0) < 6.0 else Color("cf9a6a")

func ponto_de_ronda() -> Vector3:
	var p := _rotas.get_point_position(randi() % _rotas.get_point_count())
	return Vector3(p.x, 0, p.y)

## Proximo ponto para ir de "de" ate "ate" sem bater: o proprio destino se o caminho esta livre.
func desvio(de: Vector2, ate: Vector2) -> Vector2:
	if caminho_livre(de, ate):
		return ate
	var a := _no_visivel(de)
	var b := _no_visivel(ate)
	if a < 0 or b < 0:
		return ate
	var pontos := _rotas.get_point_path(a, b)
	for k in range(pontos.size() - 1, -1, -1):
		if caminho_livre(de, pontos[k]):
			return pontos[k]
	return ate

func caminho_livre(de: Vector2, ate: Vector2) -> bool:
	for b in _blocos:
		var meio: Vector2 = b[1] + Vector2.ONE * FOLGA
		var p := _local(b, de)
		if absf(p.x) <= meio.x and absf(p.y) <= meio.y:
			continue # ja encostado: o desvio de perto cuida
		var q := _local(b, ate)
		if AABB(Vector3(-meio.x, -1, -meio.y), Vector3(meio.x * 2.0, 2, meio.y * 2.0)).intersects_segment(Vector3(p.x, 0, p.y), Vector3(q.x, 0, q.y)) != null:
			return false
	return true

# ---------------------------------------------------------------- geometria de apoio

static func _polar(graus: float, raio: float) -> Vector2:
	return Vector2.from_angle(deg_to_rad(graus)) * raio

static func _fora_do_octogono(p: Vector2, folga: float) -> bool:
	for k in 8:
		if p.dot(Vector2.from_angle(TAU * k / 8.0)) > APOTEMA - folga:
			return true
	return false

static func _local(b: Array, p: Vector2) -> Vector2:
	var d: Vector2 = p - b[0]
	var c := cos(b[2])
	var s := sin(b[2])
	return Vector2(d.x * c - d.y * s, d.x * s + d.y * c)

## Caixa solida (barra carro e tiro). "giro" em radianos; "base" e a altura do pe.
func _bloco(p: Vector2, tam: Vector3, giro: float, mat: Material, base := 0.0, superficie := &"rocha") -> void:
	var pos := Vector3(p.x, base + tam.y * 0.5, p.y)
	var rot := Vector3(0, giro, 0)
	Formas.caixa(self, tam, mat, pos, rot)
	Formas.corpo(self, Formas.forma_caixa(tam), pos, rot).set_meta("superficie", superficie)
	if base < 1.0:
		_blocos.append([p, Vector2(tam.x, tam.z) * 0.5, giro])

## Cilindro solido (silos, tanques, chamines).
func _silo(p: Vector2, raio: float, alt: float, mat: Material) -> void:
	var pos := Vector3(p.x, alt * 0.5, p.y)
	Formas.cilindro(self, raio, raio, alt, mat, pos, Vector3.ZERO, 16)
	Formas.cilindro(self, 0.2, raio * 1.05, raio * 0.5, _m.metal, pos + Vector3(0, alt * 0.5 + raio * 0.25, 0), Vector3.ZERO, 16)
	for y in [1.2, alt * 0.55, alt - 0.6]:
		Formas.cilindro(self, raio * 1.04, raio * 1.04, 0.5, _m.escuro, Vector3(p.x, y, p.y), Vector3.ZERO, 16)
	Formas.corpo(self, Formas.forma_cilindro(raio, alt), pos).set_meta("superficie", &"metal")
	_blocos.append([p, Vector2.ONE * raio, 0.0])

# ---------------------------------------------------------------- pecas que reagem

const VOLTA := {"barricada": 30.0, "barril": 25.0, "carga": 20.0} # s ate voltar
const VIDA := {"barricada": 120.0, "barril": 1.0, "carga": 90.0}
const RAIO_FOGO := 8.0 # m em volta do destroco central
const DANO_FOGO := 40.0 # por segundo; o fogo nunca mata, deixa com 1 de vida
const RAIO_BARRIL := 9.0
const DANO_BARRIL := 180.0
const DANO_BATIDA := 60.0 # em quem estoura o barril batendo

var _pecas: Array = [] # indices em _quebraveis das pecas com regra propria
var _carros := {} # carro -> ultimo instante visto, para nada reaparecer em cima de alguem

## Peca: [no visivel enquanto inteira, posicao, volta em, dados]. Entra em _quebraveis para ir no snapshot online.
func _peca(tipo: String, p: Vector2, formas: Array) -> Node3D:
	var n := Node3D.new()
	n.position = Vector3(p.x, 0, p.y)
	add_child(n)
	var dados := {"tipo": tipo, "vida": VIDA[tipo], "formas": formas}
	_pecas.append(_quebraveis.size())
	_quebraveis.append([n, p, 0.0, dados])
	return n

## Corpo solido que pertence a ultima peca criada.
func _solido(pai: Node3D, forma: Shape3D, pos: Vector3, rot: Vector3, superficie: StringName) -> CollisionShape3D:
	var corpo := Formas.corpo(pai, forma, pos, rot)
	corpo.set_meta("superficie", superficie)
	corpo.set_meta("peca", _quebraveis.size() - 1)
	return corpo.get_child(0)

func _barricada(p: Vector2, giro: float) -> void:
	var formas: Array = []
	var n := _peca("barricada", p, formas)
	Formas.caixa(n, Vector3(9.0, 1.7, 1.6), _m.concreto2, Vector3(0, 0.85, 0), Vector3(0, giro, 0))
	for k in 3:
		Formas.caixa(n, Vector3(1.2, 0.5, 1.7), _m.amarelo, Vector3(0, 1.45, 0) + Vector3(cos(giro), 0, -sin(giro)) * (k - 1) * 3.0, Vector3(0, giro, 0))
	formas.append(_solido(n, Formas.forma_caixa(Vector3(9.0, 1.7, 1.6)), Vector3(0, 0.85, 0), Vector3(0, giro, 0), &"rocha"))
	_blocos.append([p, Vector2(4.5, 0.8), giro])

func _barril(p: Vector2) -> void:
	var formas: Array = []
	var n := _peca("barril", p, formas)
	Formas.cilindro(n, 0.75, 0.75, 1.7, Formas.mat(Color("d8453b"), 0.45), Vector3(0, 0.85, 0))
	for y in [0.35, 1.35]:
		Formas.cilindro(n, 0.8, 0.8, 0.16, _m.amarelo, Vector3(0, y, 0))
	formas.append(_solido(n, Formas.forma_cilindro(0.75, 1.7), Vector3(0, 0.85, 0), Vector3.ZERO, &"metal"))

## Conteiner pendurado no guindaste: atirando nele, cai e fecha a passagem por um tempo.
func _carga(p: Vector2) -> void:
	var formas: Array = []
	var n := _peca("carga", p, formas)
	Formas.caixa(n, Vector3(0.25, 4.0, 0.25), _m.escuro, Vector3(0, 11.8, 0))
	Formas.caixa(n, Vector3(10.0, 3.4, 4.0), _m.ferrugem, Vector3(0, 8.1, 0))
	formas.append(_solido(n, Formas.forma_caixa(Vector3(10.0, 3.4, 4.0)), Vector3(0, 8.1, 0), Vector3.ZERO, &"metal"))
	var caido := Node3D.new()
	caido.position = n.position
	caido.visible = false
	add_child(caido)
	Formas.caixa(caido, Vector3(10.0, 3.4, 4.0), _m.ferrugem, Vector3(0, 1.7, 0))
	var chao := Formas.corpo(caido, Formas.forma_caixa(Vector3(10.0, 3.4, 4.0)), Vector3(0, 1.7, 0))
	chao.set_meta("superficie", &"metal")
	_quebraveis.back()[3].caido = caido
	_quebraveis.back()[3].chao = chao.get_child(0)

## Tiro numa peca (so quem manda na partida chama).
func atingir_peca(i: int, dano: float, autor: Node3D, combate: Node) -> void:
	var q: Array = _quebraveis[i]
	if not q[0].visible:
		return
	q[3].vida -= dano
	if q[3].vida <= 0.0:
		_partir(q, autor, combate)

func _partir(q: Array, autor: Node3D, combate: Node) -> void:
	q[0].visible = false
	q[2] = Time.get_ticks_msec() / 1000.0 + VOLTA[q[3].tipo]
	_ajustar(q)
	if q[3].tipo == "barricada":
		_estilhacar(q[0].position)
		combate.som.tocar("impacto_rocha", q[0].position)
	elif q[3].tipo == "carga":
		combate.explodir(q[0].position + Vector3.UP, 1.2) # baque e poeira (vai tambem para o online)
	elif q[3].tipo == "barril":
		var pos: Vector3 = q[0].position + Vector3.UP
		combate.explodir(pos, 2.2)
		combate.aplicar_splash(pos, Vector3.UP, RAIO_BARRIL, DANO_BARRIL, autor, "missil")

## A colisao acompanha o que esta a vista (o online so manda o que esta partido).
func _ajustar(q: Array) -> void:
	var inteira: bool = q[0].visible
	for f in q[3].formas:
		f.disabled = not inteira
	if q[3].has("caido"):
		q[3].caido.visible = not inteira
		q[3].chao.disabled = inteira

func _physics_process(_delta: float) -> void:
	if Engine.is_editor_hint():
		return
	for i in _pecas:
		_ajustar(_quebraveis[i])

func interagir(carro: CharacterBody3D) -> void:
	super(carro)
	var combate: Node = carro.combate
	if combate == null:
		return
	var remoto: bool = combate.autoridade_remota # o cliente so antecipa a batida na barricada, senao o carro trava nela
	var agora := Time.get_ticks_msec() / 1000.0
	_carros[carro] = agora
	var p := Vector2(carro.global_position.x, carro.global_position.z)
	var rapido := Vector2(carro.velocity.x, carro.velocity.z).length()
	for i in _pecas:
		var q: Array = _quebraveis[i]
		if q[0].visible:
			if q[3].tipo == "carga" or carro.global_position.y > 2.5 or (remoto and q[3].tipo == "barril"):
				continue
			# batida: barril estoura no toque; barricada so cede com velocidade
			var meio: Vector2 = Vector2(4.5, 0.8) if q[3].tipo == "barricada" else Vector2(0.75, 0.75)
			var giro: float = q[3].formas[0].get_parent().rotation.y
			var l := _local([q[1], meio, giro], p)
			var perto := Vector2(maxf(absf(l.x) - meio.x, 0.0), maxf(absf(l.y) - meio.y, 0.0)).length()
			if perto < carro.MODELOS[carro.modelo].raio_corpo + 0.6 and (q[3].tipo == "barril" or rapido > 9.0):
				_partir(q, carro, combate)
				if q[3].tipo == "barril": # o splash poupa o autor: quem bate leva aqui
					carro.receber(maxf(minf(DANO_BATIDA, carro.vida - 1.0), 0.0))
		elif not remoto and agora > q[2] and _livre_de_carros(q[1], agora):
			q[0].visible = true
			q[3].vida = VIDA[q[3].tipo]
	if not remoto and p.length() < RAIO_FOGO and carro.global_position.y < 3.0 and not carro.morto and not Poderes.esta_fantasma(carro):
		var dano: float = minf(DANO_FOGO / Engine.physics_ticks_per_second, carro.vida - 1.0)
		if dano > 0.0:
			carro.receber(dano)
			combate._arder(carro)

func _livre_de_carros(p: Vector2, agora: float) -> bool:
	for c in _carros.keys():
		if not is_instance_valid(c):
			_carros.erase(c)
		elif agora - _carros[c] < 0.5 and Vector2(c.global_position.x, c.global_position.z).distance_to(p) < 9.0:
			return false
	return true

# ---------------------------------------------------------------- construcao

func _terreno() -> void:
	var chao := PlaneMesh.new()
	chao.size = Vector2(METADE, METADE) * 2.0
	chao.subdivide_width = 8
	chao.subdivide_depth = 8
	Formas.no(self, chao, Formas.mat(Color("c08a5c"))).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	Formas.corpo(self, Formas.forma_caixa(Vector3(METADE * 2.0, 4, METADE * 2.0)), Vector3(0, -2, 0)).set_meta("superficie", &"areia")

func _estrada() -> void:
	var mat := _material("estrada", {"piso": "piso_cor", "piso_n": "piso_normal", "cascalho": "cascalho_cor"})
	var anel := PackedVector2Array()
	for k in 129:
		anel.append(Vector2.from_angle(TAU * k / 128.0) * 74.0)
	_fita(anel, 11.0, 0.06, mat)

func _paredao() -> void:
	var lado := 2.0 * APOTEMA * tan(PI / 8.0)
	for k in 8:
		var a := TAU * k / 8.0
		var dir := Vector2.from_angle(a)
		var giro := -a - PI * 0.5
		_bloco(dir * (APOTEMA + 2.0), Vector3(lado + 3.4, 9, 4), giro, _m.concreto2)
		Formas.caixa(self, Vector3(lado + 3.4, 0.7, 4.4), _m.ferrugem, Vector3(dir.x, 0, dir.y) * (APOTEMA + 2.0) + Vector3(0, 9.3, 0), Vector3(0, giro, 0))
		var ao_longo := dir.orthogonal()
		for n in 7:
			var q: Vector2 = dir * (APOTEMA - 0.2) + ao_longo * (n - 3) * lado / 7.5
			Formas.caixa(self, Vector3(1.4, 8.6, 0.6), _m.concreto, Vector3(q.x, 4.3, q.y), Vector3(0, giro, 0))
		# pilar nas quinas
		var quina := Vector2.from_angle(a + PI / 8.0) * (APOTEMA + 2.0) / cos(PI / 8.0)
		_silo(quina, 4.0, 14.0, _m.concreto)

## Torre no norte: plataforma com rampa suave dos dois lados (bom campo de tiro, pouca protecao) e silo atras.
func _torre_de_controle() -> void:
	const Z := -92.0
	const MEIA_LARG := 7.0
	_bloco(Vector2(0, Z), Vector3(22, ALTURA_TORRE, MEIA_LARG * 2.0), 0.0, _m.concreto)
	for s in [-1.0, 1.0]:
		var pe: float = s * 35.0
		var topo: float = s * 11.0
		var pts := PackedVector3Array([
			Vector3(pe, 0, Z - MEIA_LARG), Vector3(pe, 0, Z + MEIA_LARG), Vector3(topo, 0, Z - MEIA_LARG), Vector3(topo, 0, Z + MEIA_LARG),
			Vector3(topo, ALTURA_TORRE, Z - MEIA_LARG), Vector3(topo, ALTURA_TORRE, Z + MEIA_LARG)])
		var meio := (pts[0] + pts[1] + pts[4] + pts[5] + pts[2] + pts[3]) / 6.0
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for f in [[0, 1, 5], [0, 5, 4], [0, 4, 2], [1, 3, 5], [2, 4, 5], [2, 5, 3]]:
			Formas.tri(st, pts[f[0]], pts[f[1]], pts[f[2]], meio)
		Formas.no(self, st.commit(), _m.concreto2)
		var forma := ConvexPolygonShape3D.new()
		forma.points = pts
		Formas.corpo(self, forma).set_meta("superficie", &"asfalto")
		_blocos.append([Vector2(s * 23.0, Z), Vector2(12, MEIA_LARG), 0.0])
		marca(Vector2(s * 23.0, Z), 5.0, Color("ff9f2e"))
	# parapeito so atras
	_bloco(Vector2(0, Z - MEIA_LARG + 0.4), Vector3(22, 1.6, 0.8), 0.0, _m.amarelo, ALTURA_TORRE)
	_silo(Vector2(0, -112), 9.0, 26.0, _m.concreto)
	_silo(Vector2(-19, -113), 6.0, 18.0, _m.ferrugem)
	_silo(Vector2(19, -113), 6.0, 18.0, _m.ferrugem)
	Formas.caixa(self, Vector3(12, 6, 12), _m.ferrugem, Vector3(0, 33, -112))
	Formas.caixa(self, Vector3(12.4, 1.6, 12.4), _m.escuro, Vector3(0, 34, -112))

## Predio em ruinas em forma de U (ou L), aberto para fora do mapa.
func _predio(graus: float, raio: float, larg: float, em_l: bool, mat: Material) -> void:
	var fora := Vector2.from_angle(deg_to_rad(graus))
	var lado := fora.orthogonal()
	var giro := atan2(fora.x, fora.y) # z local aponta para fora
	var c := fora * raio
	_bloco(c, Vector3(larg, 7.0, 2.4), giro, mat)
	Formas.caixa(self, Vector3(larg * 0.45, 2.0, 2.4), mat, Vector3(c.x, 8.0, c.y) + Vector3(lado.x, 0, lado.y) * larg * 0.2, Vector3(0, giro, 0))
	for s in ([-1.0] if em_l else [-1.0, 1.0]):
		var p: Vector2 = c + lado * s * (larg * 0.5 - 1.2) + fora * 5.0
		_bloco(p, Vector3(2.4, 4.5, 8.0), giro, mat)
	# pecas repetidas (mesmos materiais, juntadas numa malha so): janelas quebradas, vigas e cano
	var colunas := int(larg / 3.6)
	for k in colunas:
		var q := c + lado * (k - (colunas - 1) * 0.5) * 3.6
		for y in [2.2, 4.9]:
			if _rng.randf() < 0.8: # as que faltam dao o ar de abandono
				for f in [-1.24, 1.24]:
					var j: Vector2 = q + fora * f
					Formas.caixa(self, Vector3(1.7, 1.4, 0.12), _m.escuro, Vector3(j.x, y, j.y), Vector3(0, giro, 0))
					Formas.caixa(self, Vector3(2.0, 0.22, 0.3), _m.ferrugem, Vector3(j.x, y - 0.8, j.y), Vector3(0, giro, 0))
	for s in [-1.0, 1.0]:
		var v: Vector2 = c + lado * s * (larg * 0.5 - 0.3)
		Formas.caixa(self, Vector3(0.6, 8.6, 2.8), _m.ferrugem, Vector3(v.x, 4.3, v.y), Vector3(0, giro, 0))
	var cano := c - fora * 1.5
	Formas.caixa(self, Vector3(larg * 0.8, 0.45, 0.45), _m.metal, Vector3(cano.x, 6.4, cano.y), Vector3(0, giro, 0))
	# entulho baixo encostado na parede, do lado do centro
	for k in 4:
		var q := c - fora * 2.0 + lado * _rng.randf_range(-larg * 0.45, larg * 0.45)
		var s := _rng.randf_range(0.5, 1.0)
		_pedra(Vector3(q.x, -0.2, q.y), Vector3(s, s * 0.7, s), false)
	marca(c, 3.0, Color("6b4436"))

func _predios() -> void:
	_predio(0.0, 54.0, 18.0, false, _m.tijolo)
	_predio(60.0, 52.0, 16.0, true, _m.concreto)
	_predio(120.0, 52.0, 18.0, false, _m.tijolo)
	_predio(187.0, 54.0, 16.0, true, _m.concreto)
	_predio(270.0, 48.0, 20.0, false, _m.tijolo)

func _obstaculos() -> void:
	# silos grandes nos lados: bloqueiam tiros e deixam uma rota por dentro e outra por fora
	for g in [0.0, 180.0, 345.0]:
		_silo(_polar(g, 102.0), 6.5, 17.0, _m.ferrugem if g != 180.0 else _m.concreto)
	_silo(_polar(195.0, 104.0), 4.5, 12.0, _m.ferrugem)
	# barricadas baixas nas rotas externas
	for d in [[60.0, 98.0], [120.0, 98.0], [255.0, 68.0], [285.0, 68.0], [15.0, 90.0], [168.0, 90.0]]:
		var p := _polar(d[0], d[1])
		var giro := atan2(p.x, p.y)
		_barricada(p, giro)
	for d in [[14.0, 63.0], [74.0, 58.0], [134.0, 58.0], [200.0, 60.0], [257.0, 57.0], [345.0, 70.0]]:
		_barril(_polar(d[0], d[1]))
	# guindaste: duas colunas e a viga passando por cima (nao barra nada em baixo)
	for x in [42.0, 70.0]:
		_bloco(Vector2(x, -78), Vector3(2.0, 14.0, 2.0), 0.0, _m.amarelo, 0.0, &"metal")
	Formas.caixa(self, Vector3(34, 1.6, 2.2), _m.amarelo, Vector3(56, 14.5, -78))
	_carga(Vector2(58, -78))
	# caixotes e tambores que os carros arrebentam
	for d in [[0.0, 44.0], [60.0, 42.0], [120.0, 42.0], [187.0, 44.0], [255.0, 90.0], [285.0, 90.0]]:
		for k in 3:
			var p := _polar(d[0] + (k - 1) * 4.0, d[1])
			quebravel(p, k != 1)
	turbo(Vector2(88, 0), PI * 0.5)
	turbo(Vector2(-88, 0), -PI * 0.5)

## Destroco queimando no meio do espaco aberto.
func _centro() -> void:
	_bloco(Vector2.ZERO, Vector3(5.0, 1.6, 9.0), 0.5, _m.queimado, 0.0, &"metal")
	Formas.caixa(self, Vector3(4.2, 1.4, 3.6), _m.queimado, Vector3(0.6, 2.2, 0.9), Vector3(0.15, 0.5, 0.1))
	Formas.caixa(self, Vector3(1.0, 0.7, 6.0), _m.escuro, Vector3(1.6, 3.0, 2.0), Vector3(-0.3, 1.1, 0))
	var chamas := Node3D.new() # fora da juncao de malhas: as chamas giram
	add_child(chamas)
	for d in [[Vector3(-1.4, 2.0, -2.0), 1.0], [Vector3(1.0, 3.0, 0.5), 1.4], [Vector3(0.2, 1.9, 2.8), 0.8]]:
		var n := Formas.cilindro(chamas, 0.05, d[1] * 0.7, d[1] * 2.2, _m.fogo, d[0] + Vector3(0, d[1], 0), Vector3.ZERO, 6)
		_girantes.append([n, Vector3.UP, 5.0])
	marca(Vector2.ZERO, 5.0, Color("ff6a1f"))

## Cinco rampas de entrada, subindo em direcao ao centro.
func _saltos() -> void:
	for a in ANGULOS_RAMPA:
		var p := _polar(a, RAIO_RAMPA)
		salto(p, rad_to_deg(atan2(p.x, p.y)), 25.0, 50.0)
		_blocos.append([p, Vector2(4.2, 8.0), atan2(p.x, p.y)])

## So paisagem: galpoes, chamines e morros do lado de fora do paredao.
func _fora() -> void:
	for k in 16:
		var a := TAU * (k + 0.5) / 16.0
		var p := Vector2.from_angle(a) * _rng.randf_range(152.0, 172.0)
		var giro := atan2(p.x, p.y)
		if k % 4 == 1:
			Formas.cilindro(self, 2.6, 3.4, 34.0, _m.tijolo, Vector3(p.x, 17, p.y))
			Formas.cilindro(self, 2.9, 2.9, 1.4, _m.escuro, Vector3(p.x, 34, p.y))
		else:
			var alt := _rng.randf_range(12.0, 20.0)
			Formas.caixa(self, Vector3(30, alt, 18), _m.concreto2 if k % 2 == 0 else _m.tijolo, Vector3(p.x, alt * 0.5, p.y), Vector3(0, giro, 0))
			Formas.caixa(self, Vector3(31, 1.2, 19), _m.ferrugem, Vector3(p.x, alt + 0.4, p.y), Vector3(0, giro, 0))
	for k in 22:
		var p := Vector2.from_angle(TAU * k / 22.0) * _rng.randf_range(215.0, 260.0)
		var s := _rng.randf_range(14.0, 24.0)
		_pedra(Vector3(p.x, -3.0, p.y), Vector3(s, s * _rng.randf_range(0.8, 1.6), s), false)

func _baloes_magicos() -> void:
	# [angulo, raio, categoria]: 8 vermelhas, 5 azuis, 6 verdes, 5 roxas, como na arena 1
	var v := Poderes.VERMELHO
	var a := Poderes.AZUL
	var g := Poderes.VERDE
	var r := Poderes.ROXO
	var lista := [
		[0.0, 60.0, v], [60.0, 59.0, a], [120.0, 59.0, g], [187.0, 60.0, r], [270.0, 55.0, v],
		[30.0, 34.0, a], [90.0, 34.0, v], [150.0, 34.0, g], [225.0, 34.0, r], [315.0, 34.0, v],
		[10.0, 112.0, g], [60.0, 112.0, v], [120.0, 112.0, r], [190.0, 115.0, a], [340.0, 115.0, v],
		[45.0, 78.0, r], [135.0, 78.0, a], [180.0, 78.0, v], [238.0, 108.0, g], [302.0, 108.0, v],
		[45.0, 16.0, g], [135.0, 16.0, r], [225.0, 16.0, g], [315.0, 16.0, a],
	]
	for d in lista:
		var p := _polar(d[0], d[1])
		_balao_poder(Vector3(p.x, 2.4, p.y), Poderes.cor(d[2]), 0.9, d[2])
	var topo := Vector3(0, ALTURA_TORRE, -91)
	_balao_poder(topo + Vector3(0, 3.2, 0), Poderes.cor(Poderes.DOURADO), 1.5, Poderes.DOURADO)
	Efeitos.circulo(self, topo, 4.0, Poderes.cor(Poderes.DOURADO))

## Pontos de passagem em aneis, ligados quando da para ir em linha reta.
func _montar_rotas() -> void:
	for d in [[22.0, 8], [42.0, 16], [68.0, 24], [80.0, 24], [96.0, 24], [113.0, 24]]:
		for k in int(d[1]):
			var p := _polar(360.0 * k / d[1], d[0])
			if not _fora_do_octogono(p, 6.0) and _solto(p):
				_rotas.add_point(_rotas.get_point_count(), p)
	for i in _rotas.get_point_count():
		for j in i:
			var p := _rotas.get_point_position(i)
			var q := _rotas.get_point_position(j)
			if p.distance_to(q) < 48.0 and caminho_livre(p, q):
				_rotas.connect_points(i, j)

func _solto(p: Vector2) -> bool:
	for b in _blocos:
		var q := _local(b, p)
		if absf(q.x) <= b[1].x + FOLGA and absf(q.y) <= b[1].y + FOLGA:
			return false
	return true

func _no_visivel(p: Vector2) -> int:
	var melhor := -1
	var menor := INF
	for i in _rotas.get_point_count():
		var q := _rotas.get_point_position(i)
		var d := p.distance_squared_to(q)
		if d < menor and caminho_livre(p, q):
			melhor = i
			menor = d
	return melhor
