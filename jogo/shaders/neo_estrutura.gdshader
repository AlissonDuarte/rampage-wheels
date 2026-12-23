// Concreto, aco, conteiner e pista: COLOR = cor, UV2.x = rugosidade, UV2.y = tipo
// (0 liso, 1 chapa ondulada, 2 asfalto, 3 faixa de perigo, 4 grade de aco, 5 painel de guarda-corpo).
shader_type spatial;
#include "neo_comum.gdshaderinc"
varying vec3 w;
varying vec3 nw;

void vertex() {
	w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	nw = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	vec3 n = normalize(nw);
	vec3 b = abs(n);
	bool deitado = b.y > 0.6;
	vec3 lado = normalize(vec3(n.z, 0.0, -n.x) + vec3(0.0001));
	vec2 p = deitado ? w.xz : vec2(dot(w, lado), w.y);
	float grao = texture(ruido, p * 0.21).g;
	float mancha = texture(ruido, p * vec2(0.05, 0.022) + 0.4).r;
	vec3 cor = COLOR.rgb;
	float aspero = UV2.x;
	int tipo = int(UV2.y + 0.5);
	float metal = 0.0;
	if (tipo == 1) {
		float f = p.x * 13.0;
		float perto = 1.0 - smoothstep(0.6, 1.8, fwidth(f));
		n = normalize(n + lado * cos(f) * 0.55 * perto);
		cor *= mix(0.85, 0.72 + 0.28 * sin(f), perto);
		cor = mix(cor, vec3(0.13, 0.055, 0.025), smoothstep(0.58, 0.86, mancha) * 0.75);
		metal = 0.25;
	} else if (tipo == 2) {
		float poca = smoothstep(0.52, 0.72, texture(ruido, p * 0.03).r);
		aspero = mix(0.42, 0.12, poca);
		cor *= mix(0.75 + grao * 0.6, 0.5, poca);
	} else if (tipo == 3) {
		float f = fract((p.x + p.y) * 0.9);
		float a = fwidth((p.x + p.y) * 0.9);
		cor = mix(vec3(0.03), cor, smoothstep(0.5 - a, 0.5 + a, f) * (0.7 + mancha * 0.3));
	} else if (tipo == 4) {
		vec2 g = p * 2.6;
		vec2 a = fwidth(g);
		vec2 q = smoothstep(vec2(0.32) + a, vec2(0.32) - a, abs(fract(g) - 0.5));
		float furo = q.x * q.y * (1.0 - smoothstep(0.35, 0.8, max(a.x, a.y)));
		vec2 placa = abs(fract(p / 6.0) - 0.5);
		float junta = smoothstep(0.485, 0.49, max(placa.x, placa.y));
		cor *= (0.85 + 0.35 * grao) * (1.0 - furo * 0.32) * (1.0 - junta * 0.6);
		cor = mix(cor, vec3(0.12, 0.055, 0.03), smoothstep(0.66, 0.9, mancha) * 0.5);
		metal = 0.3;
		aspero = mix(aspero, 0.16, smoothstep(0.5, 0.75, texture(ruido, p * 0.03).r));
	} else if (tipo == 5) {
		float f = p.x * 0.5;
		float a = fwidth(f);
		float vao = smoothstep(0.42 + a, 0.42 - a, abs(fract(f) - 0.5)) * (1.0 - smoothstep(0.3, 0.9, a));
		cor *= 1.0 - vao * 0.45;
	} else {
		cor *= 0.72 + grao * 0.3 + mancha * 0.22;
	}
	if (!deitado) { // sujeira de agua escorrida
		cor *= 0.8 + 0.2 * texture(ruido, vec2(p.x * 0.35, p.y * 0.03)).r;
	}
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	ALBEDO = cor;
	ROUGHNESS = aspero;
	METALLIC = metal;
	SPECULAR = 0.5;
	// as pistas do alto recebem a luz dos proprios guarda-corpos, nao a da rua
	EMISSION = cor * luz_da_rua(w, n) * (n.y > 0.6 && w.y > 6.0 ? 2.6 * exp(w.y * 0.11) : 3.2);
}
