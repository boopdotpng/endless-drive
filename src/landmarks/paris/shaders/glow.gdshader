shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
// Emissive landmark quads: Notre-Dame Rose Window, Eternal Flame, Eiffel golden deck bands, reflective fountain glow.
// All animation strictly < 1 Hz (calm breathing / slow wave).
global uniform float night;
varying flat vec3 c;
void vertex() {
	float e = UV.x, m = UV.y, p = UV2.x;
	if (m > 4.5) {
		// Always gently visible day & night (stained glass / golden accents)
		e *= mix(0.65, 1.0, night);
	} else if (m > 2.5) {
		// Calm eternal flame breath (~0.55 Hz)
		e *= mix(0.45, 1.0, night) * (0.78 + 0.22 * sin(TIME * 3.4 + p * 6.283));
	} else if (m > 1.5) {
		// Slow aviation / lantern pulse (~0.35 Hz)
		e *= (0.12 + 0.88 * smoothstep(0.25, 0.65, sin(TIME * 2.1 + p * 6.283))) * mix(0.25, 1.0, night);
	} else {
		e *= mix(0.22, 1.0, night);
	}
	c = COLOR.rgb * e;
}
void fragment() { ALBEDO = c; }
