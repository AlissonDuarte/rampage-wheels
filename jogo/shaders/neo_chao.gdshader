// Rua de Neo Shangai: asfalto molhado com pocas que espelham o ceu e as luzes de neon.
shader_type spatial;
#include "neo_comum.gdshaderinc"
uniform bool rico = true;
varying vec3 w;

void vertex() {
	w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float risca(float d, float meia) {
	float a = fwidth(d) + 0.001;
	return 1.0 - smoothstep(meia, meia + a, abs(d));
}

void fragment() {
	float largo = texture(ruido, w.xz * 0.0125).r;
	float medio = texture(ruido, w.xz * 0.071).r;
	float grao = texture(ruido, w.xz * 0.31).g;
	float poca = smoothstep(0.5, 0.68, largo * 0.8 + medio * 0.2);
	vec3 cor = mix(vec3(0.028, 0.031, 0.04), vec3(0.075, 0.08, 0.092), grao);
	float junta = 0.0;
	float r = length(w.xz);
	if (r < 62.0) { // praca: lajes em aneis
		float s = floor(atan(w.z, w.x) / TAU * 48.0 + 0.5);
		junta = max(risca(fract(r / 4.0) * 4.0 - 2.0, 0.05), risca(r * sin(atan(w.z, w.x) - s / 48.0 * TAU), 0.05));
		cor = mix(vec3(0.05, 0.055, 0.075), vec3(0.1, 0.105, 0.13), sorte(vec2(floor(r / 4.0 + 0.5), s)) * 0.6 + grao * 0.4);
	} else if (abs(w.x) < 160.0 && w.z > 162.0 && w.z < 266.0) { // mercado: pedra
		vec2 g = w.xz / vec2(3.2, 1.6);
		g.x += step(1.0, mod(floor(g.y), 2.0)) * 0.5;
		junta = max(risca((fract(g.x) - 0.5) * 3.2, 0.04), risca((fract(g.y) - 0.5) * 1.6, 0.04));
		cor = mix(vec3(0.06, 0.05, 0.045), vec3(0.115, 0.095, 0.08), sorte(floor(g + 0.5)) * 0.5 + grao * 0.5);
	}
	cor *= 1.0 - junta * 0.6;
	vec3 n = vec3((grao - 0.5) * 0.35, 1.0, (medio - 0.5) * 0.2);
	if (rico) { // pingos nas pocas
		vec2 g = w.xz * 0.9;
		vec2 id = floor(g);
		float t = fract(TIME * 0.9 + sorte(id));
		vec2 q = fract(g) - 0.5 - (vec2(sorte(id + 3.1), sorte(id + 7.7)) - 0.5) * 0.5;
		float o = sin((length(q) - t * 0.4) * 60.0) * smoothstep(0.06, 0.0, abs(length(q) - t * 0.4)) * (1.0 - t) * smoothstep(-42.0, -14.0, VERTEX.z);
		n = mix(n, vec3(q.x * o * 1.6, 1.0, q.y * o * 1.6), poca);
	} else {
		n = mix(n, vec3(0.0, 1.0, 0.0), poca);
	}
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(n), 0.0)).xyz);
	vec3 l = luz_da_rua(w, vec3(0.0));
	ALBEDO = cor * mix(1.0, 0.45, poca);
	ROUGHNESS = mix(0.4 + grao * 0.2, 0.07, poca);
	SPECULAR = mix(0.5, 0.75, poca);
	l /= 1.0 + max(l.r, max(l.g, l.b)) * 0.7;
	EMISSION = l * (cor * 5.5 + 0.02 + poca * 0.05);
}
