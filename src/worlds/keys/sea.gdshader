shader_type spatial;
// Keys water: pale over sand, turquoise on the flats, teal in the channels, deep blue past the reef.
// Depth and seagrass come from shore.png (40 m a pixel). COLOR.a < 1 marks the water's edge (RouteTerrain's shallows mesh).
#include "res://src/atmosphere/shaders/common.gdshaderinc"
#include "clouds.gdshaderinc"
uniform sampler2D waves_tex : filter_linear_mipmap_anisotropic, repeat_enable; // RG normal, B height, A foam noise
uniform sampler2D shore_tex : filter_linear_mipmap, repeat_disable;            // R sqrt(depth / 40 m), G seagrass
uniform vec4 shore_rect;                                                       // Map x, z, width, height in metres.
uniform vec2 map_origin;
uniform float calm = 0.75;
varying vec2 wp;
varying vec2 sp;

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wp = w.xz + world_origin.xy;
	sp = (w.xz + map_origin - shore_rect.xy) / shore_rect.zw;
}

vec3 water_colour(float d) {
	vec3 c = mix(vec3(0.47, 0.42, 0.28), vec3(0.19, 0.39, 0.29), smoothstep(0.05, 0.6, d));
	c = mix(c, vec3(0.024, 0.285, 0.262), smoothstep(0.4, 1.6, d));
	c = mix(c, vec3(0.004, 0.155, 0.205), smoothstep(1.4, 3.6, d));
	c = mix(c, vec3(0.002, 0.066, 0.145), smoothstep(3.2, 7.0, d));
	return mix(c, vec3(0.001, 0.016, 0.062), smoothstep(7.0, 24.0, d));
}

void fragment() {
	vec2 p = wp;
	float f = max(length(dFdx(p)), length(dFdy(p)));
	float dist = length(VERTEX);
	vec4 a = texture(waves_tex, p / 256.0 + vec2(TIME * 0.016, TIME * 0.005));
	vec4 b = texture(waves_tex, p.yx / 64.0 + vec2(TIME * 0.030, -TIME * 0.012) + 0.3);
	vec4 c = texture(waves_tex, p / 16.0 + vec2(TIME * 0.060, TIME * 0.033) + 0.7);
	vec4 d = texture(waves_tex, p.yx / 4.0 + vec2(-TIME * 0.10, TIME * 0.12));
	vec4 big = texture(noise_tex, p / 1024.0);
	vec4 mid = texture(noise_tex, p / 256.0 + 0.19);
	vec4 fine = texture(noise_tex, p / 32.0);

	// What lies underneath.
	vec2 warp = (vec2(mid.r, big.r) - 0.5) * 130.0 + (vec2(fine.r, mid.g) - 0.5) * 34.0;
	vec4 s = texture(shore_tex, sp + warp / shore_rect.zw);
	float depth = s.r * s.r * 40.0;
	depth *= 0.72 + 0.56 * mid.r;
	float edge = 1.0 - COLOR.a;
	depth = mix(depth, min(depth, 1.25), smoothstep(0.0, 0.35, edge));
	depth = mix(depth, 0.10, smoothstep(0.35, 1.0, edge));
	vec3 col = water_colour(depth);
	float weed = smoothstep(0.30, 0.62, s.g * 0.85 + (fine.g - 0.5) * 0.55 + (mid.g - 0.5) * 0.5) * smoothstep(0.35, 0.8, depth) * smoothstep(9.0, 4.0, depth);
	col = mix(col, vec3(0.012, 0.050, 0.034) + col * 0.12, weed * mix(0.85, 0.5, smoothstep(1.0, 5.0, depth)));
	// Sunlight netted on the sand.
	float net = pow(1.0 - abs(texture(waves_tex, p / 7.0 + vec2(TIME * 0.03, 0.0)).b - texture(waves_tex, p.yx / 6.0 - vec2(TIME * 0.025, 0.1)).b), 9.0);
	col *= 1.0 + 0.55 * net * smoothstep(3.0, 0.6, depth) * smoothstep(0.35, 0.02, f) * (1.0 - night);

	// Surface. Lee shores and flats are calmer.
	float gust = texture(noise_tex, p / 2048.0 + TIME * 0.0011).r;
	float amp = calm * mix(0.40, 1.10, gust) * mix(0.55, 1.0, smoothstep(0.3, 4.0, depth)) * (1.0 + 0.7 * rain_amount);
	vec2 q = (a.rg - 0.5) * 0.26 + (b.gr - 0.5) * 0.32 + (c.rg - 0.5) * 0.32 + (d.gr - 0.5) * 0.24;
	q *= amp;
	if (rain_amount > 0.01 && dist < 50.0) {
		q += rain_rings(p, TIME) * 0.2 * rain_amount * (1.0 - smoothstep(20.0, 50.0, dist));
	}
	vec3 v = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	float graze = 1.0 - smoothstep(0.0, 0.35, abs(v.y));
	q *= mix(1.0, 0.45, graze);
	vec3 n = normalize(vec3(q.x, 1.0, q.y));
	float lost = smoothstep(0.05, 6.0, f);
	float h = a.b * 0.5 + b.b * 0.3 + c.b * 0.2;
	col *= 0.86 + 0.34 * smoothstep(0.25, 0.65, h);

	// Foam: a broken line at the water's edge, rare caps in the open.
	float caps = smoothstep(0.56, 0.68, h + (b.a - 0.5) * 0.18) * smoothstep(0.55, 0.85, gust) * smoothstep(3.0, 7.0, depth) * (0.35 + 0.65 * d.a);
	float lap = 0.90 + 0.05 * sin(TIME * 0.7 + mid.r * 25.0) + (c.a - 0.5) * 0.12;
	float foam = clamp(caps * 0.5 + smoothstep(lap - 0.03, lap + 0.04, edge) * 0.55, 0.0, 1.0);
	col = mix(col, vec3(0.80, 0.84, 0.84), foam);

	// The tall clouds stand in the water too, stretched by the ripples.
	vec3 r = reflect(-v, normalize(vec3(q.x * 1.3, 1.0, q.y * 1.3)));
	r.y = abs(r.y);
	float fres = 0.02 + 0.52 * pow(1.0 - clamp(dot(v, n), 0.0, 1.0), 5.0);
	vec4 cl = far_clouds(normalize(r), mix(2.0, 4.5, lost));
	vec3 e = max(cl.rgb - c_horizon * 0.55, vec3(0.0)) * cl.a * fres * 1.1;

	// Moon road, and sparks on the crests.
	float m = max(dot(r, moon_dir), 0.0);
	float moon = night * smoothstep(0.0, 0.12, moon_dir.y) * (1.0 - overcast);
	float spark = smoothstep(0.52, 0.80, d.b * 0.5 + c.b * 0.5) * smoothstep(1.2, 0.05, f);
	e += vec3(0.62, 0.72, 1.0) * moon * (pow(m, 140.0) * 0.30 * (1.0 + 5.0 * spark) + pow(m, 14.0) * 0.012);

	// Phosphorescence where the sea is stirred.
	float stir = smoothstep(0.50, 0.72, c.b * 0.55 + b.b * 0.45) * smoothstep(0.42, 0.75, mid.g * 0.5 + big.g * 0.5 + edge * 0.25);
	float glint = smoothstep(0.62, 0.95, d.a) * 0.8 + 0.2;
	e += vec3(0.02, 0.46, 0.55) * night * stir * glint * (0.10 + 0.5 * edge) * smoothstep(320.0, 25.0, dist);

	ALBEDO = col;
	EMISSION = e;
	ROUGHNESS = clamp(mix(0.05, 0.16, lost) + 0.6 * foam, 0.03, 0.9);
	SPECULAR = mix(0.30, 0.24, smoothstep(2.0, 0.3, depth));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
}
