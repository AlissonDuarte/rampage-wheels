// Ceu de fim de tarde da tela inicial: degrade quente e nuvens altas.
shader_type sky;
float h2(vec2 p) { vec3 q = fract(vec3(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
float fr(vec2 p) { vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f); return mix(mix(h2(i), h2(i + vec2(1, 0)), f.x), mix(h2(i + vec2(0, 1)), h2(i + vec2(1, 1)), f.x), f.y); }
void sky() {
	vec3 d = EYEDIR;
	float y = max(d.y, 0.0);
	vec3 cor = mix(vec3(1.00, 0.66, 0.34), vec3(0.96, 0.70, 0.46), smoothstep(0.0, 0.10, y));
	cor = mix(cor, vec3(0.56, 0.60, 0.68), smoothstep(0.07, 0.26, y));
	cor = mix(cor, vec3(0.24, 0.42, 0.70), smoothstep(0.2, 0.7, y));
	// nuvens altas em fiapos, douradas por baixo
	vec2 q = d.xz / (y + 0.16) * vec2(1.5, 2.3);
	float n = 0.0;
	float amp = 0.5;
	vec2 qq = q + vec2(fr(q * 1.7), fr(q * 1.7 + 4.0)) * 0.7;
	for (int i = 0; i < 6; i++) { n += amp * fr(qq); qq = qq * 2.07 + 3.1; amp *= 0.5; }
	float nuvem = smoothstep(0.50, 0.78, n) * smoothstep(0.03, 0.13, y);
	vec3 clara = mix(vec3(1.0, 0.80, 0.58), vec3(0.98, 0.86, 0.76), smoothstep(0.1, 0.45, y));
	cor = mix(cor, clara, nuvem * 0.85);
	float s = max(dot(d, normalize(vec3(-0.62, 0.16, -0.77))), 0.0);
	cor += vec3(1.0, 0.62, 0.26) * (pow(s, 24.0) * 0.55 + pow(s, 5.0) * 0.16);
	COLOR = pow(cor, vec3(2.2)) * 1.25;
}
