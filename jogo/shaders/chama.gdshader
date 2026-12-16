// Labareda do lanca-chamas: placa virada para a camera, rasgada por ruido conforme envelhece.
// calor 1 = fogo (marfim, laranja, vermelho e fuligem); 0 = fumaca e poeira na cor da particula.
// Alfa pre-multiplicado: o miolo soma luz e a borda fria cobre o fundo, entao aparece na areia clara.
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D ruido : filter_linear_mipmap, repeat_enable;
uniform float calor = 1.0;
uniform float opaca = 1.0;
uniform float estica = 1.0; // > 1 alonga no sentido do voo (precisa de align_y na particula)
uniform float longe = 0.0; // 1 = some rente a camera

varying flat float idade;
varying flat vec2 sorte;
varying flat float perto;

void vertex() {
	float lado = length(MODEL_MATRIX[0].xyz);
	vec3 c = (VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0)).xyz;
	idade = clamp(INSTANCE_CUSTOM.y, 0.0, 1.0);
	float h = fract(sin(float(INSTANCE_ID) * 12.9898) * 43758.5453);
	sorte = vec2(h, fract(h * 57.31));
	perto = smoothstep(0.8, 3.0, length(c));
	vec2 cima;
	float alto = lado;
	if (estica > 1.0) {
		vec3 eixo = mat3(VIEW_MATRIX) * normalize(MODEL_MATRIX[1].xyz);
		float tela = length(eixo.xy);
		cima = tela > 0.05 ? eixo.xy / tela : vec2(0.0, 1.0);
		alto = lado * mix(1.0, estica, clamp(tela * 1.3, 0.0, 1.0));
	} else {
		float a = h * TAU + idade * (h > 0.5 ? 1.3 : -1.3);
		cima = vec2(sin(a), cos(a));
	}
	vec2 de_lado = vec2(cima.y, -cima.x);
	c.xy += de_lado * VERTEX.x * lado + cima * VERTEX.y * alto;
	POSITION = PROJECTION_MATRIX * vec4(c, 1.0);
	VERTEX = c;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	vec2 q = UV * 0.55 + sorte * 7.0;
	float n = texture(ruido, q + vec2(0.0, idade * 0.35)).r;
	float fino = texture(ruido, q * 1.7 - vec2(0.0, idade * 0.5)).g;
	float forca = (1.0 - r) * 1.5 + (n - 0.5) * 0.9 + (fino - 0.5) * 0.35;
	float corte = mix(0.10, 0.95, idade * idade);
	float a = smoothstep(corte, corte + 0.22, forca) * (1.0 - smoothstep(0.80, 1.0, r));
	a *= opaca * COLOR.a * mix(1.0, perto, longe) * (1.0 - smoothstep(0.75, 1.0, idade));
	// temperatura: quente no meio e no comeco da vida
	float q0 = clamp((forca - corte) * 0.9 + 0.75 - idade * 1.35, 0.0, 1.0);
	vec3 fogo = mix(vec3(0.16, 0.035, 0.015), vec3(0.95, 0.12, 0.01), smoothstep(0.0, 0.28, q0));
	fogo = mix(fogo, vec3(1.7, 0.50, 0.05), smoothstep(0.24, 0.60, q0));
	fogo = mix(fogo, vec3(2.3, 1.65, 0.75), smoothstep(0.68, 1.0, q0));
	vec3 po = COLOR.rgb * mix(0.72, 1.12, n);
	ALBEDO = mix(po, fogo, calor) * a;
	ALPHA = a * mix(1.0, mix(0.85, 0.35, q0), calor);
}
