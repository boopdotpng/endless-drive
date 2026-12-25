shader_type spatial;
// World-space concrete & granite kerb. No UVs needed. COLOR.rgb tints (white when absent).
#include "common.gdshaderinc"
uniform sampler2D sidewalk_pbr_tex : filter_linear_mipmap_anisotropic, repeat_enable; // RG slab/bevel normal, B micro-roughness, A joint grime AO
varying vec3 wp;
varying vec3 wn;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz + vec3(world_origin.x, 0.0, world_origin.y);
	wn = normalize(mat3(MODEL_MATRIX) * NORMAL);
}

void fragment() {
	vec3 n = normalize(wn);
	float top = step(0.7, n.y);
	vec2 p = top > 0.5 ? wp.xz : (abs(n.x) > abs(n.z) ? wp.zy : wp.xy);
	vec2 dx = dFdx(p);
	vec2 dy = dFdy(p);
	vec2 f = vec2(length(vec2(dx.x, dy.x)), length(vec2(dx.y, dy.y)));
	float dist = length(VERTEX);
	float near = 1.0 - smoothstep(14.0, 46.0, dist);

	vec4 big = texture(noise_tex, p / 32.0);
	vec4 mid = texture(noise_tex, p / 4.0 + 0.21);
	// 2x2 beveled concrete paving slabs in 4.0 m tile (aligns 1:1 with 2.0 m sidewalk slab grid!).
	vec4 spbr = texture(sidewalk_pbr_tex, top > 0.5 ? p / 4.0 : p / 2.0);

	float shade = hash12(mod(floor(p * 0.5), 1024.0));
	float detail = 1.0 - smoothstep(0.3, 1.5, max(f.x, f.y));
	vec4 wash = texture(noise_tex, wp.xz / 256.0 + 0.31);
	float joint = max(pulse_aa(p.x + 0.01, 2.0, 0.02, f.x), pulse_aa(p.y + 0.01, 2.0, 0.02, f.y)) * top;
	float tone = 0.25 * (1.0 + 0.20 * (shade - 0.5) * detail * top + 0.35 * (big.r - 0.5) + 0.22 * (mid.g - 0.5));
	tone *= 0.94 + 0.12 * (1.0 - spbr.b);
	tone *= 1.0 - 0.38 * joint;
	// PBR joint grime & crevice AO.
	tone *= mix(1.0, 0.62 + 0.42 * spbr.a, top * (0.45 + 0.45 * near) + (1.0 - top) * 0.35);
	tone *= 1.0 - 0.35 * smoothstep(0.80, 0.86, mid.g) * smoothstep(0.5, 0.9, big.g); // stains
	tone *= 1.0 - 0.35 * mid.b * smoothstep(0.6, 0.9, big.g);

	// Subtle rainwater puddles in slab hollows & joints.
	float field = big.r * 0.56 + mid.r * 0.34 + joint * 0.25 + (1.0 - spbr.a) * 0.12;
	float level = 1.08 - 0.46 * wetness;
	float puddle = smoothstep(level, level + 0.045, field) * top * smoothstep(0.05, 0.3, wetness);
	float meniscus = smoothstep(0.0, 0.22, puddle) * (1.0 - smoothstep(0.22, 0.55, puddle));
	float damp = max(smoothstep(level - 0.5, level, field), smoothstep(0.3, 0.9, wetness) * 0.8) * smoothstep(0.0, 0.3, wetness);
	tone *= mix(1.0, 0.50, damp) * (1.0 - 0.10 * meniscus);

	// Crisp beveled granite kerb detection on upright kerb faces (y ~ 0..0.20 m) & kerb lip glint.
	float kerb = (1.0 - top) * (1.0 - smoothstep(0.22, 0.45, wp.y));
	float kerb_lip = kerb * smoothstep(0.07, 0.15, wp.y);

	float rough = mix(0.86, 0.62, clamp(1.0 - spbr.b, 0.0, 1.0) * 0.70);
	rough = mix(rough, 0.48 + 0.14 * spbr.b, kerb * 0.75); // honed granite kerb catches warm streetlamp glints
	rough = mix(rough, 0.28 + 0.20 * spbr.b + 0.08 * mid.g, damp * mix(0.65, 1.0, top));
	rough = mix(rough, 0.022, puddle);

	// Tangent-space beveled slab & granite normals (mirror flat in puddles).
	vec2 pbr_n = (spbr.rg - 0.5) * 2.0 * (0.48 * near + 0.16) * (1.0 - puddle);
	if (rain_amount > 0.01 && top > 0.5 && dist < 40.0) {
		pbr_n += rain_rings(p, TIME) * 0.25 * min(rain_amount * 1.6, 1.0) * mix(0.25, 1.0, puddle) * (1.0 - smoothstep(15.0, 40.0, dist));
	}
	vec3 n_world;
	if (top > 0.5) {
		vec3 T = normalize(vec3(1.0, 0.0, 0.0) - n * n.x);
		vec3 B = normalize(cross(T, n));
		vec2 nm = clamp(pbr_n, vec2(-0.75), vec2(0.75));
		float nz = sqrt(max(1.0 - dot(nm, nm), 0.10));
		n_world = normalize(T * nm.x + B * nm.y + n * nz);
	} else {
		vec3 T = normalize(cross(vec3(0.0, 1.0, 0.0), n) + vec3(1e-5));
		vec3 B = vec3(0.0, 1.0, 0.0);
		// Analytical chamfer on top edge of granite kerb so headlights & streetlamps catch a clean highlight!
		vec2 nm = clamp(pbr_n * 0.65 + vec2(0.0, kerb_lip * 0.48), vec2(-0.75), vec2(0.75));
		float nz = sqrt(max(1.0 - dot(nm, nm), 0.10));
		n_world = normalize(T * nm.x + B * nm.y + n * nz);
	}
	NORMAL = normalize((VIEW_MATRIX * vec4(n_world, 0.0)).xyz);

	// Upright faces (kerbs, plinths, walls) sit in shade, with subtle granite sheen on the beveled lip.
	vec3 stone = vec3(1.03, 0.98, 0.92) + (wash.g - 0.5) * vec3(0.22, 0.04, -0.18);
	stone *= mix(vec3(0.72, 0.69, 0.80), vec3(1.0), top) * (1.0 + 0.3 * (wash.r - 0.5));
	stone *= 1.0 + 0.18 * kerb_lip;
	ALBEDO = tone * stone * COLOR.rgb;
	EMISSION = street_glow(wp.xz) * ALBEDO * night * (0.28 + 0.16 * kerb_lip) * (0.5 + big.r);
	ROUGHNESS = clamp(rough, 0.022, 1.0);
	SPECULAR = mix(0.46, 0.58, max(puddle, kerb_lip * 0.7));
}
