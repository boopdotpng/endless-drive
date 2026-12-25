shader_type spatial;
// UV2: kind (0 hillside, 1 lawn, 2 pavement, 3 car park, 4 river channel, 5 bare lot, 6 playing field, 7 freeway bank), metres from the kerb (river: metres above its bed).
#include "res://src/atmosphere/shaders/common.gdshaderinc"
varying vec3 wp;
varying vec3 wn;
varying flat float kind;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz + vec3(world_origin.x, 0.0, world_origin.y);
	wn = NORMAL;
	kind = floor(UV2.x + 0.5);
}

void fragment() {
	vec3 n = normalize(wn);
	vec2 p = wp.xz;
	vec4 macro = texture(noise_tex, p / 512.0);
	vec4 big = texture(noise_tex, p / 64.0);
	vec4 mid = texture(noise_tex, p / 8.0 + 0.4);
	vec4 fine = texture(asphalt_tex, p * 0.5);
	vec2 dx = dFdx(p), dy = dFdy(p);
	vec2 f = vec2(length(vec2(dx.x, dy.x)), length(vec2(dx.y, dy.y)));
	float slope = 1.0 - n.y;
	vec3 straw = mix(vec3(0.33, 0.235, 0.095), vec3(0.235, 0.18, 0.075), big.r);
	vec3 soil = mix(vec3(0.27, 0.19, 0.115), vec3(0.185, 0.13, 0.08), mid.g);
	vec3 c;
	float rough = 0.95;
	float bump = 0.6;
	if (kind == 2.0) {
		float joint = max(pulse_aa(p.x, 1.6, 0.025, f.x), pulse_aa(p.y, 1.6, 0.025, f.y));
		c = vec3(0.40, 0.375, 0.335) * (0.8 + 0.3 * mid.r + 0.12 * fine.b) * (1.0 - 0.4 * joint) * (1.0 - 0.3 * mid.b);
		rough = 0.85;
		bump = 0.35;
	} else if (kind == 3.0) {
		c = vec3(0.105, 0.10, 0.095) * (0.72 + 0.5 * big.r + 0.3 * fine.b) * (1.0 - 0.5 * mid.b);
		vec2 q = p;
		float bay = pulse_aa(q.x, 2.75, 0.1, f.x) * (1.0 - pulse_aa(q.y, 16.0, 6.0, f.y));
		c = mix(c, vec3(0.42), bay * 0.55 * smoothstep(0.35, 0.6, mid.r + 0.2) * smoothstep(3.0, 5.0, UV2.y));
		c = mix(c, vec3(0.03), smoothstep(0.72, 0.9, mid.g) * 0.5);
		rough = 0.8;
	} else if (kind == 4.0) {
		c = vec3(0.37, 0.35, 0.31) * (0.72 + 0.4 * big.r + 0.15 * fine.b) * (1.0 - 0.35 * smoothstep(0.55, 0.8, mid.g));
		c *= 1.0 - 0.3 * max(pulse_aa(p.x, 8.0, 0.06, f.x), pulse_aa(p.y, 8.0, 0.06, f.y));
		float wet = smoothstep(0.45, 0.25, UV2.y + (mid.r - 0.5) * 0.3);      // the river: ankle deep, all year
		c = mix(c * mix(vec3(1.0), vec3(0.55, 0.62, 0.45), smoothstep(1.2, 0.3, UV2.y)), vec3(0.018, 0.024, 0.02), wet);
		rough = mix(0.9, 0.04, wet);
		bump = mix(0.6, 0.02, wet);
	} else if (kind == 5.0) {
		c = mix(soil * 1.1, straw, smoothstep(0.45, 0.65, mid.r));
	} else {
		vec3 lawn = mix(vec3(0.085, 0.145, 0.032), vec3(0.15, 0.185, 0.05), big.r * 0.6 + mid.r * 0.4) * (0.75 + 0.35 * mid.a + 0.2 * fine.b);
		lawn = mix(lawn, straw * 0.8, smoothstep(0.60, 0.85, big.g) * 0.55);
		vec3 wild = straw * (0.7 + 0.45 * mid.a);
		float scrub = smoothstep(0.52, 0.68, big.g * 0.62 + mid.r * 0.38 + (macro.r - 0.5) * 0.35);
		wild = mix(wild, vec3(0.075, 0.078, 0.032) * (0.6 + 0.8 * mid.g), scrub * 0.9);
		wild = mix(wild, soil, smoothstep(0.10, 0.26, slope + (mid.r - 0.5) * 0.12) * 0.8);
		// Verge: bleached dust along the kerb.
		wild = mix(wild, soil * 1.15, smoothstep(3.5, 0.5, UV2.y) * 0.8);
		if (kind == 1.0) c = mix(lawn, wild, smoothstep(0.10, 0.22, slope));
		else if (kind == 6.0) c = mix(lawn * vec3(0.95, 1.1, 0.9), soil * 1.2, smoothstep(0.62, 0.8, macro.g * 0.4 + big.g * 0.6)) * (0.94 + 0.12 * step(0.5, fract(p.x / 9.0)));
		else if (kind == 7.0) c = mix(vec3(0.055, 0.095, 0.03), vec3(0.11, 0.13, 0.05), mid.r) * (0.7 + 0.6 * mid.a);
		else c = wild;
	}
	float damp = wetness * (0.65 + 0.35 * smoothstep(0.4, 0.7, big.r));
	c *= mix(1.0, 0.55, damp);
	n = normalize(n + vec3(fine.r - 0.5, 0.0, fine.g - 0.5) * bump + vec3(mid.r - 0.5, 0.0, mid.g - 0.5) * 0.25 * step(kind, 1.5));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	ALBEDO = c;
	ROUGHNESS = mix(rough, 0.45, damp);
	SPECULAR = 0.3;
	EMISSION = c * vec3(1.0, 0.5, 0.18) * night * 0.10 * smoothstep(14.0, 0.0, UV2.y) * step(0.5, kind);
}
