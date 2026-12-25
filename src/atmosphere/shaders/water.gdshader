shader_type spatial;
// Opaque, never displaced, so shorelines stay put. Optional COLOR.a < 1 adds surf foam (white when absent).
#include "common.gdshaderinc"
uniform sampler2D waves_tex : filter_linear_mipmap_anisotropic, repeat_enable; // RG normal, B height, A foam noise
varying vec3 wp;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz + vec3(world_origin.x, 0.0, world_origin.y);
}

void fragment() {
	vec2 p = wp.xz;
	float f = max(length(dFdx(p)), length(dFdy(p)));
	vec4 a = texture(waves_tex, p / 256.0 + vec2(TIME * 0.022, TIME * 0.006));
	vec4 b = texture(waves_tex, p.yx / 64.0 + vec2(TIME * 0.045, -TIME * 0.017) + 0.3);
	vec4 c = texture(waves_tex, p / 16.0 + vec2(TIME * 0.075, TIME * 0.041) + 0.7);
	vec4 d = texture(waves_tex, p.yx / 4.0 + vec2(-TIME * 0.11, TIME * 0.13));
	float gust = texture(noise_tex, p / 1024.0 + TIME * 0.0015).r;
	float amp = mix(0.55, 1.15, gust) * (1.0 + 0.6 * rain_amount);
	vec2 s = (a.rg - 0.5) * 0.30 + (b.gr - 0.5) * 0.34 + (c.rg - 0.5) * 0.30 + (d.gr - 0.5) * 0.22;
	s *= amp;
	float dist = length(VERTEX);
	if (rain_amount > 0.01 && dist < 50.0) {
		s += rain_rings(p, TIME) * 0.2 * rain_amount * (1.0 - smoothstep(20.0, 50.0, dist));
	}
	// Near grazing, tall slopes would reflect below the horizon: flatten them and widen the lobe instead.
	vec3 v = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	float graze = 1.0 - smoothstep(0.0, 0.35, abs(v.y));
	s *= mix(1.0, 0.45, graze);
	vec3 n = normalize(vec3(s.x, 1.0, s.y));
	float lost = smoothstep(0.05, 6.0, f);
	float h = a.b * 0.5 + b.b * 0.3 + c.b * 0.2;

	vec3 col = mix(vec3(0.004, 0.020, 0.030), vec3(0.012, 0.075, 0.080), smoothstep(0.22, 0.60, h) * 0.8);
	float caps = smoothstep(0.50, 0.66, h + (b.a - 0.5) * 0.18) * smoothstep(0.45, 0.8, gust) * (0.35 + 0.65 * d.a);
	float surf = (1.0 - COLOR.a) * smoothstep(0.25, 0.7, b.a * 0.6 + c.a * 0.6 + (1.0 - COLOR.a) * 0.5 - 0.3);
	float foam = clamp(caps * 0.6 + surf, 0.0, 1.0);
	ALBEDO = mix(col, vec3(0.62, 0.66, 0.68), foam);
	ROUGHNESS = clamp(mix(0.05, 0.17, lost) + 0.6 * foam, 0.03, 0.9);
	SPECULAR = 0.32;
	if (night > 0.02 && moon_dir_g.w > 0.01) {
		vec3 L = normalize(moon_dir_g.xyz);
		vec3 H = normalize(L + v);
		float ndh = max(dot(n, H), 0.0);
		float path = pow(ndh, 38.0) * 0.16 + pow(ndh, 280.0) * 1.15 * (0.40 + 0.60 * smoothstep(0.35, 0.72, h));
		float moon_m = moon_dir_g.w * night * (1.0 - foam) * (1.0 - sky_horizon_g.a * 0.85) * exp(-dist * 0.00032);
		EMISSION = vec3(0.76, 0.86, 1.0) * path * moon_m;
	}
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
}
