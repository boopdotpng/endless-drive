shader_type spatial;
render_mode cull_disabled, shadows_disabled;
// Sign sheet: rgb picture, a = glow (bright plastic about 0.6, tube 1, road signs 0.3). COLOR.r strength, COLOR.g random.
global uniform float night;
uniform sampler2D atlas : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
varying flat vec2 tone;
void vertex() { tone = COLOR.rg; }
void fragment() {
	vec4 t = texture(atlas, UV);
	float on = tone.y > 0.93 ? 0.12 : 1.0;                                   // some are switched off for the night
	if (tone.y > 0.90 && tone.y <= 0.93) { on = 0.55 + 0.45 * sin(TIME * 1.9 + tone.y * 900.0); }
	if (t.a < 0.42) { on = 1.0; }                                              // road signs never fail
	ALBEDO = mix(vec3(0.015), t.rgb * 0.55, smoothstep(0.02, 0.25, t.a));
	EMISSION = t.rgb * t.a * t.a * 4.6 * tone.x * on * mix(0.06, 1.0, night);
	ROUGHNESS = 0.35;
}
