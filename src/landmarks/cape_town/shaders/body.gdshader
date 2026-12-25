shader_type spatial;
// Cape Town landmark walls: rust-ochre Table Mountain sandstone, crisp white coastal plaster,
// luminous sculpted stadium membrane, lighthouse red/white masonry, and warm sunset/dusk floodlighting.
#include "res://src/atmosphere/shaders/common.gdshaderinc"
uniform vec4 grid[64];     // bay, window w, floor h, window h
uniform vec4 look[64];     // kind, share lit, warmth, metallic
uniform vec4 finish[64];   // roughness, spandrel shade
uniform vec3 lamp[64];     // floodlight colour
varying flat vec4 g;
varying flat vec4 k;
varying flat vec4 f;
varying flat vec3 fl;
varying flat float seed;
varying float flood;
varying float hgt;
varying vec3 NORMAL_W;

void vertex() {
	int i = int(UV2.x + 0.5);
	g = grid[i]; k = look[i]; f = finish[i]; fl = lamp[i];
	seed = floor(COLOR.a * 255.0 + 0.5);
	flood = UV2.y;
	hgt = VERTEX.y;
	NORMAL_W = NORMAL;
}

vec3 room(vec2 cell, float share, float warmth, float merged) {
	vec3 h = hash32(cell + seed * vec2(3.0, 1.0));
	float floor_h = hash12(vec2(cell.y, seed + 5.0));
	float dusk_on = smoothstep(0.0, 0.25, max(night, 0.28) * 1.25 - h.z);
	float on = step(h.x, share * (0.45 + 1.15 * floor_h)) * dusk_on;
	on = mix(on, 3.0 * share * h.x * h.x * (0.45 + 1.15 * floor_h) * max(night, 0.25), min(merged, 1.0));
	vec3 cool = mix(vec3(0.86, 0.95, 1.0), vec3(1.0, 0.92, 0.74), h.y);
	vec3 warm = mix(vec3(1.0, 0.62, 0.24), vec3(1.0, 0.84, 0.50), h.y);
	return mix(cool, warm, step(1.0 - warmth, fract(h.y * 7.7 + floor_h))) * on * (0.45 + 0.85 * fract(h.x * 37.0));
}

void fragment() {
	vec3 tint = pow(COLOR.rgb, vec3(2.2));
	float x = UV.x, y = UV.y;
	float fx = max(length(vec2(dFdx(x), dFdy(x))), 1e-4);
	float fy = max(length(vec2(dFdx(y), dFdy(y))), 1e-4);
	int kind = int(k.x + 0.5);
	vec4 grime = texture(noise_tex, vec2(x / 21.0, y / 47.0) + seed * 0.137);
	vec4 fine = texture(noise_tex, vec2(x, y) / 5.0);
	vec3 base = tint * (0.88 + 0.20 * grime.r + 0.08 * (fine.g - 0.5));
	float rough = f.x, metal = k.w;
	vec3 emit = vec3(0.0);
	float glass = 0.0;
	if (kind == 5) { // stratified Cape sandstone blocks
		float row = floor(y / g.z);
		float bx = x + row * g.x * 0.5;
		float mortar = max(pulse_aa(y, g.z, 0.04, fy), pulse_aa(bx, g.x, 0.04, fx));
		base *= (1.0 - 0.30 * mortar) * (0.90 + 0.22 * hash12(vec2(floor(bx / g.x), row)) * (1.0 - smoothstep(0.1, 0.6, max(fx, fy))) + 0.05 * smoothstep(0.1, 0.6, max(fx, fy)));
	} else if (kind == 7) { // stadium curved ribs / fluted columns
		float a = fract(x / g.x), d = 1.0 - smoothstep(0.12, 0.45, fx / g.x);
		base *= mix(0.94, 0.80 + 0.26 * sin(3.14159 * a), d);
	} else if (kind == 6) { // timber boardwalk / standing seams
		base *= 1.0 - 0.24 * pulse_aa(x, g.x, 0.07, fx);
	} else if (kind == 8) { // Green Point Lighthouse iconic diagonal red & white candy stripes!
		float diag = fract((x + y * 1.15) / g.x);
		float stripe = smoothstep(0.47, 0.53, diag) * (1.0 - smoothstep(0.95, 1.0, diag));
		vec3 red = vec3(0.72, 0.06, 0.05);
		vec3 wht = vec3(0.96, 0.95, 0.92);
		base = mix(wht, red, stripe) * (0.92 + 0.14 * grime.r);
	} else if (kind < 4) {
		float wx0 = (g.x - g.y) * 0.5;
		float sill = (g.z - g.w) * (kind == 0 ? 0.40 : 0.5);
		float col = kind == 3 ? 1.0 : pulse_aa(x - wx0, g.x, g.y, fx);
		float rowm = pulse_aa(y - sill, g.z, g.w, fy);
		float win = col * rowm * step(0.01, g.y + (kind == 3 ? 1.0 : 0.0));
		if (k.y < 0.001) { win *= 0.0; base *= mix(1.0, f.y, rowm); }
		if (kind == 1) { base = mix(base, base * f.y, col * (1.0 - rowm)); }
		if (kind == 2) { base = mix(base, base * f.y * (0.92 + 0.16 * hash12(floor(vec2(x / g.x, y / g.z)))), col * (1.0 - rowm)); }
		if (kind == 0) { base *= 1.0 - 0.16 * pulse_aa(y - sill + 0.14, g.z, 0.14, fy) * col; }
		float near = 1.0 - smoothstep(0.02, 0.10, max(fx, fy));
		float bars = near * max(pulse_aa(x - wx0, g.x, 0.05, fx) + pulse_aa(x - wx0 - g.y + 0.05, g.x, 0.05, fx), kind == 2 ? 0.0 : pulse_aa(y - sill - g.w * 0.5, g.z, 0.05, fy));
		glass = win * (1.0 - bars);
		float rw = kind >= 2 ? g.x * 2.0 : g.x;
		float lod = max(log2(max(fx * 1.6 / rw, fy * 1.6 / g.z)), 0.0);
		float a = floor(lod), b = lod - a;
		vec2 cell = vec2(x / rw, y / g.z);
		vec3 ra = room(floor(cell / exp2(a)) + a * 19.0, k.y, k.z, a);
		vec3 rb = room(floor(cell / exp2(a + 1.0)) + (a + 1.0) * 19.0, k.y, k.z, a + 1.0);
		vec3 r = mix(ra, rb, b);
		emit += r * glass * mix(1.4, 2.3, clamp(lod * 0.5, 0.0, 1.0));
		vec3 pane = mix(vec3(0.025, 0.038, 0.052), tint * 0.32 + 0.02, kind == 2 ? 0.45 : 0.12);
		base = mix(base, pane, glass);
		rough = mix(rough, 0.08, glass);
		metal = mix(metal, kind == 2 ? 0.45 : 0.12, glass);
	}
	float foot = exp(-max(hgt, 0.0) * 0.22) * (1.0 - smoothstep(0.5, 0.9, abs(NORMAL_W.y)));
	base *= mix(vec3(1.0), vec3(0.68, 0.62, 0.72), foot * (1.0 - glass));
	float graze = 0.86 + 0.28 * fine.g;
	float dusk_glow = smoothstep(0.02, 0.45, night + 0.18);
	emit += base * fl * flood * graze * (1.0 - 0.65 * glass) * dusk_glow * 1.85;
	emit += base * vec3(1.0, 0.66, 0.32) * exp(-max(hgt, 0.0) * 0.05) * 0.18 * dusk_glow * (1.0 - glass);
	ALBEDO = base * mix(1.0, 0.82, wetness * smoothstep(0.4, 0.9, NORMAL.y));
	ROUGHNESS = rough * mix(1.0, 0.72, wetness);
	METALLIC = metal;
	EMISSION = emit;
}
