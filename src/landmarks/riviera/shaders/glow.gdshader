shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
// Emissive Riviera landmark accents: Casino medallions, yacht salon decks, turquoise water glow, lantern globes.
global uniform float night;
varying flat vec3 c;
void vertex() {
	float e = UV.x, m = UV.y, p = UV2.x;
	float dusk = smoothstep(0.0, 0.4, night + 0.18);
	if (m > 4.5) { e *= mix(1.15, 1.0, night); }
	else {
		if (m > 1.5) { e *= 0.25 + 0.75 * smoothstep(0.25, 0.65, sin(TIME * (1.4 + COLOR.a * 0.5) + p * 6.283)); }
		e *= mix(0.45, 1.0, dusk);
	}
	c = COLOR.rgb * e;
}
void fragment() { ALBEDO = c; }
