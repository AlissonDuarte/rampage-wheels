// Miniatura do cartao JOGAR ONLINE: cantos chanfrados como a moldura e gradiente escuro embaixo (leitura do texto).
shader_type canvas_item;

uniform vec2 tam = vec2(314.0, 152.0); // tamanho do retangulo na tela (px)
uniform float corte = 11.0; // chanfro dos cantos (px)
uniform float escuro_de = 0.5; // onde o gradiente comeca (0 = topo, 1 = base)
uniform vec4 escuro : source_color = vec4(0.03, 0.06, 0.1, 0.9);

void fragment() {
	vec4 c = texture(TEXTURE, UV);
	c.rgb = mix(vec3(dot(c.rgb, vec3(0.3, 0.59, 0.11))), c.rgb, 0.84) * vec3(0.97, 0.95, 0.92); // cor suave, na luz do fundo
	float t = smoothstep(escuro_de, 1.0, UV.y);
	c.rgb = mix(c.rgb, escuro.rgb, t * escuro.a);
	vec2 p = UV * tam;
	vec2 q = tam - p;
	float d = min(min(p.x + p.y, q.x + p.y), min(p.x + q.y, q.x + q.y)) - corte;
	c.a *= clamp(d * 0.7071 + 0.5, 0.0, 1.0); // borda do chanfro lisa (1 px)
	COLOR = c;
}
