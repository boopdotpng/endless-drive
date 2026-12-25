shader_type spatial;
render_mode cull_disabled, shadows_disabled, depth_draw_never, blend_mix;
// One jet: crossed cards of unit height, UV.y 0 at the water. Custom: x index 0..1, y group, z random.
global uniform float night;
global uniform float music_active;
global uniform float music_level;
global uniform float music_bass;
global uniform float music_mid;
global uniform float music_treble;
uniform float show = 1.0;
varying flat vec4 c;
varying flat float high;
void vertex() {
	c = INSTANCE_CUSTOM;
	float t = TIME * 0.16;
	float g = floor(c.y + 0.5);
	// Slow figures that overlap: a travelling swell, a breathing whole, rings that answer each other.
	float swell = 0.5 + 0.5 * sin(t * 2.6 - c.x * 9.0 * (mod(g, 2.0) * 2.0 - 1.0));
	float breath = 0.5 + 0.5 * sin(t * 1.1 + g * 1.3);
	float band = g < 1.5 ? music_mid : (g < 3.5 ? music_treble : music_bass);
	float tune = mix(0.55, 0.25 + 0.75 * clamp(0.5 * band + 0.5 * music_level, 0.0, 1.0), music_active);
	float top = g < 1.5 ? 36.0 : (g < 3.5 ? 24.0 : 85.0);
	high = max(top * mix(swell, breath, 0.45) * tune * show, 0.02);
	float w = (0.40 + 0.022 * high) * (0.45 + 1.1 * UV.y * (1.0 - 0.55 * UV.y));
	VERTEX = vec3(VERTEX.x * w, VERTEX.y * high, VERTEX.z * w);
	VERTEX.x += 0.02 * high * UV.y * UV.y * sin(TIME * 0.4);
}
void fragment() {
	float x = abs(UV.x - 0.5) * 2.0;
	float s = fract(sin(floor(UV.x * 9.0) * 91.7 + c.z * 50.0) * 437.0);
	float fall = 0.55 + 0.45 * sin((UV.y * high * 0.9 - TIME * (5.0 + 3.0 * s)) * 1.7 + s * 6.0);
	float a = pow(1.0 - x * x, 1.6) * mix(1.0, 0.35, UV.y) * mix(0.7, 1.0, fall) * smoothstep(1.0, 0.55, UV.y + 0.12 * fall * x);
	ALBEDO = vec3(0.80, 0.88, 0.95);
	EMISSION = mix(vec3(1.0, 0.80, 0.52), vec3(0.75, 0.88, 1.0), step(3.5, c.y)) * night * (2.6 * exp(-UV.y * high * 0.040) + 0.25);
	ROUGHNESS = 0.6;
	ALPHA = clamp(a, 0.0, 1.0) * smoothstep(0.0, 0.05, UV.y) * 0.85 * smoothstep(0.02, 0.4, high);
}
