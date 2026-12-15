// Nuvens do HDR do pacote, sem a praia e os predios que aparecem na foto.
shader_type sky;

uniform sampler2D panorama : filter_linear, repeat_enable;
uniform float giro = 0.403; // voltas: poe o lado claro da foto junto do sol

void sky() {
	vec3 d = EYEDIR;
	float elevacao = clamp(asin(clamp(d.y, -1.0, 1.0)), 0.0, PI * 0.5);
	// usa somente o que esta acima de 21 graus na foto, esticado ate o horizonte
	float na_foto = radians(21.0) + elevacao * (69.0 / 90.0);
	vec2 uv = vec2(fract(atan(d.x, -d.z) / TAU + giro), 0.5 - na_foto / PI);
	vec3 cor = textureLod(panorama, uv, 0.0).rgb * vec3(1.02, 0.96, 0.93);
	cor = mix(cor, vec3(0.78, 0.47, 0.32), smoothstep(0.24, 0.0, d.y) * 0.85); // poeira no horizonte
	float s = max(dot(d, LIGHT0_DIRECTION), 0.0);
	cor += LIGHT0_COLOR * (pow(s, 900.0) * 5.0 + pow(s, 14.0) * 0.28);
	COLOR = cor;
}
