shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// Lamp sprites. VERTEX centre, UV corner, UV2 (radius m, mode + phase), COLOR rgb + energy / 40.
// A lamp is never drawn smaller than about 1.3 px in radius; below that it dims instead, but slowly, so skylines keep their lights.
global uniform float night;
varying flat vec3 c;
varying vec2 q;
void vertex() {
	q = UV;
	vec4 v = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	float px = -v.z * 2.0 / (PROJECTION_MATRIX[1][1] * VIEWPORT_SIZE.y);   // metres per pixel
	px = abs(px);
	float r = max(UV2.x * 2.6, px * 1.3);
	float m = floor(UV2.y), p = fract(UV2.y), e = COLOR.a * 40.0;
	if (m > 2.5) { e *= mix(0.22, 1.0, smoothstep(0.35, 0.65, fract(p * 8.0 - TIME * 0.75))); }
	else if (m > 1.5) { e *= 0.04 + 0.96 * smoothstep(0.28, 0.64, sin(TIME * (1.6 + 0.8 * p) + p * 40.0)); }
	else if (m > 0.5) { e *= 0.84 + 0.16 * sin(TIME * 3.6 + p * 45.0); }
	e *= pow(clamp(UV2.x * 2.6 / r, 0.0, 1.0), 0.72) * exp(v.z * 0.000065);
	float dusk = smoothstep(0.06, 0.72, night);
	c = COLOR.rgb * e * mix(m > 1.5 && m < 2.5 ? 0.5 : 0.06, 1.0, dusk);
	v.xy += UV * r;
	v.z += UV2.x * 1.5;                                                   // clear of the surface it sits on
	POSITION = PROJECTION_MATRIX * v;
}
void fragment() {
	float d = dot(q, q);
	ALBEDO = c * (smoothstep(0.24, 0.08, d) * 1.04 + 0.30 * pow(max(1.0 - d, 0.0), 2.6));
	ALPHA = 1.0;
}
