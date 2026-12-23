// Noite de Neo Shangai: nuvens baixas acesas pela cidade e duas fileiras de arranha-ceus com janelas. Parado de
// proposito: o reflexo no asfalto molhado e calculado uma vez so.
shader_type sky;
uniform vec3 neblina : source_color = vec3(0.09, 0.11, 0.24);
uniform sampler2D ruido : filter_linear_mipmap, repeat_enable;

float sorte(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

void sky() {
	vec3 d = EYEDIR;
	float h = d.y;
	float giro = atan(d.x, d.z) / TAU + 0.5;
	vec3 brilho = mix(vec3(0.42, 0.08, 0.36), vec3(0.05, 0.3, 0.46), 0.5 + 0.5 * sin(giro * TAU * 3.0));
	if (AT_CUBEMAP_PASS) { // o que o chao molhado e a lataria refletem: a cidade acesa
		vec3 c = mix(brilho * 0.5, vec3(0.035, 0.045, 0.11), smoothstep(0.0, 0.5, h));
		float janela = step(0.72, sorte(floor(vec2(giro * 90.0, h * 34.0))));
		c += janela * step(h, 0.36) * step(0.0, h) * mix(vec3(0.9, 0.55, 0.25), vec3(0.3, 0.8, 1.0), sorte(floor(vec2(giro * 45.0, 3.0)))) * 0.4;
		COLOR = h < 0.0 ? vec3(0.02, 0.025, 0.04) : c;
	} else {
		vec2 p = d.xz / max(h + 0.12, 0.05);
		float nuvem = texture(ruido, p * 0.06).r * 0.65 + texture(ruido, p * 0.19 + 0.3).r * 0.35;
		vec3 c = mix(vec3(0.05, 0.06, 0.15), vec3(0.012, 0.016, 0.045), smoothstep(0.05, 0.75, h));
		c += mix(brilho, vec3(0.16, 0.12, 0.3), 0.5) * nuvem * nuvem * 0.42 * (1.0 - smoothstep(0.1, 0.95, h));
		for (int k = 1; k >= 0; k--) {
			float n = k == 1 ? 86.0 : 47.0;
			float x = giro * n;
			float id = floor(x);
			float a = sorte(vec2(id, float(k) * 7.0 + 3.0));
			float topo = (k == 1 ? 0.14 : 0.07) + a * a * (k == 1 ? 0.3 : 0.26);
			float f = fract(x);
			topo -= 0.05 * step(0.3 + a * 0.3, abs(f - 0.5) * 2.0); // recuo no alto da torre
			if (h < topo) {
				vec3 parede = mix(neblina, vec3(0.03, 0.035, 0.08), k == 1 ? 0.45 : 0.75);
				vec2 j = vec2(f * (k == 1 ? 9.0 : 12.0), h * (k == 1 ? 210.0 : 160.0));
				vec2 g = fract(j);
				float acesa = step(0.76, sorte(floor(j) + id * 17.0)) * step(0.2, g.x) * step(g.x, 0.8) * step(0.25, g.y);
				parede += acesa * mix(vec3(0.9, 0.6, 0.3), vec3(0.35, 0.75, 1.0), step(0.5, sorte(vec2(id, 1.0)))) * (k == 1 ? 0.16 : 0.3);
				float fio = step(0.8, a) * step(abs(f - 0.12), 0.02) + step(a, 0.3) * step(topo - 0.006, h);
				parede += fio * mix(vec3(1.0, 0.12, 0.6), vec3(0.1, 0.8, 1.0), step(0.5, sorte(vec2(id, 9.0)))) * 0.8;
				c = mix(parede, neblina, 1.0 - smoothstep(-0.02, k == 1 ? 0.12 : 0.09, h));
			}
		}
		COLOR = h < -0.02 ? neblina : c;
	}
}
