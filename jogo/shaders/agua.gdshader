shader_type spatial;
render_mode cull_back;

#include "comum.gdshaderinc"

uniform sampler2D ondas_n : AMOSTRA;

varying vec3 pos_mundo;

void vertex() {
	pos_mundo = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = pos_mundo.xz;
	vec2 rel = relevo_de(ondas_n, p / 9.0 + vec2(TIME * 0.035, TIME * 0.02)) + relevo_de(ondas_n, p / 5.5 - vec2(TIME * 0.025, TIME * 0.045));
	float a = ruido(p * 0.12 + TIME * 0.15);
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(vec3(rel.x * 0.18, 1.0, -rel.y * 0.18)), 0.0)).xyz);
	ALBEDO = pow(mix(vec3(0.05, 0.36, 0.42), vec3(0.20, 0.62, 0.62), a), vec3(2.2));
	ROUGHNESS = 0.22;
	SPECULAR = 0.25;
}
