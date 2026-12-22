## Carro equipado na tela inicial. O normal e um recorte ja assado (menu/palco/heroi_<carro>_<skin>.jpg, feito por
## testes/fundo_menu.gd com a mesma camera do fundo): cai em cima da plataforma com sombra e reflexo certos e o menu
## nao carrega nenhum modelo 3D. Skin sem recorte assado: o carro e a plataforma sao desenhados UMA vez num SubViewport
## transparente e o 3D e solto em seguida.
extends Control

const Carro := preload("res://scripts/carro.gd")
const Skins := preload("res://scripts/skins.gd")
const Escapes := preload("res://scripts/escapes.gd")
const Mobile := preload("res://scripts/mobile.gd")

const ASPECTO := 2.2 # largura / altura do fundo assado
const FOV := 40.0 # direcao de arte: camera baixa, FOV 40-45, carro ~38% da altura da tela
# camera em relacao ao centro da plataforma (o carro fica em 0,0,0 sobre o deck)
const CAMERA := Vector3(0.0, 3.0, 10.9)
const OLHAR := Vector3(0.0, 1.72, -10.0)
const PLATAFORMA_GIRO := -34.0 # graus
const PLATAFORMA_POS := Vector3(0.3, 0.0, -0.55)
const SOL_GRAUS := Vector3(-36, -48, 0) # vem da esquerda, por tras da camera
const DECK_Y := 0.55 # altura do piso da plataforma
const CARRO_GIRO := 143.0 # graus: frente para a camera, um pouco de lado
# variante do fundo pelo carro em destaque: os dois das rampas nunca repetem o do meio
const VARIANTE := {"carro": "a", "interceptador": "a", "tanque": "b", "razor": "b", "tanuki": "b"}
const RAMPAS := {"a": ["razor", "tanque"], "b": ["interceptador", "carro"]}
# parte do fundo coberta pelo recorte do carro (fracao da imagem assada)
const RECORTE := Rect2(0.24, 0.22, 0.52, 0.68)
# tamanho em cima da plataforma (os maiores encolhem para caber como na garagem)
const ESCALA := {"tanque": 0.62, "interceptador": 0.9, "razor": 0.92, "tanuki": 0.92}
const FRENTE := {} # modelos cuja frente aponta para o outro lado

var arq := "carro"
var pronto := false # o carro 3D foi desenhado
var _vp: SubViewport
var _tela: TextureRect

## Carro do jogo como na partida: skin, escapamentos e esteira parada (o tanque).
static func carro_3d(nome: String, com_skin := true) -> Node3D:
	var caminho := "res://modelos/%s.glb" % nome
	if not ResourceLoader.exists(caminho):
		return null
	var rec := load(caminho)
	if not rec is PackedScene:
		return null
	var cena: PackedScene = Skins.cena_de(rec, nome) if com_skin else rec
	var n: Node = cena.instantiate()
	if not n is Node3D:
		n.free()
		return null
	var elo: Node = n.find_child("elo", true, false)
	if elo is MeshInstance3D: # monta a esteira parada em volta das rodas
		var volta: float = Carro.volta_da_esteira()
		var quantos := roundi(volta / Carro.PASSO)
		for x in [-Carro.BITOLA, Carro.BITOLA]:
			for k in quantos:
				var copia := MeshInstance3D.new()
				copia.mesh = elo.mesh
				copia.transform = Carro.pose_do_elo(volta * k / quantos, x)
				n.add_child(copia)
		elo.visible = false
	if com_skin:
		Skins.aplicar(n as Node3D, nome)
	Escapes.abrir(n as Node3D, nome)
	return n

static func _tex(nome: String) -> Texture2D:
	return load("res://menu/tex/%s.jpg" % nome)

static func _metal(nome: String, cor: Color, escala: float, metal: float, rug: float, normal := true) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = cor
	m.albedo_texture = _tex(nome + "_cor")
	if normal:
		m.normal_enabled = true
		m.normal_texture = _tex(nome + "_normal")
	m.roughness_texture = _tex(nome + "_rug")
	m.roughness = rug
	m.metallic = metal
	m.uv1_triplanar = true
	m.uv1_scale = Vector3.ONE * escala
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m

static func _liso(cor: Color, metal: float, rug: float, brilho := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = cor
	m.metallic = metal
	m.roughness = rug
	if brilho > 0.0:
		m.emission_enabled = true
		m.emission = cor
		m.emission_energy_multiplier = brilho
	return m

static func _bloco(pai: Node3D, tam: Vector3, pos: Vector3, mat: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var b := BoxMesh.new()
	b.size = tam
	var mi := MeshInstance3D.new()
	mi.mesh = b
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot
	pai.add_child(mi)
	return mi

## Prisma: contorno (sentido horario visto de cima) entre duas alturas, com o topo recuado (chanfro).
static func _prisma(pai: Node3D, pts: PackedVector2Array, y0: float, y1: float, recuo: float, mat: Material) -> MeshInstance3D:
	var cima := pts
	if recuo > 0.0:
		var r := Geometry2D.offset_polygon(pts, -recuo, Geometry2D.JOIN_MITER)
		if not r.is_empty() and r[0].size() == pts.size():
			# o recuo pode devolver outro ponto inicial: casa cada ponto com o mais perto
			cima = PackedVector2Array()
			for p in pts:
				var melhor: Vector2 = r[0][0]
				for q in r[0]:
					if q.distance_to(p) < melhor.distance_to(p):
						melhor = q
				cima.append(melhor)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var meio := Vector3(0, (y0 + y1) * 0.5, 0)
	var n := pts.size()
	for i in n:
		var k := (i + 1) % n
		var a := Vector3(pts[i].x, y0, pts[i].y)
		var b := Vector3(pts[k].x, y0, pts[k].y)
		var c := Vector3(cima[k].x, y1, cima[k].y)
		var d := Vector3(cima[i].x, y1, cima[i].y)
		Formas.tri(st, a, b, c, meio)
		Formas.tri(st, a, c, d, meio)
	for t in range(0, Geometry2D.triangulate_polygon(cima).size(), 3):
		var ix := Geometry2D.triangulate_polygon(cima)
		Formas.tri(st, Vector3(cima[ix[t]].x, y1, cima[ix[t]].y), Vector3(cima[ix[t + 1]].x, y1, cima[ix[t + 1]].y), Vector3(cima[ix[t + 2]].x, y1, cima[ix[t + 2]].y), meio)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	pai.add_child(mi)
	return mi

static func _chanfrado(w: float, d: float, c: float) -> PackedVector2Array:
	var x := w * 0.5
	var z := d * 0.5
	return PackedVector2Array([Vector2(-x + c, -z), Vector2(x - c, -z), Vector2(x, -z + c), Vector2(x, z - c), Vector2(x - c, z), Vector2(-x + c, z), Vector2(-x, z - c), Vector2(-x, -z + c)])

## Plataforma de exibicao: laje de aco de cantos cortados, chapas xadrez no piso, luzes embutidas, parafusos,
## escoras e uma rampinha na frente. Frente = +Z.
static func plataforma(normal := true) -> Node3D:
	var p := Node3D.new()
	p.name = "Plataforma"
	p.position = PLATAFORMA_POS
	p.rotation_degrees.y = PLATAFORMA_GIRO
	var xadrez := _metal("DiamondPlate008C", Color("a8968a"), 0.62, 0.55, 0.62, normal)
	var aco := _metal("Metal032", Color("7d7069"), 0.45, 0.6, 0.55, normal)
	var claro := _metal("Metal032", Color("a5988e"), 0.5, 0.65, 0.45, normal)
	var escuro := _metal("Metal032", Color("3d3733"), 0.5, 0.5, 0.7, normal)
	var luz := _liso(Color("ffd48a"), 0.0, 0.3, 3.4)
	var w := 4.7
	var d := 6.3
	var h := DECK_Y
	_prisma(p, _chanfrado(w - 0.5, d - 0.5, 0.7), 0.0, 0.2, 0.0, escuro)
	_prisma(p, _chanfrado(w, d, 0.8), 0.14, h - 0.12, 0.0, aco)
	_prisma(p, _chanfrado(w + 0.1, d + 0.1, 0.82), h - 0.14, h - 0.02, 0.1, claro) # aro de cima
	_prisma(p, _chanfrado(w - 0.62, d - 0.62, 0.62), h - 0.05, h, 0.03, escuro) # canaleta
	# piso em quatro chapas, com fresta entre elas
	for sx in [-1, 1]:
		for sz in [-1, 1]:
			_bloco(p, Vector3((w - 1.5) * 0.5, 0.05, (d - 1.5) * 0.5), Vector3(sx * (w - 1.42) * 0.25, h - 0.005, sz * (d - 1.42) * 0.25), xadrez)
	# luzes embutidas nas laterais e no piso, junto da borda
	for lado in [-1, 1]:
		for z in [-1.8, 0.0, 1.8]:
			_bloco(p, Vector3(0.10, 0.17, 1.12), Vector3(lado * (w * 0.5 + 0.005), 0.29, z), escuro)
			_bloco(p, Vector3(0.12, 0.075, 0.94), Vector3(lado * (w * 0.5 + 0.02), 0.29, z), luz)
			_bloco(p, Vector3(0.2, 0.05, 1.0), Vector3(lado * (w * 0.5 - 0.42), h - 0.005, z), escuro)
			_bloco(p, Vector3(0.09, 0.06, 0.84), Vector3(lado * (w * 0.5 - 0.42), h, z), luz)
		_bloco(p, Vector3(1.0, 0.17, 0.10), Vector3(lado * 1.15, 0.29, d * 0.5 + 0.005), escuro)
		_bloco(p, Vector3(0.8, 0.075, 0.12), Vector3(lado * 1.15, 0.29, d * 0.5 + 0.02), luz)
	# parafusos no aro
	var paraf := CylinderMesh.new()
	paraf.top_radius = 0.045
	paraf.bottom_radius = 0.055
	paraf.height = 0.05
	paraf.radial_segments = 8
	for lado in [-1, 1]:
		for k in 7:
			for alvo in [Vector3(lado * (w * 0.5 - 0.16), h - 0.005, -2.1 + k * 0.7), Vector3(-1.5 + k * 0.5, h - 0.005, lado * (d * 0.5 - 0.16))]:
				var mi := MeshInstance3D.new()
				mi.mesh = paraf
				mi.material_override = claro
				mi.position = alvo
				p.add_child(mi)
	# escoras em volta
	for lado in [-1, 1]:
		for z in [-2.35, -0.9, 0.9, 2.35]:
			_bloco(p, Vector3(0.62, 0.12, 0.16), Vector3(lado * (w * 0.5 + 0.2), 0.17, z), aco, Vector3(0, 0, -lado * 34))
			_bloco(p, Vector3(0.34, 0.07, 0.34), Vector3(lado * (w * 0.5 + 0.44), 0.035, z), escuro)
	# rampinha da frente
	var r := Node3D.new()
	r.position = Vector3(0, h * 0.5 - 0.03, d * 0.5 + 0.62)
	r.rotation_degrees.x = rad_to_deg(atan2(h - 0.06, 1.3))
	p.add_child(r)
	_bloco(r, Vector3(2.7, 0.09, 1.5), Vector3.ZERO, aco)
	_bloco(r, Vector3(2.35, 0.05, 1.22), Vector3(0, 0.04, 0), xadrez)
	return p

## Rampa de exibicao (fundo): chapa inclinada que sai do chao, com laterais triangulares e pes atras.
const RAMPA_GRAUS := 13.0
const RAMPA_COMP := 8.0
static func rampa(normal := true) -> Node3D:
	var r := Node3D.new()
	var xadrez := _metal("DiamondPlate008C", Color("9c8a7e"), 0.55, 0.5, 0.65, normal)
	var aco := _metal("Metal032", Color("6d615a"), 0.4, 0.6, 0.55, normal)
	var alto := sin(deg_to_rad(RAMPA_GRAUS)) * RAMPA_COMP
	var tampa := Node3D.new()
	tampa.position = Vector3(0, alto * 0.5, 0)
	tampa.rotation_degrees = Vector3(RAMPA_GRAUS, 0, 0) # sobe para tras (-Z)
	r.add_child(tampa)
	_bloco(tampa, Vector3(4.8, 0.22, RAMPA_COMP), Vector3(0, -0.11, 0), aco)
	_bloco(tampa, Vector3(4.3, 0.05, RAMPA_COMP - 0.3), Vector3(0, 0.02, 0), xadrez)
	# faixas amarelas de aviso na borda de baixo
	for i in 6:
		_bloco(tampa, Vector3(0.36, 0.06, 0.5), Vector3(-1.9 + i * 0.76, 0.04, RAMPA_COMP * 0.5 - 0.35), _liso(Color("f2b21b"), 0.2, 0.5), Vector3(0, 35, 0))
	# escoras embaixo da ponta alta
	for sx in [-1, 1]:
		for k in 3:
			var z := -RAMPA_COMP * 0.5 + 0.4 + k * 1.6
			var h := alto * (0.5 - z / RAMPA_COMP) - 0.2
			if h > 0.15:
				_bloco(r, Vector3(0.2, h, 0.2), Vector3(sx * 2.0, h * 0.5, z), aco)
		_bloco(r, Vector3(0.12, 0.12, RAMPA_COMP * 0.6), Vector3(sx * 2.0, alto * 0.35, -RAMPA_COMP * 0.2), aco, Vector3(RAMPA_GRAUS * 1.6, 0, 0))
	return r

## Onde o carro pousa na rampa (local da rampa): no meio da chapa, inclinado com ela.
static func pose_na_rampa() -> Transform3D:
	var alto := sin(deg_to_rad(RAMPA_GRAUS)) * RAMPA_COMP
	var t := Transform3D(Basis.from_euler(Vector3(deg_to_rad(RAMPA_GRAUS), 0, 0)), Vector3(0, alto * 0.5, 0))
	return t.translated_local(Vector3(0, 0.0, -0.6))

static func sol_local() -> Vector3:
	return Vector3(SOL_GRAUS.x, SOL_GRAUS.y, SOL_GRAUS.z)

# ---------------------------------------------------------------- na tela inicial

static func recorte_de(nome: String, skin: String) -> String:
	return "res://menu/palco/heroi_%s_%s.jpg" % [nome, skin if skin != "" else "padrao"]

## Poe o carro na tela: o recorte assado se existir, senao o desenho 3D de um quadro so.
func mostrar(nome: String, skin: String) -> bool:
	arq = nome
	var c := recorte_de(nome, skin)
	if not ResourceLoader.exists(c):
		return montar(nome)
	_tela = TextureRect.new()
	_tela.name = "VitrineRecorte"
	_tela.texture = load(c)
	_tela.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_tela.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_tela)
	resized.connect(_encaixar)
	_encaixar()
	pronto = true
	return true

## Mesma conta do fundo (cobre a tela mantendo a proporcao): o recorte cai no lugar exato dele.
func _encaixar() -> void:
	var t := Vector2(maxf(size.x, size.y * ASPECTO), 0)
	t.y = t.x / ASPECTO
	_tela.position = (size - t) * 0.5 + RECORTE.position * t
	_tela.size = RECORTE.size * t

## Monta e desenha uma vez. Retorna false se o carro nao carregou (a tela usa a foto PNG).
func montar(nome: String) -> bool:
	arq = nome
	var leve := Mobile.ativo()
	_vp = SubViewport.new()
	_vp.name = "VitrineVP"
	_vp.own_world_3d = true
	_vp.transparent_bg = true
	# na resolucao real da tela (o fundo assado tem 1080 de altura), menor no celular
	var alto := clampi(DisplayServer.window_get_size().y, 360, 780 if leve else 1080)
	_vp.size = Vector2i(roundi(alto * ASPECTO), alto)
	_vp.msaa_3d = Viewport.MSAA_2X
	_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_vp)
	var raiz := Node3D.new()
	_vp.add_child(raiz)
	var car := carro_3d(nome)
	if car == null:
		_vp.queue_free()
		_vp = null
		return false
	raiz.add_child(plataforma(not leve))
	car.position = Vector3(0, DECK_Y, 0)
	car.scale = Vector3.ONE * float(ESCALA.get(nome, 1.0))
	car.rotation_degrees.y = CARRO_GIRO + float(FRENTE.get(nome, 0.0))
	raiz.add_child(car)
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.background_color = Color(0, 0, 0, 0)
	# o ceu da arena so para luz ambiente e reflexo (o fundo fica transparente); um ceu simples nas mesmas cores
	var ceu := ProceduralSkyMaterial.new()
	ceu.sky_top_color = Color("6f9fd0")
	ceu.sky_horizon_color = Color("e8c6a4")
	ceu.ground_horizon_color = Color("d8a77c")
	ceu.ground_bottom_color = Color("a86f4a")
	ceu.sun_angle_max = 30.0
	var sky := Sky.new()
	sky.sky_material = ceu
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 0.55
	env.ambient_light_color = Color("c7a3b4")
	env.ambient_light_energy = 0.7
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 0.8
	env.tonemap_white = 6.0
	env.adjustment_enabled = true
	env.adjustment_saturation = 0.98
	env.adjustment_contrast = 1.08
	var we := WorldEnvironment.new()
	we.environment = env
	raiz.add_child(we)
	var sol := DirectionalLight3D.new()
	sol.rotation_degrees = sol_local()
	sol.light_color = Color("ffd3a0")
	sol.light_energy = 1.65
	sol.shadow_enabled = true
	sol.shadow_blur = 1.3
	sol.directional_shadow_max_distance = 30.0
	raiz.add_child(sol)
	var cam := Camera3D.new()
	cam.fov = FOV
	raiz.add_child(cam)
	cam.look_at_from_position(CAMERA, OLHAR)
	cam.current = true
	_tela = TextureRect.new()
	_tela.name = "VitrineTela"
	_tela.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_tela.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_tela.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_tela.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tela.modulate.a = 0.0
	add_child(_tela)
	_desenhar.call_deferred(raiz)
	return true

func _desenhar(raiz: Node3D) -> void:
	_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	var sem_tela := DisplayServer.get_name() == "headless"
	if sem_tela: # sem desenho de verdade (testes)
		for i in 3:
			await get_tree().process_frame
	else:
		await RenderingServer.frame_post_draw
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
	if not is_instance_valid(_vp):
		return
	# congela a imagem e solta o 3D: o menu fica so com uma textura
	if not sem_tela:
		var img := _vp.get_texture().get_image()
		if img and not img.is_empty():
			_tela.texture = ImageTexture.create_from_image(img)
	raiz.queue_free()
	_vp.queue_free()
	_vp = null
	pronto = true
	var t := create_tween()
	t.tween_property(_tela, "modulate:a", 1.0, 0.18)
