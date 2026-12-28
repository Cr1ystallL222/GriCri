shader_type canvas_item;
render_mode unshaded;

uniform float fill_amount : hint_range(0.0, 1.0) = 0.0;
uniform bool low_health = false;

void fragment() {
	vec2 p = (UV - vec2(0.5)) * 2.0;
	float radius = length(p);
	float edge = 1.0 - smoothstep(0.975, 1.0, radius);
	float inner = 1.0 - smoothstep(0.79, 0.81, radius);
	float bevel = smoothstep(0.81, 0.89, radius) * (1.0 - smoothstep(0.91, 0.98, radius));
	float rim_light = clamp(0.58 - p.y * 0.30 - p.x * 0.18, 0.0, 1.0);
	vec3 rim = mix(vec3(0.065, 0.062, 0.075), vec3(0.51, 0.41, 0.32), bevel * rim_light);
	rim += vec3(0.20, 0.15, 0.11) * (1.0 - smoothstep(0.008, 0.024, abs(radius - 0.94))) * rim_light;

	float level = mix(0.405, -0.405, fill_amount) + 0.012 * sin(UV.x * 13.0 + TIME * 1.65);
	float liquid = smoothstep(level - 0.009, level + 0.009, UV.y - 0.5);
	liquid = mix(liquid, 0.0, 1.0 - step(0.001, fill_amount));
	liquid = mix(liquid, 1.0, step(0.999, fill_amount));
	float center_light = 1.0 - smoothstep(0.10, 0.86, length(p + vec2(0.14, 0.08)));
	vec3 red = mix(vec3(0.30, 0.023, 0.051), vec3(0.79, 0.105, 0.16), center_light);
	float meniscus = (1.0 - smoothstep(0.0, 0.032, abs(UV.y - 0.5 - level))) * liquid;
	red += vec3(0.24, 0.065, 0.045) * meniscus * step(0.01, fill_amount) * (1.0 - step(0.99, fill_amount));
	float glass = exp(-dot((p + vec2(0.23, 0.34)) * vec2(2.8, 6.7), (p + vec2(0.23, 0.34)) * vec2(2.8, 6.7)));
	vec3 vessel = mix(vec3(0.105, 0.065, 0.093), red, liquid) + vec3(0.27, 0.20, 0.20) * glass;

		float pulse = low_health ? pow(0.5 + 0.5 * sin(TIME * 6.0), 2.0) : 0.0;
	rim = mix(rim, vec3(0.92, 0.19, 0.25), pulse * 0.64);
	vessel += vec3(0.22, 0.035, 0.039) * pulse * liquid;
	COLOR = vec4(mix(rim, vessel, inner), edge);
}
