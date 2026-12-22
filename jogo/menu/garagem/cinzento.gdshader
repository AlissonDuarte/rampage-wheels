shader_type canvas_item;
// carta trancada: quase sem cor e mais escura
void fragment() {
	float y = dot(COLOR.rgb, vec3(0.3, 0.59, 0.11));
	COLOR.rgb = mix(vec3(y), COLOR.rgb, 0.35) * 0.55;
}
