shader_type spatial;

uniform vec3 tint : source_color = vec3(0.35, 0.3, 0.24);
uniform vec2 grain_scale = vec2(5.0, 0.8);
uniform float metalness = 0.0;
uniform float base_roughness = 0.85;
uniform vec3 glow : source_color = vec3(0.0);
uniform float glow_power = 0.0;
varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float hash(vec3 p) {
	return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453);
}

float noise_at(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	vec3 t = f * f * (3.0 - 2.0 * f);
	float low = mix(mix(hash(i), hash(i + vec3(1,0,0)), t.x),
		mix(hash(i + vec3(0,1,0)), hash(i + vec3(1,1,0)), t.x), t.y);
	float high = mix(mix(hash(i + vec3(0,0,1)), hash(i + vec3(1,0,1)), t.x),
		mix(hash(i + vec3(0,1,1)), hash(i + vec3(1,1,1)), t.x), t.y);
	return mix(low, high, t.z);
}

void fragment() {
	vec3 grain = world * vec3(grain_scale.x, grain_scale.y, grain_scale.x);
	float patina = 0.58 * noise_at(grain * 2.4) + 0.26 * noise_at(grain * 14.0) +
		0.16 * hash(floor(grain * 38.0));
	ALBEDO = tint * mix(0.54, 1.4, patina);
	METALLIC = metalness;
	ROUGHNESS = clamp(base_roughness + (patina - 0.5) * 0.40, 0.12, 0.99);
	EMISSION = glow * glow_power * smoothstep(0.37, 0.68, patina) *
		(0.84 + 0.10 * sin(TIME * 6.6) + 0.06 * sin(TIME * 11.7 + world.z));
}
