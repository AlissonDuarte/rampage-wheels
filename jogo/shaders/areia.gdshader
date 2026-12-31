shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

#include "comum.gdshaderinc"

uniform sampler2D areia : source_color, AMOSTRA;
uniform sampler2D grama : source_color, AMOSTRA;
uniform sampler2D neve : source_color, AMOSTRA;
uniform sampler2D rocha : source_color, AMOSTRA;

varying vec3 pos_mundo;
varying vec3 normal_mundo;

void vertex() {
	pos_mundo = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	normal_mundo = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec2 p = pos_mundo.xz;
	float macro = ruido(p * 0.025);

	// Areia pintada calma e de baixo contraste (1 tap + variacao macro barata)
	vec3 cor_areia = texture(areia, p / 14.0).rgb;
	vec3 cor = cor_areia * mix(vec3(0.92, 0.88, 0.84), vec3(1.06, 1.03, 0.98), macro);

	// Oasis: grama tropical quente com height-based blending (0 tap extra)
	if (COLOR.b > 0.01) {
		vec3 cor_grama = texture(grama, p / 10.0).rgb * mix(vec3(0.92, 0.96, 0.86), vec3(1.06, 1.04, 0.92), macro);
		float h_areia = dot(cor_areia, vec3(0.299, 0.587, 0.114));
		float w_grama = smoothstep(0.08, 0.28, COLOR.b + (h_areia - 0.45) * 0.45 * COLOR.b + (macro - 0.5) * 0.18);
		cor = mix(cor, cor_grama, w_grama);
	}

	// Ferro-velho / terra queimada: height-based blending nitido (areia invade frestas, sem borrao linear)
	if (COLOR.g > 0.01) {
		float luma = dot(cor_areia, vec3(0.299, 0.587, 0.114));
		vec3 queimado = mix(vec3(0.25, 0.22, 0.22), vec3(0.35, 0.17, 0.11), smoothstep(0.25, 0.75, macro));
		queimado *= clamp(luma * 2.4, 0.78, 1.28);
		float borda_h = COLOR.g - (luma - 0.42) * 0.58;
		float w_queimado = smoothstep(0.22, 0.38, borda_h + (macro - 0.5) * 0.16);
		cor = mix(cor, queimado, w_queimado);
	}

	// Encostas e taludes: arenito esculpido em 1 eixo dominante (sem triplanar caro nem sin())
	float inclinacao = smoothstep(0.88, 0.70, normal_mundo.y);
	if (inclinacao > 0.01) {
		vec2 uv_rocha = abs(normal_mundo.x) > abs(normal_mundo.z)
			? vec2(pos_mundo.z, -pos_mundo.y) / 10.0
			: vec2(pos_mundo.x, -pos_mundo.y) / 10.0;
		vec3 cor_rocha = texture(rocha, uv_rocha).rgb;
		float grad_v = clamp((pos_mundo.y + 1.0) / 14.0, 0.0, 1.0);
		cor_rocha *= mix(vec3(0.86, 0.80, 0.76), vec3(1.06, 1.02, 0.96), grad_v);
		cor = mix(cor, cor_rocha, inclinacao);
	}

	// Neve estilizada com sombras azuladas suaves e brilho sutil de gelo dependente do angulo (barato)
	float w_neve = COLOR.r * (1.0 - inclinacao * 0.7);
	if (w_neve > 0.01) {
		vec3 cor_neve = texture(neve, p / 12.0).rgb * mix(vec3(0.82, 0.89, 1.03), vec3(1.03, 1.02, 1.0), macro);
		float fresnel_gelo = pow(1.0 - max(dot(NORMAL, VIEW), 0.0), 3.0);
		float faisca = step(0.972, hash(floor(p * 5.0))) * (0.10 + 0.18 * fresnel_gelo);
		cor_neve += vec3(0.85, 0.94, 1.0) * faisca;
		cor = mix(cor, cor_neve, w_neve);
	}

	// Areia molhada na beira da agua
	float molhado = smoothstep(-0.12, -0.52, pos_mundo.y);
	cor *= mix(1.0, 0.56, molhado);

	ALBEDO = cor;
	float rug = mix(0.92, 0.86, inclinacao);
	rug = mix(rug, 0.78, w_neve);
	ROUGHNESS = mix(rug, 0.30, molhado);
	SPECULAR = mix(0.18, 0.32, molhado);
}
