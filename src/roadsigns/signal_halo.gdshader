shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
// The bloom of a lit signal lamp in damp air. UV2.x = part, UV = -1..1 across the halo.
global uniform float wetness;
global uniform float night;
#include "signal.gdshaderinc"
varying flat vec3 tint;
varying vec2 at;
void vertex() {
	float lit;
	vec3 lens;
	lamp(INSTANCE_CUSTOM, UV2.x, lit, lens);
	at = UV;
	vec4 c = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	float d = length(c.xyz);
	// Only the side the lamp shines to; it fades as you pass the head.
	float front = dot(normalize((MODELVIEW_MATRIX * vec4(0.0, 0.0, 1.0, 0.0)).xyz), normalize(-c.xyz));
	tint = lens * lit * smoothstep(0.05, 0.6, front) * mix(0.05, 0.5, night) * (0.75 + 0.5 * wetness);
	c.xy += UV * (0.62 + clamp(d / 160.0, 0.0, 3.0)) * step(0.01, lit);
	POSITION = PROJECTION_MATRIX * c;
}
void fragment() {
	float r = length(at);
	ALBEDO = tint * pow(max(1.0 - r, 0.0), 2.6);
}
