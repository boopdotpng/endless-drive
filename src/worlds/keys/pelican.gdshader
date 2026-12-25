shader_type spatial;
render_mode cull_disabled;
// COLOR.a = distance out along the wing. Long glides, broken by a few beats that run down the line.
instance uniform float phase = 0.0;
void vertex() {
	float t = TIME * 0.42 - phase * 0.35;
	float beat = smoothstep(0.55, 0.75, sin(t) * 0.5 + 0.5);
	float w = sin(TIME * 7.5 - phase * 1.4) * beat;
	float a = COLOR.a;
	VERTEX.y += a * (0.46 + 0.42 * w) - a * a * (0.40 + 0.20 * w);
}
void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.8;
	SPECULAR = 0.2;
	BACKLIGHT = COLOR.rgb * 0.3;
}
