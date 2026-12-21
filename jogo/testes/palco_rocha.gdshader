// Rocha do jogo (shaders/rocha.gdshader) em escala de penhasco, so para assar o fundo da tela inicial.
shader_type spatial;
render_mode diffuse_burley, specular_disabled;
#include "res://shaders/comum.gdshaderinc"
uniform sampler2D rocha_t : AMOSTRA;
uniform sampler2D rocha_n : AMOSTRA;
uniform float escala = 14.0;
varying vec3 pm;
varying vec3 nm;
void vertex() {
	pm = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	nm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
void fragment() {
	vec3 w = pow(abs(nm), vec3(4.0));
	w /= w.x + w.y + w.z;
	vec3 q = pm / escala;
	vec2 ux = vec2(q.z, -q.y * 0.6);
	vec2 uz = vec2(q.x, -q.y * 0.6);
	float pedra = grao(rocha_t, ux) * w.x + grao(rocha_t, q.xz) * w.y + grao(rocha_t, uz) * w.z;
	float fino = grao(rocha_t, ux * 4.3) * w.x + grao(rocha_t, q.xz * 4.3) * w.y + grao(rocha_t, uz * 4.3) * w.z;
	float y = pm.y + ruido(pm.xz * 0.12) * 1.6;
	float faixa = ruido(vec2(y * 0.55, 3.0)) * 0.65 + ruido(vec2(y * 1.7, 9.0)) * 0.35;
	vec3 cor = mix(vec3(0.70, 0.33, 0.19), vec3(0.93, 0.60, 0.38), smoothstep(0.25, 0.75, faixa));
	// escorridos escuros na vertical
	float veio = ruido(vec2(pm.x + pm.z, pm.y * 0.08) * vec2(0.9, 1.0));
	cor *= mix(0.78, 1.06, smoothstep(0.2, 0.7, veio));
	cor = mix(cor, vec3(0.92, 0.68, 0.45), smoothstep(0.5, 0.9, nm.y) * 0.85);
	cor *= clamp(mix(1.0, pedra, 0.8), 0.45, 1.4) * clamp(mix(1.0, fino, 0.45), 0.6, 1.3);
	vec2 rx = relevo_de(rocha_n, ux);
	vec2 rz = relevo_de(rocha_n, uz);
	vec3 rel = vec3(0.0, rx.y, rx.x) * w.x + vec3(rz.x, rz.y, 0.0) * w.z;
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(nm + rel * 0.9), 0.0)).xyz);
	ALBEDO = pow(cor, vec3(2.2));
	ROUGHNESS = 1.0;
}
