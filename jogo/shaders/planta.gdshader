// Vegetacao opaca estilizada (GLBs do Blender com Normal Transfer e COLOR_0 linear).
shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform float vento = 0.20;
uniform float altura_vento = 5.5;

varying float alt_local;

void vertex() {
	alt_local = VERTEX.y;
	if (vento > 0.001) {
		vec3 m = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		float f = TIME * 1.55 + m.x * 0.19 + m.z * 0.15;
		float peso = smoothstep(0.65, altura_vento, VERTEX.y);
		vec2 sopro = vec2(sin(f) + sin(f * 2.1) * 0.30, cos(f * 0.85) * 0.45) * vento * peso * peso;
		VERTEX += inverse(mat3(MODEL_MATRIX)) * vec3(sopro.x, -abs(sopro.x) * 0.12, sopro.y);
	}
}

void fragment() {
	// COLOR_0 exportado do glTF ja esta em espaco linear (sem pow 2.2 duplo)
	float ao_base = mix(0.76, 1.02, smoothstep(-0.1, 1.3, alt_local));
	ALBEDO = COLOR.rgb * ao_base;
	ROUGHNESS = 0.84;
	SPECULAR = 0.16;
	BACKLIGHT = ALBEDO * 0.30;
}
