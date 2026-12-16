// Plantas dos pacotes: textura com recorte, luz atravessando a folha e vento pela altura.
shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

#include "comum.gdshaderinc"

uniform sampler2D albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 tom : source_color = vec3(1.0);
uniform float vento = 0.2;

void vertex() {
	vec3 m = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float f = TIME * 1.6 + m.x * 0.23 + m.z * 0.19;
	float peso = clamp(VERTEX.y, 0.0, 1.0);
	vec2 sopro = vec2(sin(f) + sin(f * 2.1) * 0.3, cos(f * 0.8) * 0.5) * vento * peso * peso;
	VERTEX += inverse(mat3(MODEL_MATRIX)) * vec3(sopro.x, 0.0, sopro.y);
	NORMAL = normalize(mix(NORMAL, inverse(mat3(MODEL_MATRIX)) * vec3(0.0, 1.0, 0.0), 0.6));
}

void fragment() {
	vec4 c = texture(albedo, UV);
	// mais generoso de longe, para o mato fino nao sumir
	if (c.a < mix(0.5, 0.22, clamp(length(VERTEX) / 60.0, 0.0, 1.0))) {
		discard;
	}
	ALBEDO = c.rgb * tom;
	ROUGHNESS = 0.85;
	SPECULAR = 0.15;
	BACKLIGHT = ALBEDO * 0.45;
}
