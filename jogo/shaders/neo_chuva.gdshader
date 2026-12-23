// Chuva fina num cilindro em volta da camera.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform sampler2D ruido : filter_linear_mipmap, repeat_enable;
uniform float forca = 1.0;

void fragment() {
	vec2 p = vec2(UV.x * UV2.x, UV.y * UV2.y - TIME * 2.6);
	float r = smoothstep(0.45, 1.0, texture(ruido, p).b);
	ALBEDO = vec3(0.5, 0.62, 0.85) * r * forca * smoothstep(0.0, 0.25, UV.y) * smoothstep(1.0, 0.75, UV.y) * COLOR.a;
}
