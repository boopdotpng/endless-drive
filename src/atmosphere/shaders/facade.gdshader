shader_type spatial;
// Inputs: UV metres (along wall, above ground), COLOR rgb tint + a seed, UV2 (building height, style; roofs -1).
#include "common.gdshaderinc"
#include "music.gdshaderinc"
uniform sampler2D words_tex : filter_linear_mipmap_anisotropic, repeat_disable; // 4 x 16 real words, bake_words.py
uniform sampler2D facade_pbr_tex : filter_linear_mipmap_anisotropic, repeat_enable; // RG masonry/ashlar normal, B roughness, A mortar AO
varying vec3 wp;
varying vec3 wn;
varying flat vec4 b_tint;
varying flat vec2 b_dim;

const float GROUND = 4.5;

float span_aa(float v, float lo, float hi, float f) {
	return clamp((v - lo) / f + 0.5, 0.0, 1.0) * clamp((hi - v) / f + 0.5, 0.0, 1.0);
}

// Retro painted storefront awning palettes (primary colour + stripe companion).
vec3 awning_hue(float h) {
	h = fract(h) * 5.0;
	if (h < 1.0) { return vec3(0.46, 0.10, 0.11); } // Burgundy
	if (h < 2.0) { return vec3(0.08, 0.26, 0.18); } // Forest green
	if (h < 3.0) { return vec3(0.11, 0.18, 0.34); } // Navy
	if (h < 4.0) { return vec3(0.64, 0.24, 0.18); } // Terracotta / Coral
	return vec3(0.56, 0.38, 0.11);                  // Mustard / Ochre
}

// Painted heritage woodwork colours (dark green, oxblood, slate navy, walnut, warm cream).
vec3 woodwork_hue(float h) {
	h = fract(h) * 5.0;
	if (h < 1.0) { return vec3(0.06, 0.17, 0.12); } // Racing green
	if (h < 2.0) { return vec3(0.26, 0.07, 0.08); } // Oxblood maroon
	if (h < 3.0) { return vec3(0.09, 0.13, 0.22); } // Heritage navy
	if (h < 4.0) { return vec3(0.16, 0.10, 0.07); } // Dark walnut
	return vec3(0.12, 0.13, 0.14);                  // Charcoal slate
}

vec3 neon_hue(float h) {
	// Magenta, cyan, violet, amber, acid green, red.
	h = fract(h) * 6.0;
	if (h < 1.7) { return vec3(1.0, 0.06, 0.50); }
	if (h < 3.3) { return vec3(0.02, 0.72, 1.0); }
	if (h < 4.4) { return vec3(0.42, 0.10, 1.0); }
	if (h < 5.0) { return vec3(1.0, 0.36, 0.04); }
	if (h < 5.4) { return vec3(0.12, 1.0, 0.45); }
	return vec3(1.0, 0.05, 0.07);
}

// Backlit plastic: cream, red, yellow, blue, green.
vec3 plastic_hue(float h) {
	h = fract(h) * 5.0;
	if (h < 1.6) { return vec3(1.0, 0.80, 0.52); }
	if (h < 2.7) { return vec3(1.0, 0.13, 0.06); }
	if (h < 3.5) { return vec3(1.0, 0.55, 0.08); }
	if (h < 4.3) { return vec3(0.12, 0.30, 0.95); }
	return vec3(0.10, 0.65, 0.28);
}

// A box room behind the glass. p is the entry point, d the ray (x along, y up, z inward).
// Returns light reaching the eye, before the lamp colour. shop > 0.5 stocks the walls and tints by hue.
vec3 room_shade(vec2 p, vec3 d, vec3 size, vec3 h, float office, float shop, vec3 hue) {
	vec3 inv = 1.0 / (abs(d) + 1e-4);
	float tx = (d.x > 0.0 ? size.x - p.x : p.x) * inv.x;
	float ty = (d.y > 0.0 ? size.y - p.y : p.y) * inv.y;
	float tz = size.z * inv.z;
	float t = min(tx, min(ty, tz));
	vec3 hit = vec3(p, 0.0) + d * t;
	// Desks, plants, counters and people as a silhouette row.
	float tm = size.z * (0.30 + 0.3 * h.y) * inv.z;
	vec3 m = vec3(p, 0.0) + d * tm;
	float col = floor(m.x * 1.7 + h.x * 5.0);
	float in_col = abs(fract(m.x * 1.7 + h.x * 5.0) - 0.5);
	float ch = hash12(vec2(col, h.z * 57.0));
	float tall = ch < 0.45 ? 0.75 + 0.3 * ch : (ch < 0.62 ? 1.72 - 2.2 * max(in_col - 0.14, 0.0) : 0.0);
	vec3 c;
	if (tm < t && m.y < tall && (ch < 0.45 || in_col < 0.30)) {
		c = vec3(0.05 + 0.10 * hash12(vec2(col, 3.0)));
	} else {
		// One lamp near the ceiling: brightest above, falling off into the corners.
		vec3 l = hit - vec3(size.x * 0.5, size.y * 0.92, size.z * 0.45);
		float fall = 1.0 / (0.55 + dot(l, l) * mix(0.30, 0.12, office));
		vec3 wall = mix(vec3(0.75), 0.45 + 0.4 * hash32(h.xy * 91.0), 0.55);
		if (t == ty) {
			if (d.y > 0.0) {
				vec2 g = abs(fract(vec2(hit.x / 1.5, hit.z / 2.0)) - 0.5);
				c = office > 0.5 ? vec3(0.42 + 2.6 * step(g.x, 0.34) * step(g.y, 0.08)) : vec3(0.7 * fall + 2.2 * smoothstep(0.30, 0.22, length(l.xz)));
			} else { c = vec3(0.30, 0.25, 0.20) * fall; }
		} else {
			vec2 q = t == tz ? hit.xy : hit.zy;
			c = wall * fall;
			if (shop > 0.5) {
				vec2 k = q / vec2(0.26, 0.42);
				vec3 item = hash32(floor(k) + h.xy * 60.0);
				float shelf = step(0.16, fract(k.y)) * step(0.10, fract(k.x)) * step(fract(k.y), 0.35 + 0.6 * item.x) * step(q.y, 2.3);
				c = mix(c * 0.55, mix(mix(vec3(0.55, 0.42, 0.28), item, 0.55), mix(item, hue, 0.35), neon_era) * 1.1 * fall, shelf);
				c += hue * 0.9 * neon_era * smoothstep(0.10, 0.02, abs(q.y - 2.55));
			} else {
				vec2 a = q / vec2(t == tz ? size.x : size.z, size.y) - vec2(0.12 + 0.4 * h.x, 0.40);
				float pic = step(0.0, a.x) * step(a.x, 0.26) * step(0.0, a.y) * step(a.y, 0.28);
				c = mix(c, c * hash32(h.yz * 47.0) * 0.8, pic * step(0.3, h.y));
				c *= 1.0 - 0.6 * step(q.y, 2.0) * step(abs(q.x - (t == tz ? size.x : size.z) * 0.85), 0.42) * step(0.5, h.z);
			}
		}
	}
	return c;
}

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz + vec3(world_origin.x, 0.0, world_origin.y);
	wn = normalize(mat3(MODEL_MATRIX) * NORMAL);
	b_tint = COLOR;
	b_dim = UV2;
}

void fragment() {
	vec3 n = normalize(wn);
	vec3 tint = pow(clamp(b_tint.rgb, 0.0, 1.0), vec3(2.2));
	float seed = floor(b_tint.a * 255.0 + 0.5) + floor(b_dim.x * 7.0);
	float x = UV.x;
	float y = UV.y;
	float fx = max(length(vec2(dFdx(x), dFdy(x))), 1e-4);
	float fy = max(length(vec2(dFdx(y), dFdy(y))), 1e-4);
	vec3 px = dFdx(wp);
	vec3 py = dFdy(wp);
	if (b_dim.y < -0.5) {
		// Roof: gravel, tar seams, puddles.
		vec4 big = texture(noise_tex, wp.xz / 32.0);
		vec4 fine = texture(asphalt_tex, wp.xz * 0.5);
		float seam = max(pulse_aa(wp.x, 4.0, 0.06, length(vec2(px.x, py.x))), pulse_aa(wp.z, 8.0, 0.06, length(vec2(px.z, py.z))));
		float puddle = smoothstep(1.05 - 0.5 * wetness, 1.12 - 0.5 * wetness, big.r) * smoothstep(0.1, 0.4, wetness);
		ALBEDO = mix(vec3(0.13), tint * 0.4 + 0.05, 0.4) * (0.6 + 0.4 * big.g + 0.3 * fine.b) * (1.0 - 0.5 * seam) * mix(1.0, 0.5, wetness);
		ROUGHNESS = mix(mix(0.95, 0.5, wetness), 0.04, puddle);
		SPECULAR = 0.4;
	} else {
		vec4 rs = vec4(hash32(vec2(seed, 1.7)), hash11(seed + 9.4));
		vec4 rt = vec4(hash32(vec2(seed, 71.3)), hash11(seed + 41.9));
		vec4 ra = vec4(hash32(vec2(seed, 113.7)), hash11(seed + 83.1));
		float glassy = step(0.5, b_dim.y);
		float top = b_dim.x;
		float tall = smoothstep(38.0, 52.0, top);
		float arch = ra.x; // <0.28 curtain-wall fin, <0.56 structural pier, <0.80 mega-frame, >=0.80 sculpted ribbon
		float breathe = music_breathe();

		// Wall frame in world space, T pointing along +UV.x.
		vec3 T = normalize(cross(vec3(0.0, 1.0, 0.0), n) + vec3(1e-5));
		float mirror = (dFdx(x) * dot(px, T) + dFdy(x) * dot(py, T)) < 0.0 ? -1.0 : 1.0; // -1 where +UV.x runs to the left
		T *= mirror;
		vec3 ray = -(INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz;
		vec3 rd = vec3(dot(ray, T), ray.y, max(-dot(ray, n), 0.02));
		float sun_t = clamp(dot(T, sun_dir_g.xyz), -1.0, 1.0) * sun_dir_g.w;

		// Grid — varied by skyscraper archetype so neighbouring towers never share the same monotonous lattice.
		float fh = mix(3.2 + 0.4 * rs.x, mix(3.75, 4.15, ra.y), glassy);
		float bay = mix(1.9 + 1.3 * rs.y, mix(1.45, 2.05, step(0.56, arch) * ra.y), glassy);
		float ribbon_k = step(0.80, arch) * tall;
		float fin_arch = (1.0 - step(0.28, arch)) * tall;
		float pier_arch = step(0.28, arch) * (1.0 - step(0.56, arch)) * tall;
		float mega_arch = step(0.56, arch) * (1.0 - step(0.80, arch)) * tall;
		float ww = mix(bay * (0.42 + 0.25 * rs.z), bay - mix(0.11, 0.24, fin_arch), glassy);
		float spandrel_g = mix(mix(0.26, 1.08, step(0.4, rt.x)), 1.28, ribbon_k);
		float wh = mix(fh * (0.50 + 0.14 * rt.x), fh - spandrel_g, glassy);
		float sill = mix(0.85, (fh - wh) * 0.5, glassy);
		float room_w = bay * mix(1.0, 3.0, glassy);
		// Ground-floor height varies smoothly per building (3.7 .. 5.4 m) so blocks have natural rhythm.
		float g_h = clamp(GROUND + (fract(rt.z * 3.17 + rs.x * 1.13) - 0.45) * 1.7, 3.7, 5.4);
		g_h = min(g_h, max(top - 0.6, 3.5));
		float floors = max(floor((top - g_h - 0.9) / fh), 0.0);
		float ledge = floors * fh + g_h;
		float body = clamp((y - g_h) / fy + 0.5, 0.0, 1.0) * clamp((ledge - y) / fy + 0.5, 0.0, 1.0);
		float yy = y - g_h;

		// Mechanical / sky-lobby louver bands every 12-18 floors on tall towers (warp-coherent gate).
		float mech_band = 0.0;
		float sky_lobby = 0.0;
		float band_idx = 0.0;
		if (tall > 0.01 && body > 0.01) {
			float mech_step = floor(12.0 + ra.z * 7.0);
			float mech_off = floor(9.0 + ra.y * 5.0);
			float mech_h = 1.0 + step(0.58, ra.w) * step(92.0, top);
			mech_band = pulse_aa(yy - mech_off * fh, mech_step * fh, mech_h * fh, fy)
				* clamp((yy - mech_off * fh + 0.05) / fy + 0.5, 0.0, 1.0)
				* clamp((ledge - fh * 2.1 - y) / fy + 0.5, 0.0, 1.0) * tall * body;
			if (mech_band > 0.01) {
				band_idx = floor(max(yy - mech_off * fh, 0.0) / (mech_step * fh));
				sky_lobby = mech_band * step(0.64, hash12(vec2(band_idx, seed + 17.0)));
			}
		}

		// Stepped architectural crown / recessed penthouse parapet on tall towers.
		float crown_on = smoothstep(32.0, 48.0, top);
		float crown_h = mix(fh * 1.15, fh * 2.15, ra.y) * crown_on;
		float in_crown = crown_on > 0.01 ? clamp((y - (top - crown_h)) / fy + 0.5, 0.0, 1.0) * crown_on : 0.0;
		float crown_flute = in_crown > 0.01 ? pulse_aa(x, bay * 0.5, bay * 0.24, fx) : 0.0;

		// Grand double-height lobby / mezzanine gallery on floor 0 of tall towers.
		float grand_lobby = tall * step(0.20, ra.w);
		float mezz = (grand_lobby > 0.01 && y < g_h + fh + 0.5) ? clamp((y - g_h) / fy + 0.5, 0.0, 1.0) * clamp((g_h + fh - y) / fy + 0.5, 0.0, 1.0) * grand_lobby : 0.0;

		// Structural piers, corner pilasters & mega-frame exoskeleton columns (warp-coherent per building).
		float pier_str = max(pier_arch, max(mega_arch, max(ribbon_k * 0.85, (1.0 - glassy) * 0.45 * smoothstep(18.0, 42.0, top))));
		float pier_m = 0.0;
		float pier_sh = 0.0;
		float pier_bevel = 0.0;
		if (pier_str > 0.05 && body > 0.01) {
			float pier_p = bay * mix(mix(3.0, 4.0, step(0.5, ra.y)), mix(5.0, 6.0, step(0.5, ra.y)), step(0.56, arch));
			float pier_w = mix(mix(0.46, 0.74, ra.z), mix(0.76, 1.12, ra.z), step(0.56, arch));
			pier_m = pulse_aa(x + pier_w * 0.5, pier_p, pier_w, fx) * body * (1.0 - in_crown * 0.4);
			if (pier_m > 0.01) {
				float px_in = mod(x + pier_w * 0.5, pier_p);
				pier_bevel = (line_aa(px_in - 0.06, 0.07, fx) - line_aa(px_in - (pier_w - 0.06), 0.07, fx)) * pier_m;
			}
			if (pier_m < 0.99) {
				pier_sh = pulse_aa(x + pier_w * 0.5 - sign(sun_t + 0.01) * (pier_w * 0.5 + 0.22), pier_p, 0.42, fx) * (1.0 - pier_m) * body * (0.45 + 0.55 * abs(sun_t));
			}
		}
		// Projecting vertical curtain-wall mullions / fins on glassy and fin-archetype towers.
		float fin_k = max(fin_arch, glassy * tall * 0.75);
		float fin_m = 0.0;
		float fin_side = 0.0;
		if (fin_k > 0.01 && body > 0.01 && pier_m < 0.99) {
			float fin_w = mix(0.11, 0.22, fin_arch);
			fin_m = pulse_aa(x + fin_w * 0.5, bay, fin_w, fx) * body * fin_k * (1.0 - pier_m);
			if (fin_m > 0.01) {
				fin_side = sin(fract((x + fin_w * 0.5) / bay) * 6.2831853);
			}
		}
		// Mega-frame horizontal transfer spandrel beams every 6-7 floors.
		float xbeam_m = (mega_arch > 0.01 && body > 0.01 && in_crown < 0.99) ? pulse_aa(yy + 0.42, floor(6.0 + ra.z * 2.0) * fh, 0.88, fy) * body * mega_arch * (1.0 - in_crown) : 0.0;

		float wx0 = (bay - ww) * 0.5;
		float win_y = mezz > 0.01 ? mix(pulse_aa(yy - sill, fh, wh, fy), clamp((yy - 0.15) / fy + 0.5, 0.0, 1.0) * clamp((fh - 0.42 - yy) / fy + 0.5, 0.0, 1.0), mezz) : pulse_aa(yy - sill, fh, wh, fy);
		float win = pulse_aa(x - wx0, bay, ww, fx) * win_y * body;
		float fr = 0.055;
		float inner_y = mezz > 0.01 ? mix(pulse_aa(yy - sill - fr, fh, wh - 2.0 * fr, fy), clamp((yy - 0.15 - fr) / fy + 0.5, 0.0, 1.0) * clamp((fh - 0.42 - fr - yy) / fy + 0.5, 0.0, 1.0), mezz) : pulse_aa(yy - sill - fr, fh, wh - 2.0 * fr, fy);
		float inner = pulse_aa(x - wx0 - fr, bay, ww - 2.0 * fr, fx) * inner_y * body;
		// Piers, mega-beams, louver floors and the parapet crown carve out the window grid.
		float struct_cut = clamp(pier_m + xbeam_m + mech_band * (1.0 - sky_lobby * 0.72) + in_crown * 0.88, 0.0, 1.0);
		win *= (1.0 - struct_cut);
		inner *= (1.0 - clamp(struct_cut + fin_m * 0.85, 0.0, 1.0));
		// The pane sits back in the wall: slide it along the ray; what the opening shows beside it is the reveal.
		float deep = mix(0.24, mix(0.08, 0.16, pier_arch + ribbon_k), glassy);
		vec2 slide = clamp(rd.xy / rd.z, vec2(-2.2), vec2(2.2)) * deep;
		float cut = pulse_aa(x + slide.x - wx0, bay, ww, fx) * pulse_aa(yy + slide.y - sill, fh, wh, fy) * body;
		float same = step(abs(floor((x - wx0) / bay) - floor((x + slide.x - wx0) / bay)) + abs(floor((yy - sill) / fh) - floor((yy + slide.y - sill) / fh)), 0.5);
		float reveal = win * (1.0 - cut * same) * (1.0 - mezz);
		inner *= mix(pulse_aa(x + slide.x - wx0 - fr, bay, ww - 2.0 * fr, fx) * pulse_aa(yy + slide.y - sill - fr, fh, wh - 2.0 * fr, fy) * same, 1.0, mezz);
		// Lintels shade the top of the glass.
		float below_head = sill + wh - (yy - floor(yy / fh) * fh);
		float lintel = mix(0.55, 0.24, glassy) * exp(-max(below_head, 0.0) * 3.2) * win;
		if (glassy < 0.5) { inner *= 1.0 - pulse_aa(yy + slide.y - sill - wh * 0.5, fh, 0.05, fy) * (1.0 - mezz); }

		// Rooms — tenant zones, corner offices, dark bands, and varied colour temperatures.
		float fl = floor(yy / fh);
		float rm = floor(x / room_w);
		vec3 rh = hash32(vec2(rm + seed * 3.0, fl + seed));
		float floor_h = hash12(vec2(fl, seed + 5.0));
		float zone_h = hash12(vec2(floor(fl / 3.0), seed + 29.0));
		float tenant_dark = step(0.14, zone_h); // ~14% vacant/dark multi-floor tenant bands
		float corner_bias = step(0.75, fract(rm * 0.25 + rs.x)) * 0.22; // lively corner / executive suites
		// Offices: whole floors left on for the cleaners, others dark but for a stray room.
		float office_floor = mix(0.06, 0.92, step(1.0 - mix(0.24, 0.62, rt.y), floor_h)) * tenant_dark;
		float frac_lit = clamp(mix(mix(0.12, 0.48, rt.y), mix(office_floor, mix(0.16, 0.64, rt.y) * (0.50 + 0.95 * floor_h) * tenant_dark, neon_era * 0.7), glassy) + corner_bias * tenant_dark, 0.0, 0.96);
		float frac_avg = mix(mix(0.12, 0.46, rt.y), mix(0.24, 0.58, rt.y), glassy);
		float on = smoothstep(0.0, 0.25, night * 1.25 - rh.z) * step(rh.x, frac_lit);
		// Richer colour-temperature zoning: warm tungsten, warm executive 3500K, 1986 green-white fluorescent, modern cool teal/ice.
		vec3 warm = mix(vec3(1.0, 0.44, 0.12), vec3(1.0, 0.72, 0.38), rh.y);
		vec3 cool = mix(vec3(1.0, 0.78, 0.50), vec3(0.46, 0.78, 1.0), rh.y * rh.y);
		vec3 tubes = mix(vec3(0.62, 1.0, 0.58), vec3(0.84, 0.98, 0.84), rh.y);
		tubes = mix(tubes, vec3(1.0, 0.84, 0.64), step(0.82, rh.z));
		vec3 modern_cool = mix(vec3(0.72, 0.90, 1.0), vec3(0.52, 0.86, 0.94), rh.y);
		cool = mix(tubes, mix(cool, modern_cool, step(0.55, zone_h)), clamp(neon_era * 0.65 + 0.35 * step(0.65, zone_h), 0.0, 1.0));
		float is_cool = mix(step(0.92, rh.z), step(0.18 + 0.30 * corner_bias, fract(rt.z + zone_h * 0.55)), glassy);
		vec3 lamp = mix(warm, cool, is_cool);
		if (fract(rh.y * 17.0) < 0.028 * neon_era * neon_era) { lamp = neon_hue(rh.z * 5.0) * 0.9 + 0.05; }
		float bright = mix(0.20 + 0.95 * fract(rh.x * 37.0), 0.52 + 0.42 * fract(rh.x * 37.0), glassy * (1.0 - neon_era));
		float detail = 1.0 - smoothstep(0.06, 0.28, max(fx, fy));
		vec3 shade = vec3(0.36);
		if (detail > 0.0 && win > 0.0) {
			vec2 p = vec2(x - rm * room_w, yy - fl * fh);
			vec3 s = room_shade(p, rd, vec3(room_w, fh, mix(4.2, 6.5, glassy)), rh, glassy, 0.0, vec3(0.0));
			// Blinds and curtains.
			float drop = fract(rh.y * 53.0);
			float blind = step(0.55, fract(rh.z * 29.0)) * step(sill + wh * (1.0 - drop * 0.8), p.y);
			s = mix(s, vec3(0.42, 0.37, 0.31) * (0.8 + 0.2 * sin(p.y * 90.0) * (1.0 - smoothstep(0.004, 0.02, fy))), blind);
			// Curtains at the sides of homes.
			float cu = (1.0 - glassy) * step(0.4, fract(rh.x * 71.0)) * smoothstep(0.30, 0.33, abs(p.x / room_w - 0.5) / (ww / room_w));
			s = mix(s, vec3(0.50, 0.38, 0.28) * (0.75 + 0.25 * sin(p.x * 60.0)), cu);
			shade = mix(shade, s, detail);
		}
		vec3 glow = lamp * bright * on * shade;
		// Keep distant towers rhythmically banded by floor occupancy and tenant zones instead of flat uniform glow.
		vec3 avg = mix(vec3(1.0, 0.56, 0.24), mix(vec3(0.80, 0.97, 0.74), vec3(0.95, 0.80, 0.62), max(neon_era, step(0.6, zone_h) * 0.5)), glassy * step(0.15, rt.z)) * frac_avg * (0.35 + 1.15 * floor_h) * tenant_dark * 0.26 * night;
		float far = smoothstep(0.45, 1.35, max(fx / room_w, fy / fh));
		glow = mix(glow, avg, far);

		// Grand mezzanine atrium glow & sky-lobby glow override ordinary rooms on those floors.
		vec3 atrium_c = mix(vec3(1.0, 0.72, 0.38), vec3(0.76, 0.90, 1.0), step(0.72, ra.y));
		glow = mix(glow, atrium_c * (0.72 + 0.35 * shade) * night, mezz * 0.85);
		glow = mix(glow, atrium_c * (0.58 + 0.30 * shade) * night, sky_lobby * 0.85);

		// Subtle equaliser: strictly cyberpunk-only (neon_era > 0.85) on rare towers, calm & understated; real-city skyscrapers stay stately.
		if (music_active > 0.001 && neon_era > 0.85 && rt.w > 0.88 && floors > 9.0) {
			float group = floor(rm / 2.0);
			float band = mod(group, 8.0) / 7.0;
			float level = (0.08 + 0.84 * music_band(band)) * floors;
			float lit = smoothstep(-0.6, 0.6, level - fl - 0.5) * (1.0 - far) + clamp((level * fh - yy) / max(fy, fh) + 0.5, 0.0, 1.0) * far;
			vec3 hue = mix(neon_hue(rs.x * 3.0), music_tint.rgb, 0.6);
			vec3 eq = hue * lit * 0.45 * (0.35 + 0.65 * fl / floors) * mix(vec3(1.0), shade * 1.6, 0.5) * mix(0.35, 1.0, night);
			glow = mix(glow, eq + glow * 0.75, music_active * 0.20 * smoothstep(0.85, 0.98, neon_era));
		}
		vec3 emit = (glow * mix(1.85, 1.25, glassy) + 0.035 * shade * (1.0 - night)) * inner * (1.0 - 0.6 * lintel);

		// Wall.
		vec4 grime = texture(noise_tex, vec2(x / 24.0, y / 48.0) + seed * 0.137);
		vec4 fine = texture(noise_tex, vec2(x, y) / 4.0);
		float streak = texture(noise_tex, vec2(x / 6.0, y / 90.0) + seed * 0.31).g;
		vec3 wall = mix(tint, vec3(dot(tint, vec3(0.33))), 0.15) * 0.8 + 0.012;
		float brick = (1.0 - glassy) * step(rs.w, 0.6);
		// 1K PBR masonry/ashlar texture: aligns 1:1 with brick courses (0.22 x 0.075 m) or scales to cut ashlar stone; skipped on distant/glass pixels.
		float pbr_near = 1.0 - smoothstep(0.035, 0.16, max(fx, fy));
		vec4 fpbr = vec4(0.5, 0.5, 0.65, 1.0);
		if (pbr_near > 0.01 && inner < 0.99) {
			fpbr = texture(facade_pbr_tex, brick > 0.5 ? vec2(x / 1.76, y / 1.20) : vec2(x / 4.8, y / 3.6));
		}
		if (brick > 0.5) {
			float row = floor(y / 0.075);
			float bx = x + row * 0.11;
			float bf = 1.0 - smoothstep(0.03, 0.12, max(fx, fy));
			float mortar = max(pulse_aa(y, 0.075, 0.012, fy), pulse_aa(bx, 0.22, 0.012, fx) * bf);
			wall *= 1.0 - 0.20 * mortar + 0.20 * (hash12(vec2(floor(bx / 0.22), row)) - 0.5) * bf;
		}
		wall *= mix(1.0, 0.80 + 0.24 * fpbr.a, pbr_near * (1.0 - glassy * 0.65));
		wall *= 0.72 + 0.42 * grime.r + 0.16 * (fine.g - 0.5);
		wall *= 1.0 - 0.25 * smoothstep(0.55, 0.95, streak);
		// A brush wider than any window: warm and cool drift across the face.
		vec3 wash = texture(noise_tex, vec2(x / 110.0, y / 80.0) + seed * 0.211).rgb - 0.5;
		wall *= 1.0 + wash.r * vec3(0.34, 0.10, -0.20) + wash.g * vec3(0.10, 0.12, 0.16);
		float belt = line_aa(y - g_h - 0.12, 0.16, fy) + line_aa(y - ledge - 0.1, 0.14, fy);
		belt += line_aa(y - (g_h + fh) - 0.08, 0.22, fy) * grand_lobby;
		belt += (1.0 - glassy) * pulse_aa(yy - fh * 4.0 + 0.12, fh * 5.0, 0.22, fy) * body * step(rt.w, 0.6);
		wall *= 1.0 + 0.45 * clamp(belt, 0.0, 1.0);
		// Sills catch light; every ledge, sill, podium cornice and roof cornice throws a soft shadow down the wall.
		float ledge_sh = exp(-max(ledge - 0.05 - y, 0.0) * 1.5) * step(y, ledge) + 0.7 * exp(-max(g_h - 0.05 - y, 0.0) * 2.0) * step(y, g_h);
		ledge_sh = max(ledge_sh, exp(-max(g_h + fh - 0.10 - y, 0.0) * 1.8) * step(y, g_h + fh) * grand_lobby * 0.85);
		ledge_sh = max(ledge_sh, exp(-max(top - crown_h - 0.10 - y, 0.0) * 1.4) * step(y, top - crown_h) * crown_on * 0.85);
		if (glassy < 0.5) {
			float sill_on = pulse_aa(x - wx0 + 0.09, bay, ww + 0.18, fx) * body * step(0.25, rt.w) * (1.0 - mezz);
			wall *= 1.0 + 0.40 * sill_on * pulse_aa(yy - sill + 0.13, fh, 0.13, fy);
			wall *= 1.0 - 0.34 * sill_on * pulse_aa(yy - sill + 0.36, fh, 0.23, fy);
			wall *= 1.0 + 0.22 * sill_on * pulse_aa(yy - sill - wh, fh, 0.22, fy) * step(rs.w, 0.75);
			wall *= 1.0 + 0.35 * line_aa(top - y - 0.35, 0.35, fy);
			ledge_sh = max(ledge_sh, exp(-max(top - 0.7 - y, 0.0) * 1.2) * step(y, top - 0.7));
		}
		wall *= mix(vec3(1.0), vec3(0.60, 0.57, 0.68), clamp(ledge_sh, 0.0, 1.0) * 0.75);

		// Architectural metal / stone cladding colours for piers, fins, louvers and crowns.
		vec3 metal_trim = mix(mix(vec3(0.14, 0.13, 0.12), vec3(0.32, 0.26, 0.20), step(0.45, ra.y)), mix(vec3(0.24, 0.27, 0.31), vec3(0.42, 0.44, 0.46), step(0.65, ra.z)), step(0.38, ra.z));
		vec3 frame_c = mix(vec3(0.05), mix(vec3(0.03), vec3(0.34), step(0.5, rt.w)), 1.0 - glassy * 0.5);
		vec3 spandrel_c = mix(wall * 0.42, mix(metal_trim * 0.75, vec3(0.03, 0.035, 0.045), 0.35), 0.65);
		vec3 base = mix(wall, spandrel_c, glassy * body);
		base = mix(base, frame_c, win);
		// Reveal: dark head, bright sill, half-lit jambs.
		vec3 reveal_c = wall * mix(vec3(0.62, 0.60, 0.72), mix(vec3(0.40, 0.38, 0.50), vec3(1.15), step(slide.y, 0.0)), step(abs(slide.x), abs(slide.y)));
		base = mix(base, reveal_c, reveal * (1.0 - glassy * 0.6));

		// Apply structural piers, projecting vertical fins, mega-frame transfer beams, mechanical louver bands & crown parapet.
		if (pier_m > 0.01) {
			vec3 pier_c = mix(wall * 1.18 + vec3(0.02), metal_trim * 1.15, glassy * step(0.42, ra.w));
			if (fx < 0.22) { pier_c *= 1.0 + 0.16 * (pulse_aa(x, 0.22, 0.08, fx) - 0.35) * (1.0 - smoothstep(0.05, 0.22, fx)); }
			base = mix(base, pier_c, pier_m);
		}
		if (fin_m > 0.01) { base = mix(base, metal_trim * (0.85 + 0.42 * fin_side * sun_t), fin_m); }
		if (xbeam_m > 0.01) { base = mix(base, metal_trim * 0.85 + wall * 0.18, xbeam_m); }
		base *= 1.0 - 0.30 * pier_sh;
		if (mech_band > 0.01) {
			float louver = pulse_aa(yy, 0.26, 0.12, fy);
			vec3 mech_c = metal_trim * mix(0.32, 0.82, louver) * mix(0.65, 1.0, 1.0 - sky_lobby * 0.5);
			base = mix(base, mech_c, mech_band * (1.0 - sky_lobby * 0.65) * (1.0 - pier_m * 0.6));
			// Sparse utility service slits in mechanical rooms at night.
			float util = step(0.92, hash12(vec2(floor(x / (bay * 2.0)), band_idx + seed))) * mech_band * (1.0 - sky_lobby) * (1.0 - pier_m) * pulse_aa(yy, fh, fh * 0.22, fy);
			emit += vec3(1.0, 0.68, 0.32) * util * 0.45 * night;
		}
		if (in_crown > 0.01) {
			vec3 crown_recess = mix(metal_trim * 0.28, vec3(0.03, 0.04, 0.055), 0.5);
			vec3 crown_rib = mix(wall * 1.15, metal_trim * 1.25, glassy);
			vec3 crown_base = mix(crown_recess, crown_rib, crown_flute);
			float coping = line_aa(top - y - 0.32, 0.32, fy) + line_aa(y - (top - crown_h) - 0.16, 0.22, fy);
			crown_base = mix(crown_base, crown_rib * 1.22, clamp(coping, 0.0, 1.0));
			base = mix(base, crown_base, in_crown * (1.0 - inner));
		}

		// Glass: coated architectural pane with painted sky-to-horizon Fresnel reflection.
		vec3 coat = mix(mix(vec3(0.66, 0.86, 0.98), vec3(0.96, 0.80, 0.60), step(0.55, ra.z)), mix(vec3(0.80, 0.90, 0.95), tint * 1.15 + 0.28, 0.45), step(0.28, ra.y));
		vec3 glass_c = mix(vec3(0.02, 0.024, 0.030), mix(vec3(0.09, 0.15, 0.21), tint * 0.55, 0.35) * coat, glassy);
		base = mix(base, glass_c, inner);
		float metal = 0.65 * glassy * inner + glassy * body * (1.0 - win) * 0.54;
		metal = mix(metal, mix(0.15, 0.74, glassy * step(0.42, ra.w)), pier_m);
		metal = mix(metal, 0.84, fin_m);
		metal = mix(metal, 0.70, mech_band * (1.0 - sky_lobby));
		float wall_pbr_m = (1.0 - inner) * (1.0 - fin_m) * (1.0 - mech_band) * pbr_near;
		float rough = mix(mix(0.86, 0.55, wetness * 0.6), 0.28, max(win - inner, 0.0));
		rough = mix(rough, 0.24, glassy * body * (1.0 - win));
		rough = mix(rough, mix(0.60, 0.22, glassy * step(0.42, ra.w)), pier_m);
		rough = mix(rough, 0.18, fin_m);
		rough = mix(rough, 0.32, mech_band * (1.0 - sky_lobby));
		rough = mix(rough, clamp(rough * 0.64 + fpbr.b * 0.42, 0.24, 0.96), wall_pbr_m * (1.0 - glassy * body * 0.6) * 0.65);
		rough = mix(rough, 0.038, inner);
		base *= 1.0 - lintel;
		vec3 pane = hash32(vec2(floor(x / bay), fl) + seed);
		// Tangent-space PBR masonry/stone relief + crisp analytical bevels along window reveals, sills, lintels, piers & ledges.
		float pbr_str = mix(mix(0.30, 0.40, brick), 0.14, glassy * body * (1.0 - pier_m));
		vec2 n_tan = (fpbr.rg - 0.5) * 2.0 * pbr_str * wall_pbr_m;
		if (pbr_near > 0.01 && inner < 0.99) {
			float bx_w = mod(x - wx0, bay);
			float by_w = mod(yy - sill, fh);
			float jamb_bev = (line_aa(bx_w, 0.065, fx) - line_aa(bx_w - ww, 0.065, fx)) * win_y * body * (1.0 - struct_cut);
			float sill_bev = line_aa(by_w + 0.055, 0.085, fy) * pulse_aa(x - wx0 + 0.09, bay, ww + 0.18, fx) * body * (1.0 - struct_cut) * (1.0 - mezz);
			float head_bev = line_aa(by_w - wh - 0.045, 0.075, fy) * pulse_aa(x - wx0 + 0.05, bay, ww + 0.10, fx) * body * (1.0 - struct_cut) * (1.0 - mezz);
			float belt_bev = line_aa(y - g_h - 0.22, 0.07, fy) + line_aa(y - ledge - 0.20, 0.07, fy) - line_aa(y - g_h + 0.02, 0.06, fy) * 0.65;
			float crown_rib_bev = in_crown > 0.01 ? sin(fract(x / (bay * 0.5)) * 6.2831853) * in_crown * 0.20 : 0.0;
			n_tan.x += (jamb_bev * 0.28 + fin_side * 0.24 * fin_m + pier_bevel * 0.28 + crown_rib_bev) * pbr_near;
			n_tan.y += (sill_bev * 0.36 - head_bev * 0.28 + belt_bev * 0.30 - mech_band * (1.0 - sky_lobby) * 0.28) * pbr_near;
		}
		vec2 pane_n = (pane.xy - 0.5) * 0.030 * (1.0 - far);
		n_tan = mix(n_tan, pane_n, inner);
		vec2 nt = clamp(n_tan, vec2(-0.68), vec2(0.68));
		float nz = sqrt(max(1.0 - dot(nt, nt), 0.18));
		vec3 nn = normalize(T * nt.x + vec3(0.0, 1.0, 0.0) * nt.y + n * nz);

		// Painted daytime / golden-hour / dusk sky-to-horizon glass reflections.
		if (inner > 0.01 && (glassy > 0.5 || night < 0.85)) {
			vec3 Vw = normalize(-ray);
			vec3 pn = normalize(nn);
			vec3 R = reflect(-Vw, pn);
			float om = 1.0 - clamp(dot(pn, Vw), 0.0, 1.0);
			float fres = om * om * om;
			float ry = R.y;
			vec3 sky_r = mix(sky_horizon_g.rgb, sky_zenith_g.rgb * 1.18, 1.0 - exp(-max(ry, 0.0) * 3.0));
			if (glassy > 0.5 && night < 0.88) {
				float cl = textureLod(noise_tex, R.xz / (abs(ry) + 0.36) * 0.14 + vec2(0.17, 0.31), 2.5).r;
				float cl_m = smoothstep(0.42, 0.78, cl) * smoothstep(0.01, 0.26, ry) * (1.0 - 0.65 * sky_horizon_g.a);
				sky_r = mix(sky_r, sky_horizon_g.rgb * 1.18 + vec3(0.10), cl_m * 0.52);
			}
			vec3 city_r = sky_horizon_g.rgb * 0.28 + tint * 0.06;
			vec3 refl = mix(city_r, sky_r, smoothstep(-0.16, 0.05, ry));
			float sd = max(dot(R, sun_dir_g.xyz), 0.0);
			float sd2 = sd * sd;
			float sd4 = sd2 * sd2;
			float sun_spec = sd4 * sd4 * sd4 * sd2 * sun_dir_g.w * smoothstep(-0.15, 0.25, dot(n, sun_dir_g.xyz));
			refl += mix(vec3(1.0, 0.85, 0.64), vec3(1.18, 0.56, 0.26), 1.0 - smoothstep(0.05, 0.38, sky_zenith_g.a)) * sun_spec * 0.85;
			float pane_var = 0.84 + 0.32 * pane.z;
			float face_k = 0.58 + 0.42 * smoothstep(-0.35, 0.35, dot(n, sun_dir_g.xyz));
			float refl_k = (0.28 + 0.72 * fres) * mix(0.24, 0.80, glassy) * (1.0 - night * 0.86) * face_k;
			emit += refl * coat * pane_var * refl_k * inner * (1.0 - 0.50 * lintel);
		}

		// Street level: varied stylized 1986 storefronts (5 archetypes, organic widths 3.2..8.8 m, varied g_h).
		// NOTE: Exact anchors below are patched by src/worlds/dubai/kit.gd — preserve verbatim!
		if (y < g_h + 0.5) {
			float cell_w = mix(5.1, 6.4, rt.w);
			float k0 = floor(x / cell_w);
			float b0 = k0 * cell_w + (hash12(vec2(k0, seed + 31.0)) - 0.5) * cell_w * 0.44;
			float sid = x < b0 ? (k0 - 1.0) : k0;
			float x_lo = sid * cell_w + (hash12(vec2(sid, seed + 31.0)) - 0.5) * cell_w * 0.44;
			float x_hi = (sid + 1.0) * cell_w + (hash12(vec2(sid + 1.0, seed + 31.0)) - 0.5) * cell_w * 0.44;
			float shop_w = max(x_hi - x_lo, 2.8);
			float lx = x - x_lo;
			vec3 sh = hash32(vec2(sid, seed + 13.0));
			float sh4 = hash12(vec2(sid + 19.0, seed + 47.0));
			float g = clamp((g_h - y) / fy + 0.5, 0.0, 1.0);
			float open = step(sh.x, 0.62);

			// 5 painterly storefront archetypes: 0 Cafe/Bistro, 1 Bodega/Diner, 2 Boutique/Gallery, 3 Arched Heritage, 4 Shuttered/Neon Bar.
			float arch_s = floor(fract(sh.x * 19.3) * 5.0);
			float a_cafe = step(arch_s, 0.5);
			float a_bodega = step(0.5, arch_s) * step(arch_s, 1.5);
			float a_boutique = step(1.5, arch_s) * step(arch_s, 2.5);
			float a_heritage = step(2.5, arch_s) * step(arch_s, 3.5);
			float a_after = step(3.5, arch_s);
			float neon_bar = a_after * step(0.52, fract(sh.z * 11.3));
			float shut_shop = a_after * (1.0 - neon_bar);

			vec3 hue = mix(plastic_hue(sh.y), neon_hue(sh.y), clamp(step(fract(sh.y * 5.0), neon_era * (1.0 - a_bodega * 0.75)) + neon_bar * 0.85, 0.0, 1.0));
			hue = mix(hue, music_tint.rgb, 0.7 * music_active * step(0.72, fract(sh.y * 13.0)));
			float shop_far = smoothstep(0.4, 1.2, fx / shop_w);
			float shop_detail = 1.0 - smoothstep(0.03, 0.14, max(fx, fy));

			// Vertical layout scaled cleanly to this building's ground height g_h.
			float fascia_h = mix(0.86, 1.12, a_bodega * 0.6 + a_boutique * 0.5) * clamp(g_h / 4.5, 0.84, 1.18);
			float sign_y = g_h - fascia_h * 0.54;
			float sign_hh = clamp(fascia_h * 0.34, 0.26, 0.40);
			float win_top = g_h - fascia_h - mix(0.14, 0.24, a_heritage);
			float kick_h = mix(0.56, 0.32, a_boutique) + 0.10 * a_heritage;
			float pier_pad = mix(0.26, 0.42, a_heritage);

			// Doorway bay on one side for Cafe, Boutique, Heritage & Neon Bar (when shop is wide enough).
			float has_door = step(3.6, shop_w) * (a_cafe + a_boutique + a_heritage * 0.7 + neon_bar);
			float door_right = step(0.5, sh4);
			float door_w = mix(1.08, 1.24, a_boutique);
			float d_lo = mix(pier_pad, shop_w - pier_pad - door_w, door_right);
			float d_hi = d_lo + door_w;
			float in_door_x = span_aa(lx, d_lo, d_hi, fx) * step(0.5, has_door);
			float door_h = min(win_top - 0.18, 2.38);
			float door_m = in_door_x * span_aa(y, 0.02, door_h, fy);
			float door_glass = span_aa(lx, d_lo + 0.16, d_hi - 0.16, fx) * span_aa(y, 0.82, door_h - 0.16, fy) * step(0.5, has_door);

			// Main showcase window opening (arched fanlight top on masonry Heritage shops).
			float win_x_lo = mix(pier_pad, d_hi + 0.18, step(0.5, has_door) * (1.0 - door_right));
			float win_x_hi = mix(shop_w - pier_pad, d_lo - 0.18, step(0.5, has_door) * door_right);
			float win_w = max(win_x_hi - win_x_lo, 1.0);
			float sw_rect = span_aa(lx, win_x_lo, win_x_hi, fx) * span_aa(y, kick_h, win_top, fy);
			float arch_on = a_heritage * (1.0 - glassy * 0.85);
			float arch_r = min(win_w * 0.5, 1.45);
			float arch_cy = win_top - arch_r * 0.42;
			vec2 ad = vec2((lx - (win_x_lo + win_x_hi) * 0.5) / max(win_w * 0.5, 0.5), (y - arch_cy) / max(arch_r * 0.42, 0.25));
			float arch_cap = smoothstep(1.0 + max(fx, fy) * 1.4, 1.0 - max(fx, fy) * 1.4, length(ad));
			float sw = sw_rect * mix(1.0, step(y, arch_cy) + step(arch_cy, y) * arch_cap, arch_on);
			sw = max(sw, door_glass * (1.0 - a_boutique * 0.45));

			// Mullions & transom bars per archetype.
			float n_panes = floor(clamp(win_w / mix(1.45, 2.4, a_boutique + a_bodega * 0.6), 1.0, 5.0));
			float v_bars = pulse_aa(lx - win_x_lo, win_w / max(n_panes, 1.0), mix(0.065, 0.04, a_boutique), fx) * (1.0 - a_boutique * 0.85);
			float transom = line_aa(y - (win_top - 0.52), 0.045, fy) * (a_cafe + a_heritage);
			float fan_spoke = arch_on * step(arch_cy, y) * smoothstep(0.08, 0.02, abs(abs(ad.x) - ad.y * 0.85)) * shop_detail;
			float bars = clamp(v_bars + transom + fan_spoke, 0.0, 1.0);
			float sg = sw * (1.0 - bars * (1.0 - shop_far));

			// Interior room behind glass (reuses room_shade with exact Dubai anchor).
			vec3 ss = vec3(0.32) + hue * 0.08;
			if (detail > 0.0) { ss = mix(ss, room_shade(vec2(lx, y), rd, vec3(shop_w, max(g_h - 0.9, 2.8), 5.0), sh, 1.0, 1.0, hue), detail); }
			// Boutique gallery track spotlights & display silhouettes inside the showcase window.
			if (a_boutique > 0.5 && detail > 0.0) {
				float spot_x = fract((lx - win_x_lo) / max(win_w * 0.34, 0.9)) - 0.5;
				float cone = exp(-spot_x * spot_x * 14.0) * smoothstep(kick_h, win_top, y);
				float ped = step(abs(spot_x), 0.16) * step(y, kick_h + 0.95);
				ss = mix(ss * 0.55 + vec3(0.45, 0.38, 0.28) * cone * 1.15, vec3(0.06, 0.055, 0.06), ped * 0.8);
			}
			// Warm tungsten for cafes/heritage/boutiques; crisp bright bodega fluorescent; moody amber/neon for lounges.
			vec3 cafe_lamp = mix(vec3(1.0, 0.68, 0.32), vec3(1.0, 0.78, 0.44), sh.z);
			vec3 bodega_lamp = mix(vec3(0.92, 0.98, 0.88), vec3(1.0, 0.90, 0.68), sh.z);
			vec3 slamp = mix(mix(vec3(1.0, 0.70, 0.42), mix(vec3(0.80, 1.0, 0.76), vec3(0.75, 0.90, 1.0), neon_era), step(0.5, sh.z)), hue, 0.35 * neon_era * step(0.6, fract(sh.z * 7.0)));
			slamp = mix(slamp, cafe_lamp, clamp(a_cafe + a_heritage * 0.85 + a_boutique * 0.7, 0.0, 1.0));
			slamp = mix(slamp, bodega_lamp, a_bodega * 0.85);
			slamp = mix(slamp, mix(vec3(1.0, 0.45, 0.24), hue, 0.55), neon_bar);

			float eff_open = clamp(open * (1.0 - shut_shop) + neon_bar * 0.9, 0.0, 1.0);
			float shop_on = eff_open * mix(0.24, 1.0, night) * mix(1.0, 1.22, a_bodega) * mix(1.0, 0.78, neon_bar);

			// Surround / pilasters / painted woodwork / kickplate wainscoting & tiles.
			vec3 wood_c = woodwork_hue(sh.z * 3.7 + sh.y);
			vec3 frame_surr = mix(wall * 0.58, wood_c, clamp(a_cafe * 0.85 + a_heritage * 0.92 + a_boutique * 0.88 + neon_bar * 0.90, 0.0, 1.0));
			// Carved limestone / stone pilasters framing Heritage bays.
			float pilaster = a_heritage * (1.0 - span_aa(lx, pier_pad, shop_w - pier_pad, fx));
			vec3 stone_pil = wall * 1.16 + vec3(0.04, 0.035, 0.025);
			float pil_cap = line_aa(y - win_top, 0.14, fy) + line_aa(y - 0.36, 0.36, fy);
			frame_surr = mix(frame_surr, stone_pil * (1.0 + 0.14 * clamp(pil_cap, 0.0, 1.0)), pilaster);
			// Kickplate below display window: wainscoting for Cafe/Heritage, retro checkerboard tile for Bodega, dark stone for Boutique.
			float in_kick = span_aa(lx, win_x_lo, win_x_hi, fx) * span_aa(y, 0.02, kick_h, fy);
			if (in_kick > 0.01) {
				vec3 kick_c = wood_c * 0.85;
				if (a_bodega > 0.5) {
					float tchk = mod(floor(lx / 0.16) + floor(y / 0.16), 2.0);
					vec3 tile_a = vec3(0.76, 0.72, 0.64);
					vec3 tile_b = mix(vec3(0.14, 0.34, 0.32), mix(vec3(0.42, 0.12, 0.12), vec3(0.14, 0.15, 0.17), step(0.65, sh4)), step(0.35, sh4));
					kick_c = mix(mix(tile_a, tile_b, 0.5), mix(tile_a, tile_b, tchk), shop_detail);
				} else if (a_cafe + a_heritage > 0.5) {
					float panel = pulse_aa(lx - win_x_lo, 0.45, 0.06, fx) * shop_detail;
					float brass_rail = line_aa(y - (kick_h - 0.04), 0.03, fy);
					kick_c = mix(wood_c * (0.78 + 0.22 * panel), vec3(0.58, 0.44, 0.18), brass_rail * 0.8);
				} else if (a_boutique > 0.5) {
					kick_c = vec3(0.08, 0.085, 0.095);
				}
				frame_surr = mix(frame_surr, kick_c, in_kick);
			}
			// Recessed doorway vestibule & door leaf.
			vec3 door_c = mix(wood_c * 0.52, vec3(0.035, 0.035, 0.042), a_boutique);
			float brass_handle = span_aa(lx, d_lo + 0.22, d_lo + 0.28, fx) * span_aa(y, 0.92, 1.28, fy) * step(0.5, has_door);
			door_c = mix(door_c, vec3(0.68, 0.52, 0.22), brass_handle * shop_detail);
			frame_surr = mix(frame_surr, door_c, door_m * (1.0 - door_glass * 0.85));

			// Roller shutter when closed or after-hours.
			float slat = pulse_aa(y, 0.105, 0.028, fy);
			vec3 shut_tint = mix(vec3(0.16, 0.165, 0.18), mix(vec3(0.14, 0.20, 0.22), vec3(0.22, 0.14, 0.15), step(0.5, sh4)), step(0.4, sh.z));
			vec3 shutter = shut_tint * (0.72 + 0.45 * grime.g) * (1.0 - 0.45 * slat);
			vec3 gbase = mix(frame_surr, mix(shutter, vec3(0.02), eff_open), sg);
			// Warm recessed vestibule downlight glow for Boutique / Cafe doorways.
			float vest_glow = door_m * (1.0 - sg) * eff_open * exp(-max(door_h - y, 0.0) * 1.4) * (a_boutique + a_cafe * 0.5);
			vec3 gem = slamp * ss * sg * shop_on * 1.75 + vec3(1.0, 0.72, 0.38) * vest_glow * 0.65 * mix(0.2, 1.0, night);

			// After-hours wheatpasted 1986 concert posters on the side pier + warm security bulb above shutter.
			float closed_m = 1.0 - eff_open;
			if (closed_m > 0.5 && shop_detail > 0.05) {
				float p_x = mix(0.06, shop_w - 0.56, step(0.5, sh4));
				float poster1 = span_aa(lx, p_x, p_x + 0.44, fx) * span_aa(y, 1.15, 1.78, fy) * step(0.30, sh.y);
				float poster2 = span_aa(lx, p_x + 0.06, p_x + 0.46, fx) * span_aa(y, 0.58, 1.08, fy) * step(0.58, sh.z);
				vec3 pcol1 = mix(vec3(0.76, 0.22, 0.36), vec3(0.84, 0.62, 0.16), step(0.5, sh.z));
				vec3 pcol2 = mix(vec3(0.16, 0.58, 0.64), vec3(0.82, 0.76, 0.62), step(0.5, sh.y));
				float stripe1 = step(0.45, fract((y - 1.15) * 4.5));
				float stripe2 = step(0.50, fract((lx - p_x) * 5.0));
				gbase = mix(gbase, mix(pcol1, vec3(0.90, 0.86, 0.76), stripe1 * 0.45), poster1 * shop_detail);
				gbase = mix(gbase, mix(pcol2, vec3(0.14, 0.12, 0.16), stripe2 * 0.45), poster2 * shop_detail);
				// Small warm security bulb centered above roller shutter housing.
				float bulb_d = length(vec2(lx - shop_w * 0.5, y - (win_top + 0.18)));
				float bulb = smoothstep(0.11, 0.04, bulb_d);
				gem += vec3(1.0, 0.66, 0.26) * (bulb * 2.2 + exp(-bulb_d * 2.4) * 0.28) * night * closed_m;
			}

			// Fascia cornice / brass trim molding framing the sign zone.
			float fascia_m = span_aa(lx, 0.12, shop_w - 0.12, fx) * span_aa(y, sign_y - sign_hh - 0.08, sign_y + sign_hh + 0.08, fy);
			vec3 fascia_c = mix(wood_c * 0.65, vec3(0.055, 0.06, 0.072), a_boutique + neon_bar);
			float fascia_trim = (line_aa(y - (sign_y + sign_hh + 0.06), 0.045, fy) + line_aa(y - (sign_y - sign_hh - 0.06), 0.045, fy)) * span_aa(lx, 0.12, shop_w - 0.12, fx);
			gbase = mix(gbase, fascia_c, fascia_m * (1.0 - a_bodega * 0.7));
			gbase = mix(gbase, mix(vec3(0.62, 0.48, 0.20), stone_pil * 1.15, a_heritage * 0.6), clamp(fascia_trim, 0.0, 1.0) * (a_cafe + a_boutique + a_heritage));

			// Sign: backlit box, painted gilded fascia, sleek backlit gallery letters, or neon lounge tube.
			float sign_pad = mix(0.36, 0.48, a_heritage);
			float sign_m = span_aa(lx, sign_pad, shop_w - sign_pad, fx) * line_aa(y - sign_y, sign_hh, fy);
			// One real word from the 64-word (4 x 16) atlas, centred and right-way-round on any wall.
			float word = floor(fract(sh.z * 13.7 + sh.y * 5.3 + sid * 0.19) * 64.0);
			float word_w = clamp(shop_w * 0.72, 2.6, 4.6);
			float word_h = sign_hh * 1.56;
			vec2 wuv = vec2((lx - shop_w * 0.5) * mirror / word_w + 0.5, (sign_y + word_h * 0.5 - y) / word_h);
			float inside = step(0.0, wuv.x) * step(wuv.x, 1.0) * step(0.0, wuv.y) * step(wuv.y, 1.0);
			vec2 auv = (clamp(wuv, 0.008, 0.992) + vec2(mod(word, 4.0), floor(word * 0.25))) / vec2(4.0, 16.0);
			float ink = textureGrad(words_tex, auv, vec2(fx / (word_w * 4.0), 0.0), vec2(0.0, fy / (word_h * 16.0))).r * inside;

			// Sign rendering style tailored per archetype: Bodega gets glowing backlit box; Cafe/Heritage get gilded/warm backlit letters; Boutique gets crisp cream/brass; Neon Bar gets bright tube + border!
			float boxy = clamp(a_bodega + (1.0 - a_cafe - a_boutique - a_heritage - neon_bar) * step(0.5 * neon_era, fract(sh.x * 11.0)), 0.0, 1.0);
			float sign_e = mix(0.05 + ink * 2.6, 0.95 - 0.82 * ink, boxy);
			vec3 sign_hue = hue;
			sign_hue = mix(sign_hue, vec3(1.0, 0.84, 0.54), clamp(a_cafe * 0.75 + a_heritage * 0.85, 0.0, 1.0));
			sign_hue = mix(sign_hue, mix(vec3(0.98, 0.92, 0.82), vec3(1.0, 0.78, 0.42), step(0.5, sh4)), a_boutique * 0.85);
			float sign_on = mix(step(sh.z, 0.30), 1.0, eff_open) * mix(0.32, 1.0, night) * breathe;

			// Scalloped / striped canvas awnings on Cafes (always), Heritage (sometimes), and Bodegas (sometimes).
			float want_aw = clamp(a_cafe * 0.92 + a_heritage * step(0.58, sh4) + a_bodega * step(0.68, sh4), 0.0, 1.0) * eff_open;
			float aw_y = win_top + 0.06;
			float aw_h = 0.56;
			float scallop = 0.055 * abs(sin((lx - win_x_lo) * 6.2831853 / 0.42)) * a_cafe * shop_detail;
			float aw = want_aw * span_aa(lx, pier_pad * 0.7, shop_w - pier_pad * 0.7, fx) * span_aa(y, aw_y - aw_h + scallop, aw_y, fy);
			vec3 aw_base = awning_hue(sh.y * 2.7 + sh.z);
			vec3 aw_stripe = mix(vec3(0.84, 0.79, 0.68), vec3(0.88, 0.74, 0.44), step(0.7, sh4));
			float stripe_m = pulse_aa(lx, mix(0.76, 0.48, a_cafe), mix(0.38, 0.24, a_cafe), fx) * step(0.22, fract(sh.z * 5.0));
			vec3 cloth = mix(aw_base, aw_stripe, stripe_m);
			float aw_shade = mix(0.56, 1.04, clamp((y - (aw_y - aw_h)) / aw_h, 0.0, 1.0));
			// Soft cool-violet shadow cast under the awning onto the shopfront below.
			gbase *= 1.0 - 0.44 * want_aw * smoothstep(aw_y - aw_h - 0.65, aw_y - aw_h, y) * step(y, aw_y - aw_h + 0.02);
			gbase = mix(gbase, cloth * aw_shade, aw);
			gem = mix(gem, cloth * slamp * 0.14 * night, aw);

			// Apply sign box / lettering + subtle neon border tube on Neon Bars.
			vec3 sign_bg = mix(fascia_c * 0.65, vec3(0.03), boxy + neon_bar);
			// Daytime painted/gilded lettering stays crisp and legible even at noon!
			vec3 day_ink = mix(sign_bg, mix(vec3(0.86, 0.76, 0.52), vec3(0.92, 0.90, 0.85), a_boutique), ink * (1.0 - boxy) * 0.85);
			gbase = mix(gbase, mix(day_ink, sign_bg, boxy * 0.85), sign_m);
			float neon_frame = neon_bar * sign_m * (line_aa(y - (sign_y + sign_hh - 0.03), 0.03, fy) + line_aa(y - (sign_y - sign_hh + 0.03), 0.03, fy));
			gem += sign_hue * (sign_e + neon_frame * 2.2) * sign_m * sign_on * mix(1.15, 2.05, max(neon_era, neon_bar * 0.85));
			gem += hue * 0.8 * exp(-abs(y - sign_y) * 1.6) * sign_on * (1.0 - sign_m) * (1.0 - sg) * wall * mix(0.45, 1.0, a_bodega + neon_bar);
			gem = mix(gem, (vec3(0.52) + sign_hue * 0.38) * 0.28 * mix(0.28, 1.0, night), shop_far);

			base = mix(base, gbase, g);
			emit = mix(emit, gem, g);
			metal = mix(metal, mix(0.0, 0.65, clamp(brass_handle + fascia_trim * (a_cafe + a_boutique), 0.0, 1.0)), g);
			rough = mix(rough, mix(mix(0.75, 0.4, wetness * 0.7), 0.05, sg * eff_open), g);
			nn = normalize(mix(nn, n, clamp((sg * eff_open + sign_m + aw) * g, 0.0, 1.0)));
		}

		// Grand stone / granite colonnade piers framing the double-height base of tall towers.
		if (grand_lobby > 0.01 && y < g_h + fh + 0.3) {
			float col_p = bay * mix(2.0, 3.0, step(0.5, ra.y));
			float col_w = mix(0.56, 0.86, ra.z);
			float col_m = pulse_aa(x + col_w * 0.5, col_p, col_w, fx) * clamp((g_h + fh + 0.12 - y) / fy + 0.5, 0.0, 1.0) * grand_lobby;
			float col_flute = 0.88 + 0.24 * pulse_aa(x, 0.18, 0.07, fx) * (1.0 - smoothstep(0.04, 0.18, fx));
			vec3 col_c = mix(wall * 1.12 + vec3(0.04), metal_trim * 1.10, glassy * 0.45) * col_flute;
			// Stone plinth at base & capital under podium cornice.
			float cap_band = line_aa(y - 0.55, 0.55, fy) + line_aa(y - (g_h + fh - 0.22), 0.28, fy);
			col_c *= 1.0 + 0.18 * clamp(cap_band, 0.0, 1.0);
			base = mix(base, col_c, col_m);
			emit *= 1.0 - col_m * 0.92;
			metal = mix(metal, 0.18, col_m);
			rough = mix(rough, 0.58, col_m);
		}

		// Tasteful architectural crown uplighting on tall towers at night.
		if (crown_on > 0.01 && night > 0.02 && y > top - crown_h - 2.0) {
			float crown_lit = step(0.32, hash11(seed + 19.3)) * smoothstep(38.0, 56.0, top);
			float up_fade = exp(-max(top - y, 0.0) * (1.75 / max(crown_h, 2.5))) * smoothstep(top - crown_h - 1.4, top - crown_h + 0.3, y);
			float flute_catch = mix(0.50, 1.38, crown_flute);
			vec3 crown_warm = mix(vec3(1.0, 0.78, 0.46), vec3(1.0, 0.62, 0.30), ra.z);
			vec3 crown_cool = mix(vec3(0.72, 0.86, 1.0), vec3(0.88, 0.92, 1.0), ra.z);
			vec3 crown_col = mix(crown_warm, crown_cool, glassy * step(0.45, ra.y));
			float cornice_catch = 0.40 + 0.35 * line_aa(top - y - 0.40, 0.40, fy);
			emit += crown_col * up_fade * flute_catch * cornice_catch * night * crown_lit;
		}

		// Neon accents on some buildings.
		float neon_on = mix(0.30, 1.0, night) * breathe;
		if (rs.w > mix(0.95, 0.66, neon_era) && top > 12.0) {
			vec3 hue = neon_hue(rt.x * 3.7 + rs.x);
			hue = mix(hue, music_tint.rgb, 0.7 * music_active * step(0.7, rt.y));
			float w = max(0.13, max(fx, fy) * 0.9);
			float d;
			if (fract(rs.w * 23.0) < 0.55) {
				float period = bay * (glassy > 0.5 ? 12.0 : 6.0);
				d = abs(mod(x + period * 0.5, period) - period * 0.5);
			} else {
				float vp = fh * (glassy > 0.5 ? 9.0 : 6.0);
				d = abs(mod(yy + vp * 0.5, vp) - vp * 0.5);
			}
			float upper = smoothstep(GROUND + 1.0, GROUND + 1.3, y) * smoothstep(top, top - 0.4, y);
			float tube = clamp((w * 0.5 - d) / max(fx, fy) + 0.5, 0.0, 1.0) * upper;
			emit = mix(emit, hue * 5.0 * sqrt(0.13 / w) * neon_on, tube);
			emit += hue * exp(-d * 1.3) * 0.16 * neon_on * upper * (base * 2.0 + 0.05) * (1.0 - tube);
		}
		// Lit crown.
		if (rt.z > mix(0.95, 0.62, neon_era) && top > 30.0) {
			float w = max(0.22, fy);
			vec3 hue = neon_hue(rt.z * 9.0);
			emit += hue * 5.0 * sqrt(0.22 / w) * line_aa(y - (top - 0.45), w * 0.5, fy) * neon_on;
			emit += hue * exp(-max(top - y, 0.0) * 0.45) * 0.10 * neon_on;
		}

		// Grounding: the wall darkens towards the pavement, in the colour of shade.
		base *= mix(mix(vec3(0.56, 0.53, 0.64), vec3(1.0), smoothstep(-0.4, 3.4, y)), vec3(1.0), inner);

		// Light bouncing up from the street, shifting colour along the block.
		vec3 street = street_glow(wp.xz) * night;
		emit += street * base * (1.0 - inner) * exp(-y * 0.075) * 0.55;

		ALBEDO = base;
		METALLIC = metal;
		ROUGHNESS = rough;
		SPECULAR = 0.5;
		EMISSION = emit;
		NORMAL = normalize((VIEW_MATRIX * vec4(normalize(nn), 0.0)).xyz);
	}
}
