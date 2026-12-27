@tool
## Base de toda arena: o contrato que carros, bots, minimapa, esferas, tiros e servidor de partida usam, e as pecas comuns
## (setas, rampas de salto, molas, caixotes, bases, esferas, minimapa). Cada arena (arenas.gd) estende este arquivo.
## Coordenadas em metros, norte = -Z. "altura" e o nivel da rua; o que fica em cima dela (viadutos, passarelas) e so
## colisao, e quem pergunta pelo piso informa a posicao em 3D.
extends Node3D

# limite de visao: o mapa aparece por partes em volta de quem joga e some na neblina antes disso
const VISAO := 230.0
const VISAO_MOVEL := 170.0
const Efeitos := preload("res://scripts/efeitos.gd")
const Construcoes := preload("res://scripts/construcoes.gd")
const Poderes := preload("res://scripts/poderes.gd")
const Superficies := preload("res://scripts/superficies.gd")

const CORES_EQUIPE := [Color("2f7df6"), Color("f0423c"), Color("3ec46d"), Color("ffc21f"), Color("a55bf0")]

var _marcas: Array = [] # [posicao, raio, cor] para o minimapa
var _pontas: Array = [] # pontas das rampas: [posicao, sentido da subida, inclinacao, altura da ponta]
var _corredores_rampas: Array = [] # [inicio, fim] livre para aceleracao e pouso
var cores_salto := [Color("c9824a"), Color("b06d38"), Color("6e4526")] # tabua, tabua escura, viga
var _quebraveis: Array = [] # [no, posicao, volta em]
var _turbos: Array = [] # [posicao, direcao, altura do piso]
var _mat_setas: Array[StandardMaterial3D] = []
const AVISO_CONTRA := 24.0 # m: a seta avisa quem dirige de frente para ela
const PULSO_CONTRA := 1.2 # s de pulso depois que um carro entra contra
var _contra := {} # indice da faixa -> [malha vermelha, segundos restantes]
var _malha_contra: ArrayMesh
var _mat_contra: StandardMaterial3D
var _molas: Array[Vector2] = []
var _rng := RandomNumberGenerator.new()
var _girantes: Array = [] # [no, eixo, velocidade]
var _flutuantes: Array = [] # [no, altura base, fase]
var _esferas_poder: Array = [] # esferas coletaveis: {no, base, categoria, cor, raio}
var _cabines: Array[Node3D] = [] # sempre em pe na roda-gigante
var _tempo := 0.0
var so_fisica := false # servidor de partida: sem enfeite nenhum, a colisao e as regras nao mudam

# ---------------------------------------------------------------- contrato: cada arena responde do seu jeito

## Altura da rua (o nivel 0) neste ponto.
func altura(_x: float, _z: float) -> float:
	return 0.0

## O piso mais alto que nao passa de y_ref + 1. Numa arena de um nivel so, e a propria rua.
func altura_em(x: float, z: float, _y_ref: float) -> float:
	return altura(x, z)

## Raio da area jogavel, do centro ao paredao; o minimapa mostra este circulo.
func raio() -> float:
	return 200.0

## Onde os carros nascem: Vector2 (na rua) ou Vector3 (em qualquer nivel), virados para o centro.
func partidas() -> Array:
	return []

## Como o chao muda a direcao: x = fator de velocidade, y = aderencia (11 asfalto ... 3 gelo).
func terreno_em(_pos: Vector3) -> Vector2:
	return Vector2(1.0, 9.0)

## Material do chao neste ponto, para pneus, tiros e som (nomes em superficies.gd).
func superficie(_pos: Vector3, _normal: Vector3) -> StringName:
	return &"asfalto"

## Material de um corpo sem a marca "superficie"; &"terreno" manda perguntar em superficie().
func superficie_do_corpo(_corpo: Node3D) -> StringName:
	return &"rocha"

## Distancias do centro por onde os bots passeiam quando nao veem ninguem.
func raios_de_ronda() -> Array:
	return [raio() * 0.3, raio() * 0.6]

## Alvos de treino escondidos.
func tocaias() -> Array[Vector3]:
	return []

## Para onde um bot sem alvo vai passear.
func ponto_de_ronda() -> Vector3:
	var r: float = raios_de_ronda().pick_random()
	var ang := randf() * TAU
	return Vector3(cos(ang) * r, 0, sin(ang) * r)

## Arena com andares: a mira automatica exige linha de tiro livre, os bots seguem caminho() e o minimapa separa niveis.
func tem_niveis() -> bool:
	return false

func nivel_de(_y: float) -> int:
	return 0

## Por onde um carro vai de um ponto a outro (x, y, z; w = 1 nos saltos). Vazio: siga reto.
func caminho(_de: Vector3, _para: Vector3, _pula: bool) -> PackedVector4Array:
	return PackedVector4Array()

## Da para dirigir reto de um ponto ao outro, no mesmo andar?
func reto(_de: Vector3, _para: Vector3) -> bool:
	return true

## O ponto livre de rua ou pista mais perto, para sair de um encalhe.
func via_perto(p: Vector3) -> Vector3:
	return p

## Metros em volta do carro que o minimapa mostra; 0 = o mapa inteiro.
func alcance_mapa() -> float:
	return 0.0

## Desenhos do minimapa: um por nivel e, no fim, o que aparece sempre.
func imagens_mapa() -> Array[Image]:
	return [imagem_mapa()]

## Duas alturas no mesmo andar? Numa arena de um nivel so, sempre.
func mesmo_nivel(_a: float, _b: float) -> bool:
	return true

func _cor_mapa(_p: Vector2) -> Color:
	return Color("4a4652")

# ---------------------------------------------------------------- arena ativa

func _enter_tree() -> void:
	Superficies.arena = self

func _exit_tree() -> void:
	if Superficies.arena == self:
		Superficies.arena = null

func _piso(p: Vector2, piso: float) -> float:
	return altura(p.x, p.y) if is_nan(piso) else piso

# ---------------------------------------------------------------- montagem

## Shader com as texturas reais ja ligadas: {nome do parametro: arquivo em texturas/}.
func _material(shader: String, texturas: Dictionary) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/%s.gdshader" % shader)
	for nome in texturas:
		mat.set_shader_parameter(nome, load("res://texturas/%s.jpg" % texturas[nome]))
	return mat

static func visao() -> float:
	return VISAO_MOVEL if preload("res://scripts/mobile.gd").ativo() else VISAO

## Cada pedaco so e desenhado perto o bastante para aparecer; a troca acontece escondida na neblina.
## Pecas pequenas somem antes, e o que e enorme (terreno, pistas) fica por conta da camera.
func _limitar_visao(pai: Node) -> void:
	for f in pai.get_children():
		_limitar_visao(f)
		var g := f as GeometryInstance3D
		if g == null or g is GPUParticles3D:
			continue
		var raio := g.get_aabb().size.length() * 0.5
		if raio > 140.0:
			continue
		var fim := visao() + raio
		if raio < 4.0:
			fim = visao() * 0.6
		if g.visibility_range_end <= 0.0 or g.visibility_range_end > fim:
			g.visibility_range_end = fim

## Servidor de partida (so_fisica): tira da arvore o que so desenha ou toca som. Fica todo corpo que colide, os nos
## que o jogo guarda (caixotes, esferas, roda-gigante) e qualquer animacao que mexa num conjunto com corpo.
## testes/arena_fisica.gd -- --servidor confere que a colisao sai igual a do PC.
func _podar_desenho() -> void:
	var guardados := {}
	for lista in [_girantes, _flutuantes, _quebraveis]:
		for item in lista:
			guardados[item[0]] = true
	for c in _cabines:
		guardados[c] = true
	for e in _esferas_poder:
		guardados[e.no] = true
	_podar(self, guardados)

func _podar(pai: Node, guardados: Dictionary) -> void:
	var animado := false # animacao que pode mexer em algo que colide: nada deste conjunto sai
	for f in pai.get_children():
		if f is AnimationPlayer and _tem_corpo(pai):
			animado = true
	for f in pai.get_children():
		if not animado and not guardados.has(f) and _so_desenho(f) and not _tem_corpo(f):
			pai.remove_child(f)
			f.queue_free()
		else:
			_podar(f, guardados)

static func _so_desenho(n: Node) -> bool:
	return n is GeometryInstance3D or n is Light3D or n is ReflectionProbe or n is WorldEnvironment or n is Decal \
		or n is AudioStreamPlayer3D or n is AnimationPlayer

static func _tem_corpo(n: Node) -> bool:
	if n is CollisionObject3D:
		return true
	for f in n.get_children():
		if _tem_corpo(f):
			return true
	return false

## Une as pecas paradas com o mesmo material, em blocos de 75 m (menos desenhos no celular).
func _juntar_malhas(pai: Node, bloco: float) -> void:
	var grupos := {}
	for f in pai.get_children():
		var mi := f as MeshInstance3D
		if mi == null or mi.material_override == null or mi.mesh.get_surface_count() != 1:
			continue
		var chave := [mi.material_override, floori(mi.position.x / bloco), floori(mi.position.z / bloco)]
		if not grupos.has(chave):
			grupos[chave] = []
		grupos[chave].append(mi)
	for chave in grupos:
		var lista: Array = grupos[chave]
		if lista.size() < 2:
			continue
		var st := SurfaceTool.new()
		for mi in lista:
			st.append_from(mi.mesh, 0, mi.transform)
		Formas.no(pai, st.commit(), chave[0])
		for mi in lista:
			pai.remove_child(mi)
			mi.queue_free()

func _process(delta: float) -> void:
	_tempo += delta
	for g in _girantes:
		g[0].rotate(g[1], g[2] * delta)
	for f in _flutuantes:
		f[0].position.y = f[1] + sin(_tempo * 1.3 + f[2]) * 0.45
	for k in _mat_setas.size():
		_mat_setas[k].emission_energy_multiplier = 0.3 + 1.1 * pow(0.5 + 0.5 * sin(_tempo * 9.0 - k * 2.1), 3.0)
	if _mat_contra:
		_mat_contra.emission_energy_multiplier = 0.9 + 1.6 * pow(0.5 + 0.5 * sin(_tempo * 14.0), 2.0)
	for i in _contra:
		_contra[i][1] -= delta
		_contra[i][0].visible = _contra[i][1] > 0.0
	for c in _cabines:
		c.global_rotation = Vector3(0, c.global_rotation.y, 0)

## Fita no chao ao longo de uma linha (pistas e rio).
func _fita(pontos: PackedVector2Array, largura: float, y: float, material: Material) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var comprimento := 0.0
	var bordas: Array = []
	for k in pontos.size():
		var frente := (pontos[mini(k + 1, pontos.size() - 1)] - pontos[maxi(k - 1, 0)]).normalized()
		var lado := Vector2(-frente.y, frente.x) * largura * 0.5
		if k > 0:
			comprimento += pontos[k].distance_to(pontos[k - 1])
		var a := pontos[k] - lado
		var b := pontos[k] + lado
		bordas.append([Vector3(a.x, y, a.y), Vector3(b.x, y, b.y), comprimento])
	for k in pontos.size() - 1:
		var q := [bordas[k][0], bordas[k][1], bordas[k + 1][0], bordas[k + 1][1]]
		var uv := [Vector2(0, bordas[k][2]), Vector2(1, bordas[k][2]), Vector2(0, bordas[k + 1][2]), Vector2(1, bordas[k + 1][2])]
		var ordem := [0, 1, 3, 0, 3, 2]
		# mantem a face para cima em qualquer sentido da linha
		if (q[3] - q[0]).cross(q[1] - q[0]).y < 0.0:
			ordem = [0, 3, 1, 0, 2, 3]
		for i in ordem:
			st.set_normal(Vector3.UP)
			st.set_uv(uv[i])
			st.add_vertex(q[i])
	Formas.no(self, st.commit(), material)

## Rampa de madeira curva (lanca mais alto); sobe no sentido -Z antes do giro (em graus).
func salto(p: Vector2, graus: float, corrida := 45.0, pouso := 58.0, piso := NAN) -> void:
	const LARGURA := 8.0
	const ALTO := 5.6
	const COMPRIDO := 16.0
	const GOMOS := 12
	var o := Construcoes.Obra.new(self, Vector3(p.x, _piso(p, piso) - 0.05, p.y), deg_to_rad(graus))
	var tabua := Formas.mat(cores_salto[0])
	var tabua2 := Formas.mat(cores_salto[1])
	var viga := Formas.mat(cores_salto[2])
	var faixa := Formas.mat(Color("ffc21f"), 0.6)
	var aviso := Formas.mat(Color("2f2f33"), 0.6)
	var pontos: Array[Vector2] = [] # (z, altura)
	for k in GOMOS + 1:
		var t := float(k) / GOMOS
		pontos.append(Vector2(COMPRIDO * (0.5 - t), ALTO * pow(t, 1.65)))
	var w := LARGURA * 0.5
	var faces := PackedVector3Array()
	for k in GOMOS:
		var a := pontos[k]
		var b := pontos[k + 1]
		var miolo := Vector3(0, -1.0, (a.x + b.x) * 0.5)
		var topo := [Vector3(-w, a.y, a.x), Vector3(w, a.y, a.x), Vector3(w, b.y, b.x), Vector3(-w, b.y, b.x)]
		o.quad(tabua if k % 2 == 0 else tabua2, topo[0], topo[1], topo[2], topo[3], miolo)
		for q in [0, 1, 2, 0, 2, 3]:
			faces.append(o.base * (topo[q] as Vector3))
		for x in [-w, w]:
			var lado := [Vector3(x, 0, a.x), Vector3(x, a.y, a.x), Vector3(x, b.y, b.x), Vector3(x, 0, b.x)]
			o.quad(viga, lado[0], lado[1], lado[2], lado[3], Vector3(0, a.y * 0.5, miolo.z))
			for q in [0, 1, 2, 0, 2, 3]:
				faces.append(o.base * (lado[q] as Vector3))
			# guia amarela e preta na beirada
			var meio := Vector3(x, (a.y + b.y) * 0.5 + 0.12, (a.x + b.x) * 0.5)
			o.caixa(faixa if k % 2 == 0 else aviso, Vector3(0.34, 0.22, a.distance_to(b)), meio, Vector3(atan2(b.y - a.y, a.x - b.x), 0, 0))
		# escoras aparentes
		if k % 3 == 2:
			for x in [-w - 0.12, w + 0.12]:
				o.caixa(tabua2, Vector3(0.22, b.y, 0.34), Vector3(x, b.y * 0.5, b.x))
	var fim := pontos[GOMOS]
	var fundo := [Vector3(-w, 0, fim.x), Vector3(w, 0, fim.x), Vector3(w, fim.y, fim.x), Vector3(-w, fim.y, fim.x)]
	o.quad(viga, fundo[0], fundo[1], fundo[2], fundo[3], Vector3(0, fim.y * 0.5, fim.x + 1.0))
	for q in [0, 1, 2, 0, 2, 3]:
		faces.append(o.base * (fundo[q] as Vector3))
	o.fim()
	var forma := ConcavePolygonShape3D.new()
	forma.backface_collision = true
	forma.set_faces(faces)
	Formas.corpo(self, forma)
	var sobe := -Vector2(sin(deg_to_rad(graus)), cos(deg_to_rad(graus)))
	_pontas.append([p + sobe * COMPRIDO * 0.5, sobe, 1.65 * ALTO / COMPRIDO, o.base.origin.y + ALTO])
	_corredores_rampas.append([p - sobe * (COMPRIDO * 0.5 + corrida), p + sobe * (COMPRIDO * 0.5 + pouso)])
	marca(p, 6.0, Color("ff9f2e"))

# ---------------------------------------------------------------- bases e esferas de poder

func pontos_de_partida() -> Array[Transform3D]:
	var lista: Array[Transform3D] = []
	for p in partidas():
		var onde: Vector3 = p if p is Vector3 else Vector3(p.x, altura(p.x, p.y), p.y)
		lista.append(Transform3D(Basis(Vector3.UP, atan2(onde.x, onde.z)), onde + Vector3(0, 1.0, 0)))
	return lista

func _bases() -> void:
	var mastros := Node3D.new() # fora da juncao de malhas: o pano usa as proprias coordenadas
	add_child(mastros)
	var i := 0
	for t in pontos_de_partida():
		var cor: Color = CORES_EQUIPE[i % CORES_EQUIPE.size()]
		var chao := t.origin - Vector3(0, 0.9, 0)
		Efeitos.circulo(self, chao, 4.8, cor)
		var lado := t.basis.x
		for s in [-1.0, 1.0]:
			Construcoes.bandeira(mastros, chao + lado * 6.5 * s, lado, cor)
		i += 1

func _balao_poder(pos: Vector3, cor: Color, raio: float, categoria: String) -> void:
	var n := Node3D.new()
	n.position = pos
	add_child(n)
	Efeitos.esfera(n, raio, cor)
	_flutuantes.append([n, pos.y, pos.x * 0.3 + pos.z * 0.17])
	_esferas_poder.append({"no": n, "base": pos, "categoria": categoria, "cor": cor, "raio": raio})

## As esferas coletaveis desta arena. O esferas_poder.gd usa esta lista.
func esferas_de_poder() -> Array:
	return _esferas_poder

# ---------------------------------------------------------------- interacao

func marca(p: Vector2, raio: float, cor: Color) -> void:
	_marcas.append([p, raio, cor])

## Caixote ou tambor: o carro passa por cima e ele se parte; volta depois.
func quebravel(p: Vector2, caixote: bool, piso := NAN) -> void:
	var n := Node3D.new()
	n.position = Vector3(p.x, _piso(p, piso), p.y)
	add_child(n)
	if caixote:
		Formas.caixa(n, Vector3(1.8, 1.8, 1.8), Formas.mat(Color("d99a4e")), Vector3(0, 0.9, 0))
		for y in [0.2, 1.6]:
			Formas.caixa(n, Vector3(1.88, 0.2, 1.88), Formas.mat(Color("8a5a34")), Vector3(0, y, 0))
	else:
		Formas.cilindro(n, 0.65, 0.65, 1.6, Formas.mat(Color("d8453b"), 0.45), Vector3(0, 0.8, 0))
		for y in [0.35, 1.25]:
			Formas.cilindro(n, 0.7, 0.7, 0.12, Formas.mat(Color("f4efe6")), Vector3(0, y, 0))
	_quebraveis.append([n, p, 0.0])

func turbo(p: Vector2, ang: float, piso := NAN) -> void:
	var y := _piso(p, piso) + 0.12
	var dir := Vector3(cos(ang), 0, sin(ang))
	if _mat_setas.is_empty():
		for k in 3:
			_mat_setas.append(Formas.mat(Color("35e0ff"), 0.4, 2.0 + k * 0.01))
	Formas.caixa(self, Vector3(8.4, 0.04, 8.0), Formas.mat(Color("143d5c"), 0.6), Vector3(p.x, y - 0.03, p.y), Vector3(0, atan2(dir.x, dir.z), 0))
	for k in 3:
		var c := Vector3(p.x, y, p.y) + dir * (k - 1) * 2.4
		for lado in [-1.0, 1.0]:
			Formas.barra(self, c + dir * 1.1, c + dir.cross(Vector3.UP) * 3.4 * lado - dir * 0.7, 0.22, _mat_setas[k])
	_turbos.append([p, Vector2(dir.x, dir.z), y - 0.12])

## Pulso vermelho por cima das setas ciano da faixa i, para quem vem no sentido contrario. So aparencia: uma malha
## pequena por faixa, criada no primeiro uso. No servidor de partida a arena nao desenha (process desligado).
func avisar_contra(i: int, segundos := PULSO_CONTRA) -> void:
	if not is_processing():
		return
	if not _contra.has(i):
		if _malha_contra == null:
			_mat_contra = StandardMaterial3D.new()
			_mat_contra.albedo_color = Color("ff4a1f")
			_mat_contra.emission_enabled = true
			_mat_contra.emission = Color("ff4a1f")
			var molde := Node3D.new()
			var st := SurfaceTool.new()
			for k in 3:
				for lado in [-1.0, 1.0]:
					var c := Vector3((k - 1) * 2.4, 0.0, 0.0)
					var b := Formas.barra(molde, c + Vector3(1.1, 0, 0), c + Vector3(-0.7, 0, 3.4 * lado), 0.27, _mat_contra)
					st.append_from(b.mesh, 0, b.transform)
			_malha_contra = st.commit()
			_malha_contra.surface_set_material(0, _mat_contra)
			molde.free()
		var no := MeshInstance3D.new()
		no.mesh = _malha_contra
		no.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var p: Vector2 = _turbos[i][0]
		var d: Vector2 = _turbos[i][1]
		no.position = Vector3(p.x, float(_turbos[i][2]) + 0.13, p.y)
		no.rotation.y = -d.angle()
		add_child(no)
		_contra[i] = [no, 0.0]
	_contra[i][1] = maxf(_contra[i][1], segundos)

func mola(p: Vector2) -> void:
	var y := altura(p.x, p.y)
	Efeitos.circulo(self, Vector3(p.x, y, p.y), 3.0, Color("ff4fb0"))
	_molas.append(p)
	marca(p, 3.0, Color("ff4fb0"))

## Chamado pelo carro a cada passo.
func interagir(carro: CharacterBody3D) -> void:
	var p := Vector2(carro.global_position.x, carro.global_position.z)
	var agora := Time.get_ticks_msec() / 1000.0
	for q in _quebraveis:
		if q[0].visible:
			if p.distance_to(q[1]) < carro.MODELOS[carro.modelo].alcance and absf(carro.global_position.y - q[0].position.y) < 2.5:
				q[0].visible = false
				q[2] = agora + 20.0
				_estilhacar(q[0].position)
				carro.tropecar()
		elif agora > q[2] and p.distance_to(q[1]) > 15.0:
			q[0].visible = true
	if carro.is_on_floor():
		for i in _turbos.size():
			var t: Array = _turbos[i]
			if not mesmo_nivel(carro.global_position.y, t[2]):
				continue
			var d: Vector2 = p - t[0]
			var ao_longo := d.dot(t[1])
			var de_lado := absf(d.cross(t[1]))
			if absf(ao_longo) < 4.5 and de_lado < 4.4:
				if carro.pisar_seta(t[1]) and is_processing():
					carro.efeito_freio_seta()
					avisar_contra(i)
			elif carro.piloto == null and ao_longo > 0.0 and ao_longo < AVISO_CONTRA and de_lado < 6.0 and carro.sentido_da_seta(t[1]) < -0.7:
				avisar_contra(i, 0.15) # quem joga ve a faixa vermelha antes de chegar
		for m in _molas:
			if p.distance_squared_to(m) < 9.0 and mesmo_nivel(carro.global_position.y, altura(m.x, m.y)):
				carro.lancar(17.0)
		# na ponta da rampa o carro sai voando conforme a velocidade com que chegou
		var plana := Vector2(carro.velocity.x, carro.velocity.z)
		for r in _pontas:
			var d: Vector2 = p - r[0]
			var antes := d.dot(r[1])
			var embalo := plana.dot(r[1])
			if antes > -2.2 and antes < 1.2 and absf(d.cross(r[1])) < 4.5 and embalo > 7.5 and absf(carro.global_position.y - r[3]) < 1.6:
				carro.lancar(minf(embalo * r[2] * 1.18, 18.0))

func _estilhacar(pos: Vector3) -> void:
	if so_fisica:
		return # cacos so de enfeite
	var mat := Formas.mat(Color("c98a48"))
	for i in 8:
		var caco := Formas.caixa(self, Vector3(0.5, 0.18, 0.7), mat, pos + Vector3(0, 1, 0))
		var fim := pos + Vector3(randf_range(-4, 4), 0.1, randf_range(-4, 4))
		var tw := create_tween().set_parallel(true)
		tw.tween_property(caco, "position", fim, 0.6).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
		tw.tween_property(caco, "rotation", Vector3(randf() * 6.0, randf() * 6.0, randf() * 6.0), 0.6)
		tw.chain().tween_property(caco, "scale", Vector3.ZERO, 0.4).set_delay(0.6)
		tw.chain().tween_callback(caco.queue_free)

## Minimapa: um pixel por 3 m.
func imagem_mapa() -> Image:
	var r_mapa := raio()
	var lado := int(r_mapa * 2.0 / 3.0)
	var img := Image.create_empty(lado, lado, false, Image.FORMAT_RGBA8)
	for j in lado:
		for i in lado:
			var p := Vector2(i, j) * 3.0 - Vector2.ONE * r_mapa
			if p.length() > r_mapa:
				continue
			img.set_pixel(i, j, _cor_mapa(p))
	for m in _marcas:
		var c: Vector2 = (m[0] + Vector2.ONE * r_mapa) / 3.0
		var r: float = maxf(m[1] / 3.0, 1.0)
		for j in range(int(c.y - r), int(c.y + r) + 1):
			for i in range(int(c.x - r), int(c.x + r) + 1):
				if i >= 0 and j >= 0 and i < lado and j < lado and Vector2(i, j).distance_to(c) <= r:
					img.set_pixel(i, j, m[2])
	return img
