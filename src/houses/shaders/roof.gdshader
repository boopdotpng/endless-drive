shader_type spatial;
render_mode cull_disabled;
// Roofs. UV metres (x along the eave, y up the slope), COLOR tint + house seed, UV2.x kind (+8 for ridge caps).
#include "res://src/atmosphere/shaders/common.gdshaderinc"
varying vec3 wn;
varying vec3 wp;
varying flat vec4 tint;
varying flat float kindf;

void vertex() {
	wn = normalize(mat3(MODEL_MATRIX) * NORMAL);
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz + vec3(world_origin.x, 0.0, world_origin.y);
	tint = COLOR;
	kindf = UV2.x;
}

void fragment() {
	vec3 n = normalize(wn);
	vec3 base = pow(tint.rgb, vec3(2.2));
	int kind = int(kindf + 0.5);
	bool cap = kind >= 8;
	if (cap) { kind -= 8; }
	float sd = floor(tint.a * 63.0 + 0.5);
	float x = UV.x;
	float y = UV.y;
	float fx = max(length(vec2(dFdx(x), dFdy(x))), 1e-4);
	float fy = max(length(vec2(dFdx(y), dFdy(y))), 1e-4);
	float px = max(fx, fy);
	vec4 big = texture(noise_tex, wp.xz / 11.0 + sd * 0.13);
	vec4 mid = texture(noise_tex, vec2(x, y) / 2.0 + sd * 0.27);
	vec2 g = vec2(0.0);
	float rough = 0.92;
	float metal = 0.0;
	if (kind == 0) { // Composition shingles.
		const float P = 0.145;
		float row = floor(y / P);
		float bx = x + row * 0.19 + 0.05 * hash11(row);
		float d = 1.0 - smoothstep(0.03, 0.14, px);
		float h = hash12(vec2(floor(bx / 0.17), row) + sd);
		base *= (0.80 + 0.40 * h * d + 0.20 * (1.0 - d)) * (1.0 - 0.45 * pulse_aa(y, P, 0.02, fy)) * (1.0 - 0.25 * pulse_aa(bx, 0.34, 0.012, fx));
		base *= 0.85 + 0.25 * big.r;
	} else if (kind == 1) { // Clay barrel tile.
		const float W = 0.24;
		const float P = 0.38;
		float d = 1.0 - smoothstep(0.03, 0.15, px);
		float row = floor(y / P);
		float col = floor(x / W);
		float a = fract(x / W) * 6.2832;
		float h = hash12(vec2(col, row) + sd);
		float s = sin(a);
		g.x = cos(a) * 0.95 * d;
		float valley = smoothstep(-0.2, -1.0, s);
		base *= (0.70 + 0.55 * h * d + 0.27 * (1.0 - d));
		base = mix(base, base * vec3(1.25, 1.12, 0.85), step(0.86, h) * d);
		base *= mix(0.80, 1.0 - 0.62 * valley, d);
		base *= 1.0 - 0.5 * pulse_aa(y, P, 0.045, fy);
		base *= 0.85 + 0.28 * big.r;
		rough = 0.85;
	} else if (kind == 2) { // Cedar shake: ragged courses.
		const float P = 0.24;
		float bw = 0.16;
		float col = floor(x / bw);
		float yy = y + 0.05 * hash11(col + sd);
		float row = floor(yy / P);
		float bx = x + row * 0.41;
		float d = 1.0 - smoothstep(0.03, 0.14, px);
		float h = hash12(vec2(floor(bx / bw), row) + sd);
		base *= (0.62 + 0.72 * h * d + 0.36 * (1.0 - d)) * (1.0 - 0.6 * pulse_aa(yy, P, 0.03, fy)) * (1.0 - 0.4 * pulse_aa(bx, bw, 0.012, fx));
		base = mix(base, vec3(dot(base, vec3(0.34))) * vec3(1.05, 1.0, 0.94), 0.35 * big.r);
	} else if (kind == 3) { // Gravel and rolled roofing.
		vec4 fine = texture(asphalt_tex, wp.xz * 0.6);
		base *= (0.72 + 0.35 * big.r) * (0.75 + 0.5 * fine.b) * (1.0 - 0.2 * pulse_aa(wp.x, 0.95, 0.04, length(vec2(dFdx(wp.x), dFdy(wp.x)))));
		base = mix(base, base * 0.55, smoothstep(0.6, 0.85, texture(noise_tex, wp.xz / 23.0).g) * 0.7);
	} else if (kind == 4) { // Standing seam metal.
		float s = pulse_aa(x, 0.42, 0.03, fx);
		base *= (1.0 - 0.35 * pulse_aa(x - 0.03, 0.42, 0.03, fx)) * (1.0 + 0.25 * s) * (0.9 + 0.16 * mid.r);
		rough = 0.45;
		metal = 0.35;
	} else { // Flat concrete tile.
		const float P = 0.33;
		float row = floor(y / P);
		float bx = x + mod(row, 2.0) * 0.165;
		float d = 1.0 - smoothstep(0.03, 0.15, px);
		float h = hash12(vec2(floor(bx / 0.33), row) + sd);
		base *= (0.82 + 0.30 * h * d + 0.15 * (1.0 - d)) * (1.0 - 0.55 * pulse_aa(y, P, 0.03, fy)) * (1.0 - 0.45 * pulse_aa(bx, 0.33, 0.012, fx)) * (0.88 + 0.2 * big.r);
		rough = 0.8;
	}
	if (cap) { base = pow(tint.rgb, vec3(2.2)) * (0.72 + 0.3 * mid.r) * (1.0 - 0.45 * pulse_aa(x, 0.33, 0.03, fx)); }
	// Leaves and stains gather low on the slope and in the north shade.
	base *= 1.0 - 0.22 * smoothstep(0.5, 0.9, big.g) ;
	if (!FRONT_FACING) {
		base = vec3(0.42, 0.37, 0.30) * 0.5;
		n = -n;
		g = vec2(0.0);
	}
	base *= mix(1.0, 0.55, wetness);
	rough = mix(rough, 0.28, wetness * 0.8);
	vec3 T = normalize(cross(vec3(0.0, 1.0, 0.0), n) + vec3(1e-4, 0.0, 0.0));
	n = normalize(n + T * g.x);
	ALBEDO = base;
	ROUGHNESS = rough;
	METALLIC = metal;
	SPECULAR = 0.4;
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
}
