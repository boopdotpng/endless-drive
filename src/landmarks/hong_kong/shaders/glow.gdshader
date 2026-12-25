shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
// Emissive landmark quads: Bank of China X-bracing, IFC2 fins, Central Plaza spire, The Center neon rims, Cantonese signs.
global uniform float night;
varying flat vec3 c;
void vertex() {
	float e = UV.x, m = UV.y, p = UV2.x;
	if (m > 5.5) { // gentle slow breathing harbour light show (< 0.25 Hz)
		e *= mix(0.22, 1.0, night) * (0.62 + 0.38 * smoothstep(-0.6, 1.0, sin(p * 6.283 - TIME * 0.18)));
	} else if (m > 4.5) { // always bright (neon street signs readable at dusk & midnight)
		e *= mix(0.65, 1.15, night);
	} else {
		if (m > 3.5) { e *= mix(0.25, 1.0, smoothstep(0.0, 0.08, sin(TIME * 0.7 + p * 6.283) * 0.5 + 0.35)); }
		else if (m > 2.5) { e *= mix(0.45, 1.0, step(0.5, fract(p - TIME * 0.65))); }
		else if (m > 1.5) { e *= 0.15 + 0.85 * smoothstep(0.35, 0.65, sin(TIME * (1.2 + COLOR.a * 0.5) + p * 6.283)); }
		else if (m > 0.5) { e *= 0.72 + 0.28 * smoothstep(0.0, 0.4, sin(TIME * 0.9 + p * 6.283)); }
		e *= mix(0.30, 1.05, night);
	}
	c = COLOR.rgb * e;
}
void fragment() { ALBEDO = c; }
