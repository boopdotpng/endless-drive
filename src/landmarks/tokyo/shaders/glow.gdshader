shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
// COLOR rgb + seed, UV (energy, mode), UV2 (phase, -). Modes: 0 steady, 1 flicker, 2 beacon, 3 chase, 4 slow on/off, 5 day and night.
global uniform float night;
varying flat vec3 c;
void vertex() {
	float e = UV.x, m = UV.y, p = UV2.x;
	float dusk = smoothstep(0.05, 0.72, night);
	if (m > 4.5) { e *= mix(1.5, 1.0, dusk); }
	else {
		if (m > 3.5) { e *= mix(0.16, 1.0, smoothstep(0.0, 0.08, sin(TIME * 0.85 + p * 6.283) * 0.5 + 0.3)); }
		else if (m > 2.5) { e *= mix(0.32, 1.0, smoothstep(0.38, 0.62, fract(p - TIME * 0.75))); }
		else if (m > 1.5) { e *= 0.06 + 0.94 * smoothstep(0.32, 0.62, sin(TIME * (1.7 + COLOR.a * 0.6) + p * 6.283)); }
		else if (m > 0.5) { e *= 0.82 + 0.18 * sin(TIME * 3.8 + COLOR.a * 31.0 + p * 11.0); }
		e *= mix(0.28, 1.0, dusk);
	}
	c = COLOR.rgb * e;
}
void fragment() { ALBEDO = c; }
