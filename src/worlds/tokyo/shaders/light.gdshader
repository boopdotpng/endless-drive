shader_type spatial;
render_mode cull_disabled, shadows_disabled;
// Lamps, reflectors and lit panels. COLOR.rgb colour, COLOR.a = energy / 16. UV2.x = 1 keeps its night strength by day.
global uniform float night;
void fragment() {
	ALBEDO = COLOR.rgb * 0.3;
	EMISSION = COLOR.rgb * COLOR.a * 16.0 * mix(0.45, 1.0, night);
	ROUGHNESS = 0.4;
}
