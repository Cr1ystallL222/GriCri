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
	float scuff = smoothstep(0.62, 0.87, score);
	float hammered = variation(p * 85.0);
	float wear = scuff * (0.35 + grain * 0.36) * metalness;
	float warp = sin(p.y * 364.0 + 1.65 * hammered);
	float weft = sin(p.x * 357.0 + p.z * 421.0);
	float weave = warp * weft * (1.0 - metalness);

	// Subtle relief uses local coordinates so the finish stays attached to animated armor.
	float relief = mix(weave * 0.00020, (hammered - scuff * 0.23) * 0.00072, metalness);
	vec3 x_axis = dFdx(VERTEX);
	vec3 y_axis = dFdy(VERTEX);
	vec3 from_x = cross(y_axis, NORMAL);
	vec3 from_y = cross(NORMAL, x_axis);
	float facing = dot(x_axis, from_x);
	if (abs(facing) > 0.00000001) {
		vec3 gradient = (from_x * dFdx(relief) + from_y * dFdy(relief)) / facing;
		NORMAL = normalize(NORMAL - gradient * 0.54);
	}
	ALBEDO = pigment.rgb * (0.70 + blotch * 0.43 + grain * 0.09 + weave * 0.070);
	ALBEDO = mix(ALBEDO, ALBEDO + vec3(0.11, 0.082, 0.052), wear);
	METALLIC = max(metalness - (1.0 - blotch) * 0.18, 0.0);
	ROUGHNESS = clamp(base_roughness + (blotch - 0.53) * 0.22 + hammered * 0.08 - wear * 0.42, 0.29, 0.98);
}
