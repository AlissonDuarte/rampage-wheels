// Traco da bala. Voa sozinho da boca ate 'fim'; ao bater, o jogo so reescreve 'fim'.
// colunas: 0 origem | 1 velocidade | 2 nascimento, fim (m), comprimento | 3 largura, pixels minimos, trecho final em que apaga (m)
// COLOR: cor | CUSTOM: filete
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;

#include "res://shaders/tiro_comum.gdshaderinc"

uniform vec3 nucleo = vec3(1.0);
uniform float forca_cor = 1.0;

varying flat vec3 v_cor;
varying flat vec3 v_filete;
varying float v_alfa;
varying flat vec3 v_nucleo;

void vertex() {
	vec3 d = MODEL_MATRIX[2].xyz;
	vec3 f = MODEL_MATRIX[3].xyz;
	float vel = length(MODEL_MATRIX[1].xyz);
	float idade = agora - d.x;
	// nasce com meio traco para fora da boca: o primeiro quadro ja mostra alguma coisa
	float ponta = idade * vel + d.z * 0.5;
	float cauda = max(ponta - d.z, 0.0);
	ponta = min(ponta, d.y);
	v_alfa = 0.0;
	if (idade < 0.0 || f.x <= 0.0 || cauda >= ponta) {
		VERTEX = vec3(0.0);
	} else {
		vec3 dir = MODEL_MATRIX[1].xyz / max(vel, 0.001);
		vec3 p = MODEL_MATRIX[0].xyz + dir * mix(cauda, ponta, UV.y);
		// depois de COLOR.a metros o traco cai (mesma conta do projetil)
		float caindo = max(mix(cauda, ponta, UV.y) - COLOR.a, 0.0) / max(vel, 0.001);
		p.y -= 0.5 * INSTANCE_CUSTOM.a * caindo * caindo;
		vec3 ate = CAMERA_POSITION_WORLD - p;
		float dist = length(ate);
		float larg = max(f.x, abs(f.y) * metros_por_pixel(dist, PROJECTION_MATRIX[1][1], VIEWPORT_SIZE.y));
		vec3 lado = normalize(cross(dir, ate) + vec3(0.0, 0.0001, 0.0));
		p += lado * VERTEX.x * larg;
		VERTEX = (VIEW_MATRIX * vec4(p, 1.0)).xyz;
		v_cor = COLOR.rgb * forca_cor;
		v_filete = INSTANCE_CUSTOM.rgb * forca_cor;
		// pixels minimos negativos marcam rastro de skin: miolo claro da propria cor, nao marfim
		// alem de -3 px (skin no celular) o miolo fica mais saturado, para nao sumir na areia clara
		v_nucleo = f.y < 0.0 ? mix(COLOR.rgb, vec3(1.0), f.y < -3.0 ? 0.25 : 0.5) * (f.y < -3.0 ? 2.0 : 1.6) : nucleo;
		v_alfa = perto_da_camera(dist) * (f.z > 0.0 ? clamp((d.y - ponta) / f.z, 0.0, 1.0) : 1.0);
	}
}

void fragment() {
	float u = abs(UV.x - 0.5) * 2.0;
	float dentro = 1.0 - smoothstep(0.55, 0.8, u);
	float miolo = (1.0 - smoothstep(0.15, 0.45, u)) * smoothstep(0.45, 0.9, UV.y);
	vec3 cor = mix(mix(v_filete, v_cor, dentro), v_nucleo, miolo);
	float a = v_alfa * mix(0.35, 1.0, smoothstep(0.0, 0.5, UV.y));
	ALBEDO = cor * a;
	ALPHA = a * (1.0 - 0.6 * miolo);
}
