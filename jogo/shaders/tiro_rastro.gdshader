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
varying flat float v_skin;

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
	v_skin = 0.0;
	if (idade < 0.0 || f.x <= 0.0 || cauda >= ponta) {
		VERTEX = vec3(0.0);
	} else {
		bool eh_skin = f.y < 0.0;
		v_skin = eh_skin ? 1.0 : 0.0;
		vec3 dir = MODEL_MATRIX[1].xyz / max(vel, 0.001);
		vec3 p = MODEL_MATRIX[0].xyz + dir * mix(cauda, ponta, UV.y);
		// depois de COLOR.a metros o traco cai (mesma conta do projetil)
		float caindo = max(mix(cauda, ponta, UV.y) - COLOR.a, 0.0) / max(vel, 0.001);
		p.y -= 0.5 * INSTANCE_CUSTOM.a * caindo * caindo;
		vec3 ate = CAMERA_POSITION_WORLD - p;
		float dist = length(ate);
		// pixels minimos negativos marcam rastro de skin: no PC garante espessura para borda + miolo sem sumir na areia
		float px_min = eh_skin ? (f.y < -3.0 ? abs(f.y) : max(abs(f.y) * 2.4, 3.6)) : f.y;
		float larg = max(f.x, px_min * metros_por_pixel(dist, PROJECTION_MATRIX[1][1], VIEWPORT_SIZE.y));
		vec3 lado = normalize(cross(dir, ate) + vec3(0.0, 0.0001, 0.0));
		float vx = eh_skin ? VERTEX.x * mix(1.55, 1.0, smoothstep(0.0, 0.65, UV.y)) : VERTEX.x;
		p += lado * vx * larg;
		VERTEX = (VIEW_MATRIX * vec4(p, 1.0)).xyz;
		v_cor = COLOR.rgb * (eh_skin ? 1.42 : forca_cor);
		v_filete = eh_skin ? INSTANCE_CUSTOM.rgb : INSTANCE_CUSTOM.rgb * forca_cor;
		// rastro de skin usa filamento lilas controlado (nao estoura no glow noturno nem lava na areia clara)
		v_nucleo = eh_skin ? mix(COLOR.rgb, vec3(0.96, 0.84, 1.0), 0.42) * (f.y < -3.0 ? 1.62 : 1.54) : nucleo;
		v_alfa = perto_da_camera(dist) * (f.z > 0.0 ? clamp((d.y - ponta) / f.z, 0.0, 1.0) : 1.0);
	}
}

void fragment() {
	float u = abs(UV.x - 0.5) * 2.0;
	if (v_skin > 0.5) {
		// contorno escuro em alpha blend ancora contra areia quente; filamento central fino guia a trajetoria
		float corpo = 1.0 - smoothstep(0.48, 0.80, u);
		float miolo = (1.0 - smoothstep(0.10, 0.38, u)) * smoothstep(0.22, 0.84, UV.y);
		float cauda = smoothstep(0.0, 0.22, UV.y);
		float ponta = 1.0 - smoothstep(0.93, 1.0, UV.y);
		float borda = 1.0 - smoothstep(0.88, 1.0, u);
		vec3 cor = mix(mix(v_filete, v_cor, corpo), v_nucleo, miolo);
		float a = v_alfa * mix(0.36, 0.98, cauda) * ponta * borda;
		ALBEDO = cor * a;
		ALPHA = a * (1.0 - 0.14 * miolo);
	} else {
		float dentro = 1.0 - smoothstep(0.55, 0.8, u);
		float miolo = (1.0 - smoothstep(0.15, 0.45, u)) * smoothstep(0.45, 0.9, UV.y);
		vec3 cor = mix(mix(v_filete, v_cor, dentro), v_nucleo, miolo);
		float a = v_alfa * mix(0.35, 1.0, smoothstep(0.0, 0.5, UV.y));
		ALBEDO = cor * a;
		ALPHA = a * (1.0 - 0.6 * miolo);
	}
}
