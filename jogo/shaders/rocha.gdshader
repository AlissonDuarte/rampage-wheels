shader_type spatial;
render_mode diffuse_burley, specular_disabled;

varying vec3 pos_mundo;
varying vec3 normal_mundo;

void vertex() {
	pos_mundo = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	normal_mundo = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	float faixa = sin(pos_mundo.y * 2.6 + sin(pos_mundo.x * 0.21) + sin(pos_mundo.z * 0.17));
	vec3 cor = mix(vec3(0.74, 0.37, 0.23), vec3(0.93, 0.60, 0.36), smoothstep(-0.35, 0.35, faixa));
	// poeira clara nas faces de cima
	cor = mix(cor, vec3(0.97, 0.75, 0.49), smoothstep(0.55, 0.9, normal_mundo.y));
	ALBEDO = pow(cor, vec3(2.2));
	ROUGHNESS = 1.0;
}
