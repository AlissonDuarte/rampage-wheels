// Predios de Neo Shangai: janelas sorteadas por posicao, loja no terreo. COLOR = cor da parede, UV2.x = quantas janelas
// acesas, UV2.y = estilo (0 moradia, 1 torre de vidro, 2 galpao enferrujado, 3 mercado).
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
	vec3 lado = normalize(vec3(n.z, 0.0, -n.x) + vec3(0.0001));
	vec2 p = vec2(dot(w, lado), w.y);
	int estilo = int(UV2.y + 0.5);
	float mancha = texture(ruido, p * vec2(0.04, 0.018)).r;
	float grao = texture(ruido, p * 0.23).g;
	vec3 parede = COLOR.rgb * (0.6 + mancha * 0.45 + grao * 0.25);
	vec3 acende = vec3(0.0);
	float liso = 0.0;
	if (n.y < 0.5) {
		float semente = floor(dot(n.xz, vec2(3.0, 7.0)) * 5.0);
		if (p.y > 5.2) {
			vec2 m = estilo == 1 ? vec2(2.3, 4.0) : (estilo == 2 ? vec2(5.4, 4.6) : vec2(3.3, 3.5));
			vec2 g = vec2(p.x, p.y - 5.2) / m;
			vec2 a = fwidth(g);
			vec2 id = floor(g);
			vec2 f = abs(fract(g) - 0.5);
			vec2 meia = estilo == 1 ? vec2(0.46, 0.44) : (estilo == 2 ? vec2(0.36, 0.2) : vec2(0.31, 0.3));
			vec2 q = smoothstep(meia + a, meia - a, f);
			float vidro = q.x * q.y;
			float h = sorte(id + semente * 13.0);
			float andar = sorte(vec2(floor(id.x / 3.0) + semente, id.y + 40.0)); // grupos de salas acesas juntas
			float acesa = step(1.0 - UV2.x, h * 0.55 + andar * 0.45 + 0.12);
			vec3 quente = mix(vec3(1.0, 0.62, 0.28), vec3(1.0, 0.8, 0.5), sorte(id + 5.0));
			vec3 fria = mix(vec3(0.3, 0.75, 1.0), vec3(0.8, 0.16, 0.6), step(0.88, sorte(id + 9.0)));
			vec3 cor = mix(quente, fria, step(estilo == 1 ? 0.2 : (estilo == 3 ? 0.9 : 0.6), sorte(id + 21.0)));
			float brilho = sorte(id + 31.0);
			float forca = (0.1 + 0.9 * brilho * brilho) * (0.45 + 0.75 * fract(g.y));
			float cortina = step(0.55, sorte(id + 57.0)) * step(sorte(id + 58.0) * 0.6 + 0.3, fract(g.x));
			forca *= 1.0 - cortina * 0.7;
			forca *= 1.0 - 0.8 * smoothstep(0.03 + a.x, 0.0, abs(fract(g.x) - 0.5)); // montante
			float longe = smoothstep(0.35, 0.9, max(a.x, a.y));
			acende = cor * mix(acesa * vidro * forca, UV2.x * 0.12, longe) * 0.62;
			parede = mix(parede, vec3(0.018, 0.024, 0.04), vidro * (1.0 - longe * 0.6));
			parede *= 1.0 - 0.35 * smoothstep(0.03 + a.y, 0.03 - a.y, abs(fract(g.y) - 0.03)); // laje de cada andar
			liso = vidro;
		} else { // terreo: porta de enrolar ou vitrine
			float g = p.x / 7.0;
			float id = floor(g);
			float f = abs(fract(g) - 0.5);
			float a = fwidth(g);
			float vao = smoothstep(0.42 + a, 0.42 - a, f) * step(0.25, p.y) * step(p.y, 3.7);
			float loja = step(estilo == 2 ? 0.9 : (estilo == 3 ? 0.25 : 0.55), sorte(vec2(id + semente * 3.0, 77.0)));
			vec3 porta = mix(vec3(0.07, 0.08, 0.1), COLOR.rgb * 0.7, 0.4) * (0.75 + 0.35 * sin(p.y * 24.0) * (1.0 - smoothstep(0.5, 1.6, fwidth(p.y * 24.0))));
			vec3 tom = estilo == 3 ? mix(vec3(1.0, 0.5, 0.14), vec3(1.0, 0.24, 0.12), step(0.7, sorte(vec2(id, 5.0)))) : mix(vec3(0.15, 0.75, 1.0), vec3(1.0, 0.25, 0.7), step(0.5, sorte(vec2(id, 5.0))));
			float prateleira = 0.55 + 0.45 * step(0.12, abs(fract(p.y * 0.9) - 0.5)) * (0.6 + 0.4 * sorte(floor(vec2(p.x * 2.2, p.y * 0.9))));
			parede = mix(parede * 0.8, mix(porta, vec3(0.02), loja), vao);
			acende = tom * vao * loja * prateleira * (0.25 + 0.2 * p.y) * mix(0.4, 1.0, step(0.16 + 0.34 * sorte(floor(vec2(p.x * 1.6, p.y * 1.15)) + 3.0), fract(p.y * 1.15))) * 0.42;
			liso = vao * loja;
		}
	}
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	ALBEDO = parede;
	ROUGHNESS = mix(0.62, 0.12, liso);
	SPECULAR = 0.5;
	EMISSION = acende + parede * luz_da_rua(w, n) * 3.2;
}
