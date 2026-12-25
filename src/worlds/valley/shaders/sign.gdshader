shader_type spatial;
render_mode shadows_disabled;
// Backlit plastic. Atlas RGB, A = how much of the lamp comes through. UV2: strength, seed.
global uniform float night;
uniform sampler2D atlas : source_color, filter_linear_mipmap_anisotropic;
varying flat vec2 k;
void vertex() { k = UV2; }
void fragment() {
	vec4 t = texture(atlas, UV);
	float dusk = smoothstep(0.0, 0.3, night);
	float tube = k.y > 0.95 ? 0.35 + 0.65 * step(0.3, fract(sin(floor(TIME * 11.0)) * 437.5)) : 1.0;
	ALBEDO = t.rgb * 0.75;
	EMISSION = t.rgb * t.a * k.x * mix(0.25, 2.3, dusk) * tube * (0.85 + 0.15 * sin(UV.x * 25.0));
	ROUGHNESS = 0.35;
}
