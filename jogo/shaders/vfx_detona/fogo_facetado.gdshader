shader_type spatial;
render_mode unshaded, depth_draw_opaque, cull_back, shadows_disabled;

// Bola de fogo low-poly Stylized AAA: 3 zonas termicas ricas + cavidades escuras + erosao organica
uniform vec4 cor_nucleo : source_color = vec4(1.0, 0.94, 0.64, 1.0);
uniform vec4 cor_fogo : source_color = vec4(1.0, 0.38, 0.03, 1.0);
uniform vec4 cor_borda : source_color = vec4(0.62, 0.06, 0.01, 1.0);
uniform vec4 cor_carvao : source_color = vec4(0.09, 0.05, 0.05, 1.0);
uniform float emissao_hdr : hint_range(0.5, 4.0) = 1.65;
uniform float velocidade : hint_range(0.1, 8.0) = 2.6;
uniform float escala_ruido : hint_range(0.5, 8.0) = 2.9;
uniform float potencia_fresnel : hint_range(0.5, 6.0) = 2.0;
uniform float forca_deformacao : hint_range(0.0, 0.6) = 0.28;
uniform float forca_erosao : hint_range(0.0, 1.5) = 1.0;
uniform float tempo_global = 0.0;
uniform vec3 dir_sol = vec3(0.55, 0.72, 0.42);

// INSTANCE_CUSTOM: x = vida_01 (0..1), y = semente, z = calor (0..1), w = intensidade_extra
varying vec3 v_pos_local;
varying vec3 v_pos_mundo;
varying flat vec4 v_dados;

float hash3(vec3 p) {
	p = fract(p * 0.3183099 + vec3(0.11, 0.17, 0.23));
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float ruido3(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float n000 = hash3(i);
	float n100 = hash3(i + vec3(1.0, 0.0, 0.0));
	float n010 = hash3(i + vec3(0.0, 1.0, 0.0));
	float n110 = hash3(i + vec3(1.0, 1.0, 0.0));
	float n001 = hash3(i + vec3(0.0, 0.0, 1.0));
	float n101 = hash3(i + vec3(1.0, 0.0, 1.0));
	float n011 = hash3(i + vec3(0.0, 1.0, 1.0));
	float n111 = hash3(i + vec3(1.0, 1.0, 1.0));
	return mix(
		mix(mix(n000, n100, f.x), mix(n010, n110, f.x), f.y),
		mix(mix(n001, n101, f.x), mix(n011, n111, f.x), f.y),
		f.z
	);
}

float fbm3(vec3 p) {
	float v = 0.0;
	float a = 0.56;
	v += a * ruido3(p);
	p = p * 2.05 + vec3(3.1, 1.7, 2.3);
	a *= 0.5;
	v += a * ruido3(p);
	p = p * 2.1 + vec3(1.4, 2.9, 0.8);
	a *= 0.5;
	v += a * ruido3(p);
	return v;
}

void vertex() {
	v_dados = INSTANCE_CUSTOM;
	float vida = clamp(INSTANCE_CUSTOM.x, 0.0, 1.0);
	float sem = INSTANCE_CUSTOM.y;
	vec3 p_ruido = VERTEX * escala_ruido * 0.85 + vec3(sem * 3.7, -tempo_global * velocidade * 0.85, sem * 2.1);
	float d1 = ruido3(p_ruido);
	float d2 = ruido3(p_ruido * 2.15 - vec3(0.0, tempo_global * velocidade * 1.45, 0.0));
	float bolha = (d1 * 0.62 + d2 * 0.38) * 2.0 - 1.0;
	float amp = forca_deformacao * mix(1.18, 0.78, vida);
	VERTEX += NORMAL * (bolha * amp);
	v_pos_local = VERTEX;
	v_pos_mundo = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float vida = clamp(v_dados.x, 0.0, 1.0);
	float sem = v_dados.y;
	float calor_inst = clamp(v_dados.z, 0.0, 1.0);
	float extra = max(v_dados.w, 0.5);

	// Normal facetada low-poly em espaco de mundo
	vec3 n_mundo = normalize(cross(dFdy(v_pos_mundo), dFdx(v_pos_mundo)));
	vec3 view_dir = normalize(CAMERA_POSITION_WORLD - v_pos_mundo);
	float ndv = clamp(abs(dot(n_mundo, view_dir)), 0.0, 1.0);
	float fresnel = pow(1.0 - ndv, potencia_fresnel);

	// Ruido procedural 3D em duas escalas (cristas e fendas quentes)
	vec3 q = v_pos_local * escala_ruido + vec3(sem * 5.3, -tempo_global * velocidade, sem * 2.7);
	float n_macro = fbm3(q);
	float n_det = ruido3(q * 2.4 + vec3(0.0, -tempo_global * velocidade * 1.6, 0.0));
	float mascara = n_macro * 0.68 + n_det * 0.32;

	// Erosao organica no terco final da vida (sem deixar casca oca)
	float corte = smoothstep(0.50, 0.98, vida) * 0.88 * forca_erosao;
	if (mascara < corte) {
		discard;
	}
	float borda_erosao = 1.0 - smoothstep(corte, corte + 0.14, mascara);

	// Iluminacao facetada em degraus estilizados (separa cada lobulo em tons de cinza!)
	float luz_sol = dot(n_mundo, normalize(dir_sol)) * 0.5 + 0.5;
	float banda_sol = floor(luz_sol * 3.0 + 0.25) / 3.0;

	// Mapa termico calibrado: centro quente nas fendas (ndv alto + mascara alta),
	// laranja/vermelho no corpo principal e crosta escura nas bordas Fresnel e no resfriamento
	float base_calor = calor_inst * mix(0.88, 0.12, smoothstep(0.05, 0.95, vida));
	float fenda_quente = smoothstep(0.46, 0.82, mascara) * 0.44 + ndv * 0.20;
	float resfria_borda = fresnel * 0.46;
	float temp = clamp(base_calor * 0.72 + fenda_quente + banda_sol * 0.14 - resfria_borda, 0.0, 1.0);

	// Zonas bem separadas: carvao -> vermelho escuro -> laranja vivo -> amarelo-marfim so nas fendas
	vec3 col = mix(cor_carvao.rgb, cor_borda.rgb, smoothstep(0.14, 0.36, temp));
	col = mix(col, cor_fogo.rgb, smoothstep(0.36, 0.64, temp));
	col = mix(col, cor_nucleo.rgb, smoothstep(0.76, 0.95, temp));

	// Lingua quente na borda de erosao
	float lingua = borda_erosao * smoothstep(0.95, 0.45, vida);
	col = mix(col, cor_fogo.rgb * 1.15, lingua * 0.55);

	// Contorno escuro Fresnel estilizado para recortar a bola de fogo contra a areia clara e em tons de cinza
	col = mix(col, cor_carvao.rgb * 0.7, fresnel * mix(0.38, 0.75, vida));

	// Emissao HDR moderada: so o miolo de fenda > 0.78 ultrapassa 1.2 (nao vira bola branca no ACES!)
	float ganho = mix(0.72, emissao_hdr * extra, smoothstep(0.42, 0.96, temp));
	ALBEDO = col * ganho;
}
