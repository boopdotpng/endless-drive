shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
// COLOR rgb + seed, UV (energy, mode), UV2 (phase, -). Modes: 0 steady, 1 flicker, 2 beacon, 3 chase, 4 slow on/off, 5 day and night, 6 a slow drift of light.
global uniform float night;
varying flat vec3 c;
void vertex() {
	float e = UV.x, m = UV.y, p = UV2.x;
	if (m > 5.5) { e *= night * (0.4 + 0.6 * smoothstep(-0.6, 1.0, sin(p * 6.283 - TIME * 0.11) + 0.6 * sin(p * 18.85 + COLOR.b * 5.0 + TIME * 0.17))); }
	else if (m > 4.5) { e *= mix(1.6, 1.0, night); }
	else {
		if (m > 3.5) { e *= mix(0.08, 1.0, smoothstep(0.0, 0.04, sin(TIME * 0.9 + p * 6.283) * 0.5 + 0.3)); }
		else if (m > 2.5) { e *= mix(0.25, 1.0, step(0.5, fract(p - TIME * 1.6))); }
		else if (m > 1.5) { e *= 0.04 + 0.96 * smoothstep(0.35, 0.6, sin(TIME * (2.0 + COLOR.a) + p * 6.283)); }
		else if (m > 0.5) { e *= 0.55 + 0.45 * step(0.2, fract(sin(floor(TIME * 13.0 + COLOR.a * 50.0 + p * 9.0) * 12.9898) * 43758.5)); }
		e *= mix(0.32, 1.0, night);
	}
	c = COLOR.rgb * e;
}
void fragment() { ALBEDO = c; }
