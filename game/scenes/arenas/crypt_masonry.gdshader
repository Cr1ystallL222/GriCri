shader_type spatial;

uniform vec3 stone : source_color = vec3(0.39, 0.35, 0.37);
uniform vec2 tile_size = vec2(1.45, 0.56);
varying vec3 world_position;
varying vec3 world_normal;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

float variation(vec2 cell) {
	return fract(sin(dot(cell, vec2(127.1, 311.7))) * 43758.5453);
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
	ALBEDO = stone * (mix(0.44, color_shift, face) + chamfer);
	ROUGHNESS = 0.92;
}
