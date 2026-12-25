shader_type spatial;
// Mown grass under floodlights.
#include "res://src/atmosphere/shaders/common.gdshaderinc"
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz + vec3(world_origin.x, 0.0, world_origin.y); }
void fragment() {
	float stripe = step(0.5, fract((wp.x + wp.z) * 0.707 / 9.0));
	vec3 g = mix(vec3(0.045, 0.13, 0.028), vec3(0.065, 0.17, 0.036), stripe) * (0.8 + 0.4 * texture(noise_tex, wp.xz / 8.0).r);
	ALBEDO = g;
	ROUGHNESS = 0.9;
	EMISSION = g * 0.9 * night;
}
