shader_type spatial;
render_mode cull_disabled;

uniform vec3 cloth : source_color = vec3(0.31, 0.08, 0.10);
uniform vec3 thread : source_color = vec3(0.55, 0.38, 0.18);

void vertex() {
	float pull = UV.y * UV.y;
	float billow = sin(TIME * 1.22 + UV.x * 5.3 - UV.y * 3.8);
	float fly = sin(TIME * 2.71 + UV.x * 8.0 + UV.y * 2.1);
	VERTEX.z += (billow * 0.075 + fly * 0.025) * pull;
	VERTEX.x += sin(TIME * 1.13 + UV.y * 2.7) * pull * 0.034;
}

float line_distance(vec2 point, vec2 a, vec2 b) {
	vec2 direction = b - a;
	float t = clamp(dot(point - a, direction) / dot(direction, direction), 0.0, 1.0);
	return length(point - a - direction * t);
}

void fragment() {
	vec2 cloth_uv = UV;
	float warp = sin(cloth_uv.x * 117.0) * sin(cloth_uv.y * 235.0);
	float stain = 0.93 + 0.10 * sin(cloth_uv.y * 19.0 + sin(cloth_uv.x * 7.0) * 2.2);
	float side = min(cloth_uv.x, 1.0 - cloth_uv.x);
	float braid = smoothstep(0.025, 0.032, side) * (1.0 - smoothstep(0.043, 0.053, side));
	braid += smoothstep(0.075, 0.080, side) * (1.0 - smoothstep(0.088, 0.096, side));

	vec2 badge = vec2((cloth_uv.x - 0.5) * 1.72, (cloth_uv.y - 0.41) * 2.6);
	float ring = 1.0 - smoothstep(0.010, 0.020, abs(length(badge) - 0.27));
	float crown = line_distance(badge, vec2(-0.15, 0.10), vec2(0.15, 0.10));
	crown = min(crown, line_distance(badge, vec2(-0.15, 0.10), vec2(-0.19, -0.07)));
	crown = min(crown, line_distance(badge, vec2(-0.19, -0.07), vec2(-0.07, 0.02)));
	crown = min(crown, line_distance(badge, vec2(-0.07, 0.02), vec2(0.0, -0.14)));
	crown = min(crown, line_distance(badge, vec2(0.0, -0.14), vec2(0.07, 0.02)));
	crown = min(crown, line_distance(badge, vec2(0.07, 0.02), vec2(0.19, -0.07)));
	crown = min(crown, line_distance(badge, vec2(0.19, -0.07), vec2(0.15, 0.10)));
	float embroidery = max(ring, 1.0 - smoothstep(0.013, 0.022, crown));
	ALBEDO = mix(cloth * stain, thread * 0.67, clamp(braid + embroidery, 0.0, 1.0)) * (0.98 + warp * 0.07);
	ROUGHNESS = 0.93;
}
