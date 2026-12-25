shader_type spatial;
render_mode cull_disabled, depth_draw_never;
// See-through Eiffel Tower wrought-iron cross-bracing, arches, and Pont Alexandre III ornate railings.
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
		// Eiffel X-braced wrought-iron lattice truss
		a = max(bar(q.x - q.y, w * 1.4, fd), bar(q.x + q.y - 1.0, w * 1.4, fd));
		a = max(a, max(bar(ey, w * 1.15, f.y), bar(ex, w * 1.15, f.x)));
		mean = min(w * 7.2, 0.92);
	} else if (kind < 1.5) {
		// Vertical ornate balustrade / picket railing
		a = max(bar(q.x - 0.5, w, f.x), bar(ey, 0.055, f.y));
		mean = min(w * 2.2 + 0.08, 0.95);
	} else {
		// Fine diamond ironwork
		a = max(bar(q.x - q.y, w * 1.3, fd), bar(q.x + q.y - 1.0, w * 1.3, fd));
		mean = min(w * 5.0, 0.88);
	}
	a = mix(a, mean, smoothstep(0.35, 0.9, max(f.x, f.y)));
	vec3 paint = pow(COLOR.rgb, vec3(2.2));
	ALBEDO = paint;
	ROUGHNESS = 0.52;
	METALLIC = 0.35;
	// Warm signature Parisian golden Eiffel floodlighting on ironwork at night!
	EMISSION = paint * vec3(1.0, 0.72, 0.32) * UV2.y * night * 0.95;
	ALPHA = a;
}
