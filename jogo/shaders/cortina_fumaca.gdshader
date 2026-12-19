// Cortina de fumaça volumétrica gasosa (estilo PUBG/DayZ): 1 leitura .rg de chama_ruido.png,
// blend_premul_alpha (compatível com Forward Mobile e Forward+), sem depth_texture/luz/sombra/fog.
// Mantém teto_tela e descarte de quads invisíveis de CORTINA_FUMACA.md para proteger o 1% low no iPhone 11.
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D ruido : filter_linear_mipmap, repeat_enable;
uniform vec3 cor_clara : source_color = vec3(0.92, 0.91, 0.88); // branco-fumaca PUBG
uniform vec3 cor_media : source_color = vec3(0.68, 0.69, 0.68); // dobras internas
uniform vec3 cor_borda_sup : source_color = vec3(0.28, 0.30, 0.34); // coroa superior escura PUBG
uniform vec3 cor_ouro : source_color = vec3(0.96, 0.84, 0.48); // leve calor dourado da esfera
uniform float tom_dourado : hint_range(0.0, 1.0) = 0.18;
uniform float opacidade : hint_range(0.0, 1.0) = 0.96;
uniform float alcance_lod = 140.0;
uniform float teto_tela = 0.92;

varying flat float v_idade;
varying flat vec2 v_sorte;
varying flat float v_alfa;
varying float v_topo; // 0 = base na tela, 1 = topo na tela

void vertex() {
	float idade = clamp(INSTANCE_CUSTOM.y, 0.0, 1.0);
	v_idade = idade;
	float h = fract(sin(float(INSTANCE_ID) * 12.9898) * 43758.5453);
	v_sorte = vec2(h, fract(h * 57.31));

	// Entra macio (0..8%), fica cheia e densa (8..60%), dissolve suave nas bordas (60..100%).
	float entra = smoothstep(0.0, 0.08, idade);
	float sai = 1.0 - smoothstep(0.60, 1.0, idade);

	vec3 c = (VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0)).xyz;
	float dist = max(-c.z, 0.0);
	float f_perto = smoothstep(1.3, 4.0, dist);
	float f_longe = 1.0 - smoothstep(alcance_lod * 0.72, alcance_lod, dist);
	v_alfa = opacidade * entra * sai * f_perto * f_longe;

	float lado = length(MODEL_MATRIX[0].xyz);
	if (v_alfa <= 0.005 || dist <= 0.1) {
		lado = 0.0;
	} else {
		float max_mundo = teto_tela * 2.0 * dist / max(PROJECTION_MATRIX[1][1], 0.5);
		lado = min(lado, max_mundo);
	}

	float a = h * TAU + (h > 0.5 ? 0.28 : -0.28) * idade;
	vec2 cima = vec2(sin(a), cos(a));
	vec2 de_lado = vec2(cima.y, -cima.x);
	vec2 off = de_lado * VERTEX.x + cima * VERTEX.y;
	c.xy += off * lado;
	v_topo = clamp(off.y + 0.5, 0.0, 1.0);
	POSITION = PROJECTION_MATRIX * vec4(c, 1.0);
	VERTEX = c;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	// 1 única leitura: .r = massa volumétrica, .g = fiapos turbulentos da borda.
	vec2 uv_n = UV * 0.58 + v_sorte * 6.3 + vec2(v_idade * 0.05, -v_idade * 0.14);
	vec2 n = texture(ruido, uv_n).rg;
	float nuvem = (1.0 - r) * 1.46 + (n.r - 0.5) * 0.68 + (n.g - 0.5) * 0.30;
	float erosao = mix(0.24, 0.90, smoothstep(0.58, 1.0, v_idade));
	float forma = smoothstep(erosao - 0.20, erosao + 0.36, nuvem) * (1.0 - smoothstep(0.58, 0.88, r));
	float a = clamp(forma * v_alfa, 0.0, 1.0);

	// Coroa superior escura estilo PUBG + miolo/baixo claro com leve toque dourado.
	float luz = smoothstep(0.06, 0.85, 1.0 - v_topo * 0.78 + (1.0 - r) * 0.22 + (n.r - 0.5) * 0.22);
	vec3 clara = mix(cor_clara, cor_ouro, tom_dourado * (0.40 + 0.60 * (1.0 - v_idade)));
	vec3 corpo = mix(cor_media, clara, smoothstep(0.20, 0.85, luz));
	float peso_topo = smoothstep(0.40, 0.95, v_topo) * (0.40 + 0.60 * smoothstep(0.20, 0.82, v_idade));
	vec3 cor = mix(corpo, cor_borda_sup, peso_topo * 0.72);
	cor *= mix(0.86, 1.03, smoothstep(0.15, 0.75, 1.0 - r));

	ALBEDO = cor * COLOR.rgb * a;
	ALPHA = a;
}
