// Partes comuns de Neo Shangai. "luz" e o mapa das luzes de neon na rua (880 m, montado em neo_shangai_visual.gd):
// faz o papel de centenas de lampadas sem nenhuma luz de verdade.
uniform sampler2D luz : source_color, filter_linear, repeat_disable;
uniform sampler2D ruido : filter_linear_mipmap, repeat_enable;

float sorte(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

vec3 luz_da_rua(vec3 p, vec3 n) {
	vec3 l = texture(luz, (p.xz + n.xz * 3.5) / 880.0 + 0.5).rgb;
	return l / (1.0 + max(l.r, max(l.g, l.b)) * 0.7) * exp(-max(p.y, 0.0) * 0.11);
}
