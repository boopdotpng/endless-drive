shader_type spatial;
// Mountain ground on the route engine's terrain tiles. COLOR.r canopy cover, COLOR.g gravel.
// Beyond the tree cards the surface itself rises to the treetops and takes the canopy texture.
#include "mountain.gdshaderinc"
global uniform float wetness;
global uniform float night;
uniform vec2 focus;
uniform sampler2D canopy : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_n : repeat_enable, filter_linear_mipmap_anisotropic, hint_normal;
uniform sampler2D ground_n : repeat_enable, filter_linear_mipmap_anisotropic, hint_normal;
uniform float rise_from = 420.0;
uniform float rise_to = 600.0;
uniform float fir_line = 1640.0;
uniform int hole_count = 0;
uniform vec4 hole_p[8];                  // portal foot, depth into the hill
uniform vec4 hole_d[8];                  // direction in (xz), half width, height
varying vec3 lp;
varying vec3 wp;
varying vec3 gn;
varying float far_dist;
varying float up;
varying vec2 mp;                         // map position, wraps every 8192 m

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
	up = smoothstep(rise_from, rise_to, far_dist) * smoothstep(0.35, 0.75, COLOR.r);
	if (up > 0.0) {
		float n = textureLod(mist_noise, map_xz(w) / 64.0, 0.0).a;
		VERTEX.y += up * (9.0 + 9.0 * n);
	}
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	mp = map_xz(wp.xz);
}

void fragment() {
	if (far_dist < 700.0) {
		for (int i = 0; i < hole_count; i++) {
			vec3 e = wp - hole_p[i].xyz;
			float in_d = dot(e.xz, hole_d[i].xy);
			float side = abs(dot(e.xz, vec2(-hole_d[i].y, hole_d[i].x)));
			if (in_d > -0.6 && in_d < hole_p[i].w && side < hole_d[i].z && e.y < hole_d[i].w && e.y > -0.4) discard;
		}
	}
	vec3 n = normalize(gn);
	vec4 big = texture(mist_noise, mp / 512.0);
	vec4 mid = texture(mist_noise, mp / 64.0);
	vec4 near = texture(mist_noise, mp / 8.0);
	float close = 1.0 - smoothstep(50.0, 400.0, far_dist);
	float s = season_at(lp.y);
	float wood = smoothstep(0.14, 0.42, COLOR.r + (mid.b - 0.5) * 0.25);
	float gravel = smoothstep(0.35, 0.65, COLOR.g + (near.a - 0.5) * 0.5);
	float steep = 1.0 - n.y;
	float rock = smoothstep(0.30, 0.42, steep + (mid.g - 0.5) * 0.24 + (near.b - 0.5) * 0.12);
	// Open ground: mown grass in summer, straw later.
	vec3 lawn = mix(vec3(0.060, 0.105, 0.020), vec3(0.115, 0.155, 0.035), mid.a * 0.6 + near.b * 0.4);
	vec3 straw = mix(vec3(0.19, 0.145, 0.06), vec3(0.27, 0.21, 0.095), mid.a);
	lawn = mix(lawn, straw, smoothstep(0.5, 1.9, s + (big.g - 0.5) * 0.8) * 0.85) * (0.75 + 0.5 * near.a);
	// Forest floor: litter, moss and, in autumn, fresh colour.
	vec3 litter = mix(vec3(0.030, 0.023, 0.015), vec3(0.078, 0.055, 0.032), near.b * 0.7 + near.a * 0.4);
	litter = mix(litter, vec3(0.035, 0.055, 0.018), smoothstep(0.5, 0.75, mid.r) * 0.75);
	vec4 crumbs = texture(mist_noise, mp * 0.375);
	litter = mix(litter, leaf_color(crumbs.b, fract(crumbs.a * 3.1 + mid.g * 2.0), max(s, 0.9)) * 0.75, smoothstep(0.45, 0.62, crumbs.r + (near.g - 0.5) * 0.3) * smoothstep(0.35, 0.9, s) * 0.9 * close);
	vec3 ground = mix(lawn, litter, wood);
	ground = mix(ground, vec3(0.20, 0.17, 0.13) * (0.45 + 0.8 * near.b), gravel * 0.9);
	// Rock with lichen, projected from the sides.
	vec3 bw = pow(abs(n), vec3(4.0));
	bw /= bw.x + bw.y + bw.z;
	vec2 ux = vec2(mp.y, -lp.y) / 16.0;
	vec2 uz = vec2(mp.x, -lp.y) / 16.0;
	vec4 r = texture(mist_noise, ux) * bw.x + texture(mist_noise, uz) * bw.z + texture(mist_noise, mp / 16.0) * bw.y;
	vec4 r4 = texture(mist_noise, ux * 5.0) * bw.x + texture(mist_noise, uz * 5.0) * (bw.z + bw.y);
	vec3 stone = mix(vec3(0.075, 0.072, 0.07), vec3(0.24, 0.23, 0.215), r.g * 0.6 + r4.b * 0.5);
	stone = mix(stone, vec3(0.05, 0.065, 0.03), smoothstep(0.5, 0.7, r.r) * 0.6);
	vec3 col = mix(ground, stone, rock);
	col *= 1.0 - 0.3 * wetness;
	vec3 g1 = texture(ground_n, mp / 4.0).xyz * 2.0 - 1.0;
	vec3 nx = texture(rock_n, ux).xyz * 2.0 - 1.0, nz = texture(rock_n, uz).xyz * 2.0 - 1.0;
	vec3 br = vec3(0.0, nx.y, nx.x) * bw.x + vec3(nz.x, nz.y, 0.0) * (bw.z + bw.y * 0.5);
	vec3 wn = normalize(n + mix(vec3(g1.x, 0.0, -g1.y) * 0.5 * close, br, rock));
	float ao = mix(1.0, 0.55, wood * (1.0 - up) * smoothstep(20.0, 80.0, far_dist));
	if (up > 0.01) {
		// Treetops from outside: dome shading from the height map, a colour per crown.
		// Two turned copies of the canopy, swapped by a large noise, so the pattern never lines up.
		float turn = step(0.5, texture(mist_noise, mp / 512.0 + 0.37).b + (mid.b - 0.5) * 0.4);
		vec2 cu = turn > 0.5 ? vec2(mp.y, -mp.x) * 107.0 / 8192.0 : mp / 64.0;
		vec4 c = texture(canopy, cu);
		vec2 e = vec2(1.6 / 64.0, 0.0);
		vec2 slope = vec2(texture(canopy, cu - e.xy).r - texture(canopy, cu + e.xy).r, texture(canopy, cu - e.yx).r - texture(canopy, cu + e.yx).r);
		float detail = 1.0 - smoothstep(1500.0, 5000.0, far_dist);
		// Stands of one species, so colour comes in drifts and not as confetti.
		float drift = texture(mist_noise, mp / 1024.0).g * 0.5 + texture(mist_noise, mp / 256.0).r * 0.7 - 0.1;
		float tree = clamp(mix(drift, c.g, 0.4 + 0.25 * detail), 0.0, 1.0);
		float fir = smoothstep(fir_line - 60.0, fir_line + 90.0, lp.y + (mid.a - 0.5) * 160.0 + (big.r - 0.5) * 240.0);
		fir = max(fir, step(0.93, fract(c.g * 6.7)) * step(0.35, big.g) * detail);
		vec3 tops = canopy_color(tree, fir, s);
		tops *= mix(0.74, 0.26 + 0.78 * c.r, detail) * (0.72 + 0.56 * big.b);
		col = mix(col, tops, up);
		wn = normalize(mix(wn, n + (turn > 0.5 ? vec3(-slope.y, 0.0, slope.x) : vec3(slope.x, 0.0, slope.y)) * 1.0 * detail, up));
		ao = mix(ao, mix(0.85, 0.35 + 0.65 * c.r, detail), up);
		rock *= 1.0 - up;
	}
	ALBEDO = col;
	AO = ao;
	ROUGHNESS = mix(0.95, mix(0.7, 0.45, rock), wetness);
	SPECULAR = 0.2;
	NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
	FOG = aerial(wp, CAMERA_POSITION_WORLD);
}
