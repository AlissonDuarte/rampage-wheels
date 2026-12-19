## Aura de poder do carro conforme proposta_vfx/AURA.md (ART DIRECTOR).
## Um unico QuadMesh (2 tris, 1 draw call) com jogo/shaders/aura_poder.gdshader:
## - sem textura, sem leitura de profundidade, sem particulas, sem sombra
## - guardado: anel fino discreto (1.35x comprimento, nivel 0, pulso lento)
## - ativo: anel forte com 12 tracos girando (1.90x comprimento, nivel 1, overshoot ao ativar, pisca nos ultimos 2 s)
## - sem poder, morto (fade 0.15 s), oculto por Cortina de fumaca (> 12 m para outros) ou longe (> 90 m mobile): oculto
## Um no por carro, irmao de _visual (compativel com Fantasma e troca de modelo), sem alocacao por frame.
extends Node3D

const Poderes := preload("res://scripts/poderes.gd")
const Mobile := preload("res://scripts/mobile.gd")
const SHADER_AURA := preload("res://shaders/aura_poder.gdshader")

const ALCANCE_MOVEL := 90.0 # alinhado as esferas em efeitos.gd e AURA.md
const ALCANCE_PC := 140.0
const ALTURA_CHAO := 0.08 # ~0.06 m acima do chao; pequeno respiro extra contra z-fighting em dunas
const ESCALA_GUARDADO := 1.35
const ESCALA_ATIVO := 1.90
const ESCALA_PICO := 2.05 # overshoot leve ao ativar (0.25 s)

const TEMPO_ATIVAR := 0.15 # nivel 0 -> 1
const TEMPO_OVERSHOOT := 0.25 # escala -> 2.05 -> 1.90
const TEMPO_VOLTAR := 0.50 # nivel 1 -> 0 ao voltar para guardado
const TEMPO_SAIR := 0.40 # visivel 1 -> 0 ao perder poder
const TEMPO_MORTE := 0.15 # visivel -> 0 ao morrer
const AVISO_RESTANTE := 2.0 # pisca nos ultimos 2 s do ativo
const AVISO_HZ := 4.0

static var _malha: QuadMesh

var _quad: MeshInstance3D
var _mat: ShaderMaterial
var _carro: Node3D
var _comprimento := 3.6
var _modelo_atual := -1
var _alcance_q := ALCANCE_PC * ALCANCE_PC

var _estado := "nenhum" # "nenhum", "guardado", "ativo"
var _estado_ant := "nenhum"
var _cor_alvo := Color.WHITE
var _cor_aplicada := Color(0, 0, 0, 0)
var _nivel := 0.0
var _visivel := 0.0
var _escala := 1.0
var _pulso_tempo := 0.0
var _t_ativar := 99.0 # tempo decorrido desde a ativacao (para overshoot)
var _oculto_fumaca := false
var _oculto_distancia := false
var _ult_nivel := -1.0
var _ult_visivel := -1.0
var _t_pulso := 99.0
var _dur_pulso := 0.18
var _pulso_discreto := false

func _ready() -> void:
	name = "AuraPoder"
	_carro = get_parent() as Node3D
	var alc := ALCANCE_MOVEL if Mobile.ativo() else ALCANCE_PC
	_alcance_q = alc * alc
	visible = false

static func _garantir_malha() -> void:
	if _malha != null:
		return
	var q := QuadMesh.new()
	q.size = Vector2(1.0, 1.0)
	q.orientation = PlaneMesh.FACE_Y
	_malha = q

func _garantir_no() -> void:
	if _quad != null:
		return
	_garantir_malha()
	var alc := ALCANCE_MOVEL if Mobile.ativo() else ALCANCE_PC
	_mat = ShaderMaterial.new()
	_mat.shader = SHADER_AURA
	_mat.set_shader_parameter("nivel", 0.0)
	_mat.set_shader_parameter("visivel", 0.0)
	_quad = MeshInstance3D.new()
	_quad.name = "Aura"
	_quad.mesh = _malha
	_quad.material_override = _mat
	_quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_quad.visibility_range_end = alc
	_quad.position = Vector3(0.0, ALTURA_CHAO, 0.0)
	add_child(_quad)

func _medir_modelo() -> void:
	var idx: int = int(_carro.get("modelo"))
	if idx == _modelo_atual:
		return
	_modelo_atual = idx
	_comprimento = float(_carro.MODELOS[idx].comprimento)

func _process(delta: float) -> void:
	if _carro == null:
		return
	var p: Variant = _carro.get("poder")
	var fantasma := false
	var piscando := false

	if _carro.morto:
		_estado = "nenhum"
	elif p != null and not p.vazio():
		_cor_alvo = Poderes.cor(p.categoria())
		if p.ativo:
			_estado = "ativo"
			fantasma = p.ativo_id("fantasma")
			piscando = float(p.duracao_total) > 0.0 and float(p.restante) <= AVISO_RESTANTE
		else:
			_estado = "guardado"
	else:
		_estado = "nenhum"

	if _estado == "ativo" and _estado_ant != "ativo":
		_t_ativar = 0.0
	_estado_ant = _estado

	# Transicoes sem alocacao por frame.
	if _estado == "ativo":
		_t_ativar += delta
		_nivel = move_toward(_nivel, 1.0, delta / TEMPO_ATIVAR)
		_visivel = move_toward(_visivel, 1.0, delta / TEMPO_ATIVAR)
		if _t_ativar < TEMPO_OVERSHOOT * 0.55:
			var u := _t_ativar / (TEMPO_OVERSHOOT * 0.55)
			_escala = lerpf(ESCALA_GUARDADO, ESCALA_PICO, u)
		elif _t_ativar < TEMPO_OVERSHOOT:
			var u := (_t_ativar - TEMPO_OVERSHOOT * 0.55) / (TEMPO_OVERSHOOT * 0.45)
			_escala = lerpf(ESCALA_PICO, ESCALA_ATIVO, u)
		else:
			_escala = ESCALA_ATIVO
	elif _estado == "guardado":
		_nivel = move_toward(_nivel, 0.0, delta / TEMPO_VOLTAR)
		_visivel = move_toward(_visivel, 1.0, delta / TEMPO_ATIVAR)
		_escala = lerpf(ESCALA_GUARDADO, ESCALA_ATIVO, _nivel)
	else:
		var vel_saida := (1.0 / TEMPO_MORTE) if _carro.morto else (1.0 / TEMPO_SAIR)
		_visivel = move_toward(_visivel, 0.0, delta * vel_saida)
		_nivel = move_toward(_nivel, 0.0, delta * vel_saida)
		if _visivel <= 0.001:
			_escala = ESCALA_GUARDADO
			_oculto_fumaca = false
			_oculto_distancia = false
			visible = false
			return

	# Cortina de fumaca (> 12 m para nao-donos) e suspensao por distancia.
	var cam := get_viewport().get_camera_3d()
	_oculto_fumaca = false
	_oculto_distancia = false
	if cam != null:
		if _carro.get("piloto") != null and Poderes.oculto_para(_carro, cam.global_position):
			_oculto_fumaca = true
			visible = false
			return
		if global_position.distance_squared_to(cam.global_position) > _alcance_q:
			_oculto_distancia = true
			visible = false
			return

	_garantir_no()
	_medir_modelo()
	visible = true

	# Mantem o quad alinhado ao chao e ao yaw do carro, sem inclinar com o chassi.
	global_rotation = Vector3(0.0, _carro.global_rotation.y, 0.0)
	var esc_final := _escala
	var niv_final := _nivel
	if _t_pulso < _dur_pulso:
		_t_pulso += delta
		var u := clampf(_t_pulso / _dur_pulso, 0.0, 1.0)
		if _pulso_discreto:
			esc_final = maxf(esc_final, lerpf(1.52, ESCALA_GUARDADO, u))
			niv_final = maxf(niv_final, lerpf(0.45, 0.0, u))
		else:
			var pico_t := 0.07 / _dur_pulso
			var ep := lerpf(0.60, 1.72, u / pico_t) if u < pico_t else lerpf(1.72, ESCALA_GUARDADO, (u - pico_t) / (1.0 - pico_t))
			esc_final = maxf(esc_final, ep) if u >= pico_t else ep
			niv_final = maxf(niv_final, lerpf(0.85, 0.0, u))
	var tam := _comprimento * esc_final
	_quad.scale = Vector3(tam, 1.0, tam)

	if _cor_aplicada != _cor_alvo:
		_cor_aplicada = _cor_alvo
		_mat.set_shader_parameter("cor", _cor_alvo)

	var vis_final := _visivel
	if fantasma:
		vis_final *= 0.5
	if piscando:
		_pulso_tempo += delta
		vis_final *= lerpf(0.4, 1.0, 0.5 + 0.5 * sin(_pulso_tempo * TAU * AVISO_HZ))
	else:
		_pulso_tempo = 0.0

	if absf(niv_final - _ult_nivel) > 0.004:
		_ult_nivel = niv_final
		_mat.set_shader_parameter("nivel", niv_final)
	if absf(vis_final - _ult_visivel) > 0.004:
		_ult_visivel = vis_final
		_mat.set_shader_parameter("visivel", vis_final)

## Pulso rapido quando o carro coleta uma esfera (discreto para bots).
func pulso_coleta(discreto := false) -> void:
	_pulso_discreto = discreto
	_dur_pulso = 0.15 if discreto else 0.18
	_t_pulso = 0.0
	_visivel = 1.0

# ---------------------------------------------------------------- consultas (testes)

func estado() -> String:
	return _estado

func nivel() -> float:
	return _nivel

func visivel_fator() -> float:
	return _ult_visivel if _quad != null else 0.0

func escala_atual() -> float:
	return _escala

func cor_atual() -> Color:
	return _cor_alvo

func oculto_por_fumaca() -> bool:
	return _oculto_fumaca

func oculto_por_distancia() -> bool:
	return _oculto_distancia

func malha_unica() -> bool:
	return _quad != null and get_child_count() == 1
