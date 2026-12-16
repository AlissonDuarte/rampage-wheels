## Nome e barra de vida sobre um carro inimigo. Le vida, vida_max e morto do pai.
## Cresce um pouco com a distancia para continuar legivel de longe.
extends Node3D

const ALTURA := 3.7
const LARGURA := 3.0 # metros da barra, de perto
const ESPESSURA := 0.34
const PERTO := 28.0 # ate aqui o tamanho e o normal
const CRESCE_ATE := 2.8

const SOMBREADO := """
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;
uniform float vida = 1.0;
void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}
void fragment() {
	vec3 cheio = vida > 0.5 ? mix(vec3(1.0, 0.8, 0.1), vec3(0.2, 0.85, 0.25), (vida - 0.5) * 2.0)
		: mix(vec3(0.95, 0.12, 0.08), vec3(1.0, 0.8, 0.1), vida * 2.0);
	bool borda = UV.x < 0.02 || UV.x > 0.98 || UV.y < 0.16 || UV.y > 0.84;
	vec3 cor = borda ? vec3(0.02) : ((UV.x - 0.02) / 0.96 <= vida ? cheio : vec3(0.13));
	ALBEDO = pow(cor, vec3(2.2));
}
"""

static var _sombreado: Shader

var texto := "Inimigo"
var cor := Color.WHITE
var fracao := 1.0
var _nome := Label3D.new()
var _barra := MeshInstance3D.new()
var _quadro := QuadMesh.new()
var _material := ShaderMaterial.new()

func _ready() -> void:
	position.y = ALTURA
	if _sombreado == null:
		_sombreado = Shader.new()
		_sombreado.code = SOMBREADO
	_material.shader = _sombreado
	_quadro.size = Vector2(LARGURA, ESPESSURA)
	_barra.mesh = _quadro
	_barra.material_override = _material
	_barra.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_barra)
	_nome.text = texto
	_nome.modulate = cor
	_nome.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_nome.font_size = 64
	_nome.outline_size = 16
	_nome.pixel_size = 0.011
	_nome.offset.y = 48.0 # pixels do texto: fica sempre acima da barra na tela
	add_child(_nome)

func _process(_delta: float) -> void:
	var dono := get_parent()
	visible = not dono.morto
	if not visible:
		return
	fracao = clampf(dono.vida / dono.vida_max, 0.0, 1.0)
	_material.set_shader_parameter("vida", fracao)
	var camera := get_viewport().get_camera_3d()
	if camera:
		var escala := clampf(camera.global_position.distance_to(global_position) / PERTO, 1.0, CRESCE_ATE)
		_quadro.size = Vector2(LARGURA, ESPESSURA) * escala
		_nome.pixel_size = 0.011 * escala
