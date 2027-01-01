// Plantas baixas em atlas 2D pintado unico (sem PSX, sem anisotropico pesado, com vento e AO na base).
shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform sampler2D albedo : source_color, filter_linear_mipmap, repeat_disable;
uniform bool visual_natural = false;
uniform float vento = 0.16;

varying float alt_v;

void vertex() {
	alt_v = clamp(VERTEX.y, 0.0, 1.4);
	vec3 m = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float f = TIME * 1.65 + m.x * 0.23 + m.z * 0.19;
	float peso = clamp(VERTEX.y, 0.0, 1.0);
	vec2 sopro = vec2(sin(f) + sin(f * 2.0) * 0.28, cos(f * 0.82) * 0.45) * vento * peso * peso;
	VERTEX += inverse(mat3(MODEL_MATRIX)) * vec3(sopro.x, 0.0, sopro.y);
	// Normal suave voltada para cima (Normal Transfer) evita vincos escuros nas placas cruzadas
	NORMAL = normalize(mix(NORMAL, inverse(mat3(MODEL_MATRIX)) * vec3(0.0, 1.0, 0.0), 0.75));
}

void fragment() {
	vec4 c = texture(albedo, UV);
	if (c.a < 0.42) {
		discard;
	}
	float ao_base = mix(0.72, 1.04, clamp(alt_v, 0.0, 1.0));
	vec3 folhagem = c.rgb * COLOR.rgb;
	if (visual_natural) {
		float luz = dot(folhagem, vec3(0.25, 0.64, 0.11));
		folhagem = mix(vec3(luz), folhagem, 0.72) * vec3(0.92, 0.94, 0.83);
	}
	ALBEDO = folhagem * ao_base;
	ROUGHNESS = 0.88;
	SPECULAR = 0.14;
	BACKLIGHT = ALBEDO * (visual_natural ? 0.21 : 0.36);
}
