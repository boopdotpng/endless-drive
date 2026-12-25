shader_type spatial;
// Landmark walls, stone and metal. UV metres (y above street), COLOR tint + seed, UV2 (style index, floodlight 0..).
// Style rows come from lm_styles.gd. Far away, lit rooms merge into ever larger cells so a tower keeps its sparkle.
#include "res://src/atmosphere/shaders/common.gdshaderinc"
uniform vec4 grid[40];     // bay, window w, floor h, window h
uniform vec4 look[40];     // kind, share lit, warmth, metallic
uniform vec4 finish[40];   // roughness, spandrel shade
uniform vec3 lamp[40];     // floodlight colour
varying flat vec4 g;
varying flat vec4 k;
varying flat vec4 f;
varying flat vec3 fl;
varying flat float seed;
varying float flood;
varying float hgt;
varying vec3 lp;
varying vec3 wn;
varying vec2 wxz;

void vertex() {
	int i = int(UV2.x + 0.5);
	g = grid[i]; k = look[i]; f = finish[i]; fl = lamp[i];
	seed = floor(COLOR.a * 255.0 + 0.5);
	flood = UV2.y;
	hgt = VERTEX.y;
	lp = VERTEX;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wxz = wp.xz + world_origin.xy;
}

// One room's light: colour * brightness. cell in rooms, n = rooms merged per axis.
vec3 room(vec2 cell, float share, float warmth) {
	vec3 h = hash32(cell + seed * vec2(3.0, 1.0));
	float floor_h = hash12(vec2(cell.y, seed + 5.0));
	float dusk_on = smoothstep(0.0, 0.28, night * 1.40 - h.z * 0.78);
	float on = step(h.x, share * (0.38 + 1.28 * floor_h)) * dusk_on;
	vec3 cool = mix(vec3(0.66, 0.98, 0.80), vec3(1.0, 0.92, 0.72), h.y);      // 1986 Midtown fluorescent tubes
	vec3 warm = mix(vec3(1.0, 0.44, 0.14), vec3(1.0, 0.72, 0.36), h.y);      // warm amber / tungsten interiors
	return mix(cool, warm, step(1.0 - warmth, fract(h.y * 7.7 + floor_h))) * on * (0.38 + 0.88 * fract(h.x * 37.0));
}

void fragment() {
	vec3 tint = pow(COLOR.rgb, vec3(2.2));
	float x = UV.x, y = UV.y;
	float fx = max(length(vec2(dFdx(x), dFdy(x))), 1e-4);
	float fy = max(length(vec2(dFdx(y), dFdy(y))), 1e-4);
	int kind = int(k.x + 0.5);
	vec4 grime = texture(noise_tex, vec2(x / 24.0, y / 50.0) + seed * 0.137);
	vec4 fine = texture(noise_tex, vec2(x, y) / 6.0);
	// Painterly 1986 New York masonry warmth: grounded contact AO, calm large-scale patina, gentle sky lift up tall shafts.
	float ground_ao = 0.78 + 0.22 * smoothstep(0.0, 8.0, hgt);
	float sky_lift = 0.94 + 0.12 * smoothstep(20.0, 220.0, hgt);
	vec3 base = tint * (0.82 + 0.26 * grime.r + 0.06 * (fine.g - 0.5)) * ground_ao * sky_lift;
	float rough = f.x, metal = k.w;
	vec3 emit = vec3(0.0);
	float glass = 0.0;
	vec3 world_v = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	vec3 world_n = normalize(wn);
	float fres = pow(1.0 - max(dot(world_n, world_v), 0.0), 3.0);
	vec3 refl = reflect(-world_v, world_n);
	float sky_t = smoothstep(-0.18, 0.44, refl.y);
	// Painted sky & sunset reflection for Midtown glass, Art Deco nickel spires, and weathered copper crowns.
	vec3 day_refl = mix(vec3(0.66, 0.60, 0.58), vec3(0.36, 0.52, 0.76), sky_t);
	vec3 dusk_band = vec3(1.0, 0.52, 0.28) * exp(-abs(refl.y - 0.04) * 6.5) * smoothstep(0.0, 0.40, night) * smoothstep(0.95, 0.35, night);
	vec3 night_refl = mix(vec3(0.16, 0.12, 0.18), vec3(0.03, 0.05, 0.11), sky_t) + vec3(0.22, 0.12, 0.06) * exp(-abs(refl.y + 0.02) * 8.0);
	vec3 sky_refl = mix(day_refl, night_refl, smoothstep(0.10, 0.85, night)) + dusk_band;
	if (kind == 5) {                                                     // coursed limestone / granite blocks
		float row = floor(y / g.z);
		float bx = x + row * g.x * 0.5;
		float mortar = max(pulse_aa(y, g.z, 0.035, fy), pulse_aa(bx, g.x, 0.035, fx));
		float bevel = pulse_aa(y - 0.05, g.z, 0.05, fy) * (1.0 - smoothstep(0.08, 0.45, fy));
		base *= (1.0 - 0.36 * mortar + 0.07 * bevel) * (0.87 + 0.26 * hash12(vec2(floor(bx / g.x), row)) * (1.0 - smoothstep(0.1, 0.6, max(fx, fy))) + 0.06 * smoothstep(0.1, 0.6, max(fx, fy)));
	} else if (kind == 6) {                                              // Art Deco fluted nickel / copper seams
		float seam = pulse_aa(x, g.x, 0.08, fx);
		float highlight = pulse_aa(x - 0.09, g.x, 0.10, fx) * (1.0 - smoothstep(0.06, 0.42, fx));
		base *= (1.0 - 0.28 * seam + 0.14 * highlight);
	} else if (kind < 4) {
		float wx0 = (g.x - g.y) * 0.5;
		float sill = (g.z - g.w) * (kind == 0 ? 0.42 : 0.5);
		float col = kind == 3 ? 1.0 : pulse_aa(x - wx0, g.x, g.y, fx);
		float rowm = pulse_aa(y - sill, g.z, g.w, fy);
		float win = col * rowm * step(0.01, g.y + (kind == 3 ? 1.0 : 0.0));
		if (k.y < 0.001) { win *= 0.0; base *= mix(1.0, f.y, rowm); }
		if (kind == 1) { base = mix(base, base * f.y, col * (1.0 - rowm)); }
		if (kind == 2) { base = mix(base, base * f.y * (0.90 + 0.18 * hash12(floor(vec2(x / g.x, y / g.z)))), col * (1.0 - rowm)); }
		if (kind == 0) {
			// Recessed stone window shadow under sill & warm limestone lintel highlight.
			base *= 1.0 - 0.22 * pulse_aa(y - sill + 0.15, g.z, 0.15, fy) * col;
			base *= 1.0 + 0.08 * pulse_aa(y - sill - g.w - 0.10, g.z, 0.12, fy) * col * (1.0 - smoothstep(0.08, 0.4, fy));
		}
		if (kind == 2 || kind == 3) {
			base *= 1.0 - 0.16 * pulse_aa(y - sill + 0.16, g.z, 0.18, fy);
		}
		// Frame and glazing bar.
		float near = 1.0 - smoothstep(0.02, 0.10, max(fx, fy));
		float bars = near * max(pulse_aa(x - wx0, g.x, 0.055, fx) + pulse_aa(x - wx0 - g.y + 0.055, g.x, 0.055, fx), kind == 2 ? 0.0 : pulse_aa(y - sill - g.w * 0.5, g.z, 0.055, fy));
		glass = win * (1.0 - bars);
		// Rooms, merged per axis so that a cell stays about a pixel wide. Merged cells drift towards the average:
		// real towers a few kilometres off are an even shimmer with a few brighter floors.
		float rw = kind == 1 && g.x < 1.5 ? g.x * 3.0 : (kind >= 2 ? g.x * 3.0 : g.x);
		vec2 lod2 = max(log2(max(vec2(fx * 1.25 / rw, fy * 1.25 / g.z), 1e-4)), vec2(0.0));
		vec2 la = floor(lod2);
		float lod = max(lod2.x, lod2.y);
		vec2 cell = vec2(x / rw, y / g.z);
		vec3 ra = room(floor(cell / exp2(la)) + la * 19.0, k.y, k.z);
		vec3 rb = room(floor(cell / exp2(la + 1.0)) + (la + 1.0) * 19.0, k.y, k.z);
		vec3 r = mix(ra, rb, max(fract(lod2.x), fract(lod2.y)));
		vec3 mean = mix(vec3(0.84, 0.97, 0.84), vec3(1.0, 0.66, 0.32), k.z) * k.y * 0.74 * smoothstep(0.05, 0.82, night);
		r = mix(mean, r, 1.0 / (1.0 + 0.45 * (lod2.x + lod2.y)));
		// Ceiling fittings, blinds and a brighter head of the window up close.
		vec2 q = vec2(fract(cell.x), fract((y - sill) / g.z) * g.z / g.w);
		vec3 h = hash32(floor(cell) + seed);
		float inside = 0.54 + 0.76 * smoothstep(0.24, 1.0, q.y);
		inside *= mix(1.0, 0.60, step(0.5, h.z) * step(1.0 - 0.75 * h.y, q.y));
		inside *= 1.0 - 0.52 * step(q.y, 0.30 + 0.12 * h.x) * step(0.35, fract(x * 1.3 + h.x * 9.0));
		inside += 1.15 * step(0.86, q.y) * step(0.5, fract(x / 1.2)) * (1.0 - k.z);
		r *= mix(1.0, inside, near);
		// The averaged glass keeps its true share of the wall; a small lift keeps distant windows readable.
		emit += r * glass * (kind == 2 || kind == 3 ? 0.68 : 1.08) * mix(1.05, 1.95, clamp(lod * 0.5, 0.0, 1.0));
		vec3 deep_pane = mix(vec3(0.032, 0.044, 0.056), tint * 0.34 + vec3(0.02, 0.024, 0.030), kind == 2 ? 0.52 : 0.16);
		float pane_var = 0.90 + 0.20 * hash12(floor(vec2(x / g.x, y / g.z)) + seed * 3.1);
		vec3 pane = mix(deep_pane * pane_var, sky_refl, (0.24 + 0.58 * fres) * (kind == 2 ? 0.95 : 0.58));
		base = mix(base, pane, glass);
		rough = mix(rough, 0.08, glass);
		metal = mix(metal, kind == 2 ? 0.48 : 0.12, glass);
		emit += sky_refl * glass * (0.05 + 0.16 * fres) * (kind == 2 ? 0.95 : 0.40) * (0.25 + 0.75 * night);
	}
	// Art Deco stainless/nickel spires, gold domes, and copper patina catch crisp silver-blue sky & golden dusk sheen.
	if (metal > 0.50 && glass < 0.1) {
		base = mix(base, base * 0.72 + sky_refl * 0.55, 0.24 + 0.46 * fres);
		emit += sky_refl * (0.08 + 0.18 * fres) * (1.0 - night * 0.45) * metal;
	}
	// Floodlights graze limestone setbacks & crowns; warm sodium street light spills onto lower avenues.
	float dusk_flood = smoothstep(0.08, 0.68, night);
	float graze = 0.86 + 0.28 * grime.r;
	emit += base * fl * flood * graze * (1.0 - 0.72 * glass) * dusk_flood * 1.68;
	vec3 bounce = mix(vec3(1.0, 0.54, 0.20), street_glow(wxz) * 0.85 + vec3(0.40, 0.20, 0.08), 0.24);
	emit += base * bounce * exp(-max(hgt, 0.0) * 0.065) * 0.26 * dusk_flood * (1.0 - glass * 0.85);
	ALBEDO = base * mix(1.0, 0.75, wetness * smoothstep(0.4, 0.9, NORMAL.y));
	ROUGHNESS = rough * mix(1.0, 0.7, wetness);
	METALLIC = metal;
	EMISSION = emit;

}
