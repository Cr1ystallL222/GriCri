shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix;

// Приглушённый зернистый «меловой» круг-телеграф босса на каменном полу.
// Выглядит как руна/окружность, прочерченная сухим мелом и пеплом по камню (без кислотного свечения).

uniform vec4 chalk_color : source_color = vec4(0.76, 0.66, 0.54, 0.72);
uniform vec4 ember_tint : source_color = vec4(0.74, 0.34, 0.16, 0.65);
uniform float fill_progress : hint_range(0.0, 1.0) = 1.0;
uniform float heat_mix : hint_range(0.0, 1.0) = 0.25;
uniform float alpha_scale : hint_range(0.0, 1.0) = 0.82;
uniform float seed_offset = 0.0;

float hash21(vec2 p) {
	p = fract(p * vec2(234.34, 435.345));
	p += dot(p, p + 34.23);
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

	float angle = atan(p.y, p.x); // -PI .. PI
	float norm_ang = fract((angle + 3.14159265) / 6.2831853 + seed_offset);

	// Неровный ручной контур (как мелом от руки) + зернистая шероховатость камня
	float wobble = (noise2(vec2(angle * 4.5 + seed_offset * 10.0, 2.3)) - 0.5) * 0.026;
	float grain_hi = hash21(floor(UV * 190.0) + seed_offset * 17.0);
	float grain_med = noise2(UV * 46.0 + seed_offset * 7.0);
	float chalk_tex = smoothstep(0.24, 0.82, grain_med * 0.65 + grain_hi * 0.45);

	// Внешнее толстое меловое кольцо + тонкое внутреннее пунктирное кольцо + лёгкая меловая пыль
	float r_wob = r + wobble;
	float outer_ring = 1.0 - smoothstep(0.012, 0.042, abs(r_wob - 0.92));
	float inner_ring = (1.0 - smoothstep(0.008, 0.022, abs(r_wob - 0.82))) * step(0.38, fract(norm_ang * 24.0));
	// Едва заметный пепельно-меловой налёт внутри зоны поражения
	float dust_fill = (1.0 - smoothstep(0.0, 0.92, r)) * 0.14 * grain_med;

	// Плавная прорисовка кольца по окружности (как будто мелом прочерчивается)
	float stroke_reveal = smoothstep(norm_ang - 0.06, norm_ang + 0.02, fill_progress * 1.08);
	float strokes = max(outer_ring, inner_ring * 0.72) * stroke_reveal;

	// Прерывистость сухого мела по стыкам плит
	float dry_break = smoothstep(0.18, 0.58, chalk_tex);
	float alpha = (strokes * dry_break * 0.88 + dust_fill * fill_progress) * alpha_scale;
	if (alpha < 0.02) {
		discard;
	}

	vec3 col = mix(chalk_color.rgb, ember_tint.rgb, heat_mix * (0.55 + 0.45 * grain_med));
	// Зернистая вариация яркости крошки мела
	col *= (0.82 + 0.30 * grain_hi);

	ALBEDO = col;
	ALPHA = clamp(alpha, 0.0, 0.78);
}
