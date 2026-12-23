// Holograma gigante: so soma luz, com varredura e degrade. COLOR = cor de cima, cor_baixo = cor de baixo.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform sampler2D imagem : source_color, filter_linear_mipmap;
uniform vec3 cor_baixo : source_color = vec3(1.0, 0.15, 0.6);
uniform float alcance = 260.0;
varying float longe;

void vertex() {
	longe = length((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
}

void fragment() {
	vec2 uv = UV;
	float faixa = floor(uv.y * 40.0 + UV2.y * 40.0);
	uv.x += (fract(sin(faixa + floor(TIME * 7.0)) * 43758.5) - 0.5) * 0.012 * step(0.93, fract(sin(floor(TIME * 3.0) + faixa * 0.1) * 91.7));
	vec3 c = texture(imagem, uv).rgb * mix(COLOR.rgb, cor_baixo, UV2.y);
	float linhas = 0.72 + 0.28 * sin(UV2.y * 190.0 - TIME * 5.0) * (1.0 - smoothstep(0.5, 2.0, fwidth(UV2.y * 190.0)));
	ALBEDO = c * linhas * (0.9 + 0.1 * sin(TIME * 2.3)) * UV2.x * (1.0 - smoothstep(alcance * 0.45, alcance, longe) * 0.85);
}
