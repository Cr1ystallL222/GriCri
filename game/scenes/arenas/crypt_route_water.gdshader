shader_type spatial;
render_mode cull_disabled;

varying vec2 world_xz;

void vertex() {
	world_xz = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	vec2 p = world_xz;
	float a = sin(p.x * 6.0 + p.y * 1.7 + TIME * 1.1 + sin(p.y * 3.1));
	float b = sin(p.y * 8.3 - p.x * 1.9 - TIME * 0.8);
	float ribbon = pow(max(a * b, 0.0), 5.0);
	ALBEDO = mix(vec3(0.025, 0.081, 0.090), vec3(0.105, 0.24, 0.25), ribbon);
	NORMAL_MAP = vec3(0.5 + a * 0.06, 0.5 + b * 0.06, 1.0);
	METALLIC = 0.25;
	ROUGHNESS = 0.26 + 0.09 * a;
}
