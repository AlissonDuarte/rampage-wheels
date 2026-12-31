shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled;

// Frente de choque seca e afiada no solo + pulso de ar sutil (sem parecer cupula de vidro)
uniform vec4 cor_quente : source_color = vec4(1.0, 0.68, 0.22, 1.0);
uniform vec4 cor_poeira : source_color = vec4(0.58, 0.39, 0.23, 1.0);
uniform float progresso : hint_range(0.0, 1.0) = 0.0;
uniform float opacidade : hint_range(0.0, 1.5) = 1.0;
uniform float escala_ruido : hint_range(1.0, 16.0) = 8.5;
uniform float potencia_fresnel : hint_range(0.5, 6.0) = 4.2;
uniform float velocidade : hint_range(0.1, 6.0) = 2.2;
uniform int modo_domo = 0; // 0 = frente de choque irregular no chao, 1 = pulso de ar Fresnel fino

float hash2(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float ruido2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash2(i), hash2(i + vec2(1.0, 0.0)), f.x),
		mix(hash2(i + vec2(0.0, 1.0)), hash2(i + vec2(1.0, 1.0)), f.x),
		f.y
	);
}

void fragment() {
	if (opacidade <= 0.001 || progresso >= 0.999) {
		discard;
	}
	if (modo_domo == 1) {
		// Pulso de ar bem fino so na borda Fresnel (desaparece rapido, sem cara de bolha)
		vec3 n = normalize(NORMAL);
		float fres = pow(1.0 - clamp(abs(dot(n, normalize(VIEW))), 0.0, 1.0), potencia_fresnel);
		float ru = ruido2(UV * escala_ruido + vec2(0.0, progresso * velocidade));
		float env = pow(1.0 - progresso, 1.65);
		float a = clamp(smoothstep(0.18, 0.85, fres) * (0.45 + 0.55 * ru) * env * opacidade * 0.52, 0.0, 1.0);
		if (a <= 0.008) {
			discard;
		}
		vec3 col = mix(cor_quente.rgb * 1.15, vec3(1.0, 0.94, 0.80) * 1.45, fres);
		ALBEDO = col * a;
		ALPHA = a * 0.25;
	} else {
		vec2 p = UV * 2.0 - 1.0;
		float r = length(p);
		float ang = atan(p.y, p.x);
		// Estrias radiais angulares (sem anel geometrico perfeito nem borda mole)
		float irreg = sin(ang * 5.0 + 0.7) * 0.045 + cos(ang * 11.0 - 1.3) * 0.032 + sin(ang * 17.0 + 2.1) * 0.018;
		float n_polar = ruido2(vec2(ang * 3.6 + 4.0, r * escala_ruido - progresso * velocidade));
		float n_estria = ruido2(vec2(ang * 9.5, r * 3.4 - progresso * 3.2));
		float r_mod = r + irreg + (n_polar - 0.5) * 0.09;

		float frente = mix(0.24, 0.94, sqrt(progresso));
		float espessura = mix(0.11, 0.042, progresso);
		float anel_ext = 1.0 - smoothstep(frente - 0.012, frente + 0.025, r_mod);
		float anel_int = smoothstep(frente - espessura, frente - espessura * 0.18, r_mod);
		float faixa = anel_ext * anel_int;

		// Rasga em estrias afiadas
		float corte = smoothstep(0.20, 0.92, progresso) * 0.76;
		float mascara = smoothstep(corte, corte + 0.22, n_estria * 0.68 + n_polar * 0.32);
		float calor = (1.0 - smoothstep(0.0, 0.45, progresso)) * smoothstep(frente - espessura * 0.55, frente, r_mod);

		float a = faixa * mascara * (1.0 - smoothstep(0.45, 1.0, progresso)) * opacidade;
		if (a <= 0.01) {
			discard;
		}
		vec3 borda_esc = cor_poeira.rgb * 0.65;
		vec3 col = mix(borda_esc, cor_quente.rgb * 1.48, calor);
		ALBEDO = col * a;
		ALPHA = a * (1.0 - 0.30 * calor);
	}
}
