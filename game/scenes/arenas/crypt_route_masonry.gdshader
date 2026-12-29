shader_type spatial;

uniform vec3 stone : source_color = vec3(0.39, 0.35, 0.37);
uniform vec2 tile_size = vec2(1.45, 0.56);
uniform float dampness = 0.32;
varying vec3 world_position;
varying vec3 world_normal;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

float variation(vec2 cell) {
	return fract(sin(dot(cell, vec2(127.1, 311.7))) * 43758.5453);
}

float noise_wash(vec2 surface) {
	vec2 cell = floor(surface * 0.37);
	vec2 p = smoothstep(vec2(0), vec2(1), fract(surface * 0.37));
	return mix(mix(variation(cell), variation(cell + vec2(1,0)), p.x),
		mix(variation(cell + vec2(0,1)), variation(cell + vec2(1,1)), p.x), p.y);
}

void fragment() {
	vec3 axis = abs(world_normal);
	vec2 surface = axis.y > 0.5 ? world_position.xz :
		(axis.x > 0.5 ? world_position.zy : world_position.xy);
	vec2 tiled = surface / tile_size;
	tiled.x += mod(floor(tiled.y), 2.0) * 0.5;
	vec2 cell = floor(tiled);
	vec2 tile = fract(tiled);
	vec2 sides = min(tile, 1.0 - tile);
	float edge = min(sides.x, sides.y);
	float face = smoothstep(0.022, 0.052, edge);
	float grain = variation(floor(surface * 16.0));
	float color_shift = 0.83 + variation(cell) * 0.28 + (grain - 0.5) * 0.09;
	float chamfer = (1.0 - smoothstep(0.035, 0.088, edge)) * 0.12;
	float mineral = variation(cell * 1.88);
	vec2 g = fract(surface * vec2(15.3, 8.6));
	float pits = smoothstep(0.15, 0.48, length(g - 0.5)) * (grain - 0.5);
	float wash = noise_wash(surface);
	float wet = dampness * wash;
	vec3 patina = mix(stone, stone * vec3(0.61, 0.73, 0.69), wet);
	vec3 bed = patina * (mix(0.39, color_shift, face) + chamfer + pits * 0.14);
	ALBEDO = bed * mix(0.87, 1.11, mineral);
	ROUGHNESS = mix(0.91, 0.56, wet) + pits * 0.12;
}
