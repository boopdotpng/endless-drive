shader_type spatial;
render_mode world_vertex_coords, unshaded, blend_add, depth_draw_never, fog_disabled, shadows_disabled, cull_disabled;
// The dome of light over the valley and the beam from the pyramid. VERTEX = foot of the glow, UV = corner,
// COLOR = tint, CUSTOM0 = radius, height, strength, kind (0 dome, 1 beam).
#include "far.gdshaderinc"
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
varying vec2 q;
varying flat vec4 col;
varying flat float kind;

void vertex() {
	vec3 foot = VERTEX;
	vec3 to = foot - CAMERA_POSITION_WORLD;
	to.y = 0.0;
	float d = max(length(to), 1.0);
	vec3 dir = to / d;
	vec3 side = vec3(-dir.z, 0.0, dir.x);
	kind = CUSTOM0.w;
	float r = CUSTOM0.x;
	vec3 p;
	if (kind < 0.5) {
		q = vec2(UV.x * 1.9, mix(-0.4, 2.6, UV.y));
		// Seen from outside; within, the sky shader's own city light takes over.
		col = vec4(COLOR.rgb, CUSTOM0.z * smoothstep(0.35 * r, 1.4 * r, d) * exp(-d / 70000.0) * night);
		p = CAMERA_POSITION_WORLD + dir * (max(d, 100.0) + r * 0.25);
		p.y = foot.y - drop(d);
		p += side * q.x * r + vec3(0.0, q.y * CUSTOM0.y, 0.0);
	} else {
		q = vec2(UV.x, UV.y);
		float wide = max(mix(r, r * 3.4, UV.y), d * 0.0011); // Never thinner than a pixel or two.
		col = vec4(COLOR.rgb, CUSTOM0.z * night * smoothstep(5800.0, 8300.0, d) * mix(1.0, 0.55, smoothstep(8000.0, 40000.0, d)));
		p = foot + side * UV.x * wide + vec3(0.0, UV.y * CUSTOM0.y - drop(d), 0.0);
	}
	VERTEX = p;
	POSITION = beyond(PROJECTION_MATRIX * VIEW_MATRIX * vec4(p, 1.0));
}

void fragment() {
	float g;
	vec3 c = col.rgb;
	if (kind < 0.5) {
		float v = max(q.y, 0.0);
		float n = texture(noise_tex, vec2(q.x * 0.10, q.y * 0.22 + TIME * 0.0004)).r;
		g = exp(-q.x * q.x * (1.6 + 0.9 * v)) * (0.62 * exp(-v * 2.3) + 1.0 * exp(-v * 8.5));
		g *= (0.8 + 0.4 * n) * smoothstep(1.9, 1.2, abs(q.x)) * smoothstep(2.6, 1.6, q.y) * smoothstep(-0.4, 0.0, q.y);
		c *= mix(vec3(1.0), vec3(0.95, 0.66, 0.60), clamp(v * 0.6, 0.0, 1.0));
	} else {
		float x = q.x * q.x;
		float n = texture(noise_tex, vec2(q.y * 1.5 - TIME * 0.004, 0.37)).r;
		g = (exp(-x * 9.0) + 0.25 * exp(-x * 2.5)) * (1.0 - x) * (0.75 + 0.5 * n) * exp(-q.y * 2.6) * smoothstep(1.0, 0.7, q.y);
	}
	float dither = fract(52.98 * fract(dot(FRAGCOORD.xy, vec2(0.0671, 0.00584)))) - 0.5;
	ALBEDO = max(c * g * col.a + dither * 0.003 * step(0.002, g * col.a), 0.0);
}
