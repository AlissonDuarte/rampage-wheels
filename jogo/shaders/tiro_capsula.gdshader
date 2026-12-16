// Capsulas: queda, dois quiques e parada calculados aqui, sem corpo fisico.
// colunas: 0 posicao | 1 velocidade | 2 nascimento, vida, altura do chao | 3 comprimento, diametro, giro (rad)
// COLOR: corpo | CUSTOM: base metalica (onde UV2.x da malha e 1)
shader_type spatial;
render_mode cull_back, skip_vertex_transform, specular_schlick_ggx;

#include "res://shaders/tiro_comum.gdshaderinc"

uniform float gravidade = 22.0;
uniform float volta = 0.38;

varying flat vec3 v_corpo;
varying flat vec3 v_base;
varying float v_parte;

void vertex() {
	vec3 d = MODEL_MATRIX[2].xyz;
	vec3 f = MODEL_MATRIX[3].xyz;
	float idade = agora - d.x;
	v_corpo = COLOR.rgb;
	v_base = INSTANCE_CUSTOM.rgb;
	v_parte = UV2.x;
	if (idade < 0.0 || idade >= d.y) {
		VERTEX = vec3(0.0);
	} else {
		vec3 p = MODEL_MATRIX[0].xyz;
		vec3 v = MODEL_MATRIX[1].xyz;
		float piso = d.z + f.y * 0.5;
		float resta = idade;
		float giro = 0.0;
		for (int i = 0; i < 3; i++) {
			float h = max(p.y - piso, 0.0);
			float cai = (v.y + sqrt(v.y * v.y + 2.0 * gravidade * h)) / gravidade;
			if (i == 2) { // parou de quicar: so escorrega um pouco
				p.xz += v.xz * 0.12 * (1.0 - exp(-resta / 0.12));
				p.y = piso;
				break;
			}
			if (resta < cai) {
				p += v * resta;
				p.y -= 0.5 * gravidade * resta * resta;
				// uma volta por voo, encostando deitada; sem chao (QUIQUE desligado), duas voltas no ar
				giro = d.z < -900.0 ? 12.5664 * idade / d.y : 6.2832 * resta / cai;
				break;
			}
			p.xz += v.xz * cai;
			p.y = piso;
			v.y = (gravidade * cai - v.y) * volta;
			v.xz *= 0.45;
			resta -= cai;
		}
		// pelo menos 2 pixels de grossura e sumico nos ultimos 100 ms
		float dist = length(CAMERA_POSITION_WORLD - p);
		float esc = max(1.0, 2.0 * metros_por_pixel(dist, PROJECTION_MATRIX[1][1], VIEWPORT_SIZE.y) / f.y);
		esc *= clamp((d.y - idade) / 0.1, 0.0, 1.0);
		vec3 eixo = vec3(cos(f.z), 0.0, sin(f.z)); // comprimento deitado
		vec3 alto = vec3(0.0, 1.0, 0.0);
		vec3 longo = eixo * cos(giro) + alto * sin(giro);
		vec3 outro = alto * cos(giro) - eixo * sin(giro);
		vec3 lado = cross(longo, outro);
		vec3 l = VERTEX * vec3(f.y, f.x, f.y) * esc;
		VERTEX = (VIEW_MATRIX * vec4(p + outro * l.x + longo * l.y + lado * l.z, 1.0)).xyz;
		NORMAL = normalize(mat3(VIEW_MATRIX) * (outro * NORMAL.x + longo * NORMAL.y + lado * NORMAL.z));
	}
}

void fragment() {
	ALBEDO = mix(v_corpo, v_base, step(0.5, v_parte));
	ROUGHNESS = 0.35;
	SPECULAR = 0.7;
	EMISSION = ALBEDO * 0.12; // nao some na sombra do carro
}
