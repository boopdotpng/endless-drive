shader_type spatial;
render_mode cull_disabled, shadows_disabled, depth_draw_never;
// Steel lattice seen from far away, on flat panels: X bracing with exact pixel coverage, so it never shimmers.
// UV (across, up) in panels, UV2 (bar share 0..1, floodlight), COLOR paint rgb.
global uniform float night;
global uniform float wetness;
float bar(float d, float w, float f) { return clamp((w - abs(d)) / f + 0.5, 0.0, 1.0); }
void fragment() {
	vec2 q = fract(UV);
	vec2 f = max(fwidth(UV), vec2(1e-3));
	float w = UV2.x * 0.18, fd = f.x + f.y;
	float a = max(bar(q.x - q.y, w * 1.2, fd), bar(q.x + q.y - 1.0, w * 1.2, fd));
	a = max(a, bar(min(q.y, 1.0 - q.y), w, f.y));
	a = max(a, bar(min(q.x, 1.0 - q.x), w * 1.3, f.x));
	a = mix(a, UV2.x, smoothstep(0.35, 0.9, max(f.x, f.y)));
	vec3 paint = pow(COLOR.rgb, vec3(2.2));
	ALBEDO = paint;
	ROUGHNESS = 0.48;
	vec3 lamp = mix(vec3(1.28, 3.25, 1.85), vec3(1.0, 0.74, 0.42), smoothstep(0.1, 0.5, paint.b));   // tk_styles tower_red, tower_white
	EMISSION = paint * lamp * UV2.y * smoothstep(0.08, 0.68, night) * 1.25;
	ALPHA = a;
}
