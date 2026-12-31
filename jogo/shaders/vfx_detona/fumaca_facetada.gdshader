shader_type spatial;
render_mode unshaded, depth_draw_opaque, cull_back, shadows_disabled;

// Fumaca volumetrica low-poly Stylized AAA: tufos solidos facetados com luz de sol,
// rebatimento quente da explosao por baixo e dissipacao limpa por encolhimento + micro-erosao final
uniform vec4 cor_topo : source_color = vec4(0.54, 0.50, 0.47, 1.0);
uniform vec4 cor_sombra : source_color = vec4(0.14, 0.13, 0.17, 1.0);
uniform vec4 cor_brasa : source_color = vec4(1.0, 0.36, 0.04, 1.0);
uniform float velocidade : hint_range(0.1, 5.0) = 1.2;
uniform float escala_ruido : hint_range(0.5, 6.0) = 2.6;
uniform float potencia_fresnel : hint_range(0.5, 6.0) = 2.4;
uniform float forca_deformacao : hint_range(0.0, 0.5) = 0.24;
uniform float tempo_global = 0.0;
uniform vec3 dir_sol = vec3(0.55, 0.72, 0.42);
uniform float brilho_ambiente = 1.0;

// INSTANCE_CUSTOM: x = vida_01 (0..1), y = semente, z = rebatimento_fogo (0..1), w = escuridao_fuligem (0..1)
varying vec3 v_pos_local;
varying vec3 v_pos_mundo;
varying flat vec4 v_dados;

float hash3(vec3 p) {
	p = fract(p * 0.3183099 + vec3(0.13, 0.19, 0.29));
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

void vertex() {
	v_dados = INSTANCE_CUSTOM;
	float vida = clamp(INSTANCE_CUSTOM.x, 0.0, 1.0);
	float sem = INSTANCE_CUSTOM.y;
	vec3 p = VERTEX * escala_ruido * 0.65 + vec3(sem * 4.1, -tempo_global * velocidade * 0.55, sem * 1.9);
	float d = ruido3(p) * 2.0 - 1.0;
	VERTEX += NORMAL * (d * forca_deformacao * mix(0.85, 1.35, vida));
	v_pos_local = VERTEX;
	v_pos_mundo = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float vida = clamp(v_dados.x, 0.0, 1.0);
	float sem = v_dados.y;
	float brasa = clamp(v_dados.z, 0.0, 1.0);
	float fuligem = clamp(v_dados.w, 0.0, 1.0);

	vec3 n_mundo = normalize(cross(dFdy(v_pos_mundo), dFdx(v_pos_mundo)));
	vec3 view_dir = normalize(CAMERA_POSITION_WORLD - v_pos_mundo);
	float ndv = clamp(abs(dot(n_mundo, view_dir)), 0.0, 1.0);
	float fresnel = pow(1.0 - ndv, potencia_fresnel);

	// Micro-erosao apenas nos ultimos 16% (enquanto o tufo ja esta encolhendo, sem jamais mostrar casca oca)
	vec3 q = v_pos_local * escala_ruido * 1.45 + vec3(sem * 3.1, -tempo_global * velocidade * 0.8, sem * 4.3);
	float n = ruido3(q) * 0.65 + ruido3(q * 2.2) * 0.35;
	float corte = smoothstep(0.84, 1.0, vida) * 0.92;
	if (n < corte) {
		discard;
	}

	// Iluminacao estilizada em 3 bandas suaves (leitura volumetrica AAA em tons de cinza)
	float ndl = dot(n_mundo, normalize(dir_sol)) * 0.5 + 0.5;
	float degrau = mix(ndl, floor(ndl * 3.0 + 0.35) / 3.0, 0.62);
	float topo_ao = clamp(v_pos_local.y * 0.5 + 0.55, 0.0, 1.0);

	vec3 escuro = mix(cor_sombra.rgb, cor_sombra.rgb * 0.55, fuligem);
	vec3 claro = mix(cor_topo.rgb, cor_topo.rgb * 0.68, fuligem);
	vec3 col = mix(escuro, claro, clamp(degrau * 0.76 + topo_ao * 0.24, 0.0, 1.0)) * brilho_ambiente;

	// Rebatimento de brasa na base/fendas das nuvens durante a fase quente
	float base_quente = clamp(-n_mundo.y * 0.72 + 0.32, 0.0, 1.0);
	col += cor_brasa.rgb * brasa * base_quente * (0.45 + 0.55 * n) * 1.35;

	// Rim light sutil para separar os tufos uns dos outros
	col = mix(col, claro * 1.24 * brilho_ambiente, fresnel * 0.28);
	ALBEDO = col;
}
