shader_type spatial;
// Painted girders, piers and sign frames: pale grey-green, seams every 3 m, a little rust.
#include "res://src/atmosphere/shaders/common.gdshaderinc"
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz + vec3(world_origin.x, 0.0, world_origin.y); }
void fragment() {
	vec4 n = texture(noise_tex, vec2((wp.x + wp.z) / 16.0, wp.y / 16.0 + wp.z / 64.0));
	float f = length(fwidth(UV));
	float seam = line_aa(abs(fract(UV.x / 3.0 + 0.5) - 0.5) * 3.0, 0.03, f) + 0.6 * line_aa(abs(fract(UV.x / 1.0 + 0.5) - 0.5), 0.012, f);
	vec3 paint = mix(vec3(0.27, 0.30, 0.29), vec3(0.34, 0.35, 0.33), n.r);
	vec3 c = mix(paint, vec3(0.16, 0.09, 0.05), smoothstep(0.45, 1.0, n.g) * 0.35);
	ALBEDO = c * (1.0 - 0.45 * clamp(seam, 0.0, 1.0)) * mix(1.0, 0.72, wetness);
	ROUGHNESS = mix(0.62, 0.34, wetness);
	METALLIC = 0.15;
	// Street light that bounces up under the decks.
	EMISSION = c * street_glow(wp.xz) * 0.035 * night;
}
