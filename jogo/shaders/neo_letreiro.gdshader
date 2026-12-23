// Letreiros e paineis do atlas: UV2.x = forca, UV2.y = semente do pisca (0 firme).
shader_type spatial;
render_mode unshaded, shadows_disabled;
uniform sampler2D atlas : source_color, filter_linear_mipmap_anisotropic;

void fragment() {
	float t = TIME * 1.3 + UV2.y * 53.0;
	float pisca = UV2.y > 0.0 ? 1.0 - 0.7 * step(0.88, fract(sin(floor(t * 6.0)) * 43758.5)) * step(0.7, sin(t * 0.5)) : 1.0;
	ALBEDO = texture(atlas, UV).rgb * COLOR.rgb * UV2.x * pisca;
}
