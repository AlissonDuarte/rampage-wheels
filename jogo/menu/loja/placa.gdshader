shader_type canvas_item;
// Placa da loja: miolo em degrade, luz e raios atras do item, cantos chanfrados, contorno fino e cantos de destaque.
// Medidas em px da tela logica; o retangulo tem `folga` px a mais de cada lado, para a sombra e o brilho.
uniform vec2 tam = vec2(100.0);
uniform float folga = 12.0;
uniform vec4 cortes = vec4(12.0, 0.0, 12.0, 0.0); // cima-esq, cima-dir, baixo-dir, baixo-esq
uniform vec4 cima : source_color = vec4(0.09, 0.12, 0.16, 1.0);
uniform vec4 baixo : source_color = vec4(0.07, 0.09, 0.12, 1.0);
uniform vec4 luz : source_color = vec4(0.0);
uniform vec2 luz_o = vec2(50.0);
uniform vec2 luz_r = vec2(100.0);
uniform float raios = 0.0;
uniform vec4 fio : source_color = vec4(0.3, 0.36, 0.43, 1.0);
uniform float fio_l = 1.5;
uniform vec4 canto : source_color = vec4(0.0); // cor dos cantos de destaque
uniform float canto_l = 0.0; // comprimento, a partir do chanfro
uniform vec4 quais = vec4(1.0, 0.0, 1.0, 0.0); // em quais cantos, na ordem de `cortes`
uniform float fio_dentro = 0.0; // distancia do segundo fio (0 = nenhum)
uniform float trama = 0.0; // risquinhos diagonais nos cantos
uniform float sombra = 0.5;
uniform vec4 brilho : source_color = vec4(0.0); // luz para fora da borda

void fragment() {
	vec2 p = UV * (tam + 2.0 * folga) - folga;
	vec2 q = p - tam * 0.5;
	vec2 b = tam * 0.5;
	float d = max(abs(q.x) - b.x, abs(q.y) - b.y);
	float s = b.x + b.y;
	vec4 diag = vec4(-q.x - q.y, q.x - q.y, q.x + q.y, -q.x + q.y) - s; // 0 na quina de cada canto
	vec4 dc = (diag + cortes) * 0.7071;
	dc = mix(vec4(-1e4), dc, step(0.5, cortes));
	d = max(d, max(max(dc.x, dc.y), max(dc.z, dc.w)));
	float px = max(fwidth(q.x), 0.001);
	float dentro = clamp(0.5 - d / px, 0.0, 1.0);
	// miolo
	vec4 c = mix(cima, baixo, smoothstep(0.0, 1.0, p.y / tam.y));
	vec2 lo = (p - luz_o) / luz_r;
	float l = clamp(1.0 - length(lo), 0.0, 1.0);
	c.rgb = mix(c.rgb, luz.rgb, l * l * (3.0 - 2.0 * l) * luz.a);
	if (raios > 0.0) {
		vec2 v = p - luz_o;
		float a = fract(atan(v.y, v.x) / 6.28318 * 15.0 + 0.2);
		float leque = smoothstep(0.0, 0.06, a) * (1.0 - smoothstep(0.44, 0.5, a));
		float longe = 1.0 - smoothstep(0.15, 1.15, length(v) / max(luz_r.x, luz_r.y));
		c.rgb += luz.rgb * leque * longe * raios;
	}
	if (trama > 0.0) {
		float perto = max(max(diag.x, diag.z), 0.75 * max(diag.y, diag.w) - 20.0);
		float r = abs(fract((p.x + p.y) / 5.0) - 0.5) * 2.0;
		c.rgb += vec3(0.75, 0.85, 1.0) * trama * smoothstep(0.55, 0.9, r) * smoothstep(-150.0, -10.0, perto);
	}
	// contornos
	if (fio_dentro > 0.0) {
		float f = clamp(1.0 - abs(d + fio_dentro) / max(px, 1.0), 0.0, 1.0);
		c.rgb = mix(c.rgb, fio.rgb, f * 0.55);
	}
	float faixa = clamp(0.5 + (d + fio_l) / px, 0.0, 1.0);
	c.rgb = mix(c.rgb, fio.rgb, faixa * fio.a);
	if (canto_l > 0.0) {
		vec4 perto = step(-(cortes + canto_l), diag) * quais;
		float k = max(max(perto.x, perto.y), max(perto.z, perto.w));
		c.rgb = mix(c.rgb, canto.rgb, k * canto.a * clamp(0.5 + (d + fio_l + 2.0) / px, 0.0, 1.0));
	}
	// fora da placa: sombra curta ou brilho
	float fora = clamp(1.0 - max(d, 0.0) / folga, 0.0, 1.0);
	fora *= fora;
	vec4 halo = mix(vec4(0.0, 0.0, 0.0, sombra * fora), vec4(brilho.rgb, brilho.a * fora), step(0.001, brilho.a));
	COLOR = vec4(mix(halo.rgb, c.rgb, dentro), mix(halo.a, c.a, dentro)) * vec4(COLOR.rgb, COLOR.a);
}
