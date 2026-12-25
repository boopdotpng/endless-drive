shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled, depth_draw_never;
// Mount Fuji, 98 km away: always at the horizon in its true direction, drawn just in front of the sky.
// VERTEX = unit direction to the ridge; COLOR.r 0 rock .. 1 snow; COLOR.a 0 at the hazy foot .. 1 up high.
global uniform float night;
global uniform float rain_amount;
global uniform float wetness;
uniform float strength = 1.0;
varying vec3 dir;
void vertex() {
	vec4 v = VIEW_MATRIX * vec4(VERTEX, 0.0);
	vec4 p = PROJECTION_MATRIX * vec4(v.xyz * 1000.0, 1.0);
	p.z = p.w * 1e-7;
	POSITION = p;
}
void fragment() {
	// Clear dusk and dawn show it best; by day it is a pale ghost, at night it is gone.
	float dusk = smoothstep(0.02, 0.30, night) * smoothstep(1.0, 0.72, night);
	float seen = mix(0.20 * (1.0 - smoothstep(0.0, 0.3, night)), 0.80, dusk);
	seen *= 1.0 - smoothstep(0.02, 0.25, rain_amount);
	vec3 rock = mix(vec3(0.30, 0.38, 0.52), vec3(0.055, 0.050, 0.105), dusk);
	vec3 snow = mix(vec3(0.80, 0.86, 0.95), vec3(0.16, 0.12, 0.20), dusk);
	ALBEDO = mix(rock, snow, COLOR.r);
	ALPHA = seen * COLOR.a * strength;
}
