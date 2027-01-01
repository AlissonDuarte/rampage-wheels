shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

#include "comum.gdshaderinc"

uniform sampler2D rocha_t : source_color, AMOSTRA;
uniform sampler2D rocha_n : AMOSTRA;
uniform float neve_tudo = 0.0;

varying vec3 pos_mundo;
varying vec3 normal_mundo;

void vertex() {
	pos_mundo = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	normal_mundo = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	// UV das malhas existentes; o canal R guarda a oclusão assada da rocha.
	vec2 uv = UV * 2.0;
	vec3 pedra = texture(rocha_t, uv).rgb;
	float topo = smoothstep(0.57, 0.97, normal_mundo.y);
	vec3 cor = pedra * vec3(1.22, 0.99, 0.83);
	cor = mix(cor, cor * vec3(1.19, 1.11, 1.02) + vec3(0.027, 0.019, 0.010), topo);
	cor *= mix(0.68, 1.18, COLOR.r);

	float frio = max(neve_tudo, 1.0 - smoothstep(82.0, 118.0, distance(pos_mundo.xz, vec2(215.0, 0.0))));
	float capa_neve = 0.0;
	if (frio > 0.01) {
		float borda = (ruido(pos_mundo.xz * 0.55) - 0.5) * 0.24;
		capa_neve = frio * smoothstep(0.29, 0.66, normal_mundo.y + borda);
		cor = mix(cor, vec3(0.70, 0.78, 0.86), capa_neve);
	}

	NORMAL_MAP = texture(rocha_n, uv).rgb;
	NORMAL_MAP_DEPTH = mix(0.66, 0.20, capa_neve);
	ALBEDO = cor;
	ROUGHNESS = mix(0.92, 0.77, capa_neve);
	SPECULAR = 0.18;
}
