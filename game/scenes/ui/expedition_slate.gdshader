shader_type canvas_item;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	vec2 tiles = UV * vec2(8.5, 4.2);
	tiles.x += 0.5 * mod(floor(tiles.y), 2.0);
	vec2 local = fract(tiles);
	vec2 joint = min(local, 1.0 - local);
	float seam = smoothstep(0.018, 0.064, min(joint.x, joint.y));
	float grain = hash(floor(UV * vec2(476.0, 226.0)));
	float slab = hash(floor(tiles));
	vec3 base = mix(vec3(0.09, 0.085, 0.092), vec3(0.19, 0.18, 0.19), seam);
	base += (0.023 * (slab - 0.5) + 0.021 * (grain - 0.5)) * seam;
	float vignette = 1.0 - 0.38 * distance(UV, vec2(0.5));
	COLOR = vec4(base * vignette, 1.0);
}
