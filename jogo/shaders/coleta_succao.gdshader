// Esfera de poder sendo sugada para o carro: mesma identidade visual da esfera da arena
// (3 tons bem contrastados + faixas escuras em espiral + Fresnel nitido), com deformacao
// de funil elastico no vertex shader e erosao direcional da cauda para a ponta.
// Procedural puro: sem texturas externas e sem depth_texture.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque, fog_disabled;

group_uniforms Cor;
uniform vec3 cor_primaria : source_color = vec3(0.45, 0.78, 1.0);
uniform vec3 cor_secundaria : source_color = vec3(0.184, 0.659, 1.0);
uniform vec3 cor_terciaria : source_color = vec3(0.04, 0.18, 0.38);
uniform float emissao : hint_range(0.5, 4.0) = 1.20;

group_uniforms Padrao;
uniform float velocidade : hint_range(0.0, 10.0) = 2.8;
uniform float escala_ruido : hint_range(0.5, 8.0) = 3.1;
uniform float potencia_fresnel : hint_range(0.5, 6.0) = 2.6;

group_uniforms Succao;
uniform float estica : hint_range(0.0, 1.0) = 0.0;        // 0 = esfera redonda, 1 = funil esticado
uniform float alcance_ponta : hint_range(0.0, 5.0) = 0.0; // alcance do bico frontal (-Z) em raios locais
uniform float cauda_extra : hint_range(0.0, 2.5) = 0.0;   // alongamento da cauda (+Z)
uniform float pulso : hint_range(0.0, 1.0) = 0.0;         // inchaco inicial de engate magnetico
uniform float torcao : hint_range(0.0, 6.0) = 2.8;        // giro espiral ao longo do eixo de succao
uniform float erodir : hint_range(0.0, 1.0) = 0.0;        // erosao da cauda (+Z) para a ponta (-Z)
uniform float fase : hint_range(0.0, 100.0) = 0.0;        // tempo local do slot (limpo no reuso)

varying vec3 v_pos_orig;
varying float v_z_orig;

// Ruido harmonico 3D de 2 oitavas: zero leitura de textura, sem costura de UV, barato em GPU mobile.
float ruido_espiral(vec3 p) {
	float a = dot(sin(p), cos(p.yzx));
	vec3 q = p * 2.07 + vec3(a * 0.72, -a * 0.55, a * 0.60);
	float b = dot(sin(q), cos(q.zxy));
	return clamp((a * 0.56 + b * 0.44) * 0.42 + 0.5, 0.0, 1.0);
}

void vertex() {
	vec3 v = VERTEX; // unidade: raio ~ 1.0; -Z aponta para o carro, +Z e a cauda
	v_pos_orig = v;
	v_z_orig = v.z;

	float frente = clamp(-v.z, 0.0, 1.0);
	float tras = clamp(v.z, 0.0, 1.0);
	float eixo_t = clamp((-v.z + 1.0) * 0.5, 0.0, 1.0); // 0 cauda -> 1 ponta

	// Ondulacao organica da esfera (continuidade com shield_surface.gdshader)
	float onda = sin(v.x * 5.0 + v.y * 4.0 + fase * 6.5) * cos(v.z * 5.0 - fase * 5.5);
	v += NORMAL * onda * (0.065 + 0.045 * pulso);

	// Antecipacao curta: leve inchaco elastico ao engatar a succao
	v *= 1.0 + pulso * 0.13;

	// Afunilamento gota/funil: bojo traseiro preserva leitura da esfera, pescoco frontal afina ate o carro
	float perfil_frente = mix(0.92, 0.13, pow(frente, 1.05));
	float perfil_tras = mix(0.92, 0.56, pow(tras, 1.50));
	float perfil_radial = v.z < 0.0 ? perfil_frente : perfil_tras;
	float rad = mix(1.0, perfil_radial, estica);
	v.xy *= rad;

	// Esticamento axial: frente alcanca a entrada do carro (-Z) e cauda arrasta (+Z)
	v.z += -pow(frente, 1.15) * alcance_ponta * estica + pow(tras, 1.35) * cauda_extra * estica;

	// Vortice espiral ao redor do eixo de succao (-Z)
	float ang = (eixo_t * torcao * estica) + (estica * sin(eixo_t * 6.28318 - fase * 15.0) * 0.20);
	float ca = cos(ang);
	float sa = sin(ang);
	v.xy = vec2(v.x * ca - v.y * sa, v.x * sa + v.y * ca);

	// Chicote organico na cauda (mantem a ponta firme no alvo)
	float solto = estica * (1.0 - frente * 0.85);
	v.x += sin(fase * 16.0 + v.z * 2.4) * 0.09 * solto;
	v.y += cos(fase * 13.5 + v.z * 2.1) * 0.07 * solto;

	VERTEX = v;

	vec3 n = NORMAL;
	n.xy /= max(rad, 0.25);
	n.xy = vec2(n.x * ca - n.y * sa, n.x * sa + n.y * ca);
	NORMAL = normalize(n);
}

void fragment() {
	float eixo_t = clamp((-v_z_orig + 1.0) * 0.5, 0.0, 1.0); // 0 cauda -> 1 ponta
	float fluxo = fase * velocidade * (1.0 + estica * 2.3);

	vec3 p = v_pos_orig * escala_ruido;
	float tw = p.z * (1.35 + estica * 1.55) + fluxo * 0.9;
	float ct = cos(tw);
	float st = sin(tw);
	p.xy = vec2(p.x * ct - p.y * st, p.x * st + p.y * ct);
	p.z += fluxo * 1.45;

	float n = ruido_espiral(p);
	// Faixas escuras bem marcadas (igual a esfera original na areia clara e em tons de cinza!)
	float faixas = sin(p.z * 2.8 + n * 5.2 + v_pos_orig.y * 3.5);
	float banda = mix(0.16, 1.0, smoothstep(-0.32, 0.48, faixas) * 0.65 + smoothstep(0.28, 0.88, n) * 0.35);

	// Contorno Fresnel nitido (silhueta legivel sem Bloom)
	float ndv = clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0);
	float fresnel = pow(1.0 - ndv, potencia_fresnel);

	// Concentracao luminosa na ponta que mergulha no carro
	float calor_ponta = pow(eixo_t, 1.7) * estica * 0.55;
	float val = banda * 0.85 + fresnel * 0.95 + calor_ponta;

	// Mapeamento em 3 tons bem separados: sulcos escuros (terciaria), corpo vivo (secundaria), crista (primaria)
	float s_val = smoothstep(0.18, 0.46, val);
	float p_val = smoothstep(0.62, 1.15, val);
	vec3 col = mix(cor_terciaria, cor_secundaria, s_val);
	col = mix(col, cor_primaria, p_val);

	// Acento branco-quente restrito a ponta extrema e borda maxima
	float pico = smoothstep(1.22, 1.72, val);
	col = mix(col, vec3(1.0), pico * (0.18 + 0.34 * estica));

	ALBEDO = col * emissao;

	// Erosao direcional: dissolve primeiro a traseira (+Z) ate sumir 100% em erodir=1.0
	float mascara = (n * 0.65 + eixo_t * 0.65) - erodir * 1.45 + 0.55;
	ALPHA = clamp(mascara, 0.0, 1.0);
	ALPHA_SCISSOR_THRESHOLD = 0.5;
}
