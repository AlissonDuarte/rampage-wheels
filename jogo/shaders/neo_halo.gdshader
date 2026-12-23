// Halo de luz sempre de frente para a camera. VERTEX = centro, UV = -1..1, UV2.x = raio.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform float alcance = 150.0;
varying float forca;

void vertex() {
	vec4 v = VIEW_MATRIX * MODEL_MATRIX * vec4(VERTEX, 1.0);
	float longe = -v.z;
	forca = smoothstep(alcance, alcance * 0.4, longe) * smoothstep(1.0, 6.0, longe);
	v.xy += UV * UV2.x;
	v.z += min(UV2.x * 0.5, longe * 0.3);
	POSITION = PROJECTION_MATRIX * v;
}

void fragment() {
	float d = max(1.0 - length(UV), 0.0);
	ALBEDO = COLOR.rgb * d * d * d * forca * COLOR.a;
}
