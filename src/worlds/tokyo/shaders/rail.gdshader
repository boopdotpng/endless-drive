shader_type spatial;
// Track bed. UV = metres (across, along). Gauge 1067 mm.
#include "res://src/atmosphere/shaders/common.gdshaderinc"
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz + vec3(world_origin.x, 0.0, world_origin.y); }
void fragment() {
	vec4 a = texture(asphalt_tex, wp.xz);
	vec2 f = fwidth(UV);
	vec3 c = vec3(0.17, 0.14, 0.115) * mix(0.45, 1.3, a.b);
	float sleeper = pulse_aa(UV.y, 0.62, 0.22, f.y) * step(abs(UV.x), 1.05);
	c = mix(c, vec3(0.20, 0.19, 0.18), sleeper * 0.8);
	float r = line_aa(abs(UV.x) - 0.57, 0.035, f.x);
	ALBEDO = mix(c, vec3(0.45, 0.44, 0.43), r) * mix(1.0, 0.6, wetness * (1.0 - r));
	METALLIC = r;
	ROUGHNESS = mix(0.95, 0.24, r);
}
