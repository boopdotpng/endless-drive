shader_type spatial;
render_mode unshaded;
// Red aircraft warning lamps, slow and out of step. COLOR.r = phase.
global uniform float night;
void vertex() {
	// Keep a lamp at least a couple of pixels wide from far away.
	vec3 c = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX += NORMAL * clamp(-c.z * 0.0009 - 0.4, 0.0, 3.0);
}
void fragment() {
	float t = fract(TIME / 2.6 + COLOR.r);
	float on = smoothstep(0.0, 0.12, t) * smoothstep(0.55, 0.35, t);
	ALBEDO = vec3(1.0, 0.03, 0.015) * (0.15 + 14.0 * on * mix(0.3, 1.0, night));
}
