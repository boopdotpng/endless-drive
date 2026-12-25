shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
// Summer fireflies: tiny additive dots that wander and blink in slow, separate rhythms. INSTANCE_CUSTOM: phase, speed.
#include "mountain.gdshaderinc"
global uniform float night;
varying float glow;
void vertex() {
	vec3 o = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float p = INSTANCE_CUSTOM.x * 6.28;
	float t = TIME * (0.5 + 0.5 * INSTANCE_CUSTOM.y);
	o += vec3(sin(t * 0.7 + p), sin(t * 1.1 + p * 2.0) * 0.35, cos(t * 0.6 + p * 1.7)) * 1.1;
	float blink = fract(t * 0.28 + INSTANCE_CUSTOM.x);
	glow = smoothstep(0.0, 0.06, blink) * (1.0 - smoothstep(0.2, 0.5, blink)) * smoothstep(0.5, 1.0, night) * (1.0 - smoothstep(0.15, 0.4, season)) * (1.0 - smoothstep(45.0, 80.0, distance(o, CAMERA_POSITION_WORLD)));
	float d = distance(o, CAMERA_POSITION_WORLD);
	float size = glow > 0.001 ? 0.08 + d * 0.005 : 0.0;
	vec3 w = o + (INV_VIEW_MATRIX[0].xyz * VERTEX.x + INV_VIEW_MATRIX[1].xyz * VERTEX.y) * size;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(w, 1.0)).xyz;
}
void fragment() {
	float r = length(UV * 2.0 - 1.0);
	ALBEDO = vec3(0.75, 1.0, 0.18) * (exp(-r * r * 9.0) * 14.0 + exp(-r * r * 2.5) * 0.35) * glow * smoothstep(1.0, 0.7, r);
}
