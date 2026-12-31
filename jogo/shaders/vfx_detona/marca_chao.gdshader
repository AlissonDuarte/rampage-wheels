shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

// Marca queimada radial irregular no solo com fissuras de brasa que esfriam
uniform vec4 cor_fuligem : source_color = vec4(0.06, 0.05, 0.05, 1.0);
uniform vec4 cor_borda_po : source_color = vec4(0.22, 0.16, 0.12, 1.0);
uniform vec4 cor_brasa : source_color = vec4(1.0, 0.42, 0.05, 1.0);
uniform float opacidade : hint_range(0.0, 1.0) = 0.0;
uniform float calor_brasa : hint_range(0.0, 1.5) = 0.0;
uniform float escala_ruido : hint_range(1.0, 14.0) = 6.0;
uniform float velocidade : hint_range(0.1, 4.0) = 1.4;
uniform float tempo_global = 0.0;

float hash2(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float ruido2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash2(i), hash2(i + vec2(1.0, 0.0)), f.x),
		mix(hash2(i + vec2(0.0, 1.0)), hash2(i + vec2(1.0, 1.0)), f.x),
		f.y
	);
}

void fragment() {
	if (opacidade <= 0.005) {
		discard;
	}
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float ang = atan(p.y, p.x);

	// Silhueta radial quebrada em estrias de explosao (zero circulo perfeito)
	float raios = ruido2(vec2(ang * 3.8 + 7.1, r * 2.2));
	float detalhe = ruido2(p * escala_ruido + vec2(2.3, 5.1));
	float r_dist = r + (raios - 0.5) * 0.28 + (detalhe - 0.5) * 0.14;

	float mancha = 1.0 - smoothstep(0.32, 0.86, r_dist);
	float miolo = 1.0 - smoothstep(0.10, 0.56, r_dist);
	float a = mancha * opacidade * 0.92;
	if (a <= 0.01) {
		discard;
	}

	// Veios/fissuras de brasa perto do centro que pulsam e apagam aos poucos
	float pulso = 0.82 + 0.18 * sin(tempo_global * velocidade * 3.2 + detalhe * 6.0);
	float fissura = smoothstep(0.66, 0.86, detalhe) * miolo * calor_brasa * pulso;

	vec3 col = mix(cor_borda_po.rgb, cor_fuligem.rgb, miolo);
	col += cor_brasa.rgb * fissura * 2.1;

	ALBEDO = col;
	ALPHA = a;
}
