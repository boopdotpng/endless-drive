shader_type spatial;
render_mode world_vertex_coords, fog_disabled, shadows_disabled, specular_disabled;
// Desert floor, mountains and far suburbs. COLOR.rgb = albedo.
#include "far.gdshaderinc"
uniform sampler2D noise_tex : filter_linear_mipmap_anisotropic, repeat_enable;
global uniform vec4 world_origin;
varying vec3 wp;

void vertex() {
	float d = distance(VERTEX, CAMERA_POSITION_WORLD);
	wp = VERTEX;
	VERTEX.y += shimmer(VERTEX, d) * d - drop(d);
	POSITION = beyond(PROJECTION_MATRIX * VIEW_MATRIX * vec4(VERTEX, 1.0));
}

void fragment() {
	vec3 to = wp - CAMERA_POSITION_WORLD;
	float d = length(to);
	vec2 q = wp.xz + world_origin.xy;
	vec4 a = texture(noise_tex, q / 2048.0);
	vec4 b = texture(noise_tex, q / 256.0);
	vec3 base = COLOR.rgb * COLOR.rgb * (0.62 + 0.5 * a.r + 0.35 * (b.g - 0.5) * exp(-d / 6000.0));
	float veil = 1.0 - exp(-d / mix(clear_m, clear_m * 0.62, night) * (0.45 + 0.55 * exp(-max(wp.y - 150.0, 0.0) / 420.0)));
	// The city lights the ground around it, and the near faces of the hills.
	float g = distance(wp.xz, glow_at.xz);
	vec3 n = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	float lit = exp(-g / 5200.0) * (0.35 + 0.65 * max(dot(n, normalize(glow_at + vec3(0.0, 900.0, 0.0) - wp)), 0.0));
	ALBEDO = base * (1.0 - veil);
	EMISSION = air(to) * veil * mix(1.0, 0.62, night) + base * vec3(1.0, 0.72, 0.45) * lit * 0.09 * night;
	ROUGHNESS = 0.95;
}
