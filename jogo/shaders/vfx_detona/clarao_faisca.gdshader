shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled;

// Clarao facetado e faiscas/brasas esticadas (contorno escuro ancora na areia clara sem lavar para branco)
uniform vec4 cor_nucleo : source_color = vec4(1.0, 0.95, 0.74, 1.0);
uniform vec4 cor_quente : source_color = vec4(1.0, 0.45, 0.04, 1.0);
uniform vec4 cor_borda : source_color = vec4(0.26, 0.05, 0.01, 1.0);
uniform float emissao_hdr : hint_range(0.5, 4.0) = 1.75;
uniform float velocidade : hint_range(0.1, 6.0) = 2.0;
uniform float escala_ruido : hint_range(1.0, 12.0) = 5.0;
uniform float potencia_fresnel : hint_range(0.5, 6.0) = 1.8;
uniform int modo_estrela = 0; // 0 = faisca/lasca esticada (MultiMesh), 1 = clarao estrelado de impacto

varying flat vec4 v_cor;
varying flat vec4 v_dados;

void vertex() {
	v_cor = COLOR;
	v_dados = INSTANCE_CUSTOM;
}

void fragment() {
	if (modo_estrela == 1) {
		vec2 p = UV * 2.0 - 1.0;
		float r = length(p);
		float ang = atan(p.y, p.x);
		float pontas = abs(cos(ang * 3.0 + 0.4)) * 0.58 + abs(sin(ang * 2.0 - 0.8)) * 0.36;
		float raio_eff = mix(0.24, 0.95, pontas);
		float mascara = 1.0 - smoothstep(raio_eff * 0.52, raio_eff, r);
		float miolo = 1.0 - smoothstep(0.04, 0.28, r);
		float a = mascara * v_cor.a;
		if (a <= 0.01) {
			discard;
		}
		vec3 col = mix(mix(cor_borda.rgb, cor_quente.rgb * 1.28, smoothstep(0.15, 0.65, mascara)), cor_nucleo.rgb * emissao_hdr, miolo);
		ALBEDO = col * a;
		ALPHA = a * (1.0 - 0.38 * miolo);
	} else {
		vec2 p = UV * 2.0 - 1.0;
		float d = abs(p.x) * 1.2 + abs(p.y) * 0.85;
		float forma = 1.0 - smoothstep(0.76, 0.98, d);
		float vida = clamp(v_dados.x, 0.0, 1.0);
		float escura = v_dados.y; // > 0.5 = fagulha carvao de contraste
		float a = forma * (1.0 - smoothstep(0.68, 1.0, vida)) * v_cor.a;
		if (a <= 0.01) {
			discard;
		}
		float miolo = 1.0 - smoothstep(0.04, 0.32, d);
		float corpo = 1.0 - smoothstep(0.45, 0.82, d);
		vec3 col_quente = mix(mix(cor_borda.rgb, v_cor.rgb * 1.32, corpo), cor_nucleo.rgb * emissao_hdr, miolo * (1.0 - vida * 0.65));
		vec3 col_escura = vec3(0.07, 0.05, 0.05);
		vec3 col = mix(col_quente, col_escura, escura);
		ALBEDO = col * a;
		// Cobertura alta de alpha blend evita lavagem na areia clara
		ALPHA = a * mix(1.0 - 0.18 * miolo, 1.0, escura);
	}
}
