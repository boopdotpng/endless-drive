shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// Paris landmark light sprites: Pont Alexandre III globes, Eiffel Tower golden flood & calm < 1 Hz sparkles, red beacons.
global uniform float night;
uniform vec2 haze = vec2(0.0, 1e5);
varying flat vec3 c;
varying vec2 q;
void vertex() {
	q = UV;
	vec4 v = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	float px = abs(-v.z * 2.0 / (PROJECTION_MATRIX[1][1] * VIEWPORT_SIZE.y));
	float r = max(UV2.x * 1.55, px * 1.15);
	float m = floor(UV2.y), p = fract(UV2.y), e = COLOR.a * 28.0;
	if (m > 3.5) {
		// Eiffel Tower calm golden sparkle: strictly < 1 Hz (0.30..0.62 Hz gentle independent breathing stars!)
		float freq = 1.9 + 2.0 * p;
		float wave = sin(TIME * freq + p * 62.8318);
		e *= 0.22 + 0.78 * pow(smoothstep(-0.15, 0.95, wave), 2.2);
	} else if (m > 1.5) {
		// Slow red aviation beacon (~0.30 Hz)
		e *= 0.04 + 0.96 * smoothstep(0.30, 0.65, sin(TIME * (1.7 + 0.6 * p) + p * 40.0));
	}
	e *= pow(clamp(UV2.x * 1.55 / r, 0.0, 1.0), 0.75) * exp(v.z * 0.00006);
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float lo = min(wp.y, CAMERA_POSITION_WORLD.y), hi = max(wp.y, CAMERA_POSITION_WORLD.y);
	float inside = clamp((haze.y - lo) / max(hi - lo, 0.01), 0.0, 1.0);
	float od = length(wp - CAMERA_POSITION_WORLD) * haze.x * inside;
	e *= exp(-od * 0.75);
	r *= 1.0 + min(od, 2.0) * 0.85;
	c = COLOR.rgb * e * mix(m > 1.5 && m < 2.5 ? 0.45 : 0.05, 1.0, night);
	v.xy += UV * r;
	v.z += UV2.x * 1.5;
	POSITION = PROJECTION_MATRIX * v;
}
void fragment() {
	float d = dot(q, q);
	ALBEDO = c * (smoothstep(0.22, 0.10, d) + 0.24 * pow(max(1.0 - d, 0.0), 3.0));
	ALPHA = 1.0;
}
