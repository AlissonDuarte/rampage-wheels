## Controlador reutilizavel de Explosao de Carro 3D Low-Poly Stylized AAA.
## Suporta dois modos:
##   0 = Destruicao Total AAA (~4,5 s, com pre-ignicao, sub-explosao, coluna de fumaca, destrocos e fogo residual)
##   1 = Explosao Arcade Curta (~1,4 s, seca, limpa e de alta leitura para arena multiplayer)
## 100% shaders procedurais sem texturas externas, buffers pre-alocados (0 nos criados por disparo).
extends Node3D

signal detonou(modo_ativo: int)
signal concluiu()

const Malhas := preload("res://scripts/vfx/malhas_stylized.gd")
const SH_FOGO := preload("res://shaders/vfx_detona/fogo_facetado.gdshader")
const SH_FUMACA := preload("res://shaders/vfx_detona/fumaca_facetada.gdshader")
const SH_ONDA := preload("res://shaders/vfx_detona/onda_choque.gdshader")
const SH_FAISCA := preload("res://shaders/vfx_detona/clarao_faisca.gdshader")
const SH_MARCA := preload("res://shaders/vfx_detona/marca_chao.gdshader")

const MODO_DESTRUICAO := 0
const MODO_ARCADE := 1

const MAX_FOGO := 44
const MAX_FUMACA := 46
const MAX_FAISCAS := 72
const MAX_CHAPAS := 18
const MAX_RODAS := 4

@export_enum("Destruicao Total", "Arcade Curta") var modo: int = 0
@export_enum("fogo", "neon", "gasolina") var estilo: String = "fogo"
@export_range(0.4, 3.0, 0.05) var escala: float = 1.0
@export var one_shot: bool = true
@export var perfil_mobile: bool = false
@export var usar_luz_dinamica: bool = true
@export_range(0.25, 2.0, 0.05) var velocidade_anim: float = 1.0

@export_group("Cores e Shaders")
@export var cor_nucleo := Color("fff0a8")
@export var cor_fogo := Color("ff5c08")
@export var cor_borda := Color("9e1002")
@export var cor_fumaca_topo := Color("8c827b")
@export var cor_fumaca_sombra := Color("24222c")
@export_range(0.5, 4.0, 0.05) var emissao_hdr: float = 1.65
@export_range(0.5, 8.0, 0.1) var escala_ruido: float = 2.9
@export_range(0.5, 6.0, 0.1) var potencia_fresnel: float = 2.0

# Camadas (1..7) desligaveis individualmente
var _camadas: Array[Node3D] = []
var _camadas_ativas: Array[bool] = [true, true, true, true, true, true, true]

# Nos internos (criados pelo construtor ou em _ready quando instanciado por codigo)
var _clarao_mesh: MeshInstance3D
var _pre_ignicao_mesh: MeshInstance3D
var _luz: OmniLight3D
var _anel_mesh: MeshInstance3D
var _domo_mesh: MeshInstance3D
var _mm_fogo: MultiMeshInstance3D
var _mm_fumaca: MultiMeshInstance3D
var _mm_faiscas: MultiMeshInstance3D
var _mm_chapas: MultiMeshInstance3D
var _mm_rodas: MultiMeshInstance3D
var _marca_mesh: MeshInstance3D

var _mat_fogo: ShaderMaterial
var _mat_fumaca: ShaderMaterial
var _mat_anel: ShaderMaterial
var _mat_domo: ShaderMaterial
var _mat_clarao: ShaderMaterial
var _mat_faisca: ShaderMaterial
var _mat_marca: ShaderMaterial
var _mat_chapa: StandardMaterial3D
var _mat_roda: StandardMaterial3D

# Estado de simulacao (arrays pre-alocados)
var _ativo := false
var _tempo := 0.0
var _duracao_total := 4.5
var _detonou_emitido := false
var _ultimo_cpu_us := 0
var _rng := RandomNumberGenerator.new()

# Estruturas planas de particulas
var _fogo_qtd := 0
var _fogo_atraso := PackedFloat32Array()
var _fogo_vida := PackedFloat32Array()
var _fogo_pos0 := PackedVector3Array()
var _fogo_vel := PackedVector3Array()
var _fogo_r0 := PackedFloat32Array()
var _fogo_r1 := PackedFloat32Array()
var _fogo_sem := PackedFloat32Array()
var _fogo_arrasto := PackedFloat32Array()
var _fogo_sobe := PackedFloat32Array()
var _fogo_calor := PackedFloat32Array()
var _fogo_residual := PackedByteArray()

var _fum_qtd := 0
var _fum_atraso := PackedFloat32Array()
var _fum_vida := PackedFloat32Array()
var _fum_pos0 := PackedVector3Array()
var _fum_vel := PackedVector3Array()
var _fum_r0 := PackedFloat32Array()
var _fum_r1 := PackedFloat32Array()
var _fum_sem := PackedFloat32Array()
var _fum_arrasto := PackedFloat32Array()
var _fum_sobe := PackedFloat32Array()
var _fum_fuligem := PackedFloat32Array()
var _fum_residual := PackedByteArray()

var _fai_qtd := 0
var _fai_pos := PackedVector3Array()
var _fai_vel := PackedVector3Array()
var _fai_idade := PackedFloat32Array()
var _fai_vida := PackedFloat32Array()
var _fai_tam := PackedFloat32Array()
var _fai_escura := PackedFloat32Array()
var _fai_cor: Array[Color] = []

var _cha_qtd := 0
var _cha_pos := PackedVector3Array()
var _cha_vel := PackedVector3Array()
var _cha_rot := PackedVector3Array()
var _cha_vrot := PackedVector3Array()
var _cha_esc := PackedVector3Array()
var _cha_vida := PackedFloat32Array()
var _cha_cor: Array[Color] = []
var _solo_y := 0.0
var _tem_chao := true

var _rod_qtd := 0
var _rod_pos := PackedVector3Array()
var _rod_vel := PackedVector3Array()
var _rod_rot := PackedVector3Array()
var _rod_vrot := PackedVector3Array()
var _rod_vida := PackedFloat32Array()

const T_VAZIO := Transform3D(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3(0, -500, 0))

func _ready() -> void:
	_garantir_hierarquia()
	_alocar_buffers()
	_sincronizar_uniformes()
	cancelar()

func garantir_montagem_editor(dono: Node) -> void:
	_garantir_hierarquia(dono)

func _garantir_hierarquia(dono: Node = null) -> void:
	var nomes := [
		"01_OrigemClarao",
		"02_OndaChoque",
		"03_BolaFogo",
		"04_Fumaca",
		"05_Faiscas",
		"06_Destrocos",
		"07_SoloResiduo",
	]
	_camadas.clear()
	for nome in nomes:
		var c := get_node_or_null(nome) as Node3D
		if c == null:
			c = Node3D.new()
			c.name = nome
			add_child(c)
			if dono:
				c.owner = dono
		_camadas.append(c)

	# 01 Origem e Clarao
	_mat_clarao = _criar_mat_shader(SH_FAISCA)
	_mat_clarao.set_shader_parameter("modo_estrela", 1)
	_clarao_mesh = _garantir_mi(_camadas[0], "ClaraoEstrela", Malhas.estrela_3d(), _mat_clarao, dono)
	_pre_ignicao_mesh = _garantir_mi(_camadas[0], "PreIgnicao", Malhas.estrela_3d(), _mat_clarao, dono)
	_luz = _camadas[0].get_node_or_null("LuzExplosao") as OmniLight3D
	if _luz == null:
		_luz = OmniLight3D.new()
		_luz.name = "LuzExplosao"
		_luz.position = Vector3(0, 1.5, 0)
		_luz.light_color = Color("ff8a2a")
		_luz.omni_attenuation = 1.6
		_luz.shadow_enabled = false
		_camadas[0].add_child(_luz)
		if dono:
			_luz.owner = dono

	# 02 Onda de Choque
	_mat_anel = _criar_mat_shader(SH_ONDA)
	_mat_anel.set_shader_parameter("modo_domo", 0)
	_anel_mesh = _garantir_mi(_camadas[1], "AnelSolo", Malhas.plano_xz(1.0), _mat_anel, dono)
	_anel_mesh.position = Vector3(0, 0.06, 0)

	_mat_domo = _criar_mat_shader(SH_ONDA)
	_mat_domo.set_shader_parameter("modo_domo", 1)
	_domo_mesh = _garantir_mi(_camadas[1], "DomoPressao", Malhas.domo(16, 6), _mat_domo, dono)
	_domo_mesh.position = Vector3(0, 0.15, 0)

	# 03 Bola de Fogo (MultiMesh unico)
	_mat_fogo = _criar_mat_shader(SH_FOGO)
	_mm_fogo = _garantir_mm(_camadas[2], "LobulosFogo", Malhas.icosaedro(1), _mat_fogo, MAX_FOGO, false, true, dono)

	# 04 Fumaca (MultiMesh unico)
	_mat_fumaca = _criar_mat_shader(SH_FUMACA)
	_mm_fumaca = _garantir_mm(_camadas[3], "NuvensFumaca", Malhas.icosaedro(1), _mat_fumaca, MAX_FUMACA, false, true, dono)

	# 05 Faiscas (MultiMesh unico)
	_mat_faisca = _criar_mat_shader(SH_FAISCA)
	_mat_faisca.set_shader_parameter("modo_estrela", 0)
	_mm_faiscas = _garantir_mm(_camadas[4], "FaiscasBalisticas", Malhas.quad_xy(), _mat_faisca, MAX_FAISCAS, true, true, dono)

	# 06 Destrocos (Chapas + Rodas)
	_mat_chapa = StandardMaterial3D.new()
	_mat_chapa.vertex_color_use_as_albedo = true
	_mat_chapa.roughness = 0.62
	_mat_chapa.metallic = 0.35
	_mm_chapas = _garantir_mm(_camadas[5], "ChapasCarro", Malhas.chapa_destroco(), _mat_chapa, MAX_CHAPAS, true, false, dono)

	_mat_roda = StandardMaterial3D.new()
	_mat_roda.albedo_color = Color("18191d")
	_mat_roda.roughness = 0.88
	_mm_rodas = _garantir_mm(_camadas[5], "RodasCarro", Malhas.roda_lowpoly(), _mat_roda, MAX_RODAS, false, false, dono)

	# 07 Solo e Residuo
	_mat_marca = _criar_mat_shader(SH_MARCA)
	_marca_mesh = _garantir_mi(_camadas[6], "MarcaQueimada", Malhas.plano_xz(1.0), _mat_marca, dono)
	_marca_mesh.position = Vector3(0, 0.03, 0)

func _criar_mat_shader(sh: Shader) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = sh
	return m

func _garantir_mi(pai: Node3D, nome: String, mesh: Mesh, mat: Material, dono: Node) -> MeshInstance3D:
	var mi := pai.get_node_or_null(nome) as MeshInstance3D
	if mi == null:
		mi = MeshInstance3D.new()
		mi.name = nome
		pai.add_child(mi)
		if dono:
			mi.owner = dono
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

func _garantir_mm(pai: Node3D, nome: String, mesh: Mesh, mat: Material, qtd: int, usa_cor: bool, usa_custom: bool, dono: Node) -> MultiMeshInstance3D:
	var mmi := pai.get_node_or_null(nome) as MultiMeshInstance3D
	if mmi == null:
		mmi = MultiMeshInstance3D.new()
		mmi.name = nome
		pai.add_child(mmi)
		if dono:
			mmi.owner = dono
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = usa_cor
	mm.use_custom_data = usa_custom
	mm.mesh = mesh
	mm.instance_count = qtd
	mm.visible_instance_count = 0
	for i in qtd:
		mm.set_instance_transform(i, T_VAZIO)
		if usa_cor:
			mm.set_instance_color(i, Color.WHITE)
		if usa_custom:
			mm.set_instance_custom_data(i, Color(1, 0, 0, 0))
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.custom_aabb = AABB(Vector3(-25, -4, -25), Vector3(50, 32, 50))
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.visible = false
	return mmi

func _alocar_buffers() -> void:
	for a in [_fogo_atraso, _fogo_vida, _fogo_r0, _fogo_r1, _fogo_sem, _fogo_arrasto, _fogo_sobe, _fogo_calor]:
		a.resize(MAX_FOGO)
	_fogo_pos0.resize(MAX_FOGO)
	_fogo_vel.resize(MAX_FOGO)
	_fogo_residual.resize(MAX_FOGO)

	for a in [_fum_atraso, _fum_vida, _fum_r0, _fum_r1, _fum_sem, _fum_arrasto, _fum_sobe, _fum_fuligem]:
		a.resize(MAX_FUMACA)
	_fum_pos0.resize(MAX_FUMACA)
	_fum_vel.resize(MAX_FUMACA)
	_fum_residual.resize(MAX_FUMACA)

	_fai_pos.resize(MAX_FAISCAS)
	_fai_vel.resize(MAX_FAISCAS)
	_fai_idade.resize(MAX_FAISCAS)
	_fai_vida.resize(MAX_FAISCAS)
	_fai_tam.resize(MAX_FAISCAS)
	_fai_escura.resize(MAX_FAISCAS)
	_fai_cor.resize(MAX_FAISCAS)
	_fai_cor.fill(Color.WHITE)

	_cha_pos.resize(MAX_CHAPAS)
	_cha_vel.resize(MAX_CHAPAS)
	_cha_rot.resize(MAX_CHAPAS)
	_cha_vrot.resize(MAX_CHAPAS)
	_cha_esc.resize(MAX_CHAPAS)
	_cha_vida.resize(MAX_CHAPAS)
	_cha_cor.resize(MAX_CHAPAS)
	_cha_cor.fill(Color.WHITE)

	_rod_pos.resize(MAX_RODAS)
	_rod_vel.resize(MAX_RODAS)
	_rod_rot.resize(MAX_RODAS)
	_rod_vrot.resize(MAX_RODAS)
	_rod_vida.resize(MAX_RODAS)

func definir_camada(indice_1_a_7: int, ativa: bool) -> void:
	var idx := clampi(indice_1_a_7 - 1, 0, 6)
	_camadas_ativas[idx] = ativa
	if idx < _camadas.size():
		_camadas[idx].visible = ativa

func camada_ativa(indice_1_a_7: int) -> bool:
	return _camadas_ativas[clampi(indice_1_a_7 - 1, 0, 6)]

func aplicar_estilo(novo_estilo: String) -> void:
	estilo = novo_estilo if novo_estilo in ["fogo", "neon", "gasolina"] else "fogo"
	match estilo:
		"neon":
			cor_nucleo = Color("c2fbff")
			cor_fogo = Color("1f8cff")
			cor_borda = Color("6b12f0")
			cor_fumaca_topo = Color("4c4972")
			cor_fumaca_sombra = Color("131126")
		"gasolina":
			cor_nucleo = Color("ffe085")
			cor_fogo = Color("ff2805")
			cor_borda = Color("6e0502")
			cor_fumaca_topo = Color("343030")
			cor_fumaca_sombra = Color("0c0b0d")
		_:
			cor_nucleo = Color("fff0a8")
			cor_fogo = Color("ff5c08")
			cor_borda = Color("9e1002")
			cor_fumaca_topo = Color("8c827b")
			cor_fumaca_sombra = Color("24222c")
	if _mat_fogo:
		_sincronizar_uniformes()
	if _luz:
		_luz.light_color = cor_fogo.lerp(cor_nucleo, 0.35)

func aplicar_perfil_mobile(ativo: bool) -> void:
	perfil_mobile = ativo
	if _luz:
		_luz.visible = _luz.visible and (not perfil_mobile) and usar_luz_dinamica

func ajustar_iluminacao_ambiente(dir_sol: Vector3, brilho_amb: float, cor_poeira: Color) -> void:
	if _mat_fogo:
		_mat_fogo.set_shader_parameter("dir_sol", dir_sol)
	if _mat_fumaca:
		_mat_fumaca.set_shader_parameter("dir_sol", dir_sol)
		_mat_fumaca.set_shader_parameter("brilho_ambiente", brilho_amb)
	if _mat_anel:
		_mat_anel.set_shader_parameter("cor_poeira", cor_poeira)

func _sincronizar_uniformes() -> void:
	_mat_fogo.set_shader_parameter("cor_nucleo", cor_nucleo)
	_mat_fogo.set_shader_parameter("cor_fogo", cor_fogo)
	_mat_fogo.set_shader_parameter("cor_borda", cor_borda)
	_mat_fogo.set_shader_parameter("emissao_hdr", emissao_hdr)
	_mat_fogo.set_shader_parameter("escala_ruido", escala_ruido)
	_mat_fogo.set_shader_parameter("potencia_fresnel", potencia_fresnel)

	_mat_fumaca.set_shader_parameter("cor_topo", cor_fumaca_topo)
	_mat_fumaca.set_shader_parameter("cor_sombra", cor_fumaca_sombra)
	_mat_fumaca.set_shader_parameter("cor_brasa", cor_fogo)
	_mat_fumaca.set_shader_parameter("escala_ruido", escala_ruido * 0.8)
	_mat_fumaca.set_shader_parameter("potencia_fresnel", potencia_fresnel * 1.15)

	_mat_clarao.set_shader_parameter("cor_nucleo", cor_nucleo)
	_mat_clarao.set_shader_parameter("cor_quente", cor_fogo)
	_mat_clarao.set_shader_parameter("emissao_hdr", emissao_hdr * 1.1)

	_mat_faisca.set_shader_parameter("cor_nucleo", cor_nucleo)
	_mat_faisca.set_shader_parameter("cor_quente", cor_fogo)
	_mat_faisca.set_shader_parameter("emissao_hdr", emissao_hdr * 1.05)

	_mat_anel.set_shader_parameter("cor_quente", cor_fogo.lerp(cor_nucleo, 0.45))
	_mat_domo.set_shader_parameter("cor_quente", cor_fogo.lerp(cor_nucleo, 0.35))
	_mat_marca.set_shader_parameter("cor_brasa", cor_fogo)

func ajustar_solo(y_local: float, tem_chao := true) -> void:
	_solo_y = y_local
	_tem_chao = tem_chao
	if _anel_mesh:
		_anel_mesh.position.y = _solo_y + 0.08
	if _marca_mesh:
		_marca_mesh.position.y = _solo_y + 0.05

## Dispara a explosao com reuso completo dos buffers (zero alocacao de nos).
func disparar(novo_modo := -1, semente := -1) -> void:
	if novo_modo >= 0:
		modo = novo_modo
	if semente >= 0:
		_rng.seed = semente
	else:
		_rng.randomize()

	_sincronizar_uniformes()
	_limpar_instancias()
	_ativo = true
	set_process(true)
	_tempo = 0.0
	_detonou_emitido = false
	var arcade := modo == MODO_ARCADE
	_duracao_total = 1.45 if arcade else 4.6

	var e := escala
	var mob := perfil_mobile

	# --- 1) Lobulos da Bola de Fogo (03_BolaFogo + fogo residual em 07 se Destruicao Total)
	_fogo_qtd = 0
	var n_nucleo := (5 if mob else 10) if arcade else (7 if mob else 16)
	var n_secund := (3 if mob else 5) if arcade else (4 if mob else 12)
	var n_residual := 0 if arcade else (3 if mob else 8)
	var t_pico := 0.0 if (arcade or mob) else 0.065 # 65 ms de pre-ignicao visceral no PC Destruicao Total

	for i in n_nucleo:
		var ang := (float(i) / maxf(n_nucleo, 1)) * TAU + _rng.randf_range(-0.35, 0.35)
		var elev := _rng.randf_range(0.10, 0.92)
		var dir := Vector3(cos(ang) * sqrt(1.0 - elev * elev), elev, sin(ang) * sqrt(1.0 - elev * elev))
		var vel := dir * _rng.randf_range(3.2, 7.6 if arcade else 9.2) * e
		_add_fogo(
			t_pico + _rng.randf_range(0.0, 0.04),
			_rng.randf_range(0.36, 0.56) if arcade else _rng.randf_range(0.58, 0.98),
			Vector3(_rng.randf_range(-0.55, 0.55), _rng.randf_range(0.45, 1.05), _rng.randf_range(-0.9, 0.9)) * e,
			vel,
			_rng.randf_range(0.32, 0.58) * e,
			(_rng.randf_range(1.25, 1.85) if arcade else _rng.randf_range(1.45, 2.35)) * e,
			_rng.randf_range(3.8, 5.4),
			_rng.randf_range(1.4, 3.0) * e,
			1.0,
			0
		)

	# Sub-explosao assimetrica (tanque de combustivel + coluna ascendente)
	for i in n_secund:
		var ang := _rng.randf_range(0.0, TAU)
		var r_base := _rng.randf_range(0.4, 1.45) * e
		var atraso := (t_pico + _rng.randf_range(0.03, 0.10)) if arcade else (t_pico + _rng.randf_range(0.08, 0.28))
		var dir := Vector3(cos(ang) * 0.55, _rng.randf_range(0.65, 1.15), sin(ang) * 0.55).normalized()
		_add_fogo(
			atraso,
			_rng.randf_range(0.34, 0.54) if arcade else _rng.randf_range(0.68, 1.18),
			Vector3(cos(ang) * r_base, _rng.randf_range(0.6, 1.35) * e, sin(ang) * r_base * 1.15),
			dir * _rng.randf_range(3.5, 8.8) * e,
			_rng.randf_range(0.28, 0.52) * e,
			(_rng.randf_range(0.95, 1.45) if arcade else _rng.randf_range(1.15, 1.95)) * e,
			_rng.randf_range(2.8, 4.2),
			_rng.randf_range(2.2, 4.4) * e,
			0.88,
			0
		)

	# Fogo residual crepitante na carcaca (somente Destruicao Total)
	for i in n_residual:
		var bx := _rng.randf_range(-0.65, 0.65) * e
		var bz := _rng.randf_range(-1.35, 0.45) * e
		_add_fogo(
			t_pico + 0.35 + float(i) * 0.24,
			_rng.randf_range(0.95, 1.45),
			Vector3(bx, 0.52 * e, bz),
			Vector3(_rng.randf_range(-0.35, 0.35), _rng.randf_range(1.4, 2.5), _rng.randf_range(-0.35, 0.35)) * e,
			0.22 * e,
			_rng.randf_range(0.46, 0.76) * e,
			1.4,
			1.4 * e,
			0.78,
			1
		)

	# --- 2) Nuvens de Fumaca Facetadas (04_Fumaca)
	_fum_qtd = 0
	var n_anel_fum := (4 if mob else 8) if arcade else (6 if mob else 14)
	var n_pluma := (3 if mob else 5) if arcade else (7 if mob else 20)
	var n_fum_res := 0 if arcade else (2 if mob else 6)

	# Anel de fumaca/poeira na base (expande radialmente baixo, deixando a carcaca visivel)
	for i in n_anel_fum:
		var ang := (float(i) / maxf(n_anel_fum, 1)) * TAU + _rng.randf_range(-0.22, 0.22)
		var dir := Vector3(cos(ang), _rng.randf_range(0.06, 0.22), sin(ang)).normalized()
		_add_fumaca(
			t_pico + _rng.randf_range(0.06, 0.16),
			_rng.randf_range(0.68, 1.02) if arcade else _rng.randf_range(1.45, 2.35),
			Vector3(cos(ang) * 1.15, 0.36, sin(ang) * 1.25) * e,
			dir * _rng.randf_range(4.5, 8.2 if arcade else 9.6) * e,
			_rng.randf_range(0.32, 0.52) * e,
			(_rng.randf_range(0.68, 1.02) if arcade else _rng.randf_range(0.85, 1.32)) * e,
			_rng.randf_range(2.8, 4.0),
			_rng.randf_range(0.35, 0.85) * e,
			0.22,
			0
		)

	# Pluma estilizada ascendente (sobe acima da carcaca sem virar paredao opaco na camera)
	for i in n_pluma:
		var ang := _rng.randf_range(0.0, TAU)
		var r0 := _rng.randf_range(0.15, 1.05) * e
		var atraso := (t_pico + _rng.randf_range(0.08, 0.22)) if arcade else (t_pico + _rng.randf_range(0.16, 0.68))
		var vida := _rng.randf_range(0.75, 1.12) if arcade else _rng.randf_range(2.1, 3.45)
		_add_fumaca(
			atraso,
			vida,
			Vector3(cos(ang) * r0, _rng.randf_range(1.05, 1.85) * e, sin(ang) * r0),
			Vector3(cos(ang) * _rng.randf_range(0.7, 2.4), _rng.randf_range(2.4, 5.2 if arcade else 6.8), sin(ang) * _rng.randf_range(0.7, 2.4)) * e,
			_rng.randf_range(0.36, 0.60) * e,
			(_rng.randf_range(0.82, 1.22) if arcade else _rng.randf_range(1.05, 1.72)) * e,
			_rng.randf_range(1.7, 2.6),
			(_rng.randf_range(1.1, 1.9) if arcade else _rng.randf_range(2.2, 3.8)) * e,
			_rng.randf_range(0.45, 0.82),
			0
		)

	# Fumaca preta leve residual sobre a carcaca
	for i in n_fum_res:
		_add_fumaca(
			t_pico + 0.85 + float(i) * 0.45,
			_rng.randf_range(1.5, 2.2),
			Vector3(_rng.randf_range(-0.35, 0.35), 0.85, _rng.randf_range(-1.05, 0.25)) * e,
			Vector3(_rng.randf_range(-0.3, 0.5), _rng.randf_range(1.8, 2.8), _rng.randf_range(-0.3, 0.3)) * e,
			0.26 * e,
			_rng.randf_range(0.62, 0.96) * e,
			0.9,
			1.8 * e,
			0.82,
			1
		)

	# --- 3) Faiscas e Brasas Balisticas (05_Faiscas)
	_fai_qtd = (12 if mob else 32) if arcade else (18 if mob else 64)
	for i in _fai_qtd:
		var ang := _rng.randf_range(0.0, TAU)
		var elev := _rng.randf_range(0.18, 0.92)
		var dir := Vector3(cos(ang) * sqrt(1.0 - elev * elev), elev, sin(ang) * sqrt(1.0 - elev * elev))
		var spd := _rng.randf_range(9.5, 22.0 if arcade else 25.0) * e
		_fai_pos[i] = Vector3(_rng.randf_range(-0.8, 0.8), _rng.randf_range(0.45, 1.25), _rng.randf_range(-1.4, 1.4)) * e
		_fai_vel[i] = dir * spd
		_fai_idade[i] = -t_pico - _rng.randf_range(0.0, 0.05)
		_fai_vida[i] = _rng.randf_range(0.42, 0.82) if arcade else _rng.randf_range(0.75, 1.95)
		_fai_tam[i] = _rng.randf_range(0.12, 0.28) * e
		_fai_escura[i] = 1.0 if (i % 6 == 0) else 0.0
		_fai_cor[i] = cor_nucleo.lerp(cor_fogo, _rng.randf_range(0.15, 0.95))

	# --- 4) Destrocos Low-Poly do Carro: Chapas + Rodas (06_Destrocos)
	_cha_qtd = (5 if mob else 8) if arcade else (7 if mob else 16)
	var paleta_chapas := [Color("e63e2e"), Color("c92d1f"), Color("2a2b30"), Color("f5d259"), Color("18171a")]
	for i in _cha_qtd:
		var ang := (float(i) / maxf(_cha_qtd, 1)) * TAU + _rng.randf_range(-0.3, 0.3)
		var elev := _rng.randf_range(0.35, 0.88)
		var dir := Vector3(cos(ang) * sqrt(1.0 - elev * elev), elev, sin(ang) * sqrt(1.0 - elev * elev))
		_cha_pos[i] = Vector3(_rng.randf_range(-0.85, 0.85), _rng.randf_range(0.45, 1.15), _rng.randf_range(-1.6, 1.6)) * e
		_cha_vel[i] = dir * _rng.randf_range(6.5, 14.5 if arcade else 16.5) * e
		_cha_rot[i] = Vector3(_rng.randf_range(0, TAU), _rng.randf_range(0, TAU), _rng.randf_range(0, TAU))
		_cha_vrot[i] = Vector3(_rng.randf_range(-12, 12), _rng.randf_range(-12, 12), _rng.randf_range(-12, 12))
		_cha_esc[i] = Vector3(_rng.randf_range(0.55, 1.25), _rng.randf_range(0.75, 1.35), _rng.randf_range(0.55, 1.25)) * e
		_cha_vida[i] = _rng.randf_range(0.85, 1.25) if arcade else _rng.randf_range(2.6, 4.1)
		_cha_cor[i] = paleta_chapas[i % paleta_chapas.size()]

	_rod_qtd = (0 if mob else 2) if arcade else (0 if mob else 4)
	var orig_rodas := [
		Vector3(-0.96, 0.42, -1.32), Vector3(0.96, 0.42, -1.32),
		Vector3(-0.96, 0.42, 1.32), Vector3(0.96, 0.42, 1.32),
	]
	for i in _rod_qtd:
		var p0: Vector3 = orig_rodas[i] * e
		var fora := Vector3(p0.x, 0.0, p0.z * 0.65).normalized()
		_rod_pos[i] = p0
		_rod_vel[i] = (fora * _rng.randf_range(5.5, 9.8) + Vector3.UP * _rng.randf_range(6.2, 10.4)) * e
		_rod_rot[i] = Vector3.ZERO
		_rod_vrot[i] = Vector3(_rng.randf_range(-11, 11), _rng.randf_range(-6, 6), _rng.randf_range(-9, 9))
		_rod_vida[i] = 1.15 if arcade else 4.2

	# Forca atualizacao imediata do quadro t=0
	_atualizar_simulacao(0.0)

func cancelar() -> void:
	_ativo = false
	set_process(false)
	_tempo = 0.0
	_detonou_emitido = false
	_limpar_instancias()

func _limpar_instancias() -> void:
	if _clarao_mesh:
		_clarao_mesh.visible = false
	if _pre_ignicao_mesh:
		_pre_ignicao_mesh.visible = false
	if _luz:
		_luz.visible = false
		_luz.light_energy = 0.0
	if _anel_mesh:
		_anel_mesh.visible = false
	if _domo_mesh:
		_domo_mesh.visible = false
	if _marca_mesh:
		_marca_mesh.visible = false
	for mmi in [_mm_fogo, _mm_fumaca, _mm_faiscas, _mm_chapas, _mm_rodas]:
		if mmi:
			mmi.visible = false
			if mmi.multimesh:
				mmi.multimesh.visible_instance_count = 0

func _add_fogo(atraso: float, vida: float, p0: Vector3, vel: Vector3, r0: float, r1: float, arrasto: float, sobe: float, calor: float, res: int) -> void:
	if _fogo_qtd >= MAX_FOGO:
		return
	var i := _fogo_qtd
	_fogo_qtd += 1
	_fogo_atraso[i] = atraso
	_fogo_vida[i] = vida
	_fogo_pos0[i] = p0
	_fogo_vel[i] = vel
	_fogo_r0[i] = r0
	_fogo_r1[i] = r1
	_fogo_sem[i] = _rng.randf_range(0.0, 40.0)
	_fogo_arrasto[i] = arrasto
	_fogo_sobe[i] = sobe
	_fogo_calor[i] = calor
	_fogo_residual[i] = res

func _add_fumaca(atraso: float, vida: float, p0: Vector3, vel: Vector3, r0: float, r1: float, arrasto: float, sobe: float, fuligem: float, res: int) -> void:
	if _fum_qtd >= MAX_FUMACA:
		return
	var i := _fum_qtd
	_fum_qtd += 1
	_fum_atraso[i] = atraso
	_fum_vida[i] = vida
	_fum_pos0[i] = p0
	_fum_vel[i] = vel
	_fum_r0[i] = r0
	_fum_r1[i] = r1
	_fum_sem[i] = _rng.randf_range(0.0, 40.0)
	_fum_arrasto[i] = arrasto
	_fum_sobe[i] = sobe
	_fum_fuligem[i] = fuligem
	_fum_residual[i] = res

func _process(delta: float) -> void:
	if not _ativo:
		_ultimo_cpu_us = 0
		return
	var t_ini := Time.get_ticks_usec()
	var dt := delta * velocidade_anim
	_tempo += dt
	_atualizar_simulacao(dt)
	_ultimo_cpu_us = Time.get_ticks_usec() - t_ini
	if _tempo >= _duracao_total:
		_ativo = false
		set_process(false)
		_limpar_instancias()
		concluiu.emit()

func _atualizar_simulacao(dt: float) -> void:
	var arcade := modo == MODO_ARCADE
	var t_pico := 0.0 if arcade else 0.065
	var t_pos := _tempo - t_pico
	var e := escala

	if not _detonou_emitido and t_pos >= 0.0:
		_detonou_emitido = true
		detonou.emit(modo)

	_mat_fogo.set_shader_parameter("tempo_global", _tempo)
	_mat_fumaca.set_shader_parameter("tempo_global", _tempo)
	_mat_marca.set_shader_parameter("tempo_global", _tempo)

	# --- 01 Origem, Pre-ignicao e Clarao
	var mostra_pre := (not arcade) and _tempo < t_pico and _camadas_ativas[0]
	_pre_ignicao_mesh.visible = mostra_pre
	if mostra_pre:
		var u_pre := clampf(_tempo / maxf(t_pico, 0.001), 0.0, 1.0)
		var sc_pre := lerpf(0.45, 1.85, u_pre * u_pre) * e
		_pre_ignicao_mesh.position = Vector3(0, 0.95 * e, -0.95 * e)
		_pre_ignicao_mesh.scale = Vector3.ONE * sc_pre
		_pre_ignicao_mesh.rotation.y = _tempo * 18.0

	var dur_clarao := 0.09 if arcade else 0.13
	var mostra_clarao := t_pos >= 0.0 and t_pos < dur_clarao and _camadas_ativas[0]
	_clarao_mesh.visible = mostra_clarao
	if mostra_clarao:
		var u := clampf(t_pos / dur_clarao, 0.0, 1.0)
		var pico := sin(minf(u * 2.2, 1.0) * PI * 0.5) * (1.0 - u * u)
		var sc := lerpf(1.4, 5.2 if arcade else 6.8, sqrt(u)) * e
		_clarao_mesh.position = Vector3(0, 1.15 * e, 0)
		_clarao_mesh.scale = Vector3.ONE * sc * maxf(pico, 0.15)
		_clarao_mesh.rotation = Vector3(u * 0.5, u * 1.4, u * 0.7)

	# Luz dinamica (desligada no perfil mobile)
	var dur_luz := 0.28 if arcade else 0.65
	if _camadas_ativas[0] and usar_luz_dinamica and not perfil_mobile and t_pos >= 0.0 and t_pos < dur_luz:
		var ul := t_pos / dur_luz
		_luz.visible = true
		_luz.light_energy = (10.5 if arcade else 15.0) * pow(1.0 - ul, 2.4)
		_luz.omni_range = (10.5 if arcade else 14.5) * e
	else:
		_luz.visible = false

	# --- 02 Onda de Choque (Anel irregular no chao + Domo de pressao)
	var dur_anel := 0.36 if arcade else 0.58
	if _camadas_ativas[1] and t_pos >= 0.0 and t_pos < dur_anel:
		var ua := t_pos / dur_anel
		_anel_mesh.visible = true
		_anel_mesh.scale = Vector3.ONE * (10.2 if arcade else 14.5) * e
		_mat_anel.set_shader_parameter("progresso", ua)
		_mat_anel.set_shader_parameter("opacidade", 1.0)
	else:
		_anel_mesh.visible = false

	var dur_domo := 0.11 if arcade else 0.15
	if _camadas_ativas[1] and not perfil_mobile and t_pos >= 0.0 and t_pos < dur_domo:
		var ud := t_pos / dur_domo
		_domo_mesh.visible = true
		_domo_mesh.scale = Vector3.ONE * lerpf(0.9, 3.8 if arcade else 4.8, sqrt(ud)) * e
		_mat_domo.set_shader_parameter("progresso", ud)
		_mat_domo.set_shader_parameter("opacidade", 0.78)
	else:
		_domo_mesh.visible = false

	# --- 03 Bola de Fogo (+ fogo residual controlado pela camada 07)
	var mm_f := _mm_fogo.multimesh
	var f_ativos := 0
	for i in _fogo_qtd:
		var eh_res := _fogo_residual[i] == 1
		var camada_ok := _camadas_ativas[6] if eh_res else _camadas_ativas[2]
		var idade := _tempo - _fogo_atraso[i]
		if not camada_ok or idade < 0.0 or idade >= _fogo_vida[i]:
			continue
		var u := idade / _fogo_vida[i]
		var k := _fogo_arrasto[i]
		var desl := _fogo_vel[i] * ((1.0 - exp(-k * idade)) / maxf(k, 0.01))
		var pos := _fogo_pos0[i] + desl + Vector3.UP * (_fogo_sobe[i] * idade * idade * 0.45)
		var r := lerpf(_fogo_r0[i], _fogo_r1[i], 1.0 - pow(1.0 - minf(u * 1.45, 1.0), 3.0))
		r *= lerpf(1.0, 0.18, smoothstep(0.55, 1.0, u))
		pos.y = maxf(pos.y, _solo_y + r * 0.35)
		var b := Basis.from_euler(Vector3(_fogo_sem[i] + idade * 1.4, _fogo_sem[i] * 0.7 - idade * 1.9, idade * 0.9)).scaled(Vector3.ONE * r)
		mm_f.set_instance_transform(f_ativos, Transform3D(b, pos))
		mm_f.set_instance_custom_data(f_ativos, Color(u, _fogo_sem[i], _fogo_calor[i], 0.85 if eh_res else 1.15))
		f_ativos += 1
	mm_f.visible_instance_count = f_ativos
	_mm_fogo.visible = f_ativos > 0

	# --- 04 Fumaca Facetada (+ fumaca residual controlada pela camada 07)
	var mm_s := _mm_fumaca.multimesh
	var s_ativos := 0
	var rebatimento_global := clampf(1.0 - t_pos / (0.42 if arcade else 0.95), 0.0, 1.0) if t_pos >= 0.0 else 0.0
	for i in _fum_qtd:
		var eh_res := _fum_residual[i] == 1
		var camada_ok := _camadas_ativas[6] if eh_res else _camadas_ativas[3]
		var idade := _tempo - _fum_atraso[i]
		if not camada_ok or idade < 0.0 or idade >= _fum_vida[i]:
			continue
		var u := idade / _fum_vida[i]
		var k := _fum_arrasto[i]
		var desl := _fum_vel[i] * ((1.0 - exp(-k * idade)) / maxf(k, 0.01))
		var pos := _fum_pos0[i] + desl + Vector3.UP * (_fum_sobe[i] * idade * (0.45 + 0.55 * u))
		var r := lerpf(_fum_r0[i], _fum_r1[i], sqrt(minf(u * 1.45, 1.0)))
		# Encolhimento organico estilo Zelda/Stylized AAA nos ultimos 45%: evita casca oca cortada!
		r *= (1.0 - smoothstep(0.52, 1.0, u))
		pos.y = maxf(pos.y, _solo_y + r * 0.42)
		var b := Basis.from_euler(Vector3(_fum_sem[i] + idade * 0.5, _fum_sem[i] * 0.6 + idade * 0.7, idade * 0.4)).scaled(Vector3.ONE * r)
		mm_s.set_instance_transform(s_ativos, Transform3D(b, pos))
		var brasa_inst := 0.25 * (1.0 - u) if eh_res else rebatimento_global * (1.0 - smoothstep(0.0, 0.45, u))
		mm_s.set_instance_custom_data(s_ativos, Color(u, _fum_sem[i], brasa_inst, _fum_fuligem[i]))
		s_ativos += 1
	mm_s.visible_instance_count = s_ativos
	_mm_fumaca.visible = s_ativos > 0

	# --- 05 Faiscas e Brasas Balisticas com quique
	var mm_fa := _mm_faiscas.multimesh
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	var cam_pos := to_local(cam.global_position) if cam else Vector3(0, 5, 12)
	var fa_ativos := 0
	if _camadas_ativas[4]:
		for i in _fai_qtd:
			_fai_idade[i] += dt
			var id := _fai_idade[i]
			if id < 0.0 or id >= _fai_vida[i]:
				continue
			if dt > 0.0:
				_fai_vel[i].y -= 24.0 * dt
				_fai_vel[i] *= exp(-1.6 * dt)
				_fai_pos[i] += _fai_vel[i] * dt
				if _fai_pos[i].y < _solo_y + 0.05:
					_fai_pos[i].y = _solo_y + 0.05
					_fai_vel[i].y = absf(_fai_vel[i].y) * 0.46
					_fai_vel[i].x *= 0.72
					_fai_vel[i].z *= 0.72
			var u := id / _fai_vida[i]
			var spd := _fai_vel[i].length()
			var dir := _fai_vel[i] / maxf(spd, 0.01)
			var ate := (cam_pos - _fai_pos[i]).normalized()
			var lado := dir.cross(ate)
			if lado.length_squared() < 0.001:
				lado = Vector3.RIGHT
			else:
				lado = lado.normalized()
			var norm := lado.cross(dir).normalized()
			var larg := _fai_tam[i] * (1.0 - u * 0.55)
			var comp := larg * clampf(1.8 + spd * 0.32, 1.8, 7.5)
			var b := Basis(lado * larg, dir * comp, norm * larg)
			mm_fa.set_instance_transform(fa_ativos, Transform3D(b, _fai_pos[i]))
			mm_fa.set_instance_color(fa_ativos, _fai_cor[i])
			mm_fa.set_instance_custom_data(fa_ativos, Color(u, _fai_escura[i], 0.0, 0.0))
			fa_ativos += 1
	mm_fa.visible_instance_count = fa_ativos
	_mm_faiscas.visible = fa_ativos > 0

	# --- 06 Destrocos Low-Poly (Chapas + Rodas com quique e atrito)
	var mm_c := _mm_chapas.multimesh
	var c_ativos := 0
	if _camadas_ativas[5] and t_pos >= 0.0:
		for i in _cha_qtd:
			if t_pos >= _cha_vida[i]:
				continue
			if dt > 0.0:
				_cha_vel[i].y -= 26.0 * dt
				_cha_pos[i] += _cha_vel[i] * dt
				_cha_rot[i] += _cha_vrot[i] * dt
				if _cha_pos[i].y < _solo_y + 0.08:
					_cha_pos[i].y = _solo_y + 0.08
					if absf(_cha_vel[i].y) > 0.8:
						_cha_vel[i].y = absf(_cha_vel[i].y) * 0.38
					else:
						_cha_vel[i].y = 0.0
					_cha_vel[i].x *= exp(-5.0 * dt)
					_cha_vel[i].z *= exp(-5.0 * dt)
					_cha_vrot[i] *= exp(-6.0 * dt)
			var u := t_pos / _cha_vida[i]
			var sumir := 1.0 - smoothstep(0.82, 1.0, u)
			var b := Basis.from_euler(_cha_rot[i]).scaled(_cha_esc[i] * sumir)
			mm_c.set_instance_transform(c_ativos, Transform3D(b, _cha_pos[i]))
			mm_c.set_instance_color(c_ativos, _cha_cor[i])
			c_ativos += 1
	mm_c.visible_instance_count = c_ativos
	_mm_chapas.visible = c_ativos > 0

	var mm_r := _mm_rodas.multimesh
	var r_ativos := 0
	if _camadas_ativas[5] and t_pos >= 0.0:
		for i in _rod_qtd:
			if t_pos >= _rod_vida[i]:
				continue
			if dt > 0.0:
				_rod_vel[i].y -= 25.0 * dt
				_rod_pos[i] += _rod_vel[i] * dt
				_rod_rot[i] += _rod_vrot[i] * dt
				if _rod_pos[i].y < _solo_y + 0.38 * e:
					_rod_pos[i].y = _solo_y + 0.38 * e
					if absf(_rod_vel[i].y) > 0.9:
						_rod_vel[i].y = absf(_rod_vel[i].y) * 0.48
					else:
						_rod_vel[i].y = 0.0
					_rod_vel[i].x *= exp(-2.2 * dt)
					_rod_vel[i].z *= exp(-2.2 * dt)
					_rod_vrot[i] *= exp(-2.4 * dt)
			var u := t_pos / _rod_vida[i]
			var sumir := 1.0 - smoothstep(0.84, 1.0, u)
			var b := Basis.from_euler(_rod_rot[i]).scaled(Vector3.ONE * e * sumir)
			mm_r.set_instance_transform(r_ativos, Transform3D(b, _rod_pos[i]))
			r_ativos += 1
	mm_r.visible_instance_count = r_ativos
	_mm_rodas.visible = r_ativos > 0

	# --- 07 Marca Queimada Irregular no Solo
	if _camadas_ativas[6] and _tem_chao and t_pos >= 0.0:
		var u_m := clampf(t_pos / maxf(_duracao_total - t_pico, 0.1), 0.0, 1.0)
		var op := smoothstep(0.0, 0.06, u_m) * (1.0 - smoothstep(0.75, 1.0, u_m))
		var brasa_chao := (1.0 - smoothstep(0.05, 0.55 if arcade else 0.72, u_m)) * (0.75 if arcade else 1.25)
		_marca_mesh.visible = op > 0.01
		_marca_mesh.scale = Vector3.ONE * (6.2 if arcade else 8.8) * e
		_mat_marca.set_shader_parameter("opacidade", op)
		_mat_marca.set_shader_parameter("calor_brasa", brasa_chao)
	else:
		_marca_mesh.visible = false

## Retorna telemetria exata do quadro atual para medicao de orcamento.
func estatisticas() -> Dictionary:
	var elem := 0
	var draws := 0
	if _clarao_mesh and _clarao_mesh.visible:
		elem += 1; draws += 1
	if _pre_ignicao_mesh and _pre_ignicao_mesh.visible:
		elem += 1; draws += 1
	if _anel_mesh and _anel_mesh.visible:
		elem += 1; draws += 1
	if _domo_mesh and _domo_mesh.visible:
		elem += 1; draws += 1
	if _marca_mesh and _marca_mesh.visible:
		elem += 1; draws += 1

	var f_c := _contar_visiveis(_mm_fogo)
	var s_c := _contar_visiveis(_mm_fumaca)
	var fa_c := _contar_visiveis(_mm_faiscas)
	var ch_c := _contar_visiveis(_mm_chapas)
	var rd_c := _contar_visiveis(_mm_rodas)
	if f_c > 0: draws += 1
	if s_c > 0: draws += 1
	if fa_c > 0: draws += 1
	if ch_c > 0: draws += 1
	if rd_c > 0: draws += 1
	elem += f_c + s_c + fa_c + ch_c + rd_c
	return {
		"ativo": _ativo,
		"tempo": _tempo,
		"elementos": elem,
		"fogo": f_c,
		"fumaca": s_c,
		"faiscas": fa_c,
		"destrocos": ch_c + rd_c,
		"draws_efeito": draws,
		"cpu_us": _ultimo_cpu_us,
	}

static func _contar_visiveis(mmi: MultiMeshInstance3D) -> int:
	if mmi == null or not mmi.visible or mmi.multimesh == null:
		return 0
	return maxi(0, mmi.multimesh.visible_instance_count)
