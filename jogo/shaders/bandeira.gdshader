// Pano de bandeira: preso no mastro (UV.x = 0), ondula mais na ponta e tem barra, emblema e costura.
shader_type spatial;
render_mode cull_disabled, diffuse_burley;

uniform vec4 cor : source_color = vec4(0.2, 0.5, 0.9, 1.0);
uniform float fase = 0.0;

vec3 onda(vec2 uv) {
	float t = TIME * 5.0 + fase;
	float solto = smoothstep(0.0, 0.35, uv.x);
	float z = (sin(uv.x * 9.0 - t) * 0.22 + sin(uv.x * 17.0 + uv.y * 4.0 - t * 1.7) * 0.07) * solto;
	float y = -uv.x * uv.x * 0.28 + sin(uv.x * 7.0 - t * 0.8) * 0.06 * uv.x;
	return vec3(0.0, y, z);
}

void vertex() {
	vec3 aqui = onda(UV);
	// normal pela inclinacao da onda nos dois sentidos
	vec3 du = vec3(3.4 * 0.02, 0.0, 0.0) + onda(UV + vec2(0.02, 0.0)) - aqui;
	vec3 dv = vec3(0.0, -2.1 * 0.05, 0.0) + onda(UV + vec2(0.0, 0.05)) - aqui;
	VERTEX += aqui;
	NORMAL = normalize(cross(dv, du));
}

void fragment() {
	vec3 c = cor.rgb;
	vec2 p = (UV - vec2(0.45, 0.5)) * vec2(3.4, 2.1);
	float r = length(p);
	// estrela de cinco pontas dentro de um disco claro
	float a = atan(p.x, -p.y);
	float k = abs(mod(a + 0.628318, 1.256637) - 0.628318); // 0 na ponta
	vec2 q = r * vec2(cos(k), sin(k));
	vec2 bico = vec2(0.6, 0.0);
	vec2 vale = 0.24 * vec2(0.809017, 0.587785);
	vec2 borda = vale - bico;
	float estrela = step(0.0, borda.x * (q.y - bico.y) - borda.y * (q.x - bico.x));
	c = mix(c, vec3(0.93, 0.91, 0.85), step(r, 0.68));
	c = mix(c, cor.rgb * 0.8, estrela);
	float barra = step(0.9, UV.y) + step(UV.y, 0.1);
	c = mix(c, vec3(0.93, 0.91, 0.85), min(barra, 1.0));
	c = mix(c, cor.rgb * 0.45, step(UV.x, 0.035));
	float trama = 0.94 + 0.06 * sin(UV.x * 520.0) * sin(UV.y * 330.0);
	ALBEDO = c * trama;
	ROUGHNESS = 0.82;
	SPECULAR = 0.2;
	BACKLIGHT = c * 0.35;
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
}
