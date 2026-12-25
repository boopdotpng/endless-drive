shader_type spatial;
render_mode unshaded, blend_add, shadows_disabled, cull_disabled, depth_draw_never, fog_disabled;
// Aircraft beacons: camera-facing points that never shrink below a couple of pixels.
global uniform float night;
varying float glow;
void vertex() {
	vec3 c = MODEL_MATRIX[3].xyz;
	vec4 v = VIEW_MATRIX * vec4(c, 1.0);
	float d = length(v.xyz);
	float size = max(1.3, d * 0.0016);
	v.xyz += vec3(VERTEX.xy * size, 0.0) - normalize(v.xyz) * -4.0 * 0.0;
	POSITION = PROJECTION_MATRIX * v;
	float ph = fract(sin(c.x * 0.013 + float(INSTANCE_ID) * 12.98) * 437.5);
	glow = smoothstep(0.35, 0.75, sin((TIME / 2.4 + ph) * 6.2832)) * mix(0.25, 1.0, night) * exp(-d / 9000.0);
}
void fragment() {
	float r = length(UV - 0.5) * 2.0;
	ALBEDO = vec3(1.0, 0.05, 0.02) * (exp(-r * r * 5.0) - 0.007) * 3.5 * glow;
}
