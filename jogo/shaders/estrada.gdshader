shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

#include "comum.gdshaderinc"

uniform sampler2D piso : AMOSTRA;
uniform sampler2D piso_n : AMOSTRA;
uniform sampler2D cascalho : AMOSTRA;

varying vec3 pos_mundo;

void vertex() {
	pos_mundo = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

// UV.x = atravessando a pista (0..1), UV.y = metros ao longo dela
void fragment() {
	vec2 p = pos_mundo.xz;
	float g = grao(cascalho, p / 1.6);
	vec3 cor = vec3(0.24, 0.22, 0.23) * mix(1.0, g, 0.5) * mix(0.85, 1.15, ruido(p * 0.12));
	float borda = step(0.05, UV.x) * step(UV.x, 0.085) + step(0.915, UV.x) * step(UV.x, 0.95);
	float meio = step(abs(UV.x - 0.5), 0.015) * step(fract(UV.y / 6.0), 0.55);
	float gasto = smoothstep(0.55, 0.9, grao(piso, p / 7.0)); // tinta falhada
	cor = mix(cor, vec3(0.82, 0.77, 0.64), borda * gasto);
	cor = mix(cor, vec3(0.90, 0.64, 0.14), meio * gasto);
	// areia soprada nas beiradas
	float po = smoothstep(0.16, 0.0, min(UV.x, 1.0 - UV.x) - ruido(p * 0.7) * 0.07);
	cor = mix(cor, vec3(0.78, 0.50, 0.32) * g, po * 0.9);
	vec2 rel = relevo_de(piso_n, p / 7.0) * 0.5;
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(vec3(rel.x, 1.0, -rel.y)), 0.0)).xyz);
	ALBEDO = pow(cor, vec3(2.2));
	ROUGHNESS = 0.85;
	SPECULAR = 0.25;
}
