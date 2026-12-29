shader_type canvas_item;

// PSX / Retro Low-Poly post-process:
// pixelation + 4x4 Bayer ordered dithering + color quantization + dark vignette + rage blood pulse.

uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_nearest;
uniform float pixel_size : hint_range(1.0, 8.0, 1.0) = 3.0;
uniform float color_levels : hint_range(4.0, 64.0, 1.0) = 24.0;
uniform float dither_strength : hint_range(0.0, 1.5, 0.05) = 0.65;
uniform float vignette_strength : hint_range(0.0, 1.0, 0.05) = 0.35;
uniform float flash_intensity : hint_range(0.0, 1.0, 0.01) = 0.0;
uniform vec3 flash_color : source_color = vec3(1.0, 0.85, 0.45);
uniform float rage_intensity : hint_range(0.0, 1.0, 0.01) = 0.0;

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
	vec2 low_res_size = max(vec2(1.0), floor(viewport_size / pixel_size));
	vec2 grid_pos = floor(SCREEN_UV * low_res_size);
	vec2 snapped_uv = (grid_pos + 0.5) / low_res_size;

	vec3 col = texture(screen_texture, snapped_uv).rgb;

	// Ordered Bayer dithering + PS1-like color bit-depth quantization
	float dither = bayer4x4(ivec2(grid_pos)) * (dither_strength / color_levels);
	col = clamp(col + dither, 0.0, 1.0);
	col = floor(col * color_levels + 0.5) / color_levels;

	// Dark dungeon vignette
	vec2 centered = SCREEN_UV * 2.0 - 1.0;
	float dist2 = dot(centered, centered);
	float vig = 1.0 - dist2 * vignette_strength;
	col *= clamp(vig, 0.2, 1.0);

	// Pulsing crimson blood-edge glow during Rage / Momentum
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
