shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix;

// Временные следы на каменном полу от босса:
// mark_type = 0.0 -> треснувший кратер / вмятина от удара булавой или приземления
// mark_type = 1.0 -> выжженная обугленная земля с остывающими трещинами от огня

uniform float mark_type : hint_range(0.0, 1.0) = 0.0;
uniform float fade_alpha : hint_range(0.0, 1.0) = 1.0;
uniform float heat : hint_range(0.0, 1.0) = 0.85;
uniform float seed_val = 0.0;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.5);
	return fract(p.x * p.y);
}

float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash21(i), hash21(i + vec2(1.0, 0.0)), u.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), u.x),
		u.y
	);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	if (r > 1.0) {
		discard;
	}
	float ang = atan(p.y, p.x);
	float n1 = noise2(UV * 12.0 + seed_val * 5.0);
	float n2 = noise2(UV * 34.0 - seed_val * 3.0);

	// Радиальные трещины, расходящиеся от центра удара
	float ray_pattern = abs(sin(ang * 7.0 + n1 * 3.2 + seed_val * 10.0));
	float crack = (1.0 - smoothstep(0.02, 0.14, ray_pattern)) * (1.0 - smoothstep(0.18, 0.94, r));
	float rim = (1.0 - smoothstep(0.02, 0.16, abs(r - 0.56 + (n1 - 0.5) * 0.12))) * (1.0 - mark_type);

	// Тёмная вмятина в центре + сажа/гарь
	float core = 1.0 - smoothstep(0.0, 0.88, r + (n1 - 0.5) * 0.28);
	float soot = core * (0.58 + 0.42 * n2);

	float alpha = clamp((soot * 0.72 + crack * 0.65 + rim * 0.35) * fade_alpha, 0.0, 0.88);
	if (alpha < 0.02) {
		discard;
	}

	vec3 crater_col = mix(vec3(0.05, 0.045, 0.05), vec3(0.20, 0.18, 0.17), rim * 0.7 + n2 * 0.25);
	vec3 scorch_col = vec3(0.04, 0.03, 0.03);
	vec3 ember_glow = vec3(1.0, 0.34, 0.06) * (crack * 1.15 + (1.0 - smoothstep(0.0, 0.45, r)) * 0.45) * heat;

	vec3 col = mix(crater_col, scorch_col, mark_type) + ember_glow * mix(0.28, 1.35, mark_type);
	ALBEDO = col;
	ALPHA = alpha;
}
