// Anel billboard de succao (modo=0: halo externo da esfera implodindo; modo=1: flash de absorcao no carro).
// Procedural puro em blend_mix (alto contraste na areia clara e no asfalto escuro), sem texturas nem depth_texture.
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, fog_disabled;

group_uniforms Cor;
uniform vec3 cor_primaria : source_color = vec3(0.55, 0.85, 1.0);
uniform vec3 cor_secundaria : source_color = vec3(0.184, 0.659, 1.0);
uniform float emissao : hint_range(0.5, 4.0) = 1.45;

group_uniforms Padrao;
uniform float velocidade : hint_range(0.0, 14.0) = 6.0;
uniform float escala_ruido : hint_range(1.0, 12.0) = 5.0;

group_uniforms Animacao;
uniform float progresso : hint_range(0.0, 1.0) = 0.0; // 0 -> 1 ao longo da etapa
uniform float opacidade : hint_range(0.0, 1.0) = 1.0;
uniform float modo : hint_range(0.0, 1.0) = 0.0;      // 0 = implosao do halo, 1 = absorcao no carro
uniform float fase : hint_range(0.0, 100.0) = 0.0;

void vertex() {
	float sx = length(MODEL_MATRIX[0].xyz);
	float sy = length(MODEL_MATRIX[1].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
		MAIN_CAM_INV_VIEW_MATRIX[0] * sx,
		MAIN_CAM_INV_VIEW_MATRIX[1] * sy,
		MAIN_CAM_INV_VIEW_MATRIX[2],
		MODEL_MATRIX[3]
	);
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float a = atan(p.y, p.x);

	float giro = fase * velocidade * mix(1.0, -1.8, modo);
	float onda = 0.5 + 0.5 * sin(a * 3.0 + giro + sin(a * 5.0 - giro * 0.7) * 0.85);
	float detalhe = 0.5 + 0.5 * sin(a * escala_ruido - giro * 1.3 + r * 6.0);
	float quebra = mix(0.32, 1.0, onda * 0.65 + detalhe * 0.35);

	// Modo 0: anel estilizado quebrado (igual ao shield_aura da esfera real) implodindo
	// Modo 1: onda de absorcao bem aberta em volta da silhueta inteira do carro
	float r_alvo = mix(0.78, mix(0.42, 0.88, progresso), modo);
	float largura = mix(0.15, mix(0.20, 0.085, progresso), modo);
	float anel = 1.0 - smoothstep(largura * 0.25, largura, abs(r - r_alvo));

	// Brilho central breve no impacto da absorcao (modo=1)
	float miolo = (1.0 - smoothstep(0.0, 0.52, r)) * modo * pow(1.0 - progresso, 2.2) * 0.70;

	// Arcos internos suaves (sem pontas de engrenagem fora do anel)
	float tracos_ang = pow(0.5 + 0.5 * sin(a * 6.0 + giro * 0.8), 3.0);
	float tracos_r = smoothstep(0.22, 0.48, r) * (1.0 - smoothstep(0.64, 0.82, r));
	float tracos = tracos_ang * tracos_r * 0.36;

	float mask = clamp((anel * quebra + miolo + tracos) * opacidade, 0.0, 1.0);
	float alpha = smoothstep(0.10, 0.32, mask) * opacidade;

	vec3 col = mix(cor_secundaria, cor_primaria, smoothstep(0.28, 0.82, mask));
	col = mix(col, vec3(1.0), smoothstep(0.78, 1.0, mask) * 0.35);

	ALBEDO = col * emissao;
	ALPHA = alpha;
}
