// Folhas e capim: cor por vertice (rgb) e quanto balanca com o vento (alfa).
shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

#include "comum.gdshaderinc"

uniform float vento = 0.28;

void vertex() {
	vec3 m = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float f = TIME * 1.7 + m.x * 0.21 + m.z * 0.17;
	vec2 sopro = vec2(sin(f) + sin(f * 2.3) * 0.35, cos(f * 0.8) * 0.6) * vento * COLOR.a * COLOR.a;
	VERTEX += inverse(mat3(MODEL_MATRIX)) * vec3(sopro.x, -abs(sopro.x) * 0.25, sopro.y);
}

void fragment() {
	ALBEDO = pow(COLOR.rgb, vec3(2.2));
	ROUGHNESS = 0.8;
	SPECULAR = 0.2;
	BACKLIGHT = ALBEDO * 0.55; // luz atravessando a folha
}
