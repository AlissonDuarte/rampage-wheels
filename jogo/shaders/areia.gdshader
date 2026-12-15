shader_type spatial;
render_mode diffuse_burley, specular_disabled;

varying vec3 pos_mundo;
varying vec3 normal_mundo;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float ruido(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void vertex() {
	pos_mundo = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	normal_mundo = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec2 p = pos_mundo.xz;
	float manchas = ruido(p * 0.055) * 0.65 + ruido(p * 0.21) * 0.35;
	vec3 areia = mix(vec3(0.80, 0.55, 0.38), vec3(0.93, 0.70, 0.50), manchas);

	// ondulacoes de vento, mais fortes em algumas manchas
	vec2 dir = normalize(vec2(0.83, 0.55));
	float fase = dot(p, dir) * 3.4 + ruido(p * 0.18) * 7.0;
	float forca = smoothstep(0.30, 0.75, ruido(p * 0.045 + 7.0));
	float plano = smoothstep(0.90, 0.985, normal_mundo.y);
	float onda = sin(fase) * forca * plano;
	areia *= 1.0 + onda * 0.07;

	// paredes: camadas de rocha
	float inclinacao = smoothstep(0.90, 0.72, normal_mundo.y);
	float faixa = sin(pos_mundo.y * 2.6 + ruido(p * 0.12) * 3.0);
	vec3 rocha = mix(vec3(0.66, 0.29, 0.19), vec3(0.88, 0.52, 0.31), smoothstep(-0.3, 0.3, faixa));
	rocha *= 0.92 + ruido(p * 0.8) * 0.16;

	// regioes: vegetacao, sal rachado e lama
	areia = mix(areia, vec3(0.53, 0.60, 0.30) * (0.85 + ruido(p * 0.5) * 0.3), COLOR.b * 0.85);
	float rachas = smoothstep(0.06, 0.0, abs(ruido(p * 0.28) - 0.5));
	areia = mix(areia, vec3(0.93, 0.90, 0.86) * (1.0 - rachas * 0.18), COLOR.r);
	areia = mix(areia, mix(vec3(0.34, 0.21, 0.13), vec3(0.50, 0.33, 0.20), ruido(p * 0.3)), COLOR.g);
	vec3 cor = mix(areia, rocha, inclinacao);
	// areia molhada na beira da agua
	cor *= mix(1.0, 0.68, smoothstep(-0.15, -0.55, pos_mundo.y));

	vec3 n = normalize(normal_mundo + vec3(dir.x, 0.0, dir.y) * cos(fase) * forca * plano * 0.16);
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	ALBEDO = pow(cor, vec3(2.2)); // cores escritas em sRGB
	ROUGHNESS = mix(1.0, 0.35, COLOR.g);
}
