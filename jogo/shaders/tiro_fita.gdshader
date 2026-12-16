// Fumaca do foguete: cada instancia e um trecho entre dois pontos por onde ele passou.
// colunas: 0 ponto A | 1 ponto B | 2 e 3 sentido do voo em A e em B, com tamanho 1 + nascimento
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;

#include "res://shaders/tiro_comum.gdshaderinc"

uniform vec4 cor : source_color = vec4(0.45, 0.43, 0.44, 0.42);
uniform float vida = 0.38;
uniform vec2 largura = vec2(0.14, 0.48);

varying float v_alfa;

void vertex() {
	bool fim = UV.y > 0.5;
	vec3 p = fim ? MODEL_MATRIX[1].xyz : MODEL_MATRIX[0].xyz;
	vec3 s = fim ? MODEL_MATRIX[3].xyz : MODEL_MATRIX[2].xyz;
	float tam = length(s);
	float idade = agora - (tam - 1.0);
	float novo = agora - (length(MODEL_MATRIX[3].xyz) - 1.0);
	v_alfa = 0.0;
	if (tam < 0.5 || novo >= vida) {
		VERTEX = vec3(0.0);
	} else {
		float t = clamp(idade / vida, 0.0, 1.0);
		vec3 ate = CAMERA_POSITION_WORLD - p;
		vec3 lado = normalize(cross(s / tam, ate) + vec3(0.0, 0.0001, 0.0));
		p += lado * VERTEX.x * mix(largura.x, largura.y, t);
		VERTEX = (VIEW_MATRIX * vec4(p, 1.0)).xyz;
		v_alfa = cor.a * (1.0 - smoothstep(0.35, 1.0, t)) * perto_da_camera(length(ate)) * COLOR.a;
	}
}

void fragment() {
	// duas faces, uma clara e uma escura, como uma fita dobrada
	vec3 c = cor.rgb * (UV.x < 0.45 ? 1.7 : 0.8);
	ALBEDO = c * v_alfa;
	ALPHA = v_alfa;
}
