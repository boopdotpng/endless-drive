shader_type spatial;
// Painted concrete, steel and seats. COLOR rgb = sRGB paint, a = roughness.
#include "res://src/atmosphere/shaders/common.gdshaderinc"
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz + vec3(world_origin.x, 0.0, world_origin.y); }
void fragment() {
	vec4 n = texture(noise_tex, wp.xz / 16.0 + wp.y / 23.0);
	ALBEDO = pow(COLOR.rgb, vec3(2.2)) * (0.78 + 0.36 * n.r) * mix(1.0, 0.72, wetness);
	ROUGHNESS = clamp(COLOR.a - 0.35 * wetness * smoothstep(0.4, 0.7, n.g), 0.08, 1.0);
	METALLIC = COLOR.a < 0.55 ? 0.6 : 0.0;
}
