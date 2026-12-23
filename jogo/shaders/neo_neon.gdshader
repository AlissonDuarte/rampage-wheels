// Tubos e fachos acesos: COLOR = cor, UV2.x = forca, UV2.y = falha (0 firme; ate 1 pisca de vez em quando;
// negativo = pendurado: some em pontinhos perto da camera para nao tapar a vista).
shader_type spatial;
render_mode unshaded, shadows_disabled, cull_disabled;

void fragment() {
	if (UV2.y < -0.5 && smoothstep(6.0, 13.0, -VERTEX.z) < fract(52.9829189 * fract(dot(floor(FRAGCOORD.xy), vec2(0.06711056, 0.00583715)))) + 0.001) {
		discard;
	}
	float t = TIME * 1.7 + UV2.y * 37.0;
	float pisca = UV2.y > 0.0 ? 1.0 - 0.75 * step(0.86, fract(sin(floor(t * 5.0)) * 43758.5)) * step(0.6, sin(t * 0.6)) : 1.0;
	ALBEDO = (COLOR.rgb * 0.85 + dot(COLOR.rgb, vec3(0.05))) * UV2.x * pisca;
}
