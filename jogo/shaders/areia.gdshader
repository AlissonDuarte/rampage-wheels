shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

#include "comum.gdshaderinc"

uniform sampler2D cascalho : source_color, AMOSTRA;
uniform sampler2D grama : source_color, AMOSTRA;
uniform sampler2D rocha : source_color, AMOSTRA;

varying vec3 pos_mundo;
varying vec3 normal_mundo;
varying float macro_v; // manchas de ~28 m: por vertice basta e custa menos

void vertex() {
	pos_mundo = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	normal_mundo = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	macro_v = ruido(pos_mundo.xz * 0.036);
}

void fragment() {
	vec2 p = pos_mundo.xz;
	float macro = macro_v;
	float grao_solo = dot(texture(cascalho, p / 3.4).rgb, vec3(0.30, 0.59, 0.11));
	// manchas grandes: ocre dourado, areia clara e terra avermelhada
	vec3 areia = mix(vec3(0.43, 0.205, 0.095), vec3(0.62, 0.41, 0.21), smoothstep(0.22, 0.72, macro));
	areia = mix(areia, vec3(0.70, 0.55, 0.36), smoothstep(0.62, 0.90, macro + (grao_solo - 0.25) * 0.4));
	// ondulacoes de vento, entortadas pelo macro; somem ao longe para nao cintilar
	float liso = (1.0 - COLOR.r) * (1.0 - COLOR.g) * (1.0 - COLOR.b) * smoothstep(0.80, 0.95, normal_mundo.y);
	float marca = liso * smoothstep(0.18, 0.55, macro) * (1.0 - smoothstep(30.0, 85.0, -VERTEX.z));
	float onda = sin(dot(p, vec2(0.83, 0.56)) * 3.1 + macro * 23.0 + sin(dot(p, vec2(-0.31, 0.47))) * 1.4);
	vec3 cor = areia * (0.90 + grao_solo * 0.48) * (1.0 + onda * 0.15 * marca);

	if (COLOR.b > 0.01) {
		vec3 verde = texture(grama, p / 4.6).rgb * vec3(0.93, 1.19, 0.79);
		float vegetado = smoothstep(0.04, 0.46, COLOR.b + (macro - 0.5) * 0.23);
		cor = mix(cor, verde, vegetado);
	}
	float chamuscado = smoothstep(0.08, 0.66, COLOR.g + (macro - 0.5) * COLOR.g);
	vec3 cinza = mix(vec3(0.060, 0.050, 0.043), vec3(0.16, 0.135, 0.109), macro);
	cor = mix(cor, cinza * (0.78 + grao_solo), chamuscado);

	float inclinacao = 1.0 - smoothstep(0.68, 0.89, normal_mundo.y);
	if (inclinacao > 0.01) {
		vec2 eixo = abs(normal_mundo.x) > abs(normal_mundo.z) ? vec2(0.0, 1.0) : vec2(1.0, 0.0);
		vec2 uv_pedra = vec2(dot(p, eixo), -pos_mundo.y * 1.25) / 7.2;
		vec3 pedra = texture(rocha, uv_pedra).rgb * vec3(1.17, 0.92, 0.75);
		cor = mix(cor, pedra * mix(0.86, 1.18, macro), inclinacao);
	}

	float neve = COLOR.r * (1.0 - inclinacao * 0.70);
	vec3 gelo = mix(vec3(0.54, 0.63, 0.70), vec3(0.86, 0.89, 0.93), macro);
	cor = mix(cor, gelo * (0.93 + 0.23 * grao_solo), neve);
	float molhado = 1.0 - smoothstep(-0.56, -0.11, pos_mundo.y);
	ALBEDO = cor * mix(1.0, 0.56, molhado);
	ROUGHNESS = mix(mix(0.93, 0.77, neve), 0.35, molhado);
	SPECULAR = mix(0.16, 0.31, molhado);
}
