shader_type spatial;
// Precast parapets, retaining walls and portals. UV = metres (along, up).
#include "res://src/atmosphere/shaders/common.gdshaderinc"
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz + vec3(world_origin.x, 0.0, world_origin.y); }
void fragment() {
	vec4 n = texture(noise_tex, vec2((wp.x + wp.z) / 16.0, wp.y / 16.0));
	vec4 g = texture(noise_tex, vec2((wp.x + wp.z) / 2.0, wp.y / 64.0));
	float f = length(fwidth(UV));
	float joint = line_aa(abs(fract(UV.x / 4.0 + 0.5) - 0.5) * 4.0, 0.012, f);
	float c = mix(0.21, 0.31, n.r) * mix(0.72, 1.06, g.g);           // rain streaks below the coping
	c *= mix(0.55, 1.0, smoothstep(-0.1, 0.35, UV.y));                 // tyre and splash dirt at the foot
	ALBEDO = vec3(c, c * 0.985, c * 0.94) * (1.0 - 0.6 * joint) * mix(1.0, 0.62, wetness);
	ROUGHNESS = mix(0.9, 0.5, wetness * (0.5 + 0.5 * n.g));
	SPECULAR = 0.35;
}
