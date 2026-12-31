## Armas do Tanuki (o carro nao tem tiro comum):
## 1) Mina grudenta (sticky mine): lancada pela boca do lancador no teto do Tanuki na direcao da mira
##    com arco balistico leve.
##    - Se acertar um carro inimigo: gruda na lataria acompanhando posicao e rotacao, fica visivel
##      para todos, pulsa acelerando com som curto de alerta por MINA_FUSIVEL s (1,5 s) e explode
##      causando dano + lentidao (e splash curto em inimigos colados).
##    - Se acertar o ambiente (chao/parede/obstaculo): fica plantada por MINA_DURACAO s (60 s), sem
##      limite de minas simultaneas. Somente o dono a ve opaca (0.0); todos os outros (inclusive
##      outro Tanuki) a veem semitransparente (0.5). Explode instantaneamente se um inimigo entrar
##      no raio MINA_DETONA; se ninguem ativar em 60 s, some sem explodir.
## 2) Pancada: batendo de verdade num inimigo, empurra o alvo e lanca uma granada pelo cano traseiro onde ele esta.
##    A granada acerta GRANADA_ACERTO das vezes; nas outras cai ao lado e nao machuca.
extends Node3D

const Poderes := preload("res://scripts/poderes.gd")
const MINA_GLB := preload("res://modelos/mina.glb")
const SERRA_GLB := preload("res://modelos/serra.glb")
const Mobile := preload("res://scripts/mobile.gd")
# serra (mantida por compatibilidade com tela_carga/rede)
const SERRA_DANO := 40.0
const SERRA_TEMPO_DANO := 5.0
const SERRA_PASSO := 0.5
const SERRA_GIRA := 4.0
const SERRA_LENTIDAO := 2.0
const SERRA_RAIO := 0.65
const SERRA_DENTRO := 0.35
const SERRA_ALCANCE := 42.0
const SERRA_QUEDA := 40.0
const SERRA_CHAO_DANO := SERRA_DANO * 0.5
const SERRA_CHAO_DESCANSO := 1.5
const SERRA_CHAO_MIN := 3.0
const SERRA_TRANSPARENCIA := 0.55
const MEIA_LARGURA := 1.15
# lancador fisico no teto do Tanuki (chassi atual tem pico y=4.03)
const LANCADOR_POS := Vector3(0.0, 4.00, 0.28)
const LANCADOR_BOCA_LOCAL := Vector3(0.0, 0.18, -0.96)
# mina grudenta
const MINA_VEL := 36.0 # m/s: velocidade horizontal base de lancamento
const MINA_GRAVIDADE := 14.0 # m/s2: arco balistico leve
const MINA_ALCANCE := 38.0 # m: alcance alvo da mira
const MINA_FUSIVEL := 1.5 # s: tempo piscando apos grudar num carro ate explodir
const MINA_DURACAO := 60.0 # s: tempo de vida da mina plantada no ambiente antes de sumir sem explodir
const MINA_OUTRO_TRANSPARENCIA := 0.5 # transparencia (~50%) da mina plantada para todos exceto o dono
const MINA_DETONA := 3.2 # m: raio de detonacao imediata (plantada) e splash (grudada)
const MINA_ALTURA := 2.5 # m: diferenca maxima de altura para proximidade/splash (ponte, viaduto)
const MINA_RAIO_ACERTO := 0.45 # m: folga de acerto no corpo do carro em voo
const MINA_VOO_MAX := 3.0 # s: teto de seguranca em voo
const MINA_DANO := 35.0
const MINA_LENTIDAO := 1.5 # s
# pancada e granada
const PANCADA_MIN := 6.0 # m/s do Tanuki na direcao do alvo: abaixo disso e encostao, nao pancada
const EMPURRAO := 7.5 # m/s somados ao alvo
const GRANADA_DANO := 15.0
const GRANADA_VOO := 0.5 # s
const GRANADA_ESPERA := 3.0 # s entre duas granadas do mesmo Tanuki
const GRANADA_ACERTO := 0.9
const GRANADA_ARCO := 2.6 # m de altura no meio do voo
const GRANADA_ERRO := Vector2(2.5, 3.5) # m ao lado do alvo quando erra

var combate: Node3D
var minas: Array = [] # {no, luz, halo, mat_luz, mat_halo, dono, estado, pos, vel, idade, fusivel, tempo_plantada, fase, prox_bip, grudado, local_t, visivel}
var granadas: Array = [] # {no, de, ate, t, alvo, acerta, dono}
var serras: Array = [] # {no, disco, estado, dono, vel, andou, vitima, local, t, mordidas, faisca}
enum {VOANDO, PRESA, NO_CHAO}
var _descanso := {} # carro -> s ate poder ser pego de novo por uma serra no chao
var _espera := {} # Tanuki -> s ate a proxima granada
var contagem := {"minas": 0, "detonadas": 0, "grudadas": 0, "expiradas": 0, "granadas": 0, "granadas_certas": 0,
	"serras": 0, "serras_certas": 0, "serras_chao": 0} # para testes e balanceamento
var _rng := RandomNumberGenerator.new()
var _consulta := PhysicsRayQueryParameters3D.new()
var _obs_vis: Object = null

var _malha_luz: SphereMesh
var _malha_halo: SphereMesh

func _ready() -> void:
	_rng.randomize()

## Testes fixam o sorteio da granada.
func semear(semente: int) -> void:
	_rng.seed = semente

## Mesma equipe (quando houver equipes) ou o proprio carro: nao gruda nem leva dano da mina/granada.
static func aliado(a: Object, b: Object) -> bool:
	if a == b:
		return true
	if a == null or b == null:
		return false
	var ea: Variant = a.get("equipe")
	var eb: Variant = b.get("equipe")
	return ea != null and eb != null and str(ea) != "" and ea == eb

# ---------------------------------------------------------------- lancador no teto do Tanuki

static func _mat_lancador(cor: Color, metal: float, rug: float, emissao := Color(0, 0, 0, 0), energia := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = cor
	m.metallic = metal
	m.roughness = rug
	if energia > 0.0:
		m.emission_enabled = true
		m.emission = emissao
		m.emission_energy_multiplier = energia
	else:
		m.rim_enabled = true
		m.rim = 0.34
		m.rim_tint = 0.45
	return m

## Monta o lancador fisico de minas no teto do Tanuki: base fixa + torreta giratoria + cano curto chanfrado + neon + BocaLancador.
static func montar_lancador(pai: Node3D) -> Dictionary:
	var raiz := Node3D.new()
	raiz.name = "LancadorMina"
	raiz.position = LANCADOR_POS
	pai.add_child(raiz)

	var mat_escuro := _mat_lancador(Color("252a32"), 0.72, 0.36)
	var mat_grafite := _mat_lancador(Color("343c47"), 0.62, 0.40)
	var mat_aco := _mat_lancador(Color("525d6d"), 0.78, 0.28)
	var mat_boca := _mat_lancador(Color("0a0d12"), 0.1, 0.95)
	var mat_neon := _mat_lancador(Color("ff7a22"), 0.1, 0.25, Color("ff6a1a"), 2.2)

	var base_mesh := CylinderMesh.new()
	base_mesh.top_radius = 0.36
	base_mesh.bottom_radius = 0.44
	base_mesh.height = 0.16
	base_mesh.radial_segments = 12
	base_mesh.rings = 1
	var base := MeshInstance3D.new()
	base.name = "Base"
	base.mesh = base_mesh
	base.material_override = mat_escuro
	base.position = Vector3(0.0, 0.02, 0.0)
	raiz.add_child(base)

	var torreta := Node3D.new()
	torreta.name = "Torreta"
	torreta.position = Vector3(0.0, 0.10, 0.0)
	raiz.add_child(torreta)

	var arma := Node3D.new()
	arma.name = "Arma"
	torreta.add_child(arma)

	var carc_mesh := BoxMesh.new()
	carc_mesh.size = Vector3(0.46, 0.26, 0.58)
	var carc := MeshInstance3D.new()
	carc.name = "Carcaca"
	carc.mesh = carc_mesh
	carc.material_override = mat_grafite
	carc.position = Vector3(0.0, 0.16, 0.04)
	arma.add_child(carc)

	var tampa_mesh := BoxMesh.new()
	tampa_mesh.size = Vector3(0.36, 0.09, 0.44)
	var tampa := MeshInstance3D.new()
	tampa.name = "Tampa"
	tampa.mesh = tampa_mesh
	tampa.material_override = mat_aco
	tampa.position = Vector3(0.0, 0.32, 0.08)
	arma.add_child(tampa)

	var cano_mesh := CylinderMesh.new()
	cano_mesh.top_radius = 0.16
	cano_mesh.bottom_radius = 0.19
	cano_mesh.height = 0.64
	cano_mesh.radial_segments = 12
	cano_mesh.rings = 1
	var cano := MeshInstance3D.new()
	cano.name = "Cano"
	cano.mesh = cano_mesh
	cano.material_override = mat_escuro
	cano.rotation.x = PI * 0.5
	cano.position = Vector3(0.0, 0.18, -0.44)
	arma.add_child(cano)

	var bocal_mesh := CylinderMesh.new()
	bocal_mesh.top_radius = 0.22
	bocal_mesh.bottom_radius = 0.17
	bocal_mesh.height = 0.14
	bocal_mesh.radial_segments = 12
	bocal_mesh.rings = 1
	var bocal := MeshInstance3D.new()
	bocal.name = "Bocal"
	bocal.mesh = bocal_mesh
	bocal.material_override = mat_aco
	bocal.rotation.x = PI * 0.5
	bocal.position = Vector3(0.0, 0.18, -0.80)
	arma.add_child(bocal)

	var fundo_mesh := CylinderMesh.new()
	fundo_mesh.top_radius = 0.13
	fundo_mesh.bottom_radius = 0.13
	fundo_mesh.height = 0.04
	fundo_mesh.radial_segments = 10
	fundo_mesh.rings = 1
	var fundo := MeshInstance3D.new()
	fundo.name = "FundoBoca"
	fundo.mesh = fundo_mesh
	fundo.material_override = mat_boca
	fundo.rotation.x = PI * 0.5
	fundo.position = Vector3(0.0, 0.18, -0.85)
	fundo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	arma.add_child(fundo)

	var trilho_mesh := BoxMesh.new()
	trilho_mesh.size = Vector3(0.05, 0.06, 0.42)
	for lado in [-1.0, 1.0]:
		var tr := MeshInstance3D.new()
		tr.name = "TrilhoE" if lado < 0.0 else "TrilhoD"
		tr.mesh = trilho_mesh
		tr.material_override = mat_neon
		tr.position = Vector3(0.24 * lado, 0.18, -0.02)
		tr.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		arma.add_child(tr)

	var anel_mesh := CylinderMesh.new()
	anel_mesh.top_radius = 0.205
	anel_mesh.bottom_radius = 0.205
	anel_mesh.height = 0.06
	anel_mesh.radial_segments = 12
	anel_mesh.rings = 1
	var anel := MeshInstance3D.new()
	anel.name = "AnelNeon"
	anel.mesh = anel_mesh
	anel.material_override = mat_neon
	anel.rotation.x = PI * 0.5
	anel.position = Vector3(0.0, 0.18, -0.70)
	anel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	arma.add_child(anel)

	var boca := Marker3D.new()
	boca.name = "BocaLancador"
	boca.position = LANCADOR_BOCA_LOCAL
	arma.add_child(boca)

	return {"raiz": raiz, "torreta": torreta, "arma": arma, "boca": boca}

# ---------------------------------------------------------------- minas grudentas

## Base ortonormal mao-direita com o eixo Y apontando para a normal da superficie/lataria.
static func _base_normal(normal: Vector3) -> Basis:
	var n := normal.normalized() if normal.length_squared() > 0.001 else Vector3.UP
	var ref := Vector3.FORWARD if absf(n.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT
	var x := ref.cross(n).normalized()
	var z := x.cross(n).normalized()
	return Basis(x, n, z).orthonormalized()

func _garantir_malhas_aviso() -> void:
	if _malha_luz == null:
		_malha_luz = SphereMesh.new()
		_malha_luz.radius = 0.17
		_malha_luz.height = 0.24
		_malha_luz.radial_segments = 10
		_malha_luz.rings = 5
	if _malha_halo == null:
		_malha_halo = SphereMesh.new()
		_malha_halo.radius = 0.34
		_malha_halo.height = 0.34
		_malha_halo.radial_segments = 10
		_malha_halo.rings = 5

## Instancia a malha da mina com indicador visual pulsante leve (sem luz dinamica no mobile).
func criar_visual_mina() -> Dictionary:
	_garantir_malhas_aviso()
	var no: Node3D = MINA_GLB.instantiate()
	no.name = "Mina"
	no.visible = true
	for mi in no.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat_luz := StandardMaterial3D.new()
	mat_luz.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat_luz.albedo_color = Color(1.0, 0.38, 0.1)
	var luz := MeshInstance3D.new()
	luz.name = "AvisoLuz"
	luz.mesh = _malha_luz
	luz.material_override = mat_luz
	luz.position = Vector3(0.0, 0.20, 0.0)
	luz.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	no.add_child(luz)
	var mat_halo := StandardMaterial3D.new()
	mat_halo.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat_halo.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat_halo.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat_halo.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat_halo.albedo_color = Color(1.0, 0.28, 0.06, 0.38)
	var halo := MeshInstance3D.new()
	halo.name = "AvisoHalo"
	halo.mesh = _malha_halo
	halo.material_override = mat_halo
	halo.position = Vector3(0.0, 0.20, 0.0)
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	no.add_child(halo)
	return {"no": no, "luz": luz, "halo": halo, "mat_luz": mat_luz, "mat_halo": mat_halo}

## Lanca uma mina grudenta de "origem" mirando em "destino", com arco balistico leve. Sem limite maximo.
func lancar_mina(dono: Node3D, origem: Vector3, destino: Vector3) -> Dictionary:
	var delta_p := destino - origem
	var dist3 := delta_p.length()
	var alcance := MINA_ALCANCE * Poderes.fator_alcance(dono)
	if dist3 > alcance and dist3 > 0.01:
		delta_p = delta_p * (alcance / dist3)
	var dir_h := Vector3(delta_p.x, 0.0, delta_p.z)
	var dist_h := dir_h.length()
	if dist_h < 0.05:
		dir_h = -dono.global_basis.z if dono != null and is_instance_valid(dono) else Vector3.FORWARD
		dir_h.y = 0.0
		dir_h = dir_h.normalized() if dir_h.length_squared() > 0.001 else Vector3.FORWARD
		dist_h = 2.0
	else:
		dir_h /= dist_h
	var vel_dono: Variant = dono.get("velocity") if dono != null and is_instance_valid(dono) else null
	var boost := clampf((vel_dono as Vector3).dot(dir_h), 0.0, 22.0) if vel_dono is Vector3 else 0.0
	var v_h := MINA_VEL + boost
	var t_voo := clampf(dist_h / v_h, 0.06, 1.35)
	var vy := clampf((delta_p.y + 0.5 * MINA_GRAVIDADE * t_voo * t_voo) / t_voo, -12.0, 18.0)
	var vel := dir_h * v_h + Vector3.UP * vy
	var vis := criar_visual_mina()
	var no: Node3D = vis.no
	add_child(no)
	no.global_position = origem
	var m := {
		"no": no, "luz": vis.luz, "halo": vis.halo, "mat_luz": vis.mat_luz, "mat_halo": vis.mat_halo,
		"dono": dono, "estado": "voo", "pos": origem, "vel": vel, "idade": 0.0, "fusivel": 0.0,
		"tempo_plantada": 0.0, "fase": 0.0, "prox_bip": 0.0, "grudado": null, "local_t": Transform3D.IDENTITY, "visivel": true,
	}
	minas.append(m)
	_mostrar(m)
	contagem.minas += 1
	combate.som.tocar("isca_pop", origem, 0.04)
	return m

## Planta uma mina diretamente no chao/superficie (atalho mantido para testes de altura/andares).
func soltar_mina(dono: Node3D, perto: Vector3) -> Dictionary:
	var pos := _no_chao(perto)
	var vis := criar_visual_mina()
	var no: Node3D = vis.no
	add_child(no)
	var m := {
		"no": no, "luz": vis.luz, "halo": vis.halo, "mat_luz": vis.mat_luz, "mat_halo": vis.mat_halo,
		"dono": dono, "estado": "plantada", "pos": pos[0], "vel": Vector3.ZERO, "idade": 0.0, "fusivel": 0.0,
		"tempo_plantada": 0.0, "fase": 0.0, "prox_bip": 0.0, "grudado": null, "local_t": Transform3D.IDENTITY, "visivel": true,
	}
	minas.append(m)
	contagem.minas += 1
	_plantar(m, pos[0], pos[1])
	return m

func minas_de(dono: Node3D) -> Array:
	return minas.filter(func(m: Dictionary) -> bool: return m.dono == dono)

## [ponto no chao, normal] logo abaixo de "perto" (rampa, ponte e tunel contam como chao).
func _no_chao(perto: Vector3) -> Array:
	_consulta.from = perto + Vector3.UP * 1.5
	_consulta.to = perto + Vector3.DOWN * 6.0
	var fora: Array[RID] = []
	for c in combate.todos():
		if c is CollisionObject3D:
			fora.append((c as CollisionObject3D).get_rid())
	_consulta.exclude = fora
	var bate := get_world_3d().direct_space_state.intersect_ray(_consulta) if is_inside_tree() else {}
	if bate:
		return [bate.position as Vector3, bate.normal as Vector3]
	var y: float = combate.arena.altura_em(perto.x, perto.z, perto.y) if combate.arena and combate.arena.has_method("altura_em") else perto.y
	return [Vector3(perto.x, y, perto.z), Vector3.UP]

func _tirar(m: Dictionary) -> void:
	if is_instance_valid(m.no):
		m.no.queue_free()
	minas.erase(m)

## Distancia planar da mina ao carro; INF se fora da janela vertical (ponte, viaduto, salto).
static func distancia(mina_pos: Vector3, carro: Node3D) -> float:
	var p: Vector3 = carro.global_position
	if absf(p.y - mina_pos.y) > MINA_ALTURA:
		return INF
	return Vector2(p.x - mina_pos.x, p.z - mina_pos.z).length()

## Gruda a mina diretamente na lataria de um carro inimigo (pulsa 1,5 s e explode).
func _grudar(m: Dictionary, ponto: Vector3, normal: Vector3, alvo: Node3D) -> void:
	m.estado = "grudada"
	m.fusivel = 0.0
	m.fase = 0.0
	m.prox_bip = 0.0
	m.vel = Vector3.ZERO
	m.pos = ponto
	var base := _base_normal(normal)
	m.grudado = alvo
	m.local_t = alvo.global_transform.affine_inverse() * Transform3D(base, ponto)
	m.no.global_transform = alvo.global_transform * m.local_t
	contagem.grudadas += 1
	_mostrar(m)
	combate.som.tocar("impacto_metal", ponto, 0.04)

## Planta a mina no ambiente (chao/parede/obstaculo): dura 60 s, 50% transparente para nao-donos, explode por proximidade.
func _plantar(m: Dictionary, ponto: Vector3, normal: Vector3) -> void:
	m.estado = "plantada"
	m.tempo_plantada = 0.0
	m.fusivel = 0.0
	m.fase = 0.0
	m.vel = Vector3.ZERO
	m.pos = ponto
	m.grudado = null
	m.local_t = Transform3D.IDENTITY
	m.no.global_transform = Transform3D(_base_normal(normal), ponto)
	_mostrar(m)
	combate.som.tocar("impacto_metal", ponto, 0.04)

## Alvo inimigo valido para grudar/ativar/tomar dano da mina.
func _alvo_valido(dono: Node3D, c: Object) -> bool:
	if c == null or not is_instance_valid(c):
		return false
	if c.get("morto") == true or aliado(dono, c) or Poderes.esta_fantasma(c):
		return false
	return true

## Transparencia esperada da mina para um observador (0.0 opaca para dono ou em voo/grudada; 0.5 para outros quando plantada).
static func transparencia_para(m: Dictionary, observador: Object) -> float:
	if str(m.get("estado", "")) == "plantada" and m.get("dono") != observador:
		return MINA_OUTRO_TRANSPARENCIA
	return 0.0

## A mina pertence ao jogador desta tela?
func do_jogador(m: Dictionary) -> bool:
	return combate != null and m.get("dono") == combate.get("carro")

## Aplica visibilidade por dono: opaca (0.0) para o dono (e em voo/grudada), semitransparente (0.5) para outros quando plantada.
func _mostrar(m: Dictionary) -> void:
	if not is_instance_valid(m.no):
		return
	m.no.visible = true
	var observador: Object = combate.get("carro") if combate != null else null
	var alfa := transparencia_para(m, observador)
	for mi in m.no.find_children("*", "MeshInstance3D", true, false):
		(mi as GeometryInstance3D).transparency = alfa

func atualizar_visibilidades() -> void:
	_obs_vis = combate.get("carro") if combate != null else null
	for m in minas:
		_mostrar(m)

## Atualiza o aviso visual pulsante da mina (usado localmente e no modo rede).
func atualizar_pulso(m: Dictionary, delta: float) -> void:
	var luz: Node3D = m.get("luz")
	var halo: Node3D = m.get("halo")
	var mat_luz: StandardMaterial3D = m.get("mat_luz")
	var mat_halo: StandardMaterial3D = m.get("mat_halo")
	if luz == null or not is_instance_valid(luz):
		return
	var est := str(m.get("estado", "plantada"))
	if est == "voo":
		mat_luz.albedo_color = Color(1.0, 0.55, 0.15)
		luz.scale = Vector3.ONE * 0.9
		if halo and is_instance_valid(halo):
			mat_halo.albedo_color = Color(1.0, 0.45, 0.1, 0.25)
			halo.scale = Vector3.ONE * 0.85
		return
	if est == "plantada":
		m.fase = float(m.get("fase", 0.0)) + delta * 1.6 * TAU
		var suave := 0.5 + 0.5 * sin(float(m.fase))
		var aten := 1.0 if do_jogador(m) else 0.45
		mat_luz.albedo_color = Color(1.0, lerpf(0.28, 0.55, suave), 0.10)
		luz.scale = Vector3.ONE * lerpf(0.82, 0.98, suave)
		if halo and is_instance_valid(halo):
			mat_halo.albedo_color = Color(1.0, 0.25, 0.06, lerpf(0.14, 0.28, suave) * aten)
			halo.scale = Vector3.ONE * lerpf(0.80, 1.05, suave)
		return
	# grudada em carro: pisca acelerando ate MINA_FUSIVEL (1,5 s)
	var frac := clampf(float(m.get("fusivel", 0.0)) / MINA_FUSIVEL, 0.0, 1.0)
	var freq := lerpf(3.2, 16.0, frac * frac)
	m.fase = float(m.get("fase", 0.0)) + delta * freq * TAU
	var pulso := 0.5 + 0.5 * sin(float(m.fase))
	var aceso := pulso > 0.42
	if aceso:
		mat_luz.albedo_color = Color(1.0, lerpf(0.25, 0.95, frac), lerpf(0.08, 0.55, frac))
		luz.scale = Vector3.ONE * lerpf(1.0, 1.45, frac)
		if halo and is_instance_valid(halo):
			mat_halo.albedo_color = Color(1.0, lerpf(0.18, 0.45, frac), 0.05, lerpf(0.45, 0.85, frac))
			halo.scale = Vector3.ONE * lerpf(1.0, 1.9, frac)
	else:
		mat_luz.albedo_color = Color(0.35, 0.06, 0.02)
		luz.scale = Vector3.ONE * 0.72
		if halo and is_instance_valid(halo):
			mat_halo.albedo_color = Color(0.7, 0.1, 0.02, 0.08)
			halo.scale = Vector3.ONE * 0.65

func _minas_passo(delta: float) -> void:
	if combate.get("carro") != _obs_vis:
		atualizar_visibilidades()
	var espaco := get_world_3d().direct_space_state if is_inside_tree() else null
	for k in range(minas.size() - 1, -1, -1):
		var m: Dictionary = minas[k]
		if not is_instance_valid(m.dono) or not is_instance_valid(m.no):
			_tirar(m)
			continue
		m.idade += delta
		if m.estado == "voo":
			var prev: Vector3 = m.pos
			m.vel.y -= MINA_GRAVIDADE * delta
			var prox: Vector3 = prev + m.vel * delta
			var bate := {}
			if espaco != null:
				_consulta.from = prev
				_consulta.to = prox
				var fora: Array[RID] = []
				for c in combate.todos():
					if c is CollisionObject3D and not _alvo_valido(m.dono, c):
						fora.append((c as CollisionObject3D).get_rid())
				_consulta.exclude = fora
				bate = espaco.intersect_ray(_consulta)
			if bate and combate.eh_carro(bate.collider) and _alvo_valido(m.dono, bate.collider):
				_grudar(m, bate.position as Vector3, bate.normal as Vector3, bate.collider as Node3D)
				atualizar_pulso(m, delta)
				continue
			var fim_seg: Vector3 = bate.position as Vector3 if bate else prox
			var acerto_carro: Node3D = null
			var acerto_ponto := Vector3.ZERO
			var acerto_normal := Vector3.UP
			var menor_dist_sq := INF
			for c in combate.todos():
				if not _alvo_valido(m.dono, c):
					continue
				var centro_c: Vector3 = c.centro()
				var q := Geometry3D.get_closest_point_to_segment(centro_c, prev, fim_seg)
				var r_carro: float = float(c.MODELOS[c.modelo].raio_corpo) if c.get("modelo") != null else 1.1
				var dist_h := Vector2(q.x - c.global_position.x, q.z - c.global_position.z).length()
				if dist_h <= r_carro + MINA_RAIO_ACERTO and absf(q.y - centro_c.y) <= r_carro + 0.65:
					var d_prev := prev.distance_squared_to(q)
					if d_prev < menor_dist_sq:
						menor_dist_sq = d_prev
						acerto_carro = c
						var fora_dir := q - centro_c
						if fora_dir.length_squared() < 0.001:
							fora_dir = (prev - centro_c)
						acerto_normal = fora_dir.normalized() if fora_dir.length_squared() > 0.001 else Vector3.UP
						acerto_ponto = centro_c + acerto_normal * r_carro
			if acerto_carro != null:
				_grudar(m, acerto_ponto, acerto_normal, acerto_carro)
				atualizar_pulso(m, delta)
				continue
			if bate:
				_plantar(m, bate.position as Vector3, bate.normal as Vector3)
				if _tem_vitima_no_raio(m):
					_detonar(m)
					continue
				atualizar_pulso(m, delta)
				continue
			m.pos = prox
			m.no.global_position = prox
			m.no.rotate_x(10.0 * delta)
			m.no.rotate_y(4.0 * delta)
			atualizar_pulso(m, delta)
			if m.idade >= MINA_VOO_MAX:
				var chao := _no_chao(prox)
				_plantar(m, chao[0], chao[1])
				if _tem_vitima_no_raio(m):
					_detonar(m)
		elif m.estado == "plantada":
			if _tem_vitima_no_raio(m):
				_detonar(m)
				continue
			m.tempo_plantada = float(m.get("tempo_plantada", 0.0)) + delta
			if float(m.tempo_plantada) >= MINA_DURACAO:
				contagem.expiradas += 1
				_tirar(m)
				continue
			atualizar_pulso(m, delta)
		else: # "grudada" em carro
			if m.grudado == null or not is_instance_valid(m.grudado):
				_tirar(m)
				continue
			if m.grudado.morto:
				_detonar(m)
				continue
			m.no.global_transform = m.grudado.global_transform * m.local_t
			m.pos = m.no.global_position
			m.fusivel += delta
			if m.fusivel >= m.prox_bip and m.fusivel < MINA_FUSIVEL:
				var frac := clampf(m.fusivel / MINA_FUSIVEL, 0.0, 1.0)
				combate.som.tocar("pronta", m.pos, 0.06)
				m.prox_bip = m.fusivel + lerpf(0.42, 0.14, frac)
			atualizar_pulso(m, delta)
			if m.fusivel >= MINA_FUSIVEL:
				_detonar(m)

func _tem_vitima_no_raio(m: Dictionary) -> bool:
	var pos: Vector3 = m.no.global_position if is_instance_valid(m.no) else (m.pos as Vector3)
	for c in combate.todos():
		if _alvo_valido(m.dono, c) and distancia(pos, c) <= MINA_DETONA:
			return true
	return false

func _detonar(m: Dictionary) -> void:
	var pos: Vector3 = m.no.global_position if is_instance_valid(m.no) else (m.pos as Vector3)
	var grudado: Node3D = m.grudado if m.grudado != null and is_instance_valid(m.grudado) else null
	var dono: Node3D = m.dono
	var vitimas: Array = []
	if grudado != null and _alvo_valido(dono, grudado):
		vitimas.append(grudado)
	for c in combate.todos():
		if not _alvo_valido(dono, c) or vitimas.has(c):
			continue
		if distancia(pos, c) <= MINA_DETONA:
			vitimas.append(c)
	_tirar(m)
	contagem.detonadas += 1
	combate.explodir(pos + Vector3.UP * 0.3, 1.1)
	for c in vitimas:
		combate.causar(c, MINA_DANO, dono, combate.NITRO_POR_DANO, "mina")
		if c.has_method("atrasar") and not c.morto:
			c.atrasar(MINA_LENTIDAO)

# ---------------------------------------------------------------- serras

func lancar_serra(dono: Node3D, de: Vector3, direcao: Vector3, velocidade: float) -> void:
	var s := nova_serra(dono)
	s.no.global_position = de
	s.vel = direcao.normalized() * velocidade
	_virar(s, s.vel)
	contagem.serras += 1
	combate.metricas.tiro(dono)
	combate.som.tocar("impacto_metal", de, 0.08)

## Cria a serra (disco dentro de um suporte que a orienta); usada aqui e pelo cliente online.
func nova_serra(dono: Node3D) -> Dictionary:
	var no := Node3D.new()
	var disco: Node3D = SERRA_GLB.instantiate()
	no.add_child(disco)
	for mi in disco.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		(mi as MeshInstance3D).visibility_range_end = 95.0 if Mobile.ativo() else 160.0
	add_child(no)
	var s := {"no": no, "disco": disco, "estado": VOANDO, "dono": dono, "vel": Vector3.ZERO, "andou": 0.0,
		"vitima": null, "local": Transform3D.IDENTITY, "t": 0.0, "mordidas": 0, "faisca": null}
	serras.append(s)
	return s

## Disco em pe (o eixo dele e o Y do modelo), com o plano na direcao "rumo".
func _virar(s: Dictionary, rumo: Vector3) -> void:
	s.no.global_basis = _em_pe(rumo)

static func _em_pe(rumo: Vector3) -> Basis:
	var x := rumo.normalized()
	var eixo := x.cross(Vector3.UP)
	if eixo.length() < 0.1:
		eixo = Vector3.RIGHT
	eixo = eixo.normalized()
	return Basis(x, eixo, x.cross(eixo)).orthonormalized()

static func _comprimento(c: Node3D) -> float:
	return c.MODELOS[c.modelo].comprimento if c.get("modelo") != null else 4.4

static func _lataria(c: Node3D) -> Node3D:
	var v: Variant = c.get("_visual")
	return v if v is Node3D else c

## Crava na lataria da vitima, na face mais perto do ponto de impacto.
func prender(s: Dictionary, vitima: Node3D, ponto: Vector3) -> void:
	var base := _lataria(vitima)
	var meio := _comprimento(vitima) * 0.5
	var p: Vector3 = base.global_transform.affine_inverse() * ponto
	var n := Vector3.ZERO
	if absf(p.x) / MEIA_LARGURA >= absf(p.z) / meio:
		n.x = signf(p.x) if p.x != 0.0 else 1.0
		p.x = n.x * MEIA_LARGURA
		p.z = clampf(p.z, 0.4 - meio, meio - 0.4)
	else:
		n.z = signf(p.z) if p.z != 0.0 else 1.0
		p.z = n.z * meio * 0.93
		p.x = clampf(p.x, -0.8, 0.8)
	p.y = clampf(p.y, 0.6, 1.45)
	s.local = Transform3D(_em_pe(n), p + n * SERRA_RAIO * (1.0 - 2.0 * SERRA_DENTRO))
	mostrar_presa(s, vitima)

## Estado "presa" (tambem usado pelo cliente online, com o "local" vindo do servidor).
func mostrar_presa(s: Dictionary, vitima: Node3D) -> void:
	s.estado = PRESA
	s.vitima = vitima
	s.t = 0.0
	s.no.global_transform = _lataria(vitima).global_transform * (s.local as Transform3D)
	var f := _faiscas_presa()
	s.no.add_child(f)
	f.position = Vector3(-SERRA_RAIO * (1.0 - 2.0 * SERRA_DENTRO), 0.0, 0.0) # onde o disco corta a lataria
	s.faisca = f
	combate.som.tocar("dentes", s.no.global_position, 0.1)

func _faiscas_presa() -> GPUParticles3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.62, 0.12)
	var risco := BoxMesh.new()
	risco.size = Vector3(0.035, 0.22, 0.035)
	risco.material = mat
	var proc := ParticleProcessMaterial.new()
	proc.particle_flag_align_y = true
	proc.direction = Vector3(1.0, 0.6, 0.0)
	proc.spread = 50.0
	proc.initial_velocity_min = 3.0
	proc.initial_velocity_max = 9.0
	proc.gravity = Vector3(0, -20.0, 0)
	var p := GPUParticles3D.new()
	p.process_material = proc
	p.draw_pass_1 = risco
	p.amount = 12 if Mobile.ativo() else 32
	p.lifetime = 0.35
	p.local_coords = false
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-8, -5, -8), Vector3(16, 12, 16))
	return p

## Larga a serra no chao, meio enterrada e meio transparente, ate o fim da partida.
func largar(s: Dictionary, perto: Vector3) -> void:
	var chao := _no_chao(perto)
	var normal: Vector3 = chao[1] if (chao[1] as Vector3).dot(Vector3.UP) > 0.5 else Vector3.UP
	var x := normal.cross(Vector3.FORWARD).normalized()
	var base := Basis(x, normal, x.cross(normal)).orthonormalized().rotated(normal, _rng.randf() * TAU)
	mostrar_no_chao(s, Transform3D(base.rotated(base.x, deg_to_rad(14.0)).orthonormalized(), chao[0] + normal * 0.14))
	contagem.serras_chao += 1

func mostrar_no_chao(s: Dictionary, onde: Transform3D) -> void:
	s.estado = NO_CHAO
	s.vitima = null
	s.no.global_transform = onde
	if s.faisca:
		s.faisca.queue_free()
		s.faisca = null
	for mi in s.no.find_children("*", "MeshInstance3D", true, false):
		(mi as GeometryInstance3D).transparency = SERRA_TRANSPARENCIA

func tirar_serra(s: Dictionary) -> void:
	if is_instance_valid(s.no):
		s.no.queue_free()
	serras.erase(s)

## So o que se ve: disco girando, presa a lataria e faiscas. O cliente online chama so isto.
func animar_serras(delta: float) -> void:
	for s in serras:
		if not is_instance_valid(s.no) or s.estado == NO_CHAO:
			continue
		if s.estado == VOANDO:
			s.disco.rotate_y(30.0 * delta)
			continue
		if not is_instance_valid(s.vitima):
			continue
		s.t += delta
		s.no.global_transform = _lataria(s.vitima).global_transform * (s.local as Transform3D)
		if s.t < SERRA_GIRA:
			s.disco.rotate_y(25.0 * delta)
		elif s.faisca:
			s.faisca.emitting = false

func _pegaveis(dono: Variant) -> Array:
	return combate.todos().filter(func(c: Variant) -> bool:
		return c != null and is_instance_valid(c) and not c.morto and not aliado(dono, c) and not Poderes.esta_fantasma(c))

func _voar(s: Dictionary, delta: float) -> void:
	var de: Vector3 = s.no.global_position
	if s.andou > SERRA_ALCANCE:
		s.vel.y -= SERRA_QUEDA * delta
	var ate: Vector3 = de + s.vel * delta
	var fora: Array[RID] = []
	for c in combate.todos():
		if c is CollisionObject3D:
			fora.append((c as CollisionObject3D).get_rid())
	_consulta.from = de
	_consulta.to = ate
	_consulta.exclude = fora
	var parede := get_world_3d().direct_space_state.intersect_ray(_consulta)
	var limite: float = de.distance_to(parede.position) if parede else de.distance_to(ate)
	var quem: Node3D = null
	var onde := Vector3.ZERO
	for c in _pegaveis(s.dono):
		var t: Transform3D = c.global_transform
		var inv := t.affine_inverse()
		var meio := _comprimento(c) * 0.5 + 0.3
		var caixa := AABB(Vector3(-MEIA_LARGURA - 0.3, 0.0, -meio), Vector3((MEIA_LARGURA + 0.3) * 2.0, 2.2, meio * 2.0))
		var a: Vector3 = inv * de
		var bateu: Variant = a if caixa.has_point(a) else caixa.intersects_segment(a, inv * ate)
		if bateu == null:
			continue
		var p: Vector3 = t * (bateu as Vector3)
		if de.distance_to(p) <= limite:
			limite = de.distance_to(p)
			quem = c
			onde = p
	if combate.poderes:
		for i in combate.poderes.iscas_de_outros(s.dono):
			if Geometry3D.get_closest_point_to_segment(i.centro(), de, ate).distance_to(i.centro()) < 1.5:
				i.gastar()
				largar(s, i.global_position)
				return
	if quem:
		contagem.serras_certas += 1
		combate.metricas.acerto(s.dono)
		prender(s, quem, onde)
		if quem.has_method("atrasar"):
			quem.atrasar(SERRA_LENTIDAO)
	elif parede:
		largar(s, (parede.position as Vector3) + (parede.normal as Vector3) * 0.8)
	else:
		s.andou += s.vel.length() * delta
		s.no.global_position = ate
		if s.andou > SERRA_ALCANCE * 3.0 or ate.y < -50.0: # saiu do mapa
			tirar_serra(s)

func _morder(s: Dictionary) -> void:
	var v: Variant = s.vitima
	if not is_instance_valid(v) or v.morto:
		tirar_serra(s)
		return
	var total := int(round(SERRA_TEMPO_DANO / SERRA_PASSO))
	while s.mordidas < mini(int(s.t / SERRA_PASSO + 0.001), total) and not v.morto:
		s.mordidas += 1
		combate.causar(v, SERRA_DANO / total, s.dono, combate.NITRO_POR_DANO, "serra")
	if s.mordidas >= total or v.morto:
		tirar_serra(s)

func _pisar(s: Dictionary) -> void:
	var pos: Vector3 = s.no.global_position
	for c in _pegaveis(s.dono):
		if _descanso.get(c, 0.0) > 0.0 or c.global_position.distance_squared_to(pos) > 25.0:
			continue
		var p: Vector3 = c.global_transform.affine_inverse() * pos
		if absf(p.x) > MEIA_LARGURA + 0.3 or absf(p.z) > _comprimento(c) * 0.5 + 0.3 or absf(p.y) > 1.2:
			continue
		var vel: Variant = c.get("velocity")
		var v: Vector3 = vel if vel is Vector3 else Vector3.ZERO
		if Vector2(v.x, v.z).length() < SERRA_CHAO_MIN:
			continue
		_descanso[c] = SERRA_CHAO_DESCANSO
		var lado := 1.0 if _rng.randf() < 0.5 else -1.0
		if c.has_method("derrapar"):
			c.derrapar((c.global_basis.x as Vector3) * lado * 4.0, lado * 2.8, 0.8)
		combate.causar(c, SERRA_CHAO_DANO, s.dono, combate.NITRO_POR_DANO, "serra")
		combate.som.tocar("dentes", pos, 0.1)
		combate.faiscas.batida(pos, Vector3.UP, 0.6)

func _serras_passo(delta: float) -> void:
	for c in _descanso.keys():
		_descanso[c] = maxf(_descanso[c] - delta, 0.0)
	animar_serras(delta)
	for k in range(serras.size() - 1, -1, -1):
		var s: Dictionary = serras[k]
		if not is_instance_valid(s.dono) or not is_instance_valid(s.no):
			tirar_serra(s)
			continue
		match s.estado:
			VOANDO:
				_voar(s, delta)
			PRESA:
				_morder(s)
			NO_CHAO:
				_pisar(s)

# ---------------------------------------------------------------- pancada e granada

## Chamado por combate.batida quando um carro com "pancada" entra numa batida de verdade.
## Devolve true se foi o Tanuki quem bateu (empurrou e, se pode, lancou a granada).
func pancada(quem: Node3D, vitima: Node3D) -> bool:
	if quem.morto or vitima.morto or aliado(quem, vitima):
		return false
	var para := vitima.global_position - quem.global_position
	para.y = 0.0
	if para.length() < 0.01:
		return false
	para = para.normalized()
	var v: Vector3 = quem.velocity
	var v_antes: Variant = quem.get("vel_batida")
	if v_antes is Vector3 and (v_antes as Vector3).length() > v.length():
		v = v_antes
	if Vector3(v.x, 0.0, v.z).dot(para) < PANCADA_MIN:
		return false # quem bateu foi o outro, ou foi so um encostao
	if vitima.has_method("derrapar"):
		vitima.derrapar(para * EMPURRAO, _rng.randf_range(-1.2, 1.2), 0.45)
	if _espera.get(quem, 0.0) <= 0.0:
		_espera[quem] = GRANADA_ESPERA
		lancar_granada(quem, vitima)
	return true

func lancar_granada(quem: Node3D, vitima: Node3D, acerta := -1) -> void:
	var torre: Variant = quem.get("_torre")
	var de: Vector3 = (torre as Node3D).global_position if torre != null and is_instance_valid(torre) else quem.centro() + Vector3.UP
	var vai_acertar: bool = sorteio() if acerta < 0 else acerta == 1
	var ate: Vector3 = vitima.centro()
	if not vai_acertar:
		var lado := Vector3(-(ate - de).z, 0.0, (ate - de).x).normalized()
		if lado.length() < 0.1:
			lado = Vector3.RIGHT
		ate = vitima.global_position + lado * (1.0 if _rng.randf() < 0.5 else -1.0) * _rng.randf_range(GRANADA_ERRO.x, GRANADA_ERRO.y)
		ate = _no_chao(ate)[0]
	var no := _malha_granada()
	add_child(no)
	no.global_position = de
	contagem.granadas += 1
	granadas.append({"no": no, "de": de, "ate": ate, "t": 0.0, "alvo": vitima, "acerta": vai_acertar, "dono": quem})
	combate.som.tocar("isca_pop", de)

## A granada acerta? (GRANADA_ACERTO das vezes)
func sorteio() -> bool:
	return _rng.randf() < GRANADA_ACERTO

func _malha_granada() -> MeshInstance3D:
	var EP := preload("res://scripts/efeitos_poder.gd")
	EP._garantir_granada()
	var malha := MeshInstance3D.new()
	malha.mesh = EP._malha_granada
	if EP._mat_granada != null:
		malha.material_override = EP._mat_granada
	malha.scale = Vector3.ONE * EP.GRANADA_ESCALA
	malha.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return malha

func _granadas_passo(delta: float) -> void:
	for q in _espera.keys():
		_espera[q] = maxf(_espera[q] - delta, 0.0)
	for k in range(granadas.size() - 1, -1, -1):
		var g: Dictionary = granadas[k]
		g.t += delta
		var alvo_ok: bool = is_instance_valid(g.alvo) and not g.alvo.morto
		if g.acerta and alvo_ok: # a que acerta acompanha o alvo ate o fim
			g.ate = g.alvo.centro()
		var s: float = clampf(g.t / GRANADA_VOO, 0.0, 1.0)
		var p: Vector3 = (g.de as Vector3).lerp(g.ate, s) + Vector3.UP * GRANADA_ARCO * 4.0 * s * (1.0 - s)
		if is_instance_valid(g.no):
			g.no.global_position = p
			g.no.rotate_x(12.0 * delta)
		if s < 1.0:
			continue
		granadas.remove_at(k)
		if is_instance_valid(g.no):
			g.no.queue_free()
		combate.explodir(g.ate, 0.8)
		if g.acerta and alvo_ok and is_instance_valid(g.dono):
			contagem.granadas_certas += 1
			combate.causar(g.alvo, GRANADA_DANO, g.dono, combate.NITRO_POR_DANO, "granada")

func _physics_process(delta: float) -> void:
	if combate == null:
		return
	_minas_passo(delta)
	_serras_passo(delta)
	_granadas_passo(delta)

## Fim de partida, troca de mapa ou testes.
func limpar() -> void:
	for m in minas.duplicate():
		_tirar(m)
	for s in serras.duplicate():
		tirar_serra(s)
	_descanso.clear()
	for g in granadas:
		if is_instance_valid(g.no):
			g.no.queue_free()
	granadas.clear()
	_espera.clear()
