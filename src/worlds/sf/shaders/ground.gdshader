shader_type spatial;
// San Francisco ground. UV2.x = kind: 0 coastal hills, 1 park, 2 pavement, 3 paved lot, 4 sand, 5 back garden, 6 flower bed, 7 far woods.
// UV2.y = metres from the nearest kerb.
#include "res://src/atmosphere/shaders/common.gdshaderinc"
varying vec3 wp;
varying vec3 wn;
varying flat float kind;
varying float edge;
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz + vec3(world_origin.x, 0.0, world_origin.y);
	wn = normalize(mat3(MODEL_MATRIX) * NORMAL);
	kind = UV2.x;
	edge = UV2.y;
}
void fragment() {
	vec3 n = normalize(wn);
	vec4 macro = texture(noise_tex, wp.xz / 512.0);
	vec4 big = texture(noise_tex, wp.xz / 64.0);
	vec4 mid = texture(noise_tex, wp.xz / 8.0 + 0.4);
	vec4 fine = texture(asphalt_tex, wp.xz * 0.5);
	float slope = 1.0 - n.y;
	vec3 col;
	float rough = 0.94;
	vec2 bump = (mid.rg - 0.5) * 0.2 + (fine.rg - 0.5) * 0.4;
	vec3 lawn = mix(vec3(0.085, 0.125, 0.035), vec3(0.150, 0.165, 0.055), big.r) * (0.75 + 0.4 * mid.g);
	if (kind < 0.5) {
		// Golden grass, dark brush in the hollows, stone where it is steep.
		col = mix(vec3(0.27, 0.205, 0.085), vec3(0.150, 0.150, 0.055), smoothstep(0.3, 0.8, macro.r * 0.5 + big.r * 0.55)) * (0.7 + 0.5 * mid.g);
		col = mix(col, vec3(0.040, 0.060, 0.026) * (0.7 + 0.8 * mid.g), 0.9 * smoothstep(0.52, 0.66, big.g * 0.7 + mid.r * 0.3 + slope * 0.3));
		vec3 stone = mix(vec3(0.21, 0.125, 0.085), vec3(0.30, 0.245, 0.185), big.r) * (0.65 + 0.5 * mid.r);
		col = mix(col, stone, smoothstep(0.24, 0.40, slope + (big.g - 0.5) * 0.12));
	} else if (kind < 1.5) {
		col = mix(lawn, vec3(0.20, 0.165, 0.085), 0.5 * smoothstep(0.6, 0.9, macro.g));
	} else if (kind < 2.5) {
		// Pavement in scored squares; the steepest are cut into steps along the contour.
		vec2 q = wp.xz / 1.6;
		vec2 fw = fwidth(q) + 1e-4;
		float joint = max(pulse_aa(q.x, 1.0, 0.02, fw.x), pulse_aa(q.y, 1.0, 0.02, fw.y));
		col = vec3(0.31, 0.295, 0.275) * (0.8 + 0.3 * big.g) * (1.0 - 0.45 * joint);
		float fy = fwidth(wp.y) + 1e-4;
		float steep = smoothstep(0.0235, 0.030, slope) * (1.0 - smoothstep(0.05, 0.2, fy));
		col *= mix(1.0, 1.12 - 0.62 * pulse_aa(wp.y, 0.16, 0.05, fy), steep);
		rough = mix(0.88, 0.45, wetness);
		bump *= 0.25;
	} else if (kind < 3.5) {
		col = mix(vec3(0.10, 0.098, 0.10), vec3(0.20, 0.19, 0.18), smoothstep(0.35, 0.7, big.g)) * (0.8 + 0.3 * fine.b);
	} else if (kind < 4.5) {
		col = mix(vec3(0.44, 0.36, 0.25), vec3(0.34, 0.27, 0.185), big.g) * mix(0.55, 1.0, smoothstep(0.25, 1.7, wp.y));
	} else if (kind < 5.5) {
		col = mix(lawn, vec3(0.17, 0.145, 0.115), smoothstep(0.35, 0.6, mid.r * 0.5 + big.g * 0.5));
	} else if (kind < 6.5) {
		// Hydrangeas: round heads in pinks and blues over deep green.
		vec2 q = wp.xz * 2.3;
		vec3 h = hash32(mod(floor(q), 512.0));
		float d = length(fract(q) - 0.5 - (h.xy - 0.5) * 0.4);
		vec3 bloom = mix(vec3(0.62, 0.22, 0.36), vec3(0.28, 0.30, 0.66), smoothstep(0.35, 0.65, big.g + (h.z - 0.5) * 0.3));
		col = mix(vec3(0.035, 0.075, 0.022) * (0.6 + mid.g), bloom * (0.75 + 0.5 * h.x), smoothstep(0.42, 0.30, d) * step(h.y, 0.75));
	} else {
		col = mix(vec3(0.030, 0.048, 0.022), vec3(0.062, 0.078, 0.034), big.g) * (0.7 + 0.6 * mid.r);
	}
	ALBEDO = col * mix(1.0, 0.55, wetness * 0.8);
	ROUGHNESS = rough;
	SPECULAR = 0.3;
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(n + vec3(bump.x, 0.0, bump.y)), 0.0)).xyz);
}
