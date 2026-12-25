shader_type spatial;
render_mode cull_disabled, unshaded, shadows_disabled, depth_draw_never;
// Sagging lines, never thinner than a pixel: thin ones fade instead. NORMAL = direction, UV.x = side.
global uniform float night;
varying float cover;
void vertex() {
	vec3 v = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 d = normalize((MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 s = normalize(cross(d, normalize(v)));
	float px = -v.z * 2.0 / (PROJECTION_MATRIX[1][1] * VIEWPORT_SIZE.y);
	float w = max(0.016, px * 0.75);
	cover = clamp(0.032 / (w * 2.0), 0.0, 1.0) * smoothstep(420.0, 300.0, -v.z);
	v += s * w * UV.x;
	VERTEX = (inverse(MODELVIEW_MATRIX) * vec4(v, 1.0)).xyz;
}
void fragment() { ALBEDO = vec3(0.012, 0.011, 0.012); ALPHA = cover; }
