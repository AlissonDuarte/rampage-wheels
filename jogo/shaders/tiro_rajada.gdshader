// Po, fragmentos, brilhos e labaredas: placas que voam sozinhas depois de escritas.
// colunas: 0 posicao | 1 velocidade | 2 nascimento, vida, gravidade | 3 largura, crescimento, arrasto
// COLOR: cor e opacidade | CUSTOM: celula, rotacao, altura/largura, modo + 2 * pixels minimos
// modo 0 = gira solto; modo 1 = de pe no sentido da velocidade
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;

#include "res://shaders/tiro_comum.gdshaderinc"

uniform sampler2D atlas : filter_linear_mipmap, repeat_disable;
uniform vec3 nucleo = vec3(1.0);
uniform float forca_cor = 1.0;

varying flat vec4 v_cor;
varying flat float v_quente;

void vertex() {
	vec3 tempo = MODEL_MATRIX[2].xyz;
	vec3 forma = MODEL_MATRIX[3].xyz;
	float idade = agora - tempo.x;
	float t = idade / max(tempo.y, 0.001);
	v_cor = vec4(0.0);
	v_quente = 0.0;
	if (idade < 0.0 || t >= 1.0) {
		VERTEX = vec3(0.0);
	} else {
		vec3 vel = MODEL_MATRIX[1].xyz;
		float k = max(forma.z, 0.01);
		float solta = exp(-k * idade);
		vec3 p = MODEL_MATRIX[0].xyz + vel * (1.0 - solta) / k;
		p.y -= 0.5 * tempo.z * idade * idade;
		vec3 v = (VIEW_MATRIX * vec4(p, 1.0)).xyz;
		float dist = length(v);
		float modo = mod(INSTANCE_CUSTOM.w + 0.5, 2.0) - 0.5;
		float px = floor(INSTANCE_CUSTOM.w * 0.5 + 0.01);
		float larg = forma.x * mix(1.0, forma.y, 1.0 - (1.0 - t) * (1.0 - t));
		float esc = max(1.0, px * metros_por_pixel(dist, PROJECTION_MATRIX[1][1], VIEWPORT_SIZE.y) / max(larg, 0.0001));
		float alto = larg * INSTANCE_CUSTOM.z;
		vec2 cima;
		if (modo > 0.5) {
			vec3 agora_vel = vel * solta - vec3(0.0, tempo.z * idade, 0.0);
			vec3 eixo = mat3(VIEW_MATRIX) * normalize(agora_vel + vec3(0.0, 0.0001, 0.0));
			float tela = length(eixo.xy);
			cima = tela > 0.05 ? eixo.xy / tela : vec2(0.0, 1.0);
			// visto de frente, o risco encurta em vez de virar uma lanca falsa
			alto = mix(larg, alto, clamp(tela * 1.3, 0.0, 1.0));
		} else {
			float a = INSTANCE_CUSTOM.y + idade * 9.0 * sign(INSTANCE_CUSTOM.y - 3.14);
			cima = vec2(sin(a), cos(a));
		}
		vec2 lado = vec2(cima.y, -cima.x);
		v.xy += (lado * VERTEX.x * larg + cima * VERTEX.y * alto) * esc;
		VERTEX = v;
		v_cor = vec4(COLOR.rgb * forca_cor, COLOR.a * (1.0 - smoothstep(0.5, 1.0, t)) * (px < 0.5 ? smoothstep(1.5, 6.0, dist) : perto_da_camera(dist))); // fumaca: some antes, para nao cobrir a tela
		v_quente = 1.0 - 0.55 * t;
		float c = floor(INSTANCE_CUSTOM.x + 0.5);
		UV = (vec2(mod(c, 4.0), floor(c / 4.0)) + UV) * vec2(0.25, 0.2);
	}
}

void fragment() {
	vec4 f = texture(atlas, UV);
	float miolo = f.r * v_quente;
	float a = f.a * v_cor.a;
	vec3 cor = mix(v_cor.rgb * mix(0.5, 1.2, f.g), nucleo, miolo);
	ALBEDO = cor * a;
	ALPHA = a * (1.0 - 0.6 * miolo);
}
