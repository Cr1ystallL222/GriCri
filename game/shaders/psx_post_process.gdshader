shader_type canvas_item;

// PSX / Retro Low-Poly post-process:
// pixelation + 4x4 Bayer ordered dithering + color quantization + dark vignette
// + rage blood pulse + low-HP heartbeat vignette, desaturation & edge chromatic aberration.

uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_nearest;
uniform float pixel_size : hint_range(1.0, 8.0, 0.05) = 1.25;
uniform float color_levels : hint_range(4.0, 64.0, 1.0) = 48.0;
uniform float dither_strength : hint_range(0.0, 1.5, 0.05) = 0.20;
uniform float vignette_strength : hint_range(0.0, 1.0, 0.05) = 0.20;
uniform float flash_intensity : hint_range(0.0, 1.0, 0.01) = 0.0;
uniform vec3 flash_color : source_color = vec3(1.0, 0.85, 0.45);
uniform float rage_intensity : hint_range(0.0, 1.0, 0.01) = 0.0;
uniform float low_hp_intensity : hint_range(0.0, 1.0, 0.01) = 0.0;

float bayer4x4(ivec2 pos) {
	int x = pos.x & 3;
	int y = pos.y & 3;
	int index = x + y * 4;
	const float matrix[16] = float[16](
		0.0 / 16.0,  8.0 / 16.0,  2.0 / 16.0, 10.0 / 16.0,
		12.0 / 16.0, 4.0 / 16.0, 14.0 / 16.0,  6.0 / 16.0,
		3.0 / 16.0, 11.0 / 16.0,  1.0 / 16.0,  9.0 / 16.0,
		15.0 / 16.0, 7.0 / 16.0, 13.0 / 16.0,  5.0 / 16.0
	);
	return matrix[index] - 0.5;
}

void fragment() {
	vec2 viewport_size = 1.0 / SCREEN_PIXEL_SIZE;
	vec2 sample_uv = SCREEN_UV;
	vec2 grid_pos = floor(SCREEN_UV * viewport_size);
	if (pixel_size > 1.01) {
		vec2 low_res_size = max(vec2(1.0), floor(viewport_size / pixel_size));
		grid_pos = floor(SCREEN_UV * low_res_size);
		sample_uv = (grid_pos + 0.5) / low_res_size;
	}

	vec2 centered = SCREEN_UV * 2.0 - 1.0;
	float dist2 = dot(centered, centered);

	vec3 col = texture(screen_texture, sample_uv).rgb;

	// Subtle edge chromatic aberration when critically wounded
	if (low_hp_intensity > 0.02) {
		float ca_shift = low_hp_intensity * 0.006 * clamp(dist2, 0.0, 1.2);
		float r = texture(screen_texture, clamp(sample_uv + vec2(ca_shift, 0.0), vec2(0.0), vec2(1.0))).r;
		float b = texture(screen_texture, clamp(sample_uv - vec2(ca_shift, 0.0), vec2(0.0), vec2(1.0))).b;
		col = vec3(r, col.g, b);
	}

	// Atmospheric Gothic color grading (cool deep dungeon shadows + warm torchlit highlights)
	float luma_grade = dot(col, vec3(0.299, 0.587, 0.114));
	vec3 shadow_tint = vec3(0.90, 0.94, 1.08);
	vec3 highlight_tint = vec3(1.07, 1.00, 0.92);
	col *= mix(shadow_tint, highlight_tint, smoothstep(0.12, 0.78, luma_grade));
	// Gentle S-curve contrast for dramatic dark-fantasy mood
	col = mix(col, col * col * (3.0 - 2.0 * col), 0.16);
	// Subtle organic film grain
	float grain = fract(sin(dot(grid_pos + vec2(TIME * 17.3, TIME * 9.1), vec2(12.9898, 78.233))) * 43758.5453) - 0.5;
	col = clamp(col + grain * 0.018, 0.0, 1.0);

	// Ordered Bayer dithering + PS1-like color bit-depth quantization
	float dither = bayer4x4(ivec2(grid_pos)) * (dither_strength / color_levels);
	col = clamp(col + dither, 0.0, 1.0);
	col = floor(col * color_levels + 0.5) / color_levels;

	// Dark dungeon vignette (tightens slightly when low HP)
	float vig_power = vignette_strength + low_hp_intensity * 0.28;
	float vig = 1.0 - dist2 * vig_power;
	col *= clamp(vig, 0.14, 1.0);

	// Low-HP desaturation + organic lub-dub crimson heartbeat tunnel vision
	if (low_hp_intensity > 0.01) {
		float luma = dot(col, vec3(0.299, 0.587, 0.114));
		col = mix(col, vec3(luma), low_hp_intensity * 0.42);

		float phase = fract(TIME * 1.15);
		float lub = exp(-pow((phase - 0.12) * 14.0, 2.0));
		float dub = exp(-pow((phase - 0.32) * 16.0, 2.0)) * 0.72;
		float beat = 0.45 + 0.55 * clamp(lub + dub, 0.0, 1.0);

		float edge = smoothstep(0.32, 1.45, dist2);
		vec3 blood_col = vec3(0.55, 0.02, 0.03);
		col = mix(col, blood_col, clamp(edge * low_hp_intensity * 0.65 * beat, 0.0, 0.72));
	}

	// Pulsing crimson edge glow during Rage / Momentum
	if (rage_intensity > 0.01) {
		float pulse = 0.78 + 0.22 * sin(TIME * 7.5);
		float edge = smoothstep(0.45, 1.55, dist2);
		vec3 rage_col = vec3(0.75, 0.05, 0.04);
		col = mix(col, rage_col, clamp(edge * rage_intensity * 0.42 * pulse, 0.0, 0.55));
	}

	// Parry / damage screen flash
	col = mix(col, flash_color, flash_intensity);

	COLOR = vec4(col, 1.0);
}
