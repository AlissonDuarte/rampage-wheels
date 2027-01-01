shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

#include "comum.gdshaderinc"

uniform sampler2D cascalho : source_color, AMOSTRA;
uniform sampler2D asfalto_n : AMOSTRA;

varying vec3 pos_mundo;

void vertex() {
	pos_mundo = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

// UV.x atravessa a pista (0..1); UV.y percorre a pista em metros.
void fragment() {
	vec2 p = pos_mundo.xz;
	vec2 uv = p / 2.9;
	float granulado = dot(texture(cascalho, uv).rgb, vec3(0.30, 0.59, 0.11));
	float macro = ruido(p * 0.058);
	vec3 cor = vec3(0.054, 0.052, 0.051) * (0.66 + 1.55 * granulado + 0.30 * macro);

	float laterais = 1.0 - smoothstep(0.016, 0.020, abs(min(UV.x, 1.0 - UV.x) - 0.070));
	float eixo = 1.0 - smoothstep(0.010, 0.014, abs(UV.x - 0.5));
	float faixa = eixo * (1.0 - smoothstep(0.49, 0.55, fract(UV.y / 6.0)));
	float tinta = smoothstep(0.08, 0.30, granulado) * mix(0.65, 0.94, macro);
	cor = mix(cor, vec3(0.49, 0.45, 0.37), laterais * tinta);
	cor = mix(cor, vec3(0.60, 0.36, 0.08), faixa * tinta);

	float dist_borda = min(UV.x, 1.0 - UV.x);
	float po = 1.0 - smoothstep(0.012, 0.15, dist_borda + (granulado - 0.24) * 0.08 + (macro - 0.5) * 0.14);
	cor = mix(cor, vec3(0.42, 0.29, 0.19) * (0.84 + 0.72 * granulado), po * 0.91);
	vec2 rel = relevo_de(asfalto_n, uv) * 0.34;
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(vec3(rel.x, 1.0, -rel.y)), 0.0)).xyz);
	ALBEDO = cor;
	ROUGHNESS = mix(0.84, 0.96, po);
	SPECULAR = mix(0.21, 0.12, po);
}
