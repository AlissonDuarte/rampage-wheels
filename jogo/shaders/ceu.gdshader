// Ceu estilizado equiretangular completo com disco solar macio e bruma dourada no horizonte.
shader_type sky;

uniform sampler2D panorama : source_color, filter_linear, repeat_enable;
uniform float giro = 0.85; // voltas: alinha a abertura dourada das nuvens com LIGHT0_DIRECTION

void sky() {
	vec3 d = normalize(EYEDIR);
	vec2 uv = vec2(fract(atan(d.x, -d.z) / TAU + giro), 0.5 - asin(clamp(d.y, -1.0, 1.0)) / PI);
	vec3 cor = textureLod(panorama, uv, 0.0).rgb;
	float bruma = smoothstep(0.16, -0.02, d.y);
	cor = mix(cor, vec3(0.84, 0.54, 0.30), bruma * 0.32);
	float s = max(dot(d, LIGHT0_DIRECTION), 0.0);
	float disco = smoothstep(0.9965, 0.9992, s);
	float halo = pow(s, 10.0) * 0.35 + pow(s, 80.0) * 0.45;
	cor += LIGHT0_COLOR * (disco * 3.2 + halo);
	COLOR = cor;
}
