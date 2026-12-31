shader_type spatial;

uniform vec4 pigment : source_color = vec4(0.20, 0.18, 0.15, 1.0);
uniform float metalness = 0.0;
uniform float base_roughness = 0.85;
varying vec3 surface_position;

void vertex() {
	surface_position = VERTEX;
}

float scramble(vec3 p) {
	return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453);
}

float variation(vec3 p) {
	vec3 cell = floor(p);
	vec3 f = smoothstep(vec3(0.0), vec3(1.0), fract(p));
	float front = mix(mix(scramble(cell), scramble(cell + vec3(1,0,0)), f.x),
		mix(scramble(cell + vec3(0,1,0)), scramble(cell + vec3(1,1,0)), f.x), f.y);
	float back = mix(mix(scramble(cell + vec3(0,0,1)), scramble(cell + vec3(1,0,1)), f.x),
		mix(scramble(cell + vec3(0,1,1)), scramble(cell + vec3(1,1,1)), f.x), f.y);
	return mix(front, back, f.z);
}

void fragment() {
	vec3 p = surface_position;
	float blotch = variation(p * 18.0);
	float grain = scramble(floor(p * 215.0));
	float score = variation(p * vec3(160.0, 27.0, 180.0));
	float wear = smoothstep(0.57, 0.83, score) * (0.32 + grain * 0.68) * metalness;
	float weave = sin(p.y * 530.0) * sin(p.x * 540.0 + p.z * 545.0) * (1.0 - metalness);
	ALBEDO = pigment.rgb * (0.64 + blotch * 0.48 + grain * 0.18 + weave * 0.055);
	ALBEDO = mix(ALBEDO, ALBEDO + vec3(0.11, 0.082, 0.052), wear);
	METALLIC = max(metalness - (1.0 - blotch) * 0.18, 0.0);
	ROUGHNESS = clamp(base_roughness + (blotch - 0.53) * 0.22 - wear * 0.33, 0.31, 0.98);
}
