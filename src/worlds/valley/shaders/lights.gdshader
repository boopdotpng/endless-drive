shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, fog_disabled, shadows_disabled;
// Every street lamp and window of the Valley as a point. UV.x kind, UV.y seed.
#include "far.gdshaderinc"
global uniform float night;
varying vec3 c;
void vertex() {
	vec3 v = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float l = length(v);
	float k = UV.x;
	c = k < 0.5 ? vec3(1.0, 0.42, 0.11) : k < 1.5 ? vec3(1.0, 0.55, 0.22) : k < 2.5 ? vec3(0.50, 1.0, 0.80) : k < 3.5 ? vec3(1.0, 0.80, 0.55) : k < 4.5 ? vec3(1.0, 0.1, 0.05) : mix(vec3(1.0, 0.25, 0.2), vec3(0.35, 0.65, 1.0), fract(UV.y * 7.0));
	float on = smoothstep(UV.y * 0.5, UV.y * 0.5 + 0.12, night);
	float strong = k < 0.5 ? 1.0 : k > 4.5 ? 0.9 : 0.38;
	float tw = 0.82 + 0.18 * sin(TIME * (2.0 + 5.0 * fract(UV.y * 13.0)) + UV.y * 60.0) * smoothstep(1500.0, 6000.0, l);
	float px = clamp(VIEWPORT_SIZE.y / 1300.0, 0.7, 2.0);
	float size = clamp(3800.0 / l, 1.35, 4.5);
	POINT_SIZE = size * px;
	float reach = 1.0 / (1.0 + l / 5200.0);
	c *= on * strong * tw * reach * exp(-fog * 0.33 * min(l, 9000.0)) * smoothstep(420.0, 900.0, l) * 2.1;
	if (night < 0.01) POINT_SIZE = 0.0;
	VERTEX = (inverse(MODELVIEW_MATRIX) * vec4(squeeze(v), 1.0)).xyz;
}
void fragment() { ALBEDO = c; }
