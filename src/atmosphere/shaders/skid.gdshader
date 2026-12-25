shader_type spatial;
render_mode blend_mix, shadows_disabled, depth_draw_never, specular_disabled;
// Rubber on the road. Custom: birth time, opacity at both ends.
uniform float now = 0.0;
varying float a;
void vertex() {
	a = mix(INSTANCE_CUSTOM.y, INSTANCE_CUSTOM.z, UV.y) * (1.0 - smoothstep(30.0, 60.0, now - INSTANCE_CUSTOM.x));
	// Pull towards the camera rather than lifting off the ground.
	POSITION = PROJECTION_MATRIX * vec4((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz * 0.9985, 1.0);
}
void fragment() {
	float e = abs(UV.x * 2.0 - 1.0);
	ALBEDO = vec3(0.008);
	ROUGHNESS = 0.8;
	ALPHA = a * smoothstep(1.0, 0.75, e) * (0.75 + 0.25 * step(0.25, abs(fract(UV.x * 4.0) - 0.5)));
}
