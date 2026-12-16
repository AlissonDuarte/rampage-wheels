shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

#include "comum.gdshaderinc"

uniform sampler2D cascalho : AMOSTRA;
uniform sampler2D cascalho_n : AMOSTRA;
uniform sampler2D rocha_t : AMOSTRA;
uniform sampler2D rocha_n : AMOSTRA;
uniform sampler2D grama : AMOSTRA;
uniform sampler2D capim : AMOSTRA;

varying vec3 pos_mundo;
varying vec3 normal_mundo;

void vertex() {
	pos_mundo = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	normal_mundo = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec2 p = pos_mundo.xz;
	float manchas = ruido(p * 0.055) * 0.65 + ruido(p * 0.21) * 0.35;
	vec3 areia = mix(vec3(0.75, 0.53, 0.40), vec3(0.87, 0.68, 0.52), manchas);
	// pedrisco de perto e variacao larga de longe (esconde a repeticao)
	areia *= mix(1.0, grao(cascalho, p / 4.5), 0.18) * mix(1.0, grao(cascalho, p / 37.0 + 0.37), 0.20);
	vec2 rel = relevo_de(cascalho_n, p / 4.5) * 0.2;

	// ondulacoes de vento, mais fortes em algumas manchas
	vec2 dir = normalize(vec2(0.83, 0.55));
	float fase = dot(p, dir) * 3.4 + ruido(p * 0.18) * 7.0;
	float forca = smoothstep(0.30, 0.75, ruido(p * 0.045 + 7.0));
	float plano = smoothstep(0.90, 0.985, normal_mundo.y);
	areia *= 1.0 + sin(fase) * forca * plano * 0.09;
	rel += dir * cos(fase) * forca * plano * 0.24;

	// regioes: vegetacao, sal rachado e lama
	vec3 verde = mix(texture(capim, p / 6.0).rgb * 1.15, texture(grama, p / 4.0).rgb * vec3(1.15, 1.1, 0.8), smoothstep(0.35, 0.7, ruido(p * 0.09)));
	verde *= mix(vec3(0.72, 0.92, 0.55), vec3(0.92, 1.05, 0.6), ruido(p * 0.13));
	areia = mix(areia, verde, COLOR.b * smoothstep(0.02, 0.4, ruido(p * 0.6) * 0.3 + COLOR.b * 0.6));
	// terra queimada: carvao, cinza clara em placas e borda chamuscada
	vec3 queimado = mix(vec3(0.13, 0.11, 0.10), vec3(0.30, 0.25, 0.22), ruido(p * 0.3));
	queimado = mix(queimado, vec3(0.52, 0.49, 0.46), smoothstep(0.62, 0.80, ruido(p * 0.16 + 3.0)) * 0.7);
	queimado *= grao(cascalho, p / 3.0);
	areia = mix(areia, queimado, smoothstep(0.0, 0.75, COLOR.g + (ruido(p * 0.45) - 0.5) * COLOR.g));

	// paredes: camadas de rocha com a textura de pedra projetada de lado
	float inclinacao = smoothstep(0.90, 0.72, normal_mundo.y);
	vec2 peso = abs(normal_mundo.xz) / max(abs(normal_mundo.x) + abs(normal_mundo.z), 0.001);
	vec2 uv_x = vec2(pos_mundo.z, -pos_mundo.y) / 8.0;
	vec2 uv_z = vec2(pos_mundo.x, -pos_mundo.y) / 8.0;
	float pedra = grao(rocha_t, uv_x) * peso.x + grao(rocha_t, uv_z) * peso.y;
	float faixa = sin(pos_mundo.y * 2.6 + ruido(p * 0.12) * 3.0);
	vec3 rocha = mix(vec3(0.66, 0.35, 0.24), vec3(0.85, 0.55, 0.37), smoothstep(-0.3, 0.3, faixa));
	rocha *= clamp(mix(1.0, pedra, 0.8), 0.45, 1.5);
	vec2 rx = relevo_de(rocha_n, uv_x) * peso.x;
	vec2 rz = relevo_de(rocha_n, uv_z) * peso.y;
	vec3 rel_parede = vec3(rz.x, rx.y + rz.y, rx.x) * 0.9;

	vec3 cor = mix(areia, rocha, inclinacao);
	// neve: sombras azuladas, rajadas de vento e pontos que faiscam
	vec3 branco = mix(vec3(0.70, 0.78, 0.90), vec3(0.89, 0.91, 0.95), smoothstep(0.2, 0.8, ruido(p * 0.11) * 0.6 + ruido(p * 0.45) * 0.4));
	branco *= 1.0 + sin(dot(p, dir) * 1.7 + ruido(p * 0.14) * 8.0) * 0.035;
	branco += step(0.985, hash(floor(p * 7.0))) * 0.14;
	float nevado = COLOR.r * (1.0 - inclinacao * 0.7);
	cor = mix(cor, branco, nevado);
	rel = mix(rel, relevo_de(cascalho_n, p / 11.0) * 0.12, nevado);
	// areia molhada na beira da agua
	float molhado = smoothstep(-0.15, -0.55, pos_mundo.y);
	cor *= mix(1.0, 0.62, molhado);

	vec3 n = normalize(normal_mundo + mix(vec3(rel.x, 0.0, -rel.y), rel_parede, inclinacao));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	ALBEDO = pow(cor, vec3(2.2)); // cores escritas em sRGB
	ROUGHNESS = mix(mix(0.95, 0.80, COLOR.g), 0.25, molhado);
	SPECULAR = 0.25;
}
