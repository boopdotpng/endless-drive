shader_type spatial;
render_mode cull_disabled, depth_draw_never;
// See-through steel and rails on flat panels with exact pixel coverage, so they never shimmer.
// UV panels, UV2 (kind + bar share, floodlight), COLOR paint. Kinds as in sf_mesh.panel().
global uniform float night;
global uniform float wetness;
float bar(float d, float w, float f) { return clamp((w - abs(d)) / f + 0.5, 0.0, 1.0); }
void fragment() {
	vec2 q = fract(UV);
	vec2 f = max(fwidth(UV), vec2(1e-3));
	float kind = floor(UV2.x + 0.001), w = fract(UV2.x + 0.001) * 0.5;
	float fd = f.x + f.y, a, mean = w * 2.0;
	float ex = min(q.x, 1.0 - q.x), ey = min(q.y, 1.0 - q.y);
	if (kind < 0.5) {
		a = max(bar(q.x - q.y, w * 1.4, fd), bar(q.x + q.y - 1.0, w * 1.4, fd));
		a = max(a, max(bar(ey, w, f.y), bar(ex, w, f.x)));
		mean = min(w * 7.0, 0.9);
	} else if (kind < 1.5) {
		a = max(bar(q.x - 0.5, w, f.x), bar(ey, 0.045, f.y));
		mean = min(w * 2.0 + 0.08, 0.95);
	} else if (kind < 2.5) {
		float belly = w * (0.55 + 0.55 * sin(q.y * 9.0 - 0.6));
		a = max(bar(q.x - 0.5, belly, f.x), bar(ey, 0.10, f.y));
	} else if (kind < 3.5) {
		a = max(bar(q.x - q.y, w * 1.4, fd), bar(ex, w, f.x));
		mean = min(w * 4.5, 0.9);
	} else {
		a = max(max(bar(ex, w, f.x), bar(ey, w, f.y)), 0.35);
		mean = 0.35 + w * 2.0;
	}
	a = mix(a, mean, smoothstep(0.35, 0.9, max(f.x, f.y)));
	vec3 paint = pow(COLOR.rgb, vec3(2.2));
	ALBEDO = paint;
	ROUGHNESS = 0.55;
	EMISSION = paint * vec3(1.0, 0.72, 0.46) * UV2.y * night * 1.5;
	ALPHA = a;
}
