shader_type spatial;
render_mode cull_back;
// Posts, arms and wires. COLOR rgb = paint; a > 0.5 = galvanised steel.
global uniform float wetness;
varying vec3 wp;
void vertex() { wp = VERTEX; }
void fragment() {
	ALBEDO = COLOR.rgb * (0.86 + 0.14 * sin(wp.y * 41.0) * sin(wp.y * 13.0 + 1.0));
	METALLIC = COLOR.a > 0.5 ? 0.55 : 0.0;
	ROUGHNESS = mix(0.58, 0.2, wetness);
}
