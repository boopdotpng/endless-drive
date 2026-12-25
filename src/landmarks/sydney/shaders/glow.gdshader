shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
// Emissive landmark quads: Opera House shell mouth glow, Sydney Tower turret windows, Luna Park carnival glow.
global uniform float night;
varying flat vec3 c;
void vertex() {
	float e = UV.x, m = UV.y, p = UV2.x;
	if (m > 5.5) { e *= night * (0.45 + 0.55 * smoothstep(-0.6, 1.0, sin(p * 6.283 - TIME * 0.14) + 0.5 * sin(p * 12.56 + TIME * 0.22))); }
	else if (m > 4.5) { e *= mix(1.2, 1.0, night); }
	else {
		if (m > 3.5) { e *= mix(0.15, 1.0, smoothstep(0.0, 0.06, sin(TIME * 0.8 + p * 6.283) * 0.5 + 0.35)); }
		else if (m > 2.5) { e *= mix(0.35, 1.0, step(0.5, fract(p - TIME * 0.9))); }
		else if (m > 1.5) { e *= 0.05 + 0.95 * smoothstep(0.35, 0.6, sin(TIME * (1.8 + COLOR.a) + p * 6.283)); }
		else if (m > 0.5) { e *= 0.65 + 0.35 * step(0.2, fract(sin(floor(TIME * 11.0 + COLOR.a * 50.0 + p * 9.0) * 12.9898) * 43758.5)); }
		e *= mix(0.30, 1.0, night);
	}
	c = COLOR.rgb * e;
}
void fragment() { ALBEDO = c; }
