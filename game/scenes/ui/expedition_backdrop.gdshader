shader_type canvas_item;

float arch(vec2 point, vec2 span, float spring) {
	vec2 top = vec2(point.x, max(point.y - spring, 0.0));
	return min((1.0 - length(top / span)) * span.x, point.y + 0.56);
}

void fragment() {
	vec2 p = (vec2(UV.x, 1.0 - UV.y) - vec2(0.73, 0.47));
	p.x *= SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x;
	float inner = arch(p, vec2(0.21, 0.27), 0.14);
	float outer = arch(p, vec2(0.265, 0.325), 0.14);
	float threshold = smoothstep(-0.002, 0.002, inner);
	float masonry = smoothstep(-0.002, 0.003, outer) * (1.0 - threshold);
	float lamp = exp(-7.0 * length((p - vec2(0.045, -0.42)) * vec2(1.0, 0.63)));
	float seams = smoothstep(0.014, 0.036, abs(fract((p.y + 0.39) * 13.0) - 0.5));
	float stone = mix(seams, smoothstep(0.035, 0.11, abs(fract(atan(max((p.y - 0.14), 0.0), p.x) * 6.1) - 0.5)), step(0.14, p.y));
	vec3 base = mix(vec3(0.045, 0.036, 0.057), vec3(0.12, 0.071, 0.071), lamp);
	base += masonry * (0.025 + 0.090 * stone) * vec3(1.0, 0.69, 0.48);
	base = mix(base, vec3(0.055, 0.040, 0.053) + vec3(0.24, 0.10, 0.041) * lamp, threshold);
	float stair = smoothstep(0.00, 0.12, abs(fract((p.y + 0.5) * 37.0) - 0.5));
	base += step(p.y, -0.20) * threshold * stair * vec3(0.026, 0.016, 0.009);
	float grain = fract(sin(dot(floor(FRAGCOORD.xy), vec2(12.9898, 78.233))) * 43758.5453) - 0.5;
	base += grain * 0.045;
	float shade = 0.55 + 0.45 * smoothstep(0.07, 0.83, UV.x);
	COLOR = vec4(base * shade, 1.0);
}
