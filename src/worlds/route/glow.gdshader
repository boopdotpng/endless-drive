shader_type spatial;
// Reflectors, lamp heads and light strips. COLOR.rgb hue, COLOR.a strength (x10) at night.
global uniform float night;
void fragment() {
	ALBEDO = COLOR.rgb * 0.5;
	ROUGHNESS = 0.3;
	EMISSION = COLOR.rgb * COLOR.a * 10.0 * mix(0.06, 1.0, night);
}
