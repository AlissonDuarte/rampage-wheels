// Vapor saindo das grelhas: um cartao virado para a camera com ruido subindo. VERTEX = pe, UV = (-1..1, 0..1),
// UV2 = (meia largura, altura).
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform sampler2D ruido : filter_linear_mipmap, repeat_enable;
varying float forca;
varying float semente;

void vertex() {
	vec2 d = normalize(CAMERA_POSITION_WORLD.xz - VERTEX.xz + vec2(0.001));
	float longe = distance(CAMERA_POSITION_WORLD, VERTEX);
	semente = VERTEX.x * 0.37 + VERTEX.z * 0.13;
	forca = smoothstep(95.0, 50.0, longe) * smoothstep(3.0, 9.0, longe);
	VERTEX += vec3(-d.y, 0.0, d.x) * UV.x * UV2.x * (0.45 + UV.y * 0.75) + vec3(UV.y * UV.y * 1.6, UV.y * UV2.y, 0.0);
}

void fragment() {
	vec2 p = vec2(UV.x * 0.22 + semente, UV.y * 0.32 - TIME * 0.11);
	float n = texture(ruido, p).r * 0.6 + texture(ruido, p * 2.3 + 0.4 - vec2(0.0, TIME * 0.05)).r * 0.4;
	float a = smoothstep(0.32, 0.85, n + 0.15 - UV.y * 0.25) * (1.0 - UV.x * UV.x) * smoothstep(0.0, 0.1, UV.y) * (1.0 - UV.y);
	ALBEDO = COLOR.rgb;
	ALPHA = a * forca * COLOR.a;
}
