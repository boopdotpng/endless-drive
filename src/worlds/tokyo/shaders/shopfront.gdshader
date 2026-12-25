shader_type spatial;
render_mode shadows_disabled;
// Lit ground floors: UV 0..1 over the window, COLOR.rgb light, COLOR.a = energy / 16.
#include "res://src/atmosphere/shaders/common.gdshaderinc"
varying flat float seed;
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz + vec3(world_origin.x, 0.0, world_origin.y); seed = COLOR.a * 37.0 + COLOR.b * 11.0; }
void fragment() {
	vec2 p = vec2(dot(wp.xz, normalize(vec2(dFdx(wp.x), dFdx(wp.z)) + 1e-5)), wp.y);
	float across = UV.x;
	float mull = smoothstep(0.0, 0.03, abs(fract(across * 4.0 + 0.5) - 0.5) / 4.0 * 2.0);
	float shelf = step(0.25, fract(UV.y * 5.0 + 0.1)) * step(0.12, UV.y);
	float goods = hash12(floor(vec2(across * 46.0, UV.y * 5.0)) + seed);
	vec3 stuff = mix(COLOR.rgb, vec3(goods, fract(goods * 7.3), fract(goods * 3.1)), 0.42 * step(UV.y, 0.62));
	float person = smoothstep(0.035, 0.028, abs(across - fract(seed * 5.7) * 0.8 - 0.1)) * step(UV.y, 0.68);
	float v = mix(0.35, 1.0, shelf) * mix(0.55, 1.15, UV.y) * mix(0.10, 1.0, mull) * (1.0 - 0.9 * person);
	ALBEDO = vec3(0.03);
	EMISSION = stuff * v * COLOR.a * 16.0 * mix(0.3, 1.0, night);
	ROUGHNESS = 0.12;
}
