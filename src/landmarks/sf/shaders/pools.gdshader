shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// Lamp light lying on ground and walls. UV -1..1, UV2.x energy, COLOR lamp colour.
global uniform float night;
varying flat vec3 c;
varying float far;
void vertex() {
	c = pow(COLOR.rgb, vec3(2.2)) * UV2.x * smoothstep(0.08, 0.5, night);
	far = exp((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).z * 0.0012);
	VERTEX += NORMAL * 0.05;
}
void fragment() {
	ALBEDO = c * pow(max(1.0 - length(UV), 0.0), 1.8) * 0.5 * far;
	ALPHA = 1.0;
}
