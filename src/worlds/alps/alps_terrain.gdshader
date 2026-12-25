shader_type spatial;
// Painterly Swiss Alpine terrain shader for Furka Pass (1,440 m .. 3,600 m).
// Sculpted dark charcoal-slate granite ribs breaking dramatically through wind-swept snowfields,
// emerald alpine valley meadows below 1,950 m, and rose-gold alpenglow vs glacier-blue shadows.
global uniform float wetness;
global uniform float night;
global uniform vec4 sun_dir_g;
global uniform vec4 sky_zenith_g;
global uniform vec4 sky_horizon_g;

uniform vec2 focus;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D rock_n : repeat_enable, filter_linear_mipmap_anisotropic, hint_normal;
uniform sampler2D ground_n : repeat_enable, filter_linear_mipmap_anisotropic, hint_normal;
uniform vec3 c_grass;
uniform vec3 c_scrub;
uniform vec3 c_forest;
uniform vec3 c_rock;
uniform vec3 c_soil;
uniform vec3 c_sand;
uniform float sea = 0.0;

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
	vec4 huge = texture(noise_tex, lp.xz / 512.0);
	vec4 big = texture(noise_tex, lp.xz / 128.0);
	vec4 mid = texture(noise_tex, lp.xz / 32.0);
	vec4 near = texture(noise_tex, lp.xz / 8.0);
	float close = 1.0 - smoothstep(60.0, 480.0, far_dist);

	float elev = lp.y;
	float lush = COLOR.r + (big.r - 0.5) * 0.28 + (mid.a - 0.5) * 0.22;
	float gravel = smoothstep(0.32, 0.65, COLOR.g + (near.a - 0.5) * 0.42);
	float steep = 1.0 - n.y;

	// 1. Emerald Alpine valley meadows -> warm subalpine tussock -> high granite moraine scree
	float high_pasture = smoothstep(1820.0, 2180.0, elev + (big.g - 0.5) * 140.0);
	vec3 meadow = mix(c_grass, c_forest, smoothstep(0.55, 0.85, lush));
	meadow = mix(meadow, c_scrub, clamp(high_pasture * 0.85 + (1.0 - smoothstep(0.22, 0.48, lush)) * 0.45, 0.0, 1.0));
	meadow *= 0.68 + 0.56 * mix(mid.b, near.b, close * 0.55) * (0.72 + 0.55 * huge.a);
	float scree = smoothstep(2050.0, 2320.0, elev + (mid.r - 0.5) * 110.0);
	vec3 scree_col = vec3(0.11, 0.115, 0.125) * (0.65 + 0.65 * mid.a);
	vec3 ground = mix(meadow, scree_col, scree * 0.82);
	ground = mix(ground, vec3(0.13, 0.13, 0.135) * (0.62 + 0.65 * near.b), gravel * 0.85);

	// 2. Dark charcoal-slate Alpine granite & stratified gneiss cliffs (triplanar)
	float rock = smoothstep(0.14, 0.27, steep + (mid.g - 0.5) * 0.18 + (near.g - 0.5) * 0.08 + scree * 0.12 - lush * 0.06);
	vec3 bw = pow(abs(n), vec3(4.0));
	bw /= bw.x + bw.y + bw.z;
	vec2 ux = vec2(lp.z, -lp.y) / 18.0;
	vec2 uz = vec2(lp.x, -lp.y) / 18.0;
	vec2 uy = lp.xz / 18.0;
	vec4 r = texture(noise_tex, ux) * bw.x + texture(noise_tex, uz) * bw.z + texture(noise_tex, uy) * bw.y;
	float r4 = mix(0.5, texture(noise_tex, ux * 3.5).g * bw.x + texture(noise_tex, uz * 3.5).g * (bw.z + bw.y), close);
	float strata = texture(noise_tex, vec2(lp.y / 55.0 + mid.a * 0.14, 0.35)).a;
	// Cool dark charcoal-blue alpine granite so rock faces contrast vividly against sunlit snow!
	vec3 dark_granite = vec3(0.085, 0.095, 0.115);
	vec3 granite = dark_granite * (0.35 + 1.15 * r.g) * (0.58 + 0.82 * r4);
	granite *= mix(vec3(0.78, 0.86, 1.02), vec3(1.16, 1.08, 0.96), strata);
	granite = mix(granite, dark_granite * vec3(0.45, 0.50, 0.58), smoothstep(0.54, 0.74, r.r) * 0.5);
	vec3 col = mix(ground, granite, rock);

	// 3. Sculpted Alpine Snowfields & Glacier Ridges (above ~2,180 m)
	// Steep granite arêtes (> ~30 deg) shed snow dramatically, carving crisp Alpine rock ridges into every 3,500 m peak!
	float aspect_snow = clamp(-n.z, -1.0, 1.0) * 120.0;
	float drift_noise = (huge.r - 0.5) * 230.0 + (big.g - 0.5) * 145.0 + (mid.a - 0.5) * 65.0;
	float snow_alt = smoothstep(2170.0, 2480.0, elev + aspect_snow + drift_noise);
	float high_glacier = smoothstep(2580.0, 3020.0, elev + (huge.b - 0.5) * 180.0);
	// Much tighter slope threshold so rocky ribs, couloirs, and cliff faces slice crisply through the snow!
	float slope_thresh = 0.15 + high_glacier * 0.10 + (big.r - 0.5) * 0.09 + (mid.g - 0.5) * 0.07;
	float slope_hold = 1.0 - smoothstep(slope_thresh, slope_thresh + 0.14, steep);
	float road_clear = 1.0 - smoothstep(0.35, 0.82, COLOR.g);
	float snow = clamp(max(snow_alt, high_glacier * 0.95) * slope_hold * mix(0.20, 1.0, road_clear), 0.0, 1.0);
	snow = smoothstep(0.25, 0.62, snow);

	// Linear-calibrated snow albedo (0.54..0.68) so AGX preserves crisp snow relief, wind drifts, and glacier-blue shadows!
	float glacier_ice = high_glacier * smoothstep(0.42, 0.78, big.b * 0.55 + mid.r * 0.45);
	vec3 snow_base = vec3(0.56, 0.62, 0.72);
	vec3 snow_col = mix(snow_base, vec3(0.42, 0.58, 0.76), glacier_ice * 0.55);
	// Painterly wind-sculpted sastrugi shading across distant snowfields
	snow_col *= 0.82 + 0.28 * mix(big.b * 0.5 + mid.b * 0.5, near.b, close * 0.45);

	// Sunlit rose-gold alpenglow on high snow peaks at golden hour vs cool violet-blue alpine shadow tint
	vec3 sdir = normalize(sun_dir_g.xyz);
	float low_sun = smoothstep(0.45, 0.03, sdir.y) * smoothstep(-0.04, 0.06, sdir.y) * (1.0 - night);
	float sun_face = clamp(dot(n, sdir), 0.0, 1.0);
	float peak_glow = smoothstep(2220.0, 2900.0, elev) * low_sun * sun_face;
	// Shaded snow slopes pick up crisp Alpine sapphire-violet bounce instead of flat grey
	snow_col = mix(snow_col * vec3(0.84, 0.90, 1.08), snow_col * vec3(1.18, 0.90, 0.82), clamp(sun_face * 0.8 + peak_glow * 0.6, 0.0, 1.0));

	col = mix(col, snow_col, snow);

	// Wetness darkens wet granite & valley grass, while snow stays crisp & luminous
	float wet = wetness * (1.0 - snow * 0.85);
	ALBEDO = col * (1.0 - 0.34 * wet);
	ROUGHNESS = mix(mix(0.94, mix(0.56, 0.32, rock), wet), 0.48 + 0.18 * (1.0 - glacier_ice), snow);
	SPECULAR = mix(0.36, 0.52, snow);

	// Subtle rose-gold alpenglow radiance on the highest sun-struck summits at golden hour
	EMISSION = snow_col * vec3(0.48, 0.20, 0.15) * peak_glow * snow * 0.32;

	// Crisp alpine granite facets & subtle snow wind-drift normal variation
	vec3 g1 = texture(ground_n, lp.xz / 4.0).xyz * 2.0 - 1.0;
	vec3 nx = texture(rock_n, ux).xyz * 2.0 - 1.0;
	vec3 nz = texture(rock_n, uz).xyz * 2.0 - 1.0;
	vec3 nx4 = texture(rock_n, ux * 3.5).xyz * 2.0 - 1.0;
	vec3 nz4 = texture(rock_n, uz * 3.5).xyz * 2.0 - 1.0;
	vec3 bg = vec3(g1.x, 0.0, -g1.y) * 0.42 * close;
	vec2 sx = nx.xy + nx4.xy * 0.65 * close;
	vec2 sz = nz.xy + nz4.xy * 0.65 * close;
	vec3 br = vec3(0.0, sx.y, sx.x) * bw.x + vec3(sz.x, sz.y, 0.0) * (bw.z + bw.y * 0.5);
	vec3 bump = mix(bg, br * 0.92, rock) * (1.0 - snow * 0.65);
	vec3 wn = normalize(n + bump);
	NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
}
