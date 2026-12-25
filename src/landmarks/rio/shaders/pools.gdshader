shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// Warm golden floodlight pools on Corcovado terrace, Copacabana Palace, beach volleyball sand, and bay reflections.
global uniform float night;
varying flat vec3 c;
varying float far;
void vertex() {
	float dusk = smoothstep(0.0, 0.40, night + 0.22);
	c = pow(COLOR.rgb, vec3(2.2)) * UV2.x * dusk;
	far = exp((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).z * 0.0006);
	VERTEX += NORMAL * 0.08;
}
void fragment() {
	ALBEDO = c * pow(max(1.0 - length(UV), 0.0), 1.6) * 0.56 * far;
	ALPHA = 1.0;
}
