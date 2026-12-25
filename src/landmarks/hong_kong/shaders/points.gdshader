shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// Distant skyline crown glows and red aviation beacons.
global uniform float night;
uniform vec2 haze = vec2(0.0, 1e5);
varying flat vec3 c;
varying vec2 q;
void vertex() {
	q = UV;
	vec4 v = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	float px = abs(-v.z * 2.0 / (PROJECTION_MATRIX[1][1] * VIEWPORT_SIZE.y));
	float r = max(UV2.x * 2.6, px * 1.3);
	float m = floor(UV2.y), p = fract(UV2.y), e = COLOR.a * 40.0;
	if (m > 2.5) { e *= mix(0.20, 1.0, step(0.5, fract(p * 8.0 - TIME * 0.8))); }
	else if (m > 1.5) { e *= 0.04 + 0.96 * smoothstep(0.30, 0.62, sin(TIME * (1.5 + 0.8 * p) + p * 40.0)); }
	else if (m > 0.5) { e *= 0.70 + 0.30 * smoothstep(0.0, 0.4, sin(TIME * 0.9 + p * 20.0)); }
	e *= pow(clamp(UV2.x * 2.6 / r, 0.0, 1.0), 0.75) * exp(v.z * 0.00007);
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float lo = min(wp.y, CAMERA_POSITION_WORLD.y), hi = max(wp.y, CAMERA_POSITION_WORLD.y);
	float inside = clamp((haze.y - lo) / max(hi - lo, 0.01), 0.0, 1.0);
	float od = length(wp - CAMERA_POSITION_WORLD) * haze.x * inside;
	e *= exp(-od * 0.8);
	r *= 1.0 + min(od, 2.0) * 0.9;
	c = COLOR.rgb * e * mix(m > 1.5 && m < 2.5 ? 0.5 : 0.08, 1.0, night);
	v.xy += UV * r;
	v.z += UV2.x * 1.5;
	POSITION = PROJECTION_MATRIX * v;
}
void fragment() {
	float d = dot(q, q);
	ALBEDO = c * (smoothstep(0.22, 0.10, d) + 0.24 * pow(max(1.0 - d, 0.0), 3.0));
	ALPHA = 1.0;
}
