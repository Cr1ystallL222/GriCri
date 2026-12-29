shader_type sky;
render_mode use_half_res_pass;

uniform vec3 zenith : source_color = vec3(0.055, 0.075, 0.16);
uniform vec3 horizon : source_color = vec3(0.34, 0.38, 0.54);
uniform vec3 silver : source_color = vec3(0.73, 0.80, 0.94);
uniform vec3 moon_direction = vec3(-0.27, 0.54, -0.84);

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise_at(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1,0)), u.x),
		mix(hash(i + vec2(0,1)), hash(i + vec2(1,1)), u.x), u.y);
}

float layers(vec2 p) {
	mat2 turn = mat2(vec2(1.67, -1.05), vec2(1.05, 1.67));
	float f = noise_at(p) * 0.56;
	p = turn * p + 2.1;
	f += noise_at(p) * 0.27;
	p = turn * p - 4.3;
	f += noise_at(p) * 0.12;
	return f + noise_at(turn * p + 5.7) * 0.05;
}

void sky() {
	vec3 dir = normalize(EYEDIR);
	vec3 moon = normalize(moon_direction);
	float rim = max(dot(dir, moon), 0.0);
	float height = max(dir.y, 0.0);
	if (AT_HALF_RES_PASS) {
		// Moving cloud silhouettes and soft silver edges are rendered at half resolution.
		vec2 wind = dir.xz / (0.32 + height) * 2.75;
		float drift = AT_CUBEMAP_PASS ? 0.0 : TIME * 0.009;
		vec2 p = wind + vec2(drift, -drift * 0.6);
		float broad = layers(p * 0.93);
		float wisps = layers(p * vec2(1.2, 2.85) + vec2(-3.3, 5.7));
		float density = smoothstep(0.47, 0.68, broad * 0.91 + wisps * 0.19);
		float edge = smoothstep(0.47, 0.57, broad) * (1.0 - smoothstep(0.56, 0.69, broad));
		vec3 cloud = mix(zenith * 1.19, silver * 0.45, edge * (0.36 + pow(rim, 12.0) * 0.61));
		cloud += horizon * 0.21 * (1.0 - smoothstep(0.0, 0.4, height));
		COLOR = cloud;
		ALPHA = density * smoothstep(-0.025, 0.14, dir.y) * 0.91;
	} else {
		vec3 result = mix(horizon, zenith, smoothstep(0.01, 0.82, height));
		result *= mix(0.64, 1.0, smoothstep(-0.5, 0.07, dir.y));
		vec2 star_uv = vec2(atan(dir.z, dir.x) * 118.0, dir.y * 265.0);
		vec2 cell = floor(star_uv);
		float random = hash(cell);
		vec2 jitter = vec2(hash(cell + 7.3), hash(cell - 12.5)) * 0.46 + 0.27;
		float stars = (1.0 - smoothstep(0.028, 0.13, length(fract(star_uv) - jitter))) *
			step(0.984, random) * smoothstep(0.08, 0.58, dir.y);
		result += silver * stars * 0.69;
		float disk = smoothstep(0.99913, 0.99924, rim);
		vec3 tangent = normalize(cross(moon, vec3(0,1,0)));
		vec2 lunar_uv = vec2(dot(dir, tangent), dot(dir, cross(tangent, moon))) * 76.0;
		float craters = 0.72 + 0.28 * layers(lunar_uv * 2.9 + 2.0);
		result += silver * (0.36 * pow(rim, 66.0) + 0.23 * pow(rim, 268.0) + disk * craters * 2.0);
		COLOR = mix(result, HALF_RES_COLOR.rgb, HALF_RES_COLOR.a);
	}
}
