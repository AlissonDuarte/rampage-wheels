## Nome e barra de vida sobre um carro inimigo. Le vida, vida_max e morto do pai.
## Cresce um pouco com a distancia para continuar legivel de longe.
extends Node3D

const Poderes := preload("res://scripts/poderes.gd")
const ALTURA := 3.7
const TAMANHO := Vector2(3.0, 0.46) # metros da barra, de perto
const LETRA := 0.0072 # metros por pixel do nome
const PERTO := 28.0 # ate aqui o tamanho e o normal
const CRESCE_ATE := 2.8

# moldura de metal chanfrada, pontas de encaixe, gomos com brilho de vidro e textura riscada
const SOMBREADO := """
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;
uniform float vida = 1.0;

const float L = 6.52; // largura / altura do quadro
const float GOMOS = 12.0;

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}
float caixa(vec2 p, vec2 meia, float raio) {
	vec2 q = abs(p) - meia + raio;
	return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - raio;
}
float ruido(vec2 p) {
	return fract(sin(dot(floor(p), vec2(12.9898, 78.233))) * 43758.5453);
}
void fragment() {
	vec2 p = (UV - 0.5) * vec2(L, 1.0); // altura do quadro = 1
	float fora = min(caixa(p, vec2(L * 0.5 - 0.14, 0.48), 0.2), caixa(p, vec2(L * 0.5, 0.24), 0.08));
	float aa = max(fwidth(p.y), 0.001);
	float grao = ruido(p * vec2(9.0, 40.0)) - 0.5;
	// metal: claro em cima, escuro embaixo, com contorno preto
	vec3 cor = mix(vec3(0.72, 0.74, 0.76), vec3(0.22, 0.23, 0.26), smoothstep(-0.45, 0.45, p.y)) + grao * 0.09;
	cor = mix(cor, vec3(0.05), smoothstep(-0.07 - aa, -0.07 + aa, fora));
	float dentro = caixa(p, vec2(L * 0.5 - 0.3, 0.3), 0.1);
	cor = mix(cor, vec3(0.04), 1.0 - smoothstep(0.05 - aa, 0.05 + aa, dentro));
	if (dentro < 0.0) {
		float x = (p.x + L * 0.5 - 0.3) / (L - 0.6); // 0..1 ao longo do tubo
		float y = (p.y + 0.3) / 0.6; // 0 em cima
		vec3 base = vec3(0.02, 0.40, 0.11);
		if (vida <= 0.25) base = vec3(0.55, 0.04, 0.04);
		else if (vida <= 0.5) base = vec3(0.68, 0.38, 0.0);
		bool aceso = x <= vida;
		vec3 gomo = aceso ? base * mix(1.5, 0.55, y) : vec3(0.09, 0.10, 0.10) * mix(0.7, 1.3, y);
		if (aceso) {
			float risco = step(0.55, fract((p.x + p.y) * 5.0)); // listras inclinadas
			gomo *= 0.86 + 0.2 * risco;
			gomo += grao * 0.07;
			gomo += base * 0.55 * exp(-pow((y - 0.55) * 4.0, 2.0)); // miolo aceso
		}
		float brilho = 1.0 - smoothstep(0.30, 0.42, y); // reflexo de vidro
		gomo = mix(gomo, vec3(0.85, 1.0, 0.9), brilho * (aceso ? 0.22 : 0.07));
		float junta = abs(fract(x * GOMOS + 0.5) - 0.5) * (L - 0.6) / GOMOS;
		gomo *= mix(0.25, 1.0, smoothstep(0.02, 0.02 + aa * 2.0, junta));
		cor = gomo;
	}
	ALBEDO = pow(clamp(cor, 0.0, 1.0), vec3(2.2));
	ALPHA = 1.0 - smoothstep(-aa, aa, fora);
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
	position.y = 5.2 if get_parent().get("modelo") == 1 else ALTURA # a torre do tanque e alta
	if _sombreado == null:
		_sombreado = Shader.new()
		_sombreado.code = SOMBREADO
	_material.shader = _sombreado
	_quadro.size = TAMANHO
	_barra.mesh = _quadro
	_barra.material_override = _material
	_barra.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_barra)
	_nome.text = texto
	_nome.modulate = cor
	_nome.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_nome.font_size = 64
	_nome.outline_size = 18
	_nome.pixel_size = LETRA
	_nome.offset.y = 66.0 # pixels do texto: fica sempre acima da barra na tela
	add_child(_nome)

func _process(_delta: float) -> void:
	var dono := get_parent()
	var camera := get_viewport().get_camera_3d()
	visible = not dono.morto and not (camera and Poderes.oculto_para(dono, camera.global_position))
	if not visible:
		return
	fracao = clampf(dono.vida / dono.vida_max, 0.0, 1.0)
	_material.set_shader_parameter("vida", fracao)
	camera = get_viewport().get_camera_3d()
	if camera:
		var escala := clampf(camera.global_position.distance_to(global_position) / PERTO, 1.0, CRESCE_ATE)
		_quadro.size = TAMANHO * escala
		_nome.pixel_size = LETRA * escala
