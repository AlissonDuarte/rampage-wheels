// Vegetação opaca instanciada, com fibra de casca nas malhas próximas.
shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform sampler2D fibra : source_color, filter_linear_mipmap, repeat_enable;
uniform bool visual_natural = false;
uniform float detalhe = 0.0;
uniform float vento = 0.20;
uniform float altura_vento = 5.5;

varying vec3 pos_local;

void vertex() {
	pos_local = VERTEX;
	if (vento > 0.001) {
		vec3 m = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		float f = TIME * 1.55 + m.x * 0.19 + m.z * 0.15;
		float peso = smoothstep(0.65, altura_vento, VERTEX.y);
		vec2 sopro = vec2(sin(f) + sin(f * 2.1) * 0.30, cos(f * 0.85) * 0.45) * vento * peso * peso;
		VERTEX += inverse(mat3(MODEL_MATRIX)) * vec3(sopro.x, -abs(sopro.x) * 0.12, sopro.y);
	}
}

void fragment() {
	if (!visual_natural) {
		ALBEDO = COLOR.rgb * mix(0.76, 1.02, smoothstep(-0.1, 1.3, pos_local.y));
		ROUGHNESS = 0.84;
		SPECULAR = 0.16;
		BACKLIGHT = ALBEDO * 0.30;
	} else {
		float ao_base = mix(0.72, 1.02, smoothstep(-0.1, 1.3, pos_local.y));
		float luz = dot(COLOR.rgb, vec3(0.25, 0.64, 0.11));
		vec3 cor = mix(vec3(luz), COLOR.rgb, 0.67);
		float folha = smoothstep(0.0, 0.12, COLOR.g - COLOR.r);
		if (detalhe > 0.0) {
			vec2 uv = vec2((pos_local.x + pos_local.z * 0.8) * 1.7, pos_local.y * 0.72);
			float trama = texture(fibra, uv).r - 0.72;
			cor *= 1.0 + trama * detalhe * mix(0.63, 0.26, folha);
		}
		ALBEDO = cor * mix(vec3(0.93, 0.88, 0.82), vec3(0.81, 0.87, 0.76), folha) * ao_base;
		ROUGHNESS = mix(0.96, 0.80, folha);
		SPECULAR = mix(0.10, 0.19, folha);
		BACKLIGHT = ALBEDO * (folha * 0.19);
	}
}
