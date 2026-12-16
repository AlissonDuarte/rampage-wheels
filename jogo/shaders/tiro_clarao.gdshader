// Clarao da boca e chama do foguete: dois planos cruzados ao longo do cano + um de frente.
// colunas: 0 boca | 1 direcao * comprimento | 2 velocidade do carro | 3 nascimento, vida, largura
// COLOR: borda e opacidade | CUSTOM: celula de lado (a de frente e a seguinte), rotacao, pixels minimos, aumento do plano de frente
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;

#include "res://shaders/tiro_comum.gdshaderinc"

uniform sampler2D atlas : filter_linear_mipmap, repeat_disable;
uniform vec3 nucleo = vec3(1.0);
uniform float forca_cor = 1.0;

varying flat vec4 v_cor;

void vertex() {
	vec3 tempo = MODEL_MATRIX[3].xyz;
	float idade = agora - tempo.x;
	float t = idade / max(tempo.y, 0.001);
	v_cor = vec4(0.0);
	if (idade < 0.0 || t >= 1.0) {
		VERTEX = vec3(0.0);
	} else {
		vec3 boca = MODEL_MATRIX[0].xyz + MODEL_MATRIX[2].xyz * idade;
		float comp = length(MODEL_MATRIX[1].xyz);
		vec3 dir = MODEL_MATRIX[1].xyz / max(comp, 0.0001);
		vec3 ate = CAMERA_POSITION_WORLD - boca;
		float dist = length(ate);
		float esc = max(1.0, INSTANCE_CUSTOM.z * metros_por_pixel(dist, PROJECTION_MATRIX[1][1], VIEWPORT_SIZE.y) / max(tempo.z, 0.0001));
		esc *= 1.0 - 0.4 * t * t;
		float larg = tempo.z * esc;
		vec3 ref = abs(dir.y) > 0.95 ? vec3(1.0, 0.0, 0.0) : vec3(0.0, 1.0, 0.0);
		vec3 x = normalize(cross(dir, ref));
		vec3 y = cross(x, dir);
		float s = sin(INSTANCE_CUSTOM.y);
		float c = cos(INSTANCE_CUSTOM.y);
		vec3 a = x * c + y * s;
		vec3 b = y * c - x * s;
		float cel = floor(INSTANCE_CUSTOM.x + 0.5);
		vec3 p;
		float op = COLOR.a;
		if (UV2.x < 1.5) {
			vec3 plano = UV2.x < 0.5 ? a : b;
			// o plano de perfil para a camera apaga, senao aparece como uma linha
			vec3 n = cross(dir, plano);
			op *= smoothstep(0.08, 0.35, abs(dot(n, ate / max(dist, 0.001))));
			p = boca + dir * (VERTEX.x + 0.5) * comp * esc + plano * VERTEX.y * larg;
		} else {
			cel += 1.0;
			vec3 dx = vec3(INV_VIEW_MATRIX[0].xyz);
			vec3 dy = vec3(INV_VIEW_MATRIX[1].xyz);
			p = boca + dir * comp * 0.16 * esc + ((dx * c + dy * s) * VERTEX.x + (dy * c - dx * s) * VERTEX.y) * larg * INSTANCE_CUSTOM.w;
		}
		VERTEX = (VIEW_MATRIX * vec4(p, 1.0)).xyz;
		v_cor = vec4(COLOR.rgb * forca_cor, op * (1.0 - t * t) * perto_da_camera(dist));
		UV = (vec2(mod(cel, 4.0), floor(cel / 4.0)) + UV) * vec2(0.25, 0.2);
	}
}

void fragment() {
	vec4 f = texture(atlas, UV);
	float a = f.a * v_cor.a;
	ALBEDO = mix(v_cor.rgb * mix(0.6, 1.15, f.g), nucleo, f.r) * a;
	ALPHA = a * (1.0 - 0.6 * f.r);
}
