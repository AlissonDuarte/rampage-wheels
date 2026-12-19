// Escudo de poder: casco de tartaruga. Placas hexagonais verde escuro, juntas claras e brilho na borda.
// forca = quanto do escudo resta (0..1); impacto = flash ao absorver um golpe (0..1).
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform vec3 escala = vec3(1.0);
uniform float forca = 1.0;
uniform float impacto = 0.0;
uniform float densidade = 3.6;

varying vec3 pos;
varying vec3 nrm;

// distancia ao centro da celula hexagonal mais proxima: x = borda (0 no meio, 1 na junta)
vec2 hexa(vec2 p) {
	const vec2 s = vec2(1.0, 1.7320508);
	vec4 hc = floor(vec4(p, p - vec2(1.0, 0.5)) / s.xyxy) + 0.5;
	vec4 h = vec4(p - hc.xy * s, p - (hc.zw + 0.5) * s);
	vec2 a = h.xy; vec2 b = h.zw;
	vec2 q = dot(a, a) < dot(b, b) ? a : b;
	vec2 aq = abs(q);
	float d = max(dot(aq, s * 0.5), aq.x);
	return vec2(d, hc.x);
}

float placas(vec3 p, vec3 n) {
	vec3 w = pow(abs(n), vec3(4.0));
	w /= w.x + w.y + w.z + 0.0001;
	float a = hexa(p.zy).x;
	float b = hexa(p.xz).x;
	float c = hexa(p.xy).x;
	return a * w.x + b * w.y + c * w.z;
}

void vertex() {
	pos = VERTEX * escala * densidade;
	nrm = normalize(NORMAL);
}

void fragment() {
	float d = placas(pos, nrm); // 0.5 = centro..., sobe ate ~0.5 na junta
	float junta = smoothstep(0.40, 0.49, d);
	float miolo = 1.0 - smoothstep(0.0, 0.45, d);
	float fres = pow(1.0 - clamp(abs(dot(normalize(NORMAL), VIEW)), 0.0, 1.0), 2.2);
	vec3 escuro = vec3(0.02, 0.11, 0.05);
	vec3 medio = vec3(0.05, 0.24, 0.09);
	vec3 claro = vec3(0.35, 0.85, 0.40);
	vec3 cor = mix(escuro, medio, miolo * 0.8 + fres * 0.3);
	cor = mix(cor, claro, junta * 0.85);
	cor += claro * fres * 0.25;
	cor += vec3(1.0, 1.0, 0.85) * impacto * (0.4 + junta);
	float a = mix(0.50, 0.68, miolo) + junta * 0.25 + fres * 0.25;
	a *= mix(0.55, 1.0, clamp(forca, 0.0, 1.0));
	a = clamp(a + impacto * 0.4, 0.0, 0.95);
	ALBEDO = cor;
	ALPHA = a;
}
