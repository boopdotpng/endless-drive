shader_type spatial;
// Yards. UV metres (local x, z or along/across), COLOR tint + seed, UV2 (kind, extra).
// 0 lawn, 1 concrete, 2 brick pavers, 3 mulch, 4 pool water, 5 flagstone, 6 asphalt, 7 gravel, 8 deck, 9 coping.
#include "res://src/atmosphere/shaders/common.gdshaderinc"
varying vec3 wp;
varying vec3 wn;
varying flat vec4 tint;
varying flat vec2 info;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz + vec3(world_origin.x, 0.0, world_origin.y);
	wn = normalize(mat3(MODEL_MATRIX) * NORMAL);
	tint = COLOR;
	info = UV2;
}

void fragment() {
	vec3 base = pow(tint.rgb, vec3(2.2));
	int kind = int(info.x + 0.5);
	vec2 p = UV;
	float fx = max(length(vec2(dFdx(p.x), dFdy(p.x))), 1e-4);
	float fy = max(length(vec2(dFdx(p.y), dFdy(p.y))), 1e-4);
	float px = max(fx, fy);
	float near = 1.0 - smoothstep(0.01, 0.08, px);
	vec4 big = texture(noise_tex, wp.xz / 16.0);
	vec4 mid = texture(noise_tex, wp.xz / 3.0);
	vec4 fine = texture(noise_tex, wp.xz * 1.7);
	vec4 grit = texture(asphalt_tex, wp.xz * 0.7);
	vec3 n = normalize(wn);
	float rough = 0.95;
	float spec = 0.3;
	vec3 emit = vec3(0.0);
	float wet = wetness;
	if (kind == 0) {
		// Lawn: mown stripes, dry patches (tint.a high = thirsty), clover.
		float dry = clamp(tint.a * 1.5 - 0.5 + (big.r - 0.5) * 1.6 + (mid.g - 0.5) * 0.5, 0.0, 1.0);
		base = mix(base, vec3(dot(base, vec3(0.4))), 0.28) * 0.78;
		vec3 straw = vec3(0.27, 0.215, 0.11);
		base = mix(base, straw, dry * 0.8);
		base *= 0.70 + 0.35 * mid.r + 0.45 * (fine.a - 0.5) * near + 0.25 * (fine.r - 0.5);
		base *= 0.95 + 0.07 * sign(sin(p.x * 5.7)) * step(tint.a, 0.45) * (1.0 - smoothstep(0.1, 0.4, fx));
		n = normalize(n + vec3(fine.r - 0.5, 0.0, fine.g - 0.5) * 0.5 * near);
		wet *= 0.4;
	} else if (kind == 1 || kind == 9) {
		float seam = max(pulse_aa(p.x + 0.01, 1.5, 0.02, fx), pulse_aa(p.y + 0.01, 1.5, 0.02, fy));
		float crack = smoothstep(0.75, 0.95, texture(noise_tex, wp.xz / 7.0).b);
		base *= (0.80 + 0.22 * big.r + 0.12 * (grit.b - 0.5)) * (1.0 - 0.45 * seam * step(info.x, 1.5)) * (1.0 - 0.35 * crack * step(info.x, 1.5));
		if (info.y > 0.5) { // Drive: oil under where the car stands, tyre-polished tracks.
			float oil = smoothstep(0.7, 0.0, length((p - vec2(info.y * 0.5, 3.2)) * vec2(1.4, 0.7))) * (0.5 + 0.5 * mid.r);
			base *= 1.0 - 0.5 * oil;
		}
		rough = 0.85;
	} else if (kind == 2) {
		float row = floor(p.y / 0.11);
		float bx = p.x + mod(row, 2.0) * 0.11;
		float j = clamp(pulse_aa(p.y, 0.11, 0.010, fy) + pulse_aa(bx, 0.22, 0.010, fx), 0.0, 1.0);
		base *= (0.72 + 0.5 * hash12(vec2(floor(bx / 0.22), row)) * near + 0.25 * (1.0 - near)) * (1.0 - 0.5 * j) * (0.85 + 0.25 * big.r);
	} else if (kind == 3) {
		base *= 0.55 + 0.7 * fine.r + 0.4 * (grit.b - 0.5);
	} else if (kind == 4) {
		// Pool: tiled bed seen through moving water, lamp-lit at night.
		vec3 v = normalize(wp - vec3(world_origin.x, 0.0, world_origin.y) - CAMERA_POSITION_WORLD);
		vec2 q = p + v.xz / max(-v.y, 0.25) * 0.9;
		float t = TIME * 0.35;
		vec2 a = texture(noise_tex, wp.xz / 2.3 + t * vec2(0.10, 0.07)).rg - texture(noise_tex, wp.xz / 1.7 - t * vec2(0.08, 0.11)).rg;
		q += a * 0.25;
		float ca = texture(noise_tex, q / 1.6 + t * 0.06).b * texture(noise_tex, q / 1.3 - t * 0.05).b;
		float tile = max(pulse_aa(q.x, 0.3, 0.02, px), pulse_aa(q.y, 0.3, 0.02, px));
		vec3 bed = mix(vec3(0.04, 0.36, 0.44), vec3(0.10, 0.60, 0.66), 0.5 + 0.5 * big.r) * (1.0 - 0.15 * tile) + vec3(0.6, 0.8, 0.7) * ca * 0.5;
		base = bed * 0.55;
		emit = bed * vec3(0.30, 1.0, 1.05) * night * 0.95 * tint.a;
		n = normalize(vec3(a.x * 0.22, 1.0, a.y * 0.22));
		rough = 0.03;
		spec = 0.6;
		wet = 0.0;
	} else if (kind == 5) {
		vec2 q = p / 0.62;
		vec2 c = floor(q);
		float d1 = 9.0; float d2 = 9.0; float id = 0.0;
		for (int i = -1; i <= 1; i++) for (int j = -1; j <= 1; j++) {
			vec2 o = c + vec2(float(i), float(j));
			vec3 h = hash32(o + 3.0);
			float dd = length(o + 0.5 + (h.xy - 0.5) * 0.8 - q);
			if (dd < d1) { d2 = d1; d1 = dd; id = h.z; } else { d2 = min(d2, dd); }
		}
		float joint = smoothstep(0.10, 0.03, d2 - d1);
		base = mix(base * (0.7 + 0.5 * id), vec3(0.10, 0.13, 0.05), joint) * (0.85 + 0.3 * mid.r);
	} else if (kind == 6) {
		base *= 0.8 + 0.4 * grit.b;
	} else if (kind == 7) {
		base *= 0.6 + 0.55 * grit.b + 0.35 * mid.r;
	} else if (kind == 8) {
		float bd = floor(p.x / 0.14);
		base *= (0.75 + 0.35 * hash11(bd)) * (1.0 - 0.7 * pulse_aa(p.x, 0.14, 0.012, fx)) * (0.8 + 0.35 * texture(noise_tex, vec2(p.x * 3.0, p.y * 0.25)).r);
		rough = 0.7;
	}
	if (kind != 4) {
		float pud = smoothstep(0.55, 0.75, big.g + wet * 0.35) * wet * step(0.5, info.x);
		base *= 1.0 - 0.42 * wet;
		rough = mix(rough, mix(0.5, 0.06, pud), wet);
	}
	ALBEDO = base;
	ROUGHNESS = rough;
	SPECULAR = spec;
	EMISSION = emit;
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
}
