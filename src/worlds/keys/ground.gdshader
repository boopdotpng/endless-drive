shader_type spatial;
// route/terrain.gdshader for coral islands: no cliffs, sand only at the tide line. Vertices slide to the coarser level's surface before a tile is swapped.
// Mesh positions are relative to a multiple of 128 m, so textures repeating in 128 m never show a seam.
global uniform float wetness;
uniform vec2 focus;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D rock_n : repeat_enable, filter_linear_mipmap_anisotropic, hint_normal;
uniform sampler2D ground_n : repeat_enable, filter_linear_mipmap_anisotropic, hint_normal;
uniform vec3 c_grass; uniform vec3 c_scrub; uniform vec3 c_forest;
uniform vec3 c_rock; uniform vec3 c_soil; uniform vec3 c_sand;
uniform float sea = 1.0;
varying vec3 lp;
varying vec3 gn;
varying float far_dist;

void vertex() {
	vec2 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
	far_dist = distance(w, focus);
	float m = UV2.y > 0.0 ? smoothstep(0.68, 0.98, far_dist / UV2.y) : 0.0;
	VERTEX.y += UV2.x * m;
	NORMAL = normalize(mix(NORMAL, CUSTOM0.xyz, m));
	TANGENT = vec3(1.0, 0.0, 0.0);
	BINORMAL = vec3(0.0, 0.0, 1.0);
	lp = VERTEX;
	gn = NORMAL;
}

void fragment() {
	vec3 n = normalize(gn);
	vec4 big = texture(noise_tex, lp.xz / 128.0);
	vec4 near = texture(noise_tex, lp.xz / 8.0);
	float close = 1.0 - smoothstep(60.0, 500.0, far_dist);
	vec4 mid = texture(noise_tex, lp.xz / 32.0);
	float lush = COLOR.r + (big.r - 0.5) * 0.35 + (mid.a - 0.5) * 0.3;
	float gravel = smoothstep(0.35, 0.65, COLOR.g + (near.a - 0.5) * 0.5);
	float steep = 1.0 - n.y;
	float rock = smoothstep(0.24, 0.36, steep + (mid.g - 0.5) * 0.22 + (near.g - 0.5) * 0.1 - lush * 0.06);
	// Ground cover.
	vec3 ground = mix(c_grass, c_scrub, smoothstep(0.24, 0.46, lush));
	ground = mix(ground, c_forest, smoothstep(0.5, 0.75, lush));
	ground *= 0.55 + 0.9 * mix(mid.b, near.b, close * 0.7) * (0.6 + 0.8 * mid.a);
	ground = mix(ground, c_soil * (0.7 + 0.6 * near.a), smoothstep(0.6, 0.75, near.r * 0.5 + big.a * 0.5) * 0.5);
	ground = mix(ground, c_soil * (0.55 + 0.8 * near.b), gravel);
	float beach = sea * smoothstep(0.85, 0.45, lp.y + (mid.a - 0.5) * 0.7) * (1.0 - smoothstep(0.1, 0.25, steep));
	ground = mix(ground, c_sand * (0.8 + 0.4 * near.b), beach);
	// Rock, projected from the two sides.
	vec3 bw = pow(abs(n), vec3(4.0));
	bw /= bw.x + bw.y + bw.z;
	vec2 ux = vec2(lp.z, -lp.y) / 16.0;
	vec2 uz = vec2(lp.x, -lp.y) / 16.0;
	vec2 uy = lp.xz / 16.0;
	vec4 rx = texture(noise_tex, ux);
	vec4 rz = texture(noise_tex, uz);
	vec4 r = rx * bw.x + rz * bw.z + texture(noise_tex, uy) * bw.y;
	float r4 = mix(0.5, texture(noise_tex, ux * 4.0).g * bw.x + texture(noise_tex, uz * 4.0).g * (bw.z + bw.y), close);
	float band = texture(noise_tex, vec2(lp.y / 90.0 + mid.a * 0.08, 0.3)).a;
	vec3 stone = c_rock * (0.25 + 1.15 * r.g) * (0.55 + 0.9 * r4) * mix(vec3(1.05, 1.0, 0.92), vec3(0.82, 0.86, 0.95), band);
	stone = mix(stone, c_soil * (0.4 + r.a), smoothstep(0.55, 0.7, r.r) * 0.35);
	vec3 col = mix(ground, stone, rock);
	// Tide line and foam.
	float tide = sea * smoothstep(0.55, 0.15, lp.y);
	col *= 1.0 - 0.55 * tide * (rock + 0.4 * (1.0 - rock));
	float swash = 0.06 + 0.05 * sin(TIME * 0.55 + big.r * 14.0) + mid.a * 0.12;
	float foam = sea * smoothstep(swash, swash - 0.08, lp.y) * smoothstep(0.25, 0.6, near.b + 0.2);
	col = mix(col, vec3(0.75, 0.8, 0.82), foam * 0.6);
	float wet = max(wetness * 0.8, tide);
	ALBEDO = col * (1.0 - 0.38 * wet);
	ROUGHNESS = mix(0.96, mix(0.62, 0.42, rock), wet);
	SPECULAR = 0.35;
	// Bump: add tangent-space detail straight onto the smooth normal.
	vec3 g1 = texture(ground_n, lp.xz / 4.0).xyz * 2.0 - 1.0;
	vec3 nx = texture(rock_n, ux).xyz * 2.0 - 1.0;
	vec3 nz = texture(rock_n, uz).xyz * 2.0 - 1.0;
	vec3 nx4 = texture(rock_n, ux * 4.0).xyz * 2.0 - 1.0;
	vec3 nz4 = texture(rock_n, uz * 4.0).xyz * 2.0 - 1.0;
	vec3 bg = vec3(g1.x, 0.0, -g1.y) * 0.45 * close;
	vec2 sx = nx.xy + nx4.xy * 0.7 * close, sz = nz.xy + nz4.xy * 0.7 * close;
	vec3 br = vec3(0.0, sx.y, sx.x) * bw.x + vec3(sz.x, sz.y, 0.0) * (bw.z + bw.y * 0.5);
	vec3 wn = normalize(n + mix(bg, br * 0.8, rock));
	NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
}
