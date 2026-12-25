shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// Warm golden floodlight pools on Casino Plaza and glowing yacht reflections across Port Hercule water.
global uniform float night;
varying flat vec3 c;
varying float far;
void vertex() {
	float dusk = smoothstep(0.0, 0.45, night + 0.16);
	c = pow(COLOR.rgb, vec3(2.2)) * UV2.x * dusk;
	far = exp((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).z * 0.0010);
	VERTEX += NORMAL * 0.06;
}
void fragment() {
	ALBEDO = c * pow(max(1.0 - length(UV), 0.0), 1.7) * 0.52 * far;
	ALPHA = 1.0;
}
