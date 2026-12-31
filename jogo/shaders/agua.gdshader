shader_type spatial;
render_mode cull_back;

#include "comum.gdshaderinc"

uniform sampler2D ondas_n : AMOSTRA;
uniform vec3 cor_raso : source_color = vec3(0.259, 0.851, 0.784); // #42D9C8 turquesa raso
uniform vec3 cor_fundo : source_color = vec3(0.078, 0.435, 0.518); // #146F84 azul-petroleo fundo
uniform vec3 cor_espuma : source_color = vec3(0.93, 0.97, 0.98);
uniform float prof_max = 2.0;

varying vec3 pos_mundo;

void vertex() {
	pos_mundo = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = pos_mundo.xz;
	// Profundidade real gravada nos vertices em COLOR.r (0..prof_max), sem DEPTH_TEXTURE
	float prof = COLOR.r * prof_max;

	vec2 r1 = relevo_de(ondas_n, p / 8.5 + vec2(TIME * 0.036, TIME * 0.020));
	vec2 r2 = relevo_de(ondas_n, p / 5.5 - vec2(TIME * 0.028, TIME * 0.042));
	vec2 rel = r1 + r2;

	float t_fundo = smoothstep(0.05, 1.25, prof);
	vec3 cor = mix(cor_raso, cor_fundo, t_fundo);

	// Fresnel barato: brilho ceu/sol nas bordas vistas de lado, sem reflexo em tempo real
	float fresnel = pow(1.0 - max(dot(NORMAL, VIEW), 0.0), 3.0);
	cor = mix(cor, vec3(0.60, 0.86, 0.92), fresnel * 0.38);

	// Caustics estilizados suaves, mais visiveis na parte rasa
	float caust = smoothstep(0.24, 0.68, abs(r1.x + r2.y)) * (1.0 - t_fundo * 0.65);
	cor += vec3(0.14, 0.26, 0.24) * caust;

	// Espuma branca estilizada animada na margem (profundidade < 0.24 m)
	float marola = (ruido(p * 0.55 + vec2(TIME * 0.32, -TIME * 0.20)) - 0.5) * 0.11 + sin(TIME * 2.4 + prof * 14.0) * 0.028;
	float espuma = smoothstep(0.24, 0.05, prof + marola);
	cor = mix(cor, cor_espuma, espuma * 0.92);

	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(vec3(rel.x * 0.18, 1.0, -rel.y * 0.18)), 0.0)).xyz);
	ALBEDO = cor;
	ROUGHNESS = mix(0.08, 0.52, espuma);
	SPECULAR = mix(0.75, 0.25, espuma);
}
