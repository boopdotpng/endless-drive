shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
// Emissive Rio landmark accents: Cristo Redentor floodlit glow, Bondinho glowing cabins,
// Copacabana Palace warm arches & turquoise pool, beachfront kiosk & volleyball lamps.
global uniform float night;
varying flat vec3 c;
void vertex() {
	float e = UV.x, m = UV.y, p = UV2.x;
	float dusk = smoothstep(0.0, 0.38, night + 0.24);
	if (m > 4.5) { e *= mix(1.25, 1.0, night); }
	else {
		if (m > 1.5) { e *= 0.22 + 0.78 * smoothstep(0.25, 0.65, sin(TIME * (1.3 + COLOR.a * 0.5) + p * 6.283)); }
		e *= mix(0.50, 1.0, dusk);
	}
	c = COLOR.rgb * e;
}
void fragment() { ALBEDO = c; }
