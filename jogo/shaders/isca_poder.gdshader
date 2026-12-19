// Isca: bolha (esfera, fresnel) e coluna de luz (cilindro aberto). Aditivo, sem textura/profundidade.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, fog_disabled;

uniform vec3 cor : source_color = vec3(0.706, 0.361, 1.0); // #B45CFF
uniform bool coluna = false;                // false = bolha, true = coluna de luz
uniform float forca : hint_range(0.0, 2.0) = 1.0; // pop/fade: animar por script
uniform float pisca : hint_range(0.0, 1.0) = 0.0; // 0 normal, 1 = ultimos 0,8 s (cintila forte)

void fragment() {
	float f;
	if (coluna) {
		f = (1.0 - UV.y) * 0.55;                       // mais forte na base, some no topo
		f *= 0.8 + 0.2 * sin(TIME * 6.0 + UV.y * 10.0);
	} else {
		float fr = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 2.0);
		f = 0.22 + fr * 1.3;                            // miolo claro + borda brilhante
		f *= 0.85 + 0.15 * sin(TIME * 8.0);
	}
	f *= mix(1.0, 0.55 + 0.45 * sin(TIME * 40.0), pisca);
	ALBEDO = cor * f * forca * 1.6;
	ALPHA = 1.0;
}
