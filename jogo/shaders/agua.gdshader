shader_type spatial;
render_mode blend_mix, cull_back;

varying vec3 pos_mundo;

void vertex() {
	pos_mundo = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = pos_mundo.xz;
	float a = sin(p.x * 1.1 + sin(p.y * 0.6) * 2.0 + TIME * 1.4) + sin(p.y * 0.8 + sin(p.x * 0.9) * 1.6 - TIME * 1.1) + sin((p.x - p.y * 0.4) * 0.5 + TIME * 0.8);
	vec3 n = normalize(vec3(cos(p.x * 1.3 + TIME * 1.4) * 0.12, 1.0, cos(p.y * 1.7 - TIME * 1.1) * 0.12));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	ALBEDO = pow(mix(vec3(0.08, 0.56, 0.64), vec3(0.42, 0.84, 0.82), smoothstep(0.4, 2.6, a)), vec3(2.2));
	ALPHA = 0.82;
	ROUGHNESS = 0.12;
	SPECULAR = 0.6;
}
