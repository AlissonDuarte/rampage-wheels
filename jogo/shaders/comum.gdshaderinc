// Texturas reais usadas como grao e relevo por cima das cores do mapa.
#define AMOSTRA filter_linear_mipmap_anisotropic, repeat_enable

// sem sin(): com coordenadas grandes ele criava quadrados marcados no chao e na agua
float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}
float ruido(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

// claridade da textura em relacao a media dela (1.0 = neutro)
float grao(sampler2D t, vec2 uv) {
	const vec3 L = vec3(0.3, 0.59, 0.11);
	return dot(texture(t, uv).rgb, L) / max(dot(textureLod(t, uv, 16.0).rgb, L), 0.05);
}

vec2 relevo_de(sampler2D t, vec2 uv) { return texture(t, uv).rg * 2.0 - 1.0; }
