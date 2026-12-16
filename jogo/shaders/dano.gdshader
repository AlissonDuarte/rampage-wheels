// Dano na tela: arcos curvos apontando para quem atirou e, no dano pesado ou continuo,
// uma borda de espinhos de fogo. Tudo calculado por pixel: sem textura e sem aresta.
shader_type canvas_item;
render_mode unshaded;

uniform vec2 tamanho = vec2(1280.0, 720.0);
uniform vec4 arcos[3]; // angulo (0 = frente, horario), opacidade, espessura, meia abertura
uniform vec4 cores[3]; // rgb, pulso
uniform float borda = 0.0; // 0..1
uniform float rumo = 0.0; // lado de onde vem o dano pesado
uniform vec3 cor_borda : source_color = vec3(0.85, 0.08, 0.02);
uniform float relogio = 0.0;

const float ESPINHOS = 60.0; // maior = espinhos mais finos

// ruido de gradiente: sem os quadrados do ruido simples
vec2 sorte(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.xx + q.yz) * q.zy) * 2.0 - 1.0;
}

float ruido(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	float a = dot(sorte(i), f);
	float b = dot(sorte(i + vec2(1.0, 0.0)), f - vec2(1.0, 0.0));
	float c = dot(sorte(i + vec2(0.0, 1.0)), f - vec2(0.0, 1.0));
	float d = dot(sorte(i + vec2(1.0, 1.0)), f - vec2(1.0, 1.0));
	return clamp(0.5 + 0.75 * mix(mix(a, b, u.x), mix(c, d, u.x), u.y), 0.0, 1.0);
}

float nuvem(vec2 p) {
	float soma = 0.0;
	float peso = 0.5;
	for (int k = 0; k < 4; k++) {
		soma += peso * ruido(p);
		p = mat2(vec2(1.6, 1.2), vec2(-1.2, 1.6)) * p;
		peso *= 0.5;
	}
	return soma;
}

// "sobre": poe a camada de cima na de baixo
vec4 sobre(vec4 cima, vec4 baixo) {
	float a = cima.a + baixo.a * (1.0 - cima.a);
	if (a <= 0.0) {
		return vec4(0.0);
	}
	return vec4((cima.rgb * cima.a + baixo.rgb * baixo.a * (1.0 - cima.a)) / a, a);
}

void fragment() {
	vec2 p = (UV - 0.5) * tamanho / tamanho.y;
	float ang = atan(p.x, -p.y);
	float dist = length(p);
	vec2 volta = vec2(cos(ang), sin(ang)); // ruido sem emenda em volta da tela
	vec4 cor = vec4(0.0);

	if (borda > 0.001) {
		vec2 q = abs(UV - 0.5) * 2.0;
		float r = pow(pow(q.x, 3.0) + pow(q.y, 3.0), 1.0 / 3.0); // cantos redondos
		// espinhos de fogo: o ruido e lido longe, em volta do centro, e vira riscos que apontam para dentro.
		// O vaivem anima sem mudar o desenho com o tempo de partida.
		float vaivem = abs(mod(relogio * 1.4, 16.0) - 8.0);
		vec2 m = p * 3.2 - volta * (ESPINHOS + vaivem);
		vec2 torce = vec2(nuvem(m + vec2(0.0, relogio * 0.45)), nuvem(m + vec2(5.2, 1.3 - relogio * 0.4))) - 0.5;
		float lingua = nuvem(m + torce * 2.2);
		float fino = nuvem(m * 2.3 - torce * 1.8 + vec2(9.0, relogio * 0.7));
		float lado = 0.6 + 0.4 * max(cos(ang - rumo), 0.0);
		float inicio = 1.13 - 0.46 * borda * lado - (lingua - 0.5) * 1.0;
		float fogo = smoothstep(inicio - 0.02, inicio + 0.34, r);
		float brasa = smoothstep(inicio + 0.02, inicio + 0.34, r) * smoothstep(0.42, 0.72, fino);
		vec3 c = mix(cor_borda * 0.5, cor_borda * 1.1, smoothstep(0.35, 0.7, lingua));
		c = mix(c, vec3(1.0, 0.56, 0.14), brasa);
		cor = vec4(c, fogo * min(borda * 1.6, 1.0) * mix(0.7, 1.0, lado) * 0.95);
	}

	for (int i = 0; i < 3; i++) {
		float forca = arcos[i].y;
		if (forca <= 0.001) {
			continue;
		}
		float d = mod(ang - arcos[i].x + PI, TAU) - PI;
		float t = d / arcos[i].w;
		if (abs(t) > 1.35) {
			continue;
		}
		float ponta = pow(max(1.0 - t * t, 0.0), 1.15); // lua crescente: afina nas pontas
		float treme = (nuvem(vec2(d * 9.0, relogio * 2.2 + float(i) * 7.0)) - 0.5);
		float pulso = cores[i].a;
		float raio = 0.285 + pulso * 0.018 + treme * 0.008;
		float grossura = arcos[i].z * (1.0 + pulso * 0.45) * ponta;
		float farpa = exp(-pow((d + 0.02 * sin(relogio * 3.0)) / 0.055, 2.0)) * arcos[i].z * (1.1 + treme);
		float dentro = raio - grossura * 0.35;
		float fora = raio + grossura * 0.65 + farpa + max(treme, 0.0) * grossura * 0.9;
		float sd = max(dentro - dist, dist - fora); // negativo dentro da forma
		float macio = fwidth(dist) * 1.5 + 0.0015;
		float corpo = (1.0 - smoothstep(-macio, macio, sd)) * smoothstep(0.0, 0.16, ponta);
		float halo = exp(-max(sd, 0.0) / (0.016 + pulso * 0.012)) * pow(max(1.0 - t * t / 1.8, 0.0), 2.0);
		float miolo = exp(-pow((dist - raio) / max(grossura * 0.32, 0.001), 2.0)) * ponta;
		float fio = nuvem(vec2(d * 26.0, dist * 120.0 - relogio * 1.5));
		vec3 c = cores[i].rgb * (0.75 + 0.5 * fio);
		c = mix(c, vec3(1.0, 0.97, 0.9), miolo * (0.45 + pulso * 0.4));
		float a = clamp(corpo * (0.82 + 0.25 * fio) + halo * 0.42, 0.0, 1.0) * forca;
		cor = sobre(vec4(c, a), cor);
	}
	COLOR = cor;
}
