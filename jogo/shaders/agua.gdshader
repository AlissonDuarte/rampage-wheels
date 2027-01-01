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
	float visada = 1.0 - max(dot(NORMAL, VIEW), 0.0);
	float fresnel = visada * visada * visada;
	cor = mix(cor, vec3(0.49, 0.56, 0.62), fresnel * 0.28);

	// Onda quebrando em trechos rasos; a cor da margem ainda indica a profundidade.
	float marola = (r1.x + r2.y) * 0.054;
	float espuma = (1.0 - smoothstep(0.012, 0.16, prof + marola)) * smoothstep(-0.12, 0.38, r1.y);
	cor = mix(cor, cor_espuma, espuma * 0.49);

	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(vec3(rel.x * 0.18, 1.0, -rel.y * 0.18)), 0.0)).xyz);
	ALBEDO = cor;
	ROUGHNESS = mix(0.16, 0.52, espuma);
	SPECULAR = mix(0.75, 0.25, espuma);
}
