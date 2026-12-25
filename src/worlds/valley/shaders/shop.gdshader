shader_type spatial;
// Shops, offices, schools. UV metres (x along, y above ground), COLOR tint, UV2: kind, seed. Kinds:
// 0 stucco, 1 shopfront, 2 office ribbon, 3 school windows, 4 gravel roof, 5 roof tile, 6 parking deck, 7 curtain wall, 8 lit soffit, 9 metal box, 10 church: tall narrow lights.
#include "res://src/atmosphere/shaders/common.gdshaderinc"
varying flat float kind;
varying flat float seed;
varying vec3 wp;

void vertex() {
	kind = floor(UV2.x + 0.5);
	seed = UV2.y;
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz + vec3(world_origin.x, 0.0, world_origin.y);
}

void fragment() {
	vec2 u = UV;
	vec2 f = fwidth(u);
	float dusk = smoothstep(0.02, 0.4, night);
	vec4 big = texture(noise_tex, u / 24.0 + seed);
	big.r = mix(0.5, big.r, 0.45);
	vec4 mid = texture(noise_tex, u / 5.0 + seed * 3.0);
	vec4 fine = texture(asphalt_tex, u);
	vec3 c = COLOR.rgb;
	vec3 e = vec3(0.0);
	float rough = 0.9, spec = 0.3;
	vec3 glass = vec3(0.025, 0.032, 0.035);
	vec3 wall = c * (0.80 + 0.2 * big.r + 0.14 * fine.b) * (1.0 - 0.22 * smoothstep(1.0, 0.0, u.y) * mid.r);
	if (kind == 1.0) {
		float bay = floor(u.x / 4.8);
		float r = hash12(vec2(bay, floor(seed * 911.0)));
		float mull = max(pulse_aa(u.x, 1.6, 0.07, f.x), max(1.0 - smoothstep(0.32, 0.36, u.y), max(smoothstep(2.92, 2.96, u.y), line_aa(u.y - 2.3, 0.035, f.y))));
		float shelf = texture(noise_tex, vec2(u.x / 3.0 + r * 9.0, floor(u.y * 2.6) * 0.37 + seed)).g;
		vec3 goods = mix(vec3(0.9, 0.75, 0.5), mix(vec3(0.95, 0.35, 0.25), vec3(0.3, 0.55, 0.8), step(0.5, fract(shelf * 7.0))), 0.5) * (0.35 + shelf);
		vec3 tube = mix(vec3(1.0, 0.93, 0.78), vec3(0.86, 1.0, 0.92), step(0.6, r));
		float open = step(0.14, r);
		vec3 room = tube * mix(goods, vec3(1.0), smoothstep(1.5, 2.9, u.y) * 0.7) * (0.55 + 0.45 * smoothstep(0.2, 2.6, u.y));
		float poster = step(0.72, hash12(vec2(floor(u.x / 1.6), seed * 77.0))) * step(0.9, u.y) * step(u.y, 1.9);
		room = mix(room, vec3(0.9, 0.25, 0.2) * step(0.35, fract(u.y * 5.0)) + 0.2, poster * 0.8);
		c = mix(glass, vec3(0.30, 0.27, 0.24), mull);
		e = room * (1.0 - mull) * open * mix(0.10, 2.1, dusk);
		e += tube * (1.0 - open) * (1.0 - mull) * 0.05 * dusk;
		rough = mix(0.07, 0.5, mull);
		spec = 0.6;
	} else if (kind == 2.0 || kind == 3.0 || kind == 10.0 || kind == 7.0) {
		float fh = kind == 7.0 ? 3.9 : 3.7;
		if (kind == 10.0) fh = 60.0;
		vec2 cell = vec2(kind == 3.0 ? 2.4 : kind == 10.0 ? 3.4 : 1.5, fh);
		vec2 id = floor(u / cell);
		float v = mod(u.y, fh);
		float lo = kind == 7.0 ? 0.55 : 1.0, hi = kind == 7.0 ? 3.7 : kind == 10.0 ? 5.0 : 2.7;
		float win = clamp((v - lo) / max(f.y, 0.01) + 0.5, 0.0, 1.0) * clamp((hi - v) / max(f.y, 0.01) + 0.5, 0.0, 1.0) * (1.0 - pulse_aa(u.x, cell.x, kind == 3.0 ? 0.7 : kind == 10.0 ? 2.7 : 0.09, f.x));
		float r = hash12(id + floor(seed * 377.0));
		float on = step(kind == 3.0 ? 0.93 : 0.74, hash12(vec2(floor(id.x / 4.0), id.y) + seed * 91.0)) * (0.6 + 0.4 * r);
		vec3 tint = kind == 7.0 ? mix(vec3(0.10, 0.08, 0.055), vec3(0.045, 0.06, 0.07), step(0.5, seed)) : glass;
		c = mix(wall, tint, win);
		e = mix(vec3(1.0, 0.86, 0.62), vec3(0.85, 1.0, 0.9), step(0.5, r)) * on * win * dusk * 1.1;
		rough = mix(0.9, 0.08, win);
		spec = mix(0.3, 0.7, win);
	} else if (kind == 4.0) {
		c *= 0.62 + 0.5 * big.r + 0.25 * fine.b;
	} else if (kind == 5.0) {
		float row = fract(u.y * 3.2);
		float wave = 0.5 + 0.5 * sin(u.x * 24.0);
		float far = smoothstep(0.06, 0.02, f.x);
		c *= (0.65 + 0.5 * mix(0.6, wave, far)) * (0.7 + 0.3 * mix(0.6, row, far)) * (0.75 + 0.5 * hash12(floor(vec2(u.x * 3.8, u.y * 3.2))) * far + 0.2 * (1.0 - far));
	} else if (kind == 6.0) {
		float v = mod(u.y, 3.1);
		float gap = smoothstep(1.05, 1.1, v) * smoothstep(2.75, 2.7, v) * (1.0 - pulse_aa(u.x, 8.0, 0.6, f.x));
		c = mix(wall, vec3(0.02), gap);
		e = vec3(1.0, 0.62, 0.28) * gap * dusk * 0.35 * smoothstep(1.8, 2.7, v);
	} else if (kind == 8.0) {
		c = vec3(0.8);
		e = vec3(1.0, 0.92, 0.74) * (0.35 + 1.0 * pulse_aa(u.x + u.y, 2.4, 0.5, f.x + f.y)) * dusk * 2.2;
	} else if (kind == 9.0) {
		c *= 0.7 + 0.3 * step(0.3, fract(u.x * 6.0));
		rough = 0.6;
	} else {
		c = wall;
		// Wash from the sign lights.
		e = c * vec3(1.0, 0.72, 0.42) * dusk * 0.10 * smoothstep(6.0, 2.5, u.y) * smoothstep(0.0, 2.5, u.y);
	}
	ALBEDO = c;
	EMISSION = e;
	ROUGHNESS = rough;
	SPECULAR = spec;
}
