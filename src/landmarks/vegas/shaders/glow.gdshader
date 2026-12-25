shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;
// Camera-facing lamps with a minimum size on screen. UV corner, UV2 (radius m, blink phase; 0 steady).
global uniform float night;
varying flat vec4 col;
varying flat float k;
void vertex() {
	vec4 v = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	float d = length(v.xyz);
	float px = d * 2.0 / max(abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y, 1.0);
	float r = max(max(UV2.x * 2.4, px * 1.6), 1e-4);
	k = min(1.0, UV2.x * 2.4 / r + 0.25) * exp(-d / 14000.0);
	if (UV2.y > 0.0) { // Aircraft beacon: slow, soft, every one with its own time.
		float t = fract(TIME * (0.42 + 0.10 * UV2.y) + UV2.y);
		k *= (0.08 + 0.92 * smoothstep(0.0, 0.12, t) * (1.0 - smoothstep(0.42, 0.62, t))) * mix(0.25, 1.0, night);
	} else { k *= mix(0.18, 1.0, night); }
	v.xyz += vec3(UV * r, min(r, d * 0.1));
	col = COLOR;
	POSITION = PROJECTION_MATRIX * v;
}
void fragment() {
	float r = length(UV);
	float g = smoothstep(1.0, 0.0, r);
	vec3 c = pow(max(col.rgb, vec3(0.0)), vec3(2.2)) * (g * g * g * 3.0 + smoothstep(0.35, 0.15, r) * 4.0) * k * clamp(col.a, 0.0, 1.5);
	ALBEDO = clamp(c, vec3(0.0), vec3(14.0));
}
