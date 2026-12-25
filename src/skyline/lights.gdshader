shader_type spatial;
render_mode world_vertex_coords, unshaded, blend_add, depth_draw_never, fog_disabled, shadows_disabled, cull_disabled;
// Every point of light, as point primitives in one draw. COLOR = rgb.
// CUSTOM0 = path xyz (kinds 3 and 6 travel along it; kind 4 turns in its plane), w unused.
// CUSTOM1 = phase 0..1, rate (cycles per second), strength, kind:
// 0 street lamp, 1 red beacon, 2 window or porch, 3 traffic, 4 wheel, 5 slow strobe, 6 aircraft, 7 stadium, 8 shop sign, 9 steady.
#include "skyline.gdshaderinc"
varying flat vec3 col;

void vertex() {
	float ph = CUSTOM1.x;
	float k = CUSTOM1.w;
	float power = CUSTOM1.z;
	vec3 c = COLOR.rgb;
	vec3 p = VERTEX;
	float on = smoothstep(0.15 + ph * 0.55, 0.25 + ph * 0.55, night); // Each lamp has its own light sensor.
	if (k < 0.5) {
	} else if (k < 1.5) {
		float s = 0.5 + 0.5 * sin(TAU * (ph + TIME * CUSTOM1.y));
		power *= 0.10 + 0.90 * smoothstep(0.35, 0.85, s);
		on = mix(0.25, 1.0, night);
	} else if (k < 2.5) {
		on = smoothstep(ph - 0.01, ph + 0.01, home) * smoothstep(0.05, 0.5, night);
	} else if (k < 3.5) {
		float t = fract(ph + TIME * CUSTOM1.y);
		p += CUSTOM0.xyz * t;
		power *= 0.8 * smoothstep(0.0, 0.03, t) * smoothstep(1.0, 0.97, t);
		// White coming, red going, and brightest straight down the road.
		float toward = dot(normalize(CUSTOM0.xyz), normalize(CAMERA_POSITION_WORLD - p));
		c = mix(vec3(1.0, 0.05, 0.02) * 0.55, vec3(1.0, 0.84, 0.58) * (0.6 + 1.6 * max(toward, 0.0)), smoothstep(-0.15, 0.15, toward));
		on = smoothstep(0.1, 0.6, night);
	} else if (k < 4.5) {
		float a = TAU * (ph + TIME * CUSTOM1.y);
		p += CUSTOM0.xyz * cos(a) + vec3(0.0, length(CUSTOM0.xyz) * sin(a), 0.0);
		on *= smoothstep(0.02, 0.10, shop);
		power *= 0.7 + 0.3 * sin(TIME * 0.9 + ph * TAU * 3.0);
	} else if (k < 5.5) {
		float s = fract(ph + TIME * CUSTOM1.y);
		power *= smoothstep(0.0, 0.04, s) * smoothstep(0.22, 0.05, s);
		on = mix(0.35, 1.0, night);
	} else if (k < 6.5) {
		float t = fract(ph + TIME * CUSTOM1.y);
		p += CUSTOM0.xyz * t;
		power *= smoothstep(0.0, 0.05, t) * smoothstep(1.0, 0.985, t);
		// Landing lights point ahead.
		power *= mix(0.25, 1.0, smoothstep(0.4, 1.0, dot(normalize(CUSTOM0.xyz), normalize(CAMERA_POSITION_WORLD - p))));
		on = mix(0.4, 1.0, night);
	} else if (k < 7.5) {
		on = smoothstep(0.35, 0.5, shop) * smoothstep(0.1, 0.4, night);
	} else if (k < 8.5) {
		on *= smoothstep(ph - 0.02, ph + 0.02, shop);
	} else {
		on = 1.0;
	}
	float d = distance(p, CAMERA_POSITION_WORLD);
	// Twinkle grows with the length of air the light crosses.
	float tw = smoothstep(2500.0, 16000.0, d) * 0.32;
	float f = 0.35 + 0.55 * h11(ph * 977.0);
	power *= 1.0 - tw * (0.5 + 0.5 * sin(TAU * TIME * f + ph * 61.0) * sin(TAU * TIME * f * 0.37 + ph * 23.0));
	// Seen along the ground, houses and trees hide most street lights; from height they all show.
	if (k < 0.5 || (k > 1.5 && k < 2.5) || (k > 7.5 && k < 8.5)) {
		float open = mix(0.20, 1.0, smoothstep(0.001, 0.028, (CAMERA_POSITION_WORLD.y - p.y) / d));
		open = mix(1.0, open, smoothstep(1200.0, 4000.0, d));
		power *= smoothstep(0.0, 0.08, open - h11(ph * 3719.0));
	}
	p.y += shimmer(p, d, TIME) * d - drop(d);
	// Falls off more gently than physics, as the eye adapts.
	float flux = power * pow(3200.0 / max(d, 700.0), 1.08) * exp(-d / light_m);
	float unit = VIEWPORT_SIZE.y / 1340.0;
	float want = 1.75 * unit * sqrt(flux);          // Core diameter in pixels at full brightness.
	float size = clamp(want, 1.5, 7.0 * unit);
	float level = min(want / size, 1.0);
	level *= level;
	// Air takes the blue out first.
	c = mix(c, c * vec3(1.05, 0.72, 0.45), 1.0 - exp(-d / 30000.0));
	col = c * on * level * fade * 7.0;
	VERTEX = p;
	POSITION = beyond(PROJECTION_MATRIX * VIEW_MATRIX * vec4(p, 1.0));
	POINT_SIZE = size * 2.2;
	if (on * level < 0.004) {
		POSITION = vec4(2.0, 2.0, 2.0, 0.0); // Out of sight, nothing to draw.
	}
}

void fragment() {
	vec2 q = POINT_COORD * 2.0 - 1.0;
	float r2 = dot(q, q);
	ALBEDO = col * max(exp(-r2 * 5.5) - 0.004, 0.0);
}
