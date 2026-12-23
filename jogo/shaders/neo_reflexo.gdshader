// Risco de luz no chao molhado: do pe do letreiro na direcao de quem olha. VERTEX = pe, UV = (-1..1, 0..1),
// UV2 = (meia largura, comprimento), NORMAL = para onde o letreiro aponta.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform sampler2D ruido : filter_linear_mipmap, repeat_enable;
uniform float alcance = 120.0;
varying vec3 w;
varying float forca;

void vertex() {
	vec3 pe = VERTEX;
	vec2 d = CAMERA_POSITION_WORLD.xz - pe.xz;
	float longe = length(d);
	d /= max(longe, 0.01);
	float comp = min(UV2.y, longe * 0.8);
	w = pe + vec3(-d.y, 0.0, d.x) * UV.x * UV2.x + vec3(d.x, 0.0, d.y) * UV.y * comp;
	VERTEX = w;
	forca = smoothstep(alcance, alcance * 0.4, longe) * smoothstep(3.0, 10.0, longe) * mix(1.0, smoothstep(-0.15, 0.3, dot(normalize(NORMAL.xz + vec2(0.0001)), d)), step(0.1, length(NORMAL.xz)));
}

void fragment() {
	float ondas = texture(ruido, w.xz * vec2(0.23)).g;
	float poca = smoothstep(0.35, 0.65, texture(ruido, w.xz * 0.0125).r * 0.62 + texture(ruido, w.xz * 0.071).r * 0.38);
	float b = 1.0 - UV.x * UV.x;
	float a = b * b * smoothstep(0.0, 0.08, UV.y) * (1.0 - UV.y) * (0.35 + ondas * 0.9);
	ALBEDO = COLOR.rgb * a * forca * mix(0.3, 1.0, poca) * COLOR.a;
}
