shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

#include "comum.gdshaderinc"

uniform sampler2D estrada : source_color, AMOSTRA;
uniform sampler2D estrada_n : AMOSTRA;
uniform float normal_scale = 0.28;

varying vec3 pos_mundo;

void vertex() {
	pos_mundo = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

// UV.x = atravessando a pista (0..1), UV.y = metros ao longo dela
void fragment() {
	vec2 uv = vec2(UV.x, UV.y / 14.0);
	vec3 cor = texture(estrada, uv).rgb;
	// Variacao macro larga e desgaste sutil ao longo das trilhas de roda
	float macro = ruido(pos_mundo.xz * 0.045);
	float detalhe = ruido(pos_mundo.xz * 0.28);
	cor *= mix(0.90, 1.08, macro);

	float trilha = smoothstep(0.18, 0.04, abs(abs(UV.x - 0.5) - 0.22));
	cor *= mix(1.0, 0.90, trilha * 0.55);

	// Areia invadindo as laterais de forma organica + leve AO de contato junto ao meio-fio
	float dist_borda = min(UV.x, 1.0 - UV.x);
	float invade = smoothstep(0.13, 0.0, dist_borda + (detalhe - 0.5) * 0.08);
	cor = mix(cor, vec3(0.68, 0.44, 0.22), invade * 0.58);
	float ao_borda = smoothstep(0.035, 0.095, dist_borda);
	cor *= mix(0.82, 1.0, ao_borda);

	vec2 rel = relevo_de(estrada_n, uv) * normal_scale * 1.25;
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(vec3(rel.x, 1.0, -rel.y)), 0.0)).xyz);
	ALBEDO = cor;
	// Roughness variado: trilhas de pneu um pouco mais lisas, areia na borda totalmente fosca
	float rug = mix(0.88, 0.68, trilha * (0.45 + 0.55 * macro));
	ROUGHNESS = mix(rug, 0.95, invade);
	SPECULAR = mix(0.28, 0.14, invade);
}
