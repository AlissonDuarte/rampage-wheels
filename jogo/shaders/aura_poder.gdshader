// Aura de poder: um quad horizontal por carro (1x1 m, escalar pelo tamanho do carro).
// Sem textura, sem leitura de profundidade, sem ruido: custo minimo para celular.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, fog_disabled;

uniform vec3 cor : source_color = vec3(0.18, 0.66, 1.0);
uniform float nivel : hint_range(0.0, 1.0) = 0.0;   // 0 = guardado (discreto), 1 = ativo (forte). Animar por tween.
uniform float visivel : hint_range(0.0, 1.0) = 1.0; // fade de entrada/saida (morte, fumaca, distancia)

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);                  // 0 centro, 1 borda do quad
	float a = atan(p.y, p.x);
	// anel fino na borda + preenchimento suave por dentro (nivel alto enche mais)
	float anel = smoothstep(0.80, 0.90, r) * (1.0 - smoothstep(0.93, 1.0, r));
	float disco = (1.0 - smoothstep(0.0, 0.92, r)) * mix(0.05, 0.28, nivel);
	// pulso lento (guardado) -> rapido (ativo)
	float pulso = 0.85 + 0.15 * sin(TIME * mix(2.0, 7.0, nivel));
	// 12 tracos girando no anel ativo (le o estado sem depender so da cor)
	float tracos = smoothstep(0.1, 0.5, sin(a * 12.0 - TIME * 2.5 * nivel)) * nivel;
	float anel_f = anel * mix(0.55, 1.0, tracos) ;
	float forca = (anel_f * mix(0.7, 1.4, nivel) + disco) * pulso * visivel;
	ALBEDO = cor * forca * mix(1.0, 1.8, nivel);
	ALPHA = 1.0; // blend_add: o brilho vem do ALBEDO
}
