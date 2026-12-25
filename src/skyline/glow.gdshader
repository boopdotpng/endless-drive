shader_type spatial;
render_mode world_vertex_coords, unshaded, blend_add, depth_draw_never, fog_disabled, shadows_disabled, cull_disabled;
// Domes of city light on haze and cloud base. VERTEX = city centre, UV = corner, COLOR = tint, CUSTOM0 = radius m, height m, strength, seed.
#include "skyline.gdshaderinc"
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform float cloud = 0.0;
varying vec2 q;
varying flat vec4 col;
varying flat float seed;
varying flat float above; // 1 when looked down on, so the dome has no hard foot on the ground.

void vertex() {
	vec3 to = VERTEX - CAMERA_POSITION_WORLD;
	to.y = 0.0;
	float d = length(to);
	vec3 dir = to / max(d, 1.0);
	float r = CUSTOM0.x;
	q = vec2(UV.x * 1.9, mix(-0.05, 2.6, UV.y));
	// Stays a dome seen from outside: from within, the air is evenly lit and the sky does the work.
	float inside = smoothstep(0.25 * r, 1.3 * r, d);
	col = vec4(COLOR.rgb, CUSTOM0.z * inside * exp(-d / 75000.0) * night * sqrt(night) * fade * mix(1.0, music_breathe(), 0.25));
	seed = CUSTOM0.w;
	above = smoothstep(0.004, 0.035, (CAMERA_POSITION_WORLD.y - VERTEX.y) / max(d, 100.0));
	float back = max(d, 100.0) + r * 0.25;
	vec3 p = CAMERA_POSITION_WORLD + dir * back;
	p.y = VERTEX.y - drop(d);
	p += vec3(-dir.z, 0.0, dir.x) * q.x * r + vec3(0.0, q.y * CUSTOM0.y, 0.0);
	VERTEX = p;
	POSITION = beyond(PROJECTION_MATRIX * VIEW_MATRIX * vec4(p, 1.0));
}

void fragment() {
	float v = max(q.y, 0.0);
	float n = texture(noise_tex, vec2(q.x * 0.10 + seed, q.y * 0.22 + TIME * 0.0004)).r;
	float n2 = texture(noise_tex, vec2(q.x * 0.045 + seed * 3.0 + TIME * 0.0003, q.y * 0.16)).r;
	float side = exp(-q.x * q.x * (1.6 + 0.9 * v));
	float g = side * (0.75 * exp(-v * 2.4) + 0.85 * exp(-v * 9.0));
	g *= 0.75 + 0.5 * n;
	// The cloud base catches the light in long patches.
	g += side * mix(0.05, 0.36, cloud) * smoothstep(0.35, 0.85, n2) * exp(-pow((v - 0.95) * 2.2, 2.0));
	g *= smoothstep(1.9, 1.2, abs(q.x)) * smoothstep(2.6, 1.6, q.y) * smoothstep(-0.05, 0.0, q.y);
	g *= mix(1.0, smoothstep(0.0, 0.35, v), above);
	vec3 c = mix(col.rgb, col.rgb * vec3(1.0, 0.62, 0.42), clamp(v * 0.7, 0.0, 1.0));
	ALBEDO = max(c * g * col.a + (ign(FRAGCOORD.xy) - 0.5) * 0.0016 * step(0.002, g * col.a), 0.0);
}
