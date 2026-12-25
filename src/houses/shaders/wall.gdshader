shader_type spatial;
// House walls and trim. UV metres (x along, y above the floor), COLOR sRGB tint + house seed,
// UV2 (kind, wall top height; 50 = no eave shade). Kinds are listed in house_style.gd.
#include "res://src/atmosphere/shaders/common.gdshaderinc"
global uniform float house_hour;
varying vec3 wn;
varying flat vec4 tint;
varying flat vec2 info;

void vertex() {
	wn = normalize(mat3(MODEL_MATRIX) * NORMAL);
	tint = COLOR;
	info = UV2;
}

void fragment() {
	vec3 n = normalize(wn);
	vec3 base = pow(tint.rgb, vec3(2.2));
	base = max(mix(vec3(dot(base, vec3(0.3, 0.6, 0.1))), base, 1.22), 0.0) * 0.80; // Sunlit paint clips to white otherwise.
	int kind = int(info.x + 0.5);
	float sd = tint.a * 63.0;
	float x = UV.x;
	float y = UV.y;
	float fx = max(length(vec2(dFdx(x), dFdy(x))), 1e-4);
	float fy = max(length(vec2(dFdx(y), dFdy(y))), 1e-4);
	float px = max(fx, fy);
	float near = 1.0 - smoothstep(0.006, 0.05, px);
	vec4 big = texture(noise_tex, vec2(x, y) / 9.0 + sd * 0.17);
	vec4 mid = texture(noise_tex, vec2(x, y) / 2.2 + sd * 0.31);
	vec2 g = vec2(0.0); // Slope of the relief along x and up.
	float rough = 0.88;
	float spec = 0.35;
	float metal = 0.0;
	vec3 emit = vec3(0.0);
	float dirt = 1.0;
	if (kind == 0) { // Stucco, sand finish.
		vec4 fine = texture(asphalt_tex, vec2(x, y) * 0.9);
		g = (fine.rg - 0.5) * 0.35 * near;
		base *= 0.90 + 0.16 * big.r + 0.05 * (mid.g - 0.5);
		base *= 1.0 - 0.10 * smoothstep(0.62, 0.9, big.b);
	} else if (kind == 1) { // Lap siding.
		const float P = 0.17;
		float f = fract(y / P);
		float lip = pulse_aa(y, P, 0.022, fy);
		base *= (0.93 + 0.12 * hash12(vec2(floor(y / P), sd))) * (1.0 - 0.55 * lip) * (0.94 + 0.1 * mid.r);
		g.y = -0.16 * (1.0 - smoothstep(0.02, 0.10, fy)) * step(0.1, f);
		rough = 0.7;
	} else if (kind == 2) { // Board and batten.
		const float P = 0.40;
		float f = fract(x / P);
		float edge = pulse_aa(x + 0.012, P, 0.012, fx) + pulse_aa(x - 0.055, P, 0.012, fx);
		base *= (1.0 - 0.5 * edge) * (0.92 + 0.12 * big.r);
		base *= 1.0 + 0.07 * step(f, 0.14);
		rough = 0.75;
	} else if (kind == 3) { // Brick.
		float row = floor(y / 0.076);
		float bx = x + row * 0.11;
		float d = 1.0 - smoothstep(0.02, 0.09, px);
		float h = hash12(vec2(floor(bx / 0.22), row) + sd);
		float mortar = clamp(pulse_aa(y, 0.076, 0.012, fy) + pulse_aa(bx, 0.22, 0.012, fx), 0.0, 1.0);
		vec3 b = base * (0.72 + 0.55 * h * d + 0.27 * (1.0 - d));
		b = mix(b, b * vec3(0.62, 0.55, 0.55), step(0.88, h) * d);
		base = mix(b, vec3(0.50, 0.46, 0.41), mortar * 0.75) * (0.86 + 0.24 * big.r);
	} else if (kind == 4) { // Board-formed concrete.
		float row = floor(y / 0.19);
		float seam = pulse_aa(y, 0.19, 0.010, fy);
		float grain = texture(noise_tex, vec2(x * 0.35 + row * 3.7, y * 5.0)).r;
		base *= (0.86 + 0.16 * hash12(vec2(row, floor((x + row * 1.3) / 2.4)))) * (1.0 - 0.35 * seam) * (0.82 + 0.30 * grain) * (0.86 + 0.22 * big.r);
		float hole = smoothstep(0.03, 0.02, length(vec2(fract(x / 1.2) - 0.5, (fract(y / 1.14) - 0.5) * 0.95) * 1.2));
		base *= 1.0 - 0.6 * hole;
		rough = 0.8;
	} else if (kind == 5) { // Slumped block.
		float row = floor(y / 0.105);
		float bx = x + mod(row, 2.0) * 0.2;
		float h = hash12(vec2(floor(bx / 0.4), row) + sd);
		float mortar = clamp(pulse_aa(y, 0.105, 0.014, fy) + pulse_aa(bx, 0.4, 0.014, fx), 0.0, 1.0);
		base *= (0.84 + 0.22 * h) * (1.0 - 0.28 * mortar) * (0.9 + 0.2 * mid.r);
	} else if (kind == 6) { // Rubble stone veneer.
		vec2 q = vec2(x, y) / vec2(0.34, 0.20);
		q.x += floor(q.y) * 0.37;
		vec2 c = floor(q);
		float d1 = 9.0; float d2 = 9.0; float id = 0.0;
		for (int i = -1; i <= 1; i++) for (int j = -1; j <= 1; j++) {
			vec2 o = c + vec2(float(i), float(j));
			vec3 h = hash32(o + sd);
			vec2 e = (o + 0.5 + (h.xy - 0.5) * 0.75 - q);
			float dd = max(abs(e.x) * 0.95, abs(e.y)) + 0.25 * length(e);
			if (dd < d1) { d2 = d1; d1 = dd; id = h.z; } else { d2 = min(d2, dd); }
		}
		float joint = smoothstep(0.10, 0.02 , d2 - d1);
		vec3 s = base * (0.62 + 0.7 * id) * mix(vec3(1.06, 1.0, 0.92), vec3(0.9, 0.95, 1.05), fract(id * 7.0));
		base = mix(s * (0.85 + 0.3 * mid.r), base * 0.45, joint * mix(0.4, 1.0, near));
		g = vec2(d2 - d1 < 0.15 ? 0.2 : 0.0) * near;
	} else if (kind == 7 || kind == 9) { // Paint, or dark metal.
		base *= 0.94 + 0.10 * big.r;
		rough = kind == 9 ? 0.4 : 0.62;
		metal = kind == 9 ? 0.6 : 0.0;
	} else if (kind == 8) { // Cedar shingles.
		float row = floor(y / 0.16);
		float bx = x + row * 0.37;
		float w = 0.15;
		float h = hash12(vec2(floor(bx / w), row) + sd);
		base *= (0.72 + 0.45 * h * near + 0.22 * (1.0 - near)) * (1.0 - 0.5 * pulse_aa(y, 0.16, 0.018, fy)) * (1.0 - 0.35 * pulse_aa(bx, w, 0.008, fx));
	} else if (kind == 10) { // Grooved plywood and tongue-and-groove wood.
		float bd = floor(x / 0.2);
		float grain = texture(noise_tex, vec2(x * 4.0, y * 0.22) + bd * 0.37).r;
		base *= (0.80 + 0.22 * hash12(vec2(bd, sd))) * (0.74 + 0.45 * grain) * (1.0 - 0.65 * pulse_aa(x, 0.2, 0.012, fx));
		rough = 0.68;
	} else if (kind == 11) { // Louvres and shutters.
		float f = pulse_aa(y, 0.055, 0.02, fy);
		float rail = 1.0 - smoothstep(0.03, 0.04, x);
		base *= mix(1.0 - 0.6 * f, 1.0, rail);
		rough = 0.6;
	} else if (kind == 12) { // Neon tube.
		float buzz = 1.0 - 0.25 * step(0.965, hash11(floor(TIME * 9.0) + sd)) * step(0.8, fract(sd * 0.37));
		float on = smoothstep(0.05, 0.5, night) * buzz;
		emit = (base * 7.0 + 0.5) * on;
		base = mix(vec3(0.75), base, 0.3);
		dirt = 0.0;
	} else if (kind == 13) { // Porch lantern glass.
		float e = house_hour < 12.0 ? house_hour + 24.0 : house_hour;
		float r1 = hash11(sd + 3.1);
		float on = step(0.22, r1) * step(17.4 + r1, e) * step(e, mix(23.0, 31.0, step(0.55, fract(r1 * 7.0)))) * smoothstep(0.08, 0.35, night);
		emit = base * 5.0 * on;
		base = vec3(0.6, 0.55, 0.45);
		dirt = 0.0;
	} else if (kind == 14) { // Terrazzo.
		vec3 c = hash32(floor(vec2(x, y) * 45.0));
		base = mix(base, c * 0.8, step(0.72, c.x) * 0.5 * near);
		rough = 0.35;
	} else if (kind == 15) { // Breeze block screen: rings in a square grid.
		vec2 q = fract(vec2(x, y) / 0.30) - 0.5;
		float r = length(q);
		float aa = px / 0.30;
		float ring = smoothstep(0.36 - aa, 0.36, r) * smoothstep(0.47, 0.47 - aa, r);
		float sq = smoothstep(0.44 - aa, 0.44, max(abs(q.x), abs(q.y)));
		float cross = smoothstep(0.05 + aa, 0.05, min(abs(q.x), abs(q.y))) * step(r, 0.4);
		float solid = clamp(ring + sq + cross, 0.0, 1.0);
		solid = mix(solid, 0.55, smoothstep(0.05, 0.25, aa));
		base *= mix(0.10, 1.0, solid);
	} else if (kind == 17) { // Bark: rings on palms, ridges on trees.
		vec4 k = texture(noise_tex, vec2(x * 0.7, y * 0.9));
		base *= (0.62 + 0.6 * k.r) * (1.0 - 0.30 * pulse_aa(y + 0.05 * k.g, 0.21, 0.06, fy));
		rough = 0.95;
	} else { // Awning canvas, striped.
		float s = pulse_aa(x, 0.36, 0.18, fx) * step(0.4, fract(sd * 0.71));
		base = mix(base, vec3(0.86, 0.82, 0.74), s) * (0.9 + 0.15 * mid.r);
		rough = 0.9;
	}
	// Weather: streaks from the top, splash at the ground, shade under the eave.
	float wall_like = step(info.y, 49.0) * dirt;
	float streak = texture(noise_tex, vec2(x / 6.0, y / 40.0) + sd * 0.41, 2.5).g;
	base *= 1.0 - 0.13 * smoothstep(0.5, 0.95, streak) * wall_like * (0.4 + 0.6 * smoothstep(-0.5, 3.0, y));
	base = mix(base, vec3(0.20, 0.16, 0.12), wall_like * 0.42 * smoothstep(0.55, -0.15, y + 0.35 * (mid.r - 0.5)));
	float ao = 1.0 - 0.45 * wall_like * smoothstep(0.75, 0.0, info.y - y);
	ao *= 1.0 - 0.25 * wall_like * smoothstep(0.7, -0.2, y);
	base *= ao;
	float wet = wetness * smoothstep(1.6, -0.3, y + 0.8 * (big.r - 0.5)) * wall_like;
	base *= 1.0 - 0.38 * max(wet, wetness * 0.25);
	rough = mix(rough, rough * 0.55, max(wet, wetness * 0.3));

	vec3 T = normalize(cross(vec3(0.0, 1.0, 0.0), n) + vec3(1e-4, 0.0, 0.0));
	vec3 nn = normalize(n + (T * g.x + vec3(0.0, g.y, 0.0)) * step(abs(n.y), 0.6));
	ALBEDO = base;
	ROUGHNESS = rough;
	SPECULAR = spec;
	METALLIC = metal;
	EMISSION = emit;
	AO = ao;
	NORMAL = normalize((VIEW_MATRIX * vec4(nn, 0.0)).xyz);
}
