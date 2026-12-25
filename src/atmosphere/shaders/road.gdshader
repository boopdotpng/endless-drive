shader_type spatial;
// Inputs: UV metres (across, + is right of travel; along), UV2 (half width, lanes), COLOR.r one-way, COLOR.g no markings.
#include "common.gdshaderinc"
uniform sampler2D asphalt_pbr_tex : filter_linear_mipmap_anisotropic, repeat_enable; // RG tangent normal, B roughness, A crevice/tar-crack AO
varying vec3 wp;
varying flat vec2 road_dim;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz + vec3(world_origin.x, 0.0, world_origin.y);
	road_dim = UV2;
}

void fragment() {
	float x = UV.x;
	float y = UV.y;
	float fx = length(vec2(dFdx(x), dFdy(x)));
	float fy = length(vec2(dFdx(y), dFdy(y)));
	float hw = max(road_dim.x, 1.0);
	float lanes = max(floor(road_dim.y + 0.5), 1.0);
	float lw = min(2.0 * hw / lanes, 3.75);
	float edge = lw * lanes * 0.5;
	bool one_way = COLOR.r > 0.5;
	float mark_on = 1.0 - smoothstep(0.4, 0.6, COLOR.g);
	float dist = length(VERTEX);
	float near = 1.0 - smoothstep(20.0, 60.0, dist);
	float near_fine = 1.0 - smoothstep(8.0, 28.0, dist);
	float near_macro = 1.0 - smoothstep(32.0, 115.0, dist);

	vec4 big = texture(noise_tex, wp.xz / 64.0);
	vec4 mid = texture(noise_tex, wp.xz / 16.0 + 0.37);
	// Dual-scale 1K PBR asphalt: fine crushed aggregate up close (2 m, skipped past 28 m), macro tar cracks & coarse patches (16 m).
	vec4 pbr_macro = texture(asphalt_pbr_tex, wp.xz / 16.0 + vec2(0.19, 0.43));
	vec4 pbr_fine = near_fine > 0.005 ? texture(asphalt_pbr_tex, wp.xz / 2.0) : vec4(0.5, 0.5, pbr_macro.b, 0.88);

	// Asphalt.
	float tone = 0.050 + 0.030 * (big.r - 0.5) + 0.020 * (mid.g - 0.5);
	float lane_x = (x + edge) / lw;
	float in_lane = (fract(lane_x) - 0.5) * lw;
	float on_lanes = step(abs(x), edge) * mark_on;
	float rut = exp(-pow((abs(in_lane) - 0.85) / 0.33, 2.0)) * on_lanes;
	float oil = exp(-in_lane * in_lane * 5.0) * on_lanes;
	tone *= 1.0 - 0.16 * rut - 0.12 * oil * mid.r;
	// Utility patches, lane-aligned.
	vec2 pc = vec2(floor(lane_x), floor(y / 23.0));
	vec3 ph = hash32(mod(pc, 977.0) + 3.1);
	float py = y - (pc.y + 0.15 + 0.3 * ph.y) * 23.0;
	float plen = 2.0 + 9.0 * ph.z;
	float pd = min(min(py, plen - py), lw * 0.42 - abs(in_lane + (ph.y - 0.5) * 0.4));
	float pf = max(fx, fy);
	float patch_on = step(ph.x, 0.16) * on_lanes;
	float patch_m = clamp(pd / max(pf, 0.02) + 0.5, 0.0, 1.0) * patch_on;
	float tar = line_aa(pd, 0.03, pf) * patch_on;
	tone *= mix(1.0, 0.68, patch_m);
	// Macro branched tar-seams + procedural cracks with PBR AO depth.
	float pbr_crack = smoothstep(0.62, 0.18, pbr_macro.a) * smoothstep(0.32, 0.72, big.g) * (1.0 - patch_m);
	float crack = max(mid.b * smoothstep(0.45, 0.75, big.g) * (1.0 - patch_m), pbr_crack * 0.9);
	tone *= 1.0 - 0.60 * max(crack, tar);
	// Tactile aggregate micro-AO & glint contrast (calm painterly depth, zero shimmer).
	float agg_ao = mix(1.0, 0.72 + 0.38 * pbr_fine.a, 0.65 + 0.30 * near_fine);
	tone *= agg_ao * (0.90 + 0.22 * (1.0 - pbr_fine.b));
	// Slow washes of warm and cool, wider than the road; the gutter gathers silt & shade.
	vec4 wash = texture(noise_tex, wp.xz / 512.0 + 0.13);
	tone *= 1.12 + 0.50 * (wash.r - 0.5);
	vec3 col = tone * (vec3(1.02, 0.985, 0.955) + (wash.g - 0.5) * vec3(0.16, 0.02, -0.16));
	float gutter = smoothstep(hw - 1.05, hw, abs(x)) * mark_on;
	col *= mix(vec3(1.0), vec3(0.66, 0.63, 0.72), gutter);

	// Paint: thermoplastic lane markings with realistic tire-track wear & edge contrast.
	float white = 0.0;
	float yellow = 0.0;
	float bi = floor(lane_x + 0.5);
	float bd = (lane_x - bi) * lw;
	float centre = floor(lanes * 0.5);
	if (bi > 0.5 && bi < lanes - 0.5) {
		if (!one_way && bi == centre) {
			yellow = line_aa(abs(bd) - 0.12, 0.055, fx);
		} else {
			white = line_aa(bd, 0.065, fx) * pulse_aa(y, 12.0, 3.0, fy);
		}
	}
	float ex = min(edge, hw - 0.28);
	float el = line_aa(x + ex, 0.065, fx);
	white += line_aa(x - ex, 0.065, fx);
	if (one_way) { yellow += el; } else { white += el; }
	float wear_field = mid.g * 0.45 + big.g * 0.20 + (1.0 - pbr_fine.a) * 0.38 + rut * 0.22;
	float worn = smoothstep(1.02, 0.54, wear_field);
	white = clamp(white, 0.0, 1.0) * mark_on * worn;
	yellow = clamp(yellow, 0.0, 1.0) * mark_on * worn;
	col = mix(col, vec3(0.64, 0.65, 0.64), white);
	col = mix(col, vec3(0.64, 0.37, 0.028), yellow);
	float paint = max(white, yellow);

	// Water: damp gritty film everywhere, realistic puddles when truly wet (soft sunlit sheen by day, crisp neon mirrors at night).
	float field = big.r * 0.55 + mid.r * 0.30 + mid.g * 0.15;
	field += 0.16 * smoothstep(hw - 1.4, hw, abs(x)) * mark_on + 0.06 * rut - 0.10 * patch_m;
	float level = 1.04 - 0.56 * wetness;
	float puddle = smoothstep(level, level + 0.18, field) * smoothstep(0.18, 0.50, wetness);
	float meniscus = smoothstep(0.0, 0.28, puddle) * (1.0 - smoothstep(0.28, 0.68, puddle));
	float damp = smoothstep(level - 0.70, level + 0.02, field + 0.1 * pbr_fine.a) * smoothstep(0.0, 0.32, wetness);
	damp = max(damp, smoothstep(0.35, 0.9, wetness) * 0.85);
	col *= mix(1.0, 0.48, damp * (1.0 - 0.48 * paint));
	col *= 1.0 - 0.08 * meniscus;
	col = mix(col, col * vec3(0.58, 0.63, 0.72), puddle * 0.52);

	// Physically contrasted roughness: dry asphalt, damp satin, and puddles that avoid blinding solar glare in daylight.
	float pbr_r = mix(pbr_macro.b, pbr_fine.b, 0.45 + 0.35 * near_fine);
	float dry_rough = mix(0.92, 0.68, rut * 0.65) + (pbr_r - 0.68) * 0.30;
	float rough = mix(dry_rough, 0.52 + 0.12 * (1.0 - worn), paint * 0.85);
	rough -= 0.22 * max(tar, pbr_crack * 0.7);
	rough += 0.06 * gutter;
	// Damp asphalt retains micro-aggregate roughness; slightly softer by day so low sun spreads gently instead of clipping bloom.
	float day_soft = 1.0 - night;
	float damp_rough = mix(0.26, 0.38, day_soft) + 0.24 * pbr_r + 0.05 * (1.0 - pbr_macro.a) - 0.05 * rut;
	rough = mix(rough, mix(damp_rough, 0.30, paint * 0.5), damp);
	rough = mix(rough, mix(0.16, 0.24, day_soft), meniscus * 0.35);
	// Water puddles: ~0.12 micro-rippled roughness by day (calm realistic sky/sun glint, no nuclear bloom), ~0.038 mirror at night for neon.
	float puddle_rough = mix(0.038, 0.125, day_soft);
	rough = mix(rough, puddle_rough, puddle);

	// Dual-scale tangent-space PBR normals: compacted fine aggregate up close + subtle macro tar-crack relief, calm water in puddles.
	vec2 n_fine = (pbr_fine.rg - 0.5) * 2.0;
	vec2 n_macro = (pbr_macro.rg - 0.5) * 2.0;
	float relief_k = (1.0 - puddle) * (1.0 - 0.62 * paint) * mix(1.0, 0.52, damp);
	vec2 slope = (n_fine * (0.34 * near_fine + 0.08) + n_macro * (0.14 * near_macro + 0.03)) * relief_k;
	if (rain_amount > 0.01 && near > 0.0) {
		slope += rain_rings(wp.xz, TIME) * 0.30 * near * min(rain_amount * 1.6, 1.0) * mix(0.25, 1.0, puddle) * damp;
	}
	// Rain chop softens mirror puddles in heavy downpours.
	rough = max(rough, 0.11 * rain_amount * puddle);

	vec3 wn = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 T = normalize(vec3(1.0, 0.0, 0.0) - wn * wn.x);
	vec3 B = normalize(cross(T, wn));
	vec2 nm_xy = clamp(slope, vec2(-0.82), vec2(0.82));
	float nm_z = sqrt(max(1.0 - dot(nm_xy, nm_xy), 0.06));
	vec3 n_world = normalize(T * nm_xy.x + B * nm_xy.y + wn * nm_z);
	NORMAL = normalize((VIEW_MATRIX * vec4(n_world, 0.0)).xyz);
	ALBEDO = col;
	ROUGHNESS = clamp(rough, 0.032, 1.0);
	// Realistic physical water F0 (~0.02 -> Godot specular ~0.26) in daylight so sun doesn't blow out bloom; richer reflection at night.
	float wet_spec = mix(0.50, 0.26, day_soft);
	SPECULAR = mix(mix(0.36, 0.46, paint), wet_spec, max(damp * 0.7, puddle));
}
