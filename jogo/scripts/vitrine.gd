## Vitrine da tela inicial: a plataforma com o carro equipado (com a skin), desenhada UMA vez num SubViewport
## transparente por cima do fundo assado (menu/palco_a.jpg e palco_b.jpg, feitos por testes/fundo_menu.gd).
## Mesma camera, mesmo sol e mesma proporcao do fundo: a plataforma cai em cima da plataforma do fundo.
## Depois do primeiro quadro o SubViewport para de desenhar e o 3D e liberado: nada roda no menu.
extends Control

const Carro := preload("res://scripts/carro.gd")
const Skins := preload("res://scripts/skins.gd")
const Escapes := preload("res://scripts/escapes.gd")
const Mobile := preload("res://scripts/mobile.gd")

const ASPECTO := 2.2 # largura / altura do fundo assado
const FOV := 34.0
# camera em relacao ao centro da plataforma (o carro fica em 0,0,0 sobre o deck)
const CAMERA := Vector3(0.0, 3.9, 14.5)
const OLHAR := Vector3(0.0, 2.1, -3.0)
const PALCO_GIRO := -168.0 # graus: giro do conjunto no mundo (o sol e girado junto na vitrine)
const SOL_GRAUS := Vector3(-33, -55, 0) # o mesmo da arena
const DECK_Y := 0.42 # altura do piso da plataforma
const CARRO_GIRO := 222.0 # graus: frente para a camera, um pouco de lado
# variante do fundo pelo carro em destaque: os dois das rampas nunca repetem o do meio
const VARIANTE := {"carro": "a", "interceptador": "a", "tanque": "b", "razor": "b", "tanuki": "b"}
const RAMPAS := {"a": ["razor", "tanque"], "b": ["interceptador", "carro"]}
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

## Plataforma de exibicao: deck de chapa xadrez, moldura de aco chanfrada, luzes nas bordas e pes.
static func plataforma(normal := true) -> Node3D:
	var p := Node3D.new()
	p.name = "Plataforma"
	var xadrez := _metal("DiamondPlate008C", Color("a7b0ba"), 0.55, 0.45, 0.5, normal)
	var aco := _metal("Metal032", Color("4a505a"), 0.4, 0.5, 0.5, normal)
	var escuro := _liso(Color("1b1e23"), 0.6, 0.6)
	var luz := _liso(Color("fff1c4"), 0.0, 0.3, 3.2)
	var w := 6.0
	var d := 4.8
	var h := DECK_Y
	_bloco(p, Vector3(w + 0.9, 0.16, d + 0.9), Vector3(0, 0.08, 0), escuro) # sapata no chao
	_bloco(p, Vector3(w, h - 0.06, d), Vector3(0, (h - 0.06) * 0.5, 0), aco)
	_bloco(p, Vector3(w - 0.5, 0.06, d - 0.5), Vector3(0, h - 0.03, 0), xadrez)
	# moldura chanfrada em volta do deck
	for lado in [-1, 1]:
		_bloco(p, Vector3(w + 0.1, 0.12, 0.42), Vector3(0, h - 0.04, lado * (d * 0.5 - 0.12)), aco, Vector3(lado * 16, 0, 0))
		_bloco(p, Vector3(0.42, 0.12, d + 0.1), Vector3(lado * (w * 0.5 - 0.12), h - 0.04, 0), aco, Vector3(0, 0, -lado * 16))
	# luzes nas bordas (frente e laterais), em segmentos
	for i in 4:
		var x := -w * 0.36 + i * w * 0.24
		_bloco(p, Vector3(0.9, 0.05, 0.05), Vector3(x, h * 0.55, d * 0.5 + 0.01), luz)
		_bloco(p, Vector3(0.9, 0.05, 0.05), Vector3(x, h * 0.55, -d * 0.5 - 0.01), luz)
	for lado in [-1, 1]:
		for i in 3:
			var z := -d * 0.3 + i * d * 0.3
			_bloco(p, Vector3(0.05, 0.05, 0.9), Vector3(lado * (w * 0.5 + 0.01), h * 0.55, z), luz)
	# pes triangulares nos cantos
	for sx in [-1, 1]:
		for sz in [-1, 1]:
			_bloco(p, Vector3(0.18, 0.5, 0.9), Vector3(sx * (w * 0.5 + 0.25), 0.22, sz * (d * 0.5 - 0.6)), escuro, Vector3(0, 0, sx * 28))
	return p

## Rampa de exibicao (fundo): chapa inclinada que sai do chao, com laterais triangulares e pes atras.
const RAMPA_GRAUS := 13.0
const RAMPA_COMP := 8.0
static func rampa(normal := true) -> Node3D:
	var r := Node3D.new()
	var xadrez := _metal("DiamondPlate008C", Color("8d959e"), 0.55, 0.85, 0.6, normal)
	var aco := _metal("Metal032", Color("383c44"), 0.4, 0.9, 0.5, normal)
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
	return Vector3(SOL_GRAUS.x, SOL_GRAUS.y - PALCO_GIRO, SOL_GRAUS.z)

# ---------------------------------------------------------------- na tela inicial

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
