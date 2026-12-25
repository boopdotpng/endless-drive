shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
// Emissive Cape Town landmark accents: Cape Town Stadium glowing shell rim, Green Point Lighthouse lantern,
// Table Mountain Cableway windows & Camps Bay Pavilion warm coastal glow.
global uniform float night;
varying flat vec3 c;
void vertex() {
	float e = UV.x, m = UV.y, p = UV2.x;
	float dusk = smoothstep(0.0, 0.4, night + 0.20);
	if (m > 4.5) { e *= mix(1.15, 1.0, night); }
	else {
		if (m > 1.5) { e *= 0.25 + 0.75 * smoothstep(0.25, 0.65, sin(TIME * (1.2 + COLOR.a * 0.4) + p * 6.283)); }
		e *= mix(0.42, 1.0, dusk);
	}
	c = COLOR.rgb * e;
}
void fragment() { ALBEDO = c; }
