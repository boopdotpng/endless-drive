shader_type spatial;
// Line paint. COLOR.rgb paint, COLOR.a = 1 inside tunnels.
#include "res://src/atmosphere/shaders/common.gdshaderinc"
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz + vec3(world_origin.x, 0.0, world_origin.y); }
void fragment() {
	vec4 a = texture(asphalt_tex, wp.xz / 2.0);
	vec4 n = texture(noise_tex, wp.xz / 16.0 + 0.37);
	float cover = COLOR.a;
	float wet = wetness * (1.0 - 0.85 * cover);
	float worn = smoothstep(1.0, 0.45, n.g * 0.6 + (1.0 - a.b) * 0.5);
	vec3 c = COLOR.rgb * mix(0.42, 1.0, worn);
	ALBEDO = c * mix(1.0, 0.7, wet);
	EMISSION = c * vec3(1.0, 0.47, 0.13) * 0.42 * cover;
	ROUGHNESS = mix(0.7, 0.22, wet);
	AO = 1.0 - 0.9 * cover;
}
