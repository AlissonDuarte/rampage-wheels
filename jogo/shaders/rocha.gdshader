shader_type spatial;
render_mode diffuse_burley, specular_disabled;

#include "comum.gdshaderinc"

uniform sampler2D rocha_t : AMOSTRA;
uniform sampler2D rocha_n : AMOSTRA;
uniform sampler2D cascalho : AMOSTRA;

varying vec3 pos_mundo;
varying vec3 normal_mundo;

void vertex() {
	pos_mundo = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	normal_mundo = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 peso = pow(abs(normal_mundo), vec3(4.0));
	peso /= peso.x + peso.y + peso.z;
	vec3 q = pos_mundo / 7.0;
	vec2 uv_x = vec2(q.z, -q.y);
	vec2 uv_z = vec2(q.x, -q.y);
	float pedra = grao(rocha_t, uv_x) * peso.x + grao(rocha_t, q.xz) * peso.y + grao(rocha_t, uv_z) * peso.z;
	float faixa = sin(pos_mundo.y * 2.6 + sin(pos_mundo.x * 0.21) + sin(pos_mundo.z * 0.17));
	vec3 cor = mix(vec3(0.75, 0.46, 0.33), vec3(0.89, 0.64, 0.46), smoothstep(-0.35, 0.35, faixa));
	// poeira clara nas faces de cima
	float topo = smoothstep(0.55, 0.9, normal_mundo.y);
	cor = mix(cor, vec3(0.93, 0.74, 0.56) * mix(1.0, grao(cascalho, pos_mundo.xz / 4.0), 0.6), topo);
	cor *= clamp(mix(1.0, pedra, 0.75), 0.45, 1.45);

	vec2 rx = relevo_de(rocha_n, uv_x);
	vec2 ry = relevo_de(rocha_n, q.xz);
	vec2 rz = relevo_de(rocha_n, uv_z);
	vec3 rel = vec3(0.0, rx.y, rx.x) * peso.x + vec3(ry.x, 0.0, -ry.y) * peso.y + vec3(rz.x, rz.y, 0.0) * peso.z;
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(normal_mundo + rel * 0.8), 0.0)).xyz);
	ALBEDO = pow(cor, vec3(2.2));
	ROUGHNESS = 1.0;
}
