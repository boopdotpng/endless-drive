shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// Soft warm pools of architectural uplight on Parisian stonework, vaults, and plazas.
global uniform float night;
varying flat vec3 c;
varying float far;
void vertex() {
	c = pow(COLOR.rgb, vec3(2.2)) * UV2.x * smoothstep(0.06, 0.48, night);
	far = exp((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).z * 0.0012);
	VERTEX += NORMAL * 0.06;
}
void fragment() {
	ALBEDO = c * pow(max(1.0 - length(UV), 0.0), 1.8) * 0.52 * far;
	ALPHA = 1.0;
}
