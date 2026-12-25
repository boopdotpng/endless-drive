shader_type spatial;
// World-space ground: grass on flats, soil on banks, rock on steeps.
// Optional COLOR: rgb tint, alpha < 1 blends to beach sand (white when absent).
#include "common.gdshaderinc"
uniform sampler2D waves_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D asphalt_pbr_tex : filter_linear_mipmap_anisotropic, repeat_enable; // soil/gravel/crag normal, roughness, AO
uniform sampler2D facade_pbr_tex : filter_linear_mipmap_anisotropic, repeat_enable;  // fractured cliff ledge normal, roughness, AO
varying vec3 wp;
varying vec3 wn;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz + vec3(world_origin.x, 0.0, world_origin.y);
	wn = normalize(mat3(MODEL_MATRIX) * NORMAL);
}

void fragment() {
	vec3 n = normalize(wn);
	float dist = length(VERTEX);
	float near = 1.0 - smoothstep(22.0, 110.0, dist);
	vec4 macro = texture(noise_tex, wp.xz / 512.0);
	vec2 warp = (macro.rg - 0.5) * 42.0;
	vec4 big = texture(noise_tex, (wp.xz + warp) / 73.0);
	vec4 mid = texture(noise_tex, (wp.xz + warp * 0.25) / 13.0 + 0.4);
	vec4 fine = texture(asphalt_tex, wp.xz * 0.5);
	// Fine soil & pebble PBR normal/roughness/AO only up close (fades out cleanly past 110 m so distant hills never tile).
	vec4 soil_fine = texture(asphalt_pbr_tex, wp.xz / 4.0);

	float slope = 1.0 - n.y;
	float jitter = (big.g - 0.5) * 0.12 + (mid.r - 0.5) * 0.09;
	float rock = smoothstep(0.20, 0.34, slope + jitter);
	float soil = smoothstep(0.05, 0.16, slope + jitter * 1.6 + (macro.g - 0.7) * 0.15);
	float sand = 1.0 - COLOR.a;

	// Dry coastal grass with greener hollows and scrub blotches.
	vec3 grass = mix(vec3(0.25, 0.185, 0.075), vec3(0.135, 0.125, 0.045), smoothstep(0.25, 0.85, macro.r * 0.6 + big.r * 0.5));
	grass *= 0.78 + 0.34 * mid.g + 0.12 * mid.a;
	float scrub = smoothstep(0.62, 0.78, big.g * 0.7 + mid.r * 0.3 + (macro.r - 0.5) * 0.3);
	grass = mix(grass, vec3(0.032, 0.045, 0.018) * (0.6 + 0.8 * mid.g), scrub * 0.85);
	vec3 dirt = mix(vec3(0.185, 0.120, 0.072), vec3(0.120, 0.082, 0.055), mid.g) * (0.75 + 0.4 * fine.b);
	dirt *= mix(1.0, mix(0.84, 1.06, soil_fine.a), near);
	vec3 col = mix(grass, dirt, soil * 0.85);

	vec2 soil_n = (soil_fine.rg - 0.5) * (0.42 * near);
	vec2 bump = (mid.rg - 0.5) * 0.24 + (big.rg - 0.5) * 0.16 + soil_n * mix(0.65, 1.15, soil);
	vec3 nn = n + vec3(bump.x, 0.0, bump.y);
	float pbr_rough = mix(0.95, 0.82 + 0.16 * soil_fine.b, soil * 0.75 * near);

	if (rock > 0.001) {
		// Organic non-repeating geological rock strata, vertical erosion gullies & near-field crag detail (never tiled masonry).
		vec3 bw = pow(abs(n) + 0.001, vec3(6.0));
		bw /= bw.x + bw.z + 0.0001;
		vec2 w_zy = wp.zy + vec2(macro.g, macro.r) * 28.0;
		vec2 w_xy = wp.xy + vec2(macro.r, macro.g) * 28.0;
		vec4 r_far = texture(noise_tex, w_zy / 137.0) * bw.x + texture(noise_tex, w_xy / 137.0) * bw.z;
		vec4 r_mid = texture(noise_tex, w_zy / 31.0) * bw.x + texture(noise_tex, w_xy / 31.0) * bw.z;
		// Vertical erosion ribs & talus chutes running down mountain faces.
		vec4 gully = texture(noise_tex, vec2(wp.z / 54.0, wp.y / 260.0)) * bw.x + texture(noise_tex, vec2(wp.x / 54.0, wp.y / 260.0)) * bw.z;
		// Sedimentary horizontal sandstone/granite strata warped gently across the ridge.
		float strata_y = wp.y / 34.0 + (macro.r - 0.5) * 2.2 + (r_far.g - 0.5) * 0.8;
		float strata = texture(noise_tex, vec2(strata_y, 0.31)).g * 0.65 + texture(noise_tex, vec2(strata_y * 2.7, 0.73)).r * 0.35;
		vec3 stone = mix(vec3(0.145, 0.114, 0.088), vec3(0.270, 0.224, 0.175), strata * 0.55 + r_far.g * 0.25 + r_mid.g * 0.20);
		stone *= (0.72 + 0.44 * r_far.r) * (0.82 + 0.30 * gully.g) * (1.0 - 0.32 * r_mid.b);
		// Fine craggy rock grain only within ~110 m.
		vec4 micro_r = texture(asphalt_pbr_tex, wp.zy / 5.0) * bw.x + texture(asphalt_pbr_tex, wp.xy / 5.0) * bw.z;
		stone *= mix(1.0, mix(0.76, 1.08, micro_r.a), near);
		col = mix(col, stone, rock);
		vec2 wx = (r_mid.rg - 0.5) * 0.65 + (gully.rg - 0.5) * 0.45 + (micro_r.rg - 0.5) * (0.48 * near);
		vec2 wz = (r_mid.gb - 0.5) * 0.65 + (gully.gb - 0.5) * 0.45 + (micro_r.rg - 0.5) * (0.48 * near);
		vec3 rn = n + vec3(wz.x * bw.z, (wx.y * bw.x + wz.y * bw.z) * 0.85, wx.x * bw.x) * 1.15;
		nn = mix(nn, rn, rock);
		pbr_rough = mix(pbr_rough, 0.78 + 0.16 * r_mid.b, rock);
	}
	vec3 beach = mix(vec3(0.42, 0.34, 0.235), vec3(0.34, 0.27, 0.18), big.g) * (0.85 + 0.2 * mid.a);
	col = mix(col, beach, sand);
	nn = mix(nn, n + vec3(bump.x, 0.0, bump.y) * 0.35, sand);

	float damp = wetness * (0.65 + 0.35 * smoothstep(0.4, 0.7, big.r));
	col *= mix(1.0, 0.52, damp);
	ROUGHNESS = clamp(mix(pbr_rough, mix(0.58, 0.34, max(rock, soil * 0.6)), damp), 0.25, 0.98);
	SPECULAR = mix(0.28, 0.46, max(damp, rock * 0.35));
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(nn), 0.0)).xyz);
	// Hollows hold blue shade, crowns catch warm light.
	col *= mix(vec3(0.84, 0.83, 0.94), vec3(1.10, 1.06, 0.98), smoothstep(0.25, 0.75, big.r * 0.6 + macro.r * 0.4));
	ALBEDO = col * COLOR.rgb;
}
