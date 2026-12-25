shader_type spatial;
// Parked cars. COLOR rgb: colour, white takes the instance's paint; COLOR.a < 0.5: glass. UV = hub of a front wheel (y, z), UV2.x = 1 there.
// INSTANCE_CUSTOM = paint, 2 + angle of the front wheels.
global uniform float wetness;
varying vec4 c;
void vertex() {
	c = COLOR;
	if (c.r > 0.98 && c.g > 0.98) { c.rgb = pow(INSTANCE_CUSTOM.rgb, vec3(2.2)); }
	if (UV2.x > 0.5) {
		float a = INSTANCE_CUSTOM.w - 2.0;
		vec2 hub = UV;
		vec2 q = VERTEX.xz - hub;
		VERTEX.xz = hub + vec2(q.x * cos(a) + q.y * sin(a), -q.x * sin(a) + q.y * cos(a));
	}
}
void fragment() {
	ALBEDO = c.rgb;
	ROUGHNESS = c.a < 0.5 ? 0.08 : mix(0.34, 0.2, wetness);
	SPECULAR = 0.55;
}
