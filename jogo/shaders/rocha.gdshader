shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

#include "comum.gdshaderinc"

uniform sampler2D rocha_t : source_color, AMOSTRA;
uniform sampler2D rocha_n : AMOSTRA;
uniform float neve_tudo = 0.0;

varying vec3 pos_mundo;
varying vec3 normal_mundo;

void vertex() {
	pos_mundo = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	normal_mundo = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	// UV estratificado esculpido no Blender + COLOR_0 linear (R=AO, G=gradiente vertical, B=curvatura)
	vec3 tex = texture(rocha_t, UV).rgb;
	float ao = clamp(COLOR.r, 0.0, 1.0);
	float grad = clamp(COLOR.g, 0.0, 1.0);
	float curv = clamp(COLOR.b, 0.0, 1.0);

	// Rampa arenito quente (base ancorada -> meio arenito -> coroa ao sol), sem listras sin()
	vec3 c_base = vec3(0.30, 0.11, 0.06);
	vec3 c_meio = vec3(0.68, 0.30, 0.14);
	vec3 c_topo = vec3(0.88, 0.56, 0.28);
	vec3 rampa = grad < 0.5
		? mix(c_base, c_meio, grad * 2.0)
		: mix(c_meio, c_topo, (grad - 0.5) * 2.0);
	vec3 cor = mix(rampa, tex * vec3(1.04, 0.92, 0.82), 0.54);

	// Variacao macro barata no mundo para quebrar repeticao entre rochas vizinhas
	float macro = ruido(pos_mundo.xz * 0.035);
	cor *= mix(0.91, 1.07, macro);

	// Realce de quina chanfrada convexa (estilizado Overwatch/Fortnite)
	float quina = smoothstep(0.56, 0.85, curv);
	cor = mix(cor, cor * 1.15 + vec3(0.06, 0.04, 0.02), quina * 0.40);

	// Poeira de areia clara nas faces de cima
	float topo = smoothstep(0.62, 0.90, normal_mundo.y);
	cor = mix(cor, vec3(0.84, 0.56, 0.30), topo * 0.48);

	// AO assado na base e frestas (ancora no chao com SSAO desligado)
	cor *= mix(0.54, 1.04, ao);

	// Setor Artico: manto fofo de neve no topo das rochas perto da zona fria
	float frio = max(neve_tudo, smoothstep(118.0, 82.0, distance(pos_mundo.xz, vec2(215.0, 0.0))));
	float capa_neve = 0.0;
	if (frio > 0.01) {
		cor = mix(cor, cor * vec3(0.68, 0.78, 0.96), frio * 0.52);
		float n_borda = (ruido(pos_mundo.xz * 0.55) - 0.5) * 0.26;
		capa_neve = frio * smoothstep(0.26, 0.58, normal_mundo.y + n_borda);
		vec3 cor_neve = mix(vec3(0.74, 0.83, 0.95), vec3(0.90, 0.94, 0.98), clamp(normal_mundo.y, 0.0, 1.0));
		cor = mix(cor, cor_neve, capa_neve);
	}

	NORMAL_MAP = texture(rocha_n, UV).rgb;
	NORMAL_MAP_DEPTH = mix(0.42, 0.14, capa_neve);
	ALBEDO = cor;
	ROUGHNESS = mix(0.88, 0.76, capa_neve);
	SPECULAR = 0.20;
}
