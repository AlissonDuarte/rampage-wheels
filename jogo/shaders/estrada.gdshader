shader_type spatial;
render_mode diffuse_burley, specular_disabled;

// UV.x = atravessando a pista (0..1), UV.y = metros ao longo dela

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

void fragment() {
	vec3 cor = vec3(0.17, 0.16, 0.19) * (0.92 + hash(floor(UV * vec2(40.0, 4.0))) * 0.14);
	float borda = step(0.05, UV.x) * step(UV.x, 0.085) + step(0.915, UV.x) * step(UV.x, 0.95);
	float meio = step(abs(UV.x - 0.5), 0.015) * step(fract(UV.y / 6.0), 0.55);
	cor = mix(cor, vec3(0.90, 0.86, 0.74), borda);
	cor = mix(cor, vec3(0.98, 0.72, 0.16), meio);
	// areia soprada nas beiradas
	float po = smoothstep(0.10, 0.0, min(UV.x, 1.0 - UV.x));
	ALBEDO = pow(mix(cor * 1.5, vec3(0.85, 0.58, 0.35), po * 0.85), vec3(2.2));
	ROUGHNESS = 0.95;
}
