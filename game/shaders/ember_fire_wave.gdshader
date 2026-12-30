shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque, blend_mix;

// Реалистичный объёмный огонь стелющейся огненной волны босса (fBM-турбулентность + градиент чёрного тела).

uniform float time_offset = 0.0;
uniform float fade_alpha : hint_range(0.0, 1.0) = 1.0;
uniform float intensity : hint_range(0.2, 4.0) = 2.1;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	mat2 rot = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8));
	for (int i = 0; i < 4; i++) {
		v += a * noise2(p);
		p = rot * p * 2.05 + vec2(1.7, -2.3);
		a *= 0.5;
	}
	return v;
}

void fragment() {
	// UV.y = 0 наверху, UV.y = 1 у самого пола (горячее основание)
	float h = 1.0 - UV.y;
	float x_centered = abs(UV.x - 0.5) * 2.0;

	float t = TIME * 3.4 + time_offset;
	// Турбулентные языки пламени, вырывающиеся вверх и чуть назад
	float warp = fbm(vec2(UV.x * 3.8, h * 2.6 - t * 0.85));
	float flames = fbm(vec2(UV.x * 5.2 + (warp - 0.5) * 1.1, h * 4.0 - t * 1.35));
	float detail = fbm(vec2(UV.x * 11.0 - (warp - 0.5) * 0.6, h * 7.5 - t * 2.2));

	// Форма пламени: широкое основание у пола, рваные тонкие языки вверху
	float edge_mask = 1.0 - smoothstep(0.32, 0.96, x_centered + h * 0.35);
	float body = (flames * 0.68 + detail * 0.32) * edge_mask;
	float flame_val = body - h * 0.62 + 0.36;

	float alpha = smoothstep(0.08, 0.36, flame_val) * smoothstep(0.0, 0.10, h) * fade_alpha;
	if (alpha < 0.03) {
		discard;
	}

	// Реалистичная температура пламени: тёмный дым -> багровый -> оранжевый -> бело-золотое ядро
	float heat = clamp((flame_val - 0.12) * 1.75 + (1.0 - h) * 0.38, 0.0, 1.0);
	vec3 smoke_col = vec3(0.11, 0.06, 0.05);
	vec3 deep_red  = vec3(0.68, 0.11, 0.03);
	vec3 orange    = vec3(1.00, 0.42, 0.06);
	vec3 hot_core  = vec3(1.00, 0.86, 0.48);

	vec3 col = mix(smoke_col, deep_red, smoothstep(0.05, 0.34, heat));
	col = mix(col, orange, smoothstep(0.30, 0.66, heat));
	col = mix(col, hot_core, smoothstep(0.64, 0.94, heat));

	ALBEDO = col * intensity;
	ALPHA = clamp(alpha * 0.92, 0.0, 0.95);
}
