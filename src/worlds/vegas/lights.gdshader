shader_type spatial;
render_mode world_vertex_coords, unshaded, blend_add, depth_draw_never, fog_disabled, shadows_disabled, cull_disabled;
// Every lamp of the valley as one draw of points. COLOR.rgb = colour; CUSTOM0 = path xyz, rate or phase;
// CUSTOM1 = (kind, power). Kinds: 0 street lamp, 1 traffic, 2 sign, 3 red beacon.
#include "far.gdshaderinc"
varying flat vec3 col;

void vertex() {
	vec3 p = VERTEX;
	vec3 c = COLOR.rgb * CUSTOM1.y;
	float kind = CUSTOM1.x;
	float ph = CUSTOM0.w;
	float power = 1.0;
	float from = 520.0;
	if (kind > 0.5 && kind < 1.5) {
		float t = fract(floor(ph) * 0.3719 + TIME * fract(ph));
		p += CUSTOM0.xyz * t;
		float toward = dot(normalize(CUSTOM0.xyz), normalize(CAMERA_POSITION_WORLD - p));
		c *= mix(vec3(1.0, 0.05, 0.02) * 0.55, vec3(1.0, 0.93, 0.80) * (0.5 + 1.7 * max(toward, 0.0)), smoothstep(-0.15, 0.15, toward));
		power = smoothstep(0.0, 0.03, t) * smoothstep(1.0, 0.97, t);
		from = 900.0;
	} else if (kind > 1.5 && kind < 2.5) {
		power = 0.75 + 0.35 * sin(TIME * (0.6 + 2.0 * fract(ph * 7.0)) + ph * 40.0);
		from = 1500.0;
	} else if (kind > 2.5) {
		power = 0.08 + smoothstep(0.35, 0.85, 0.5 + 0.5 * sin(6.2832 * (ph + TIME * (0.45 + 0.1 * ph))));
		from = 1200.0;
	}
	float d = distance(p, CAMERA_POSITION_WORLD);
	power *= smoothstep(from, from * 1.7, d) * smoothstep(0.1 + fract(ph * 3.0) * 0.4, 0.25 + fract(ph * 3.0) * 0.4, night);
	// Seen edge-on, thousands of lamps share a few pixels: let the signs lead there and keep the lamps warm.
	if (kind < 0.5) {
		float edge_on = smoothstep(4000.0, 14000.0, d) * smoothstep(0.10, 0.02, (CAMERA_POSITION_WORLD.y - p.y) / d);
		power *= 1.0 - 0.72 * edge_on;
		c = mix(c, c * vec3(1.15, 0.80, 0.50), edge_on);
	}
	// Warm air over the desert makes the far lights boil a little.
	float tw = smoothstep(2500.0, 16000.0, d) * 0.45;
	power *= 1.0 - tw * (0.5 + 0.5 * sin(TIME * (2.5 + 4.0 * fract(ph * 9.7)) + ph * 61.0));
	p.y += shimmer(p, d) * d - drop(d);
	float flux = power * pow(3000.0 / max(d, 150.0), 1.1) * exp(-d / 42000.0);
	float unit = VIEWPORT_SIZE.y / 1340.0;
	float want = 2.0 * unit * sqrt(flux);
	float size = clamp(want, 1.6, 9.0 * unit);
	float level = min(want / size, 1.0);
	level *= level;
	col = mix(c, c * vec3(1.05, 0.80, 0.58), 1.0 - exp(-d / 45000.0)) * level * 4.5;
	VERTEX = p;
	POSITION = beyond(PROJECTION_MATRIX * VIEW_MATRIX * vec4(p, 1.0));
	POINT_SIZE = size * 2.2;
	if (level * power < 0.004) { POSITION = vec4(2.0, 2.0, 2.0, 0.0); }
}

void fragment() {
	vec2 q = POINT_COORD * 2.0 - 1.0;
	ALBEDO = col * max(exp(-dot(q, q) * 4.5) - 0.011, 0.0);
}
