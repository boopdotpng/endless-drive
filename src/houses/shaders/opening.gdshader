shader_type spatial;
// Windows, doors, garage doors, balcony rails. UV metres inside the opening, COLOR frame or door tint + a
// seed for this opening, UV2 ((kind + 32 if deep set) * 64 + width, house seed * 32 + height).
// Windows light by house_hour: people come home, watch television, go to bed.
#include "res://src/atmosphere/shaders/common.gdshaderinc"
global uniform float house_hour;
varying vec3 wn;
varying vec3 wpos;
varying flat vec4 tint;
varying flat vec4 dim;   // width, height, kind, deep
varying flat vec4 lamp;  // colour, amount
varying flat vec2 who;   // house, opening

float people(float house, float s, float hour, out float tv) {
	vec3 h = hash32(vec2(s * 251.0, house * 7.0 + 3.0));
	vec3 g = hash32(vec2(s * 83.0 + 5.0, house * 3.0));
	float e = hour < 12.0 ? hour + 24.0 : hour;
	float on = smoothstep(17.3 + 2.4 * h.y, 17.4 + 2.4 * h.y, e) * (1.0 - smoothstep(21.3 + 3.2 * h.z * h.z, 21.4 + 3.2 * h.z * h.z, e));
	float away = step(hash12(vec2(house, 9.1)), 0.13);
	on *= step(h.x, mix(0.66, 0.10, away));
	float owl = step(0.965, g.y) * step(20.0, e);
	float dawn = step(g.z, 0.32) * smoothstep(5.4 + g.x, 5.5 + g.x, hour) * (1.0 - smoothstep(7.0 + g.x, 7.1 + g.x, hour));
	tv = step(g.x, 0.11) * step(19.0 + h.y, e) * step(e, 23.0 + 2.0 * h.z) * (1.0 - away);
	return max(max(on, owl), max(dawn, tv)) * smoothstep(0.04, 0.35, night);
}

void vertex() {
	wn = normalize(mat3(MODEL_MATRIX) * NORMAL);
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	tint = COLOR;
	float k = floor(UV2.x / 64.0);
	float house = floor(UV2.y / 32.0);
	dim = vec4(UV2.x - k * 64.0, UV2.y - house * 32.0, mod(k, 32.0), floor(k / 32.0));
	who = vec2(house, floor(COLOR.a * 255.0 + 0.5));
	float tv;
	float on = people(house, COLOR.a, house_hour, tv);
	float chosen = step(0.9935, COLOR.a); // Hero windows: 1.0 warm, 254 an orange kitchen.
	vec3 h = hash32(vec2(who.y, house));
	vec3 warm = mix(vec3(1.0, 0.47, 0.15), vec3(1.0, 0.66, 0.34), h.x);
	if (h.z > 0.93) { warm = vec3(0.78, 1.0, 0.80); } // A kitchen tube.
	float t = TIME * 0.55 + who.y;
	float fl = mix(hash11(floor(t)), hash11(floor(t) + 1.0), smoothstep(0.55, 1.0, fract(t)));
	fl = 0.55 + 0.45 * fl + 0.06 * sin(TIME * 2.3 + who.y);
	vec3 col = mix(warm * (0.55 + 0.75 * h.y), vec3(0.34, 0.52, 1.0) * fl * 0.8, tv);
	if (chosen > 0.5) {
		float e = house_hour < 12.0 ? house_hour + 24.0 : house_hour;
		on = smoothstep(17.2, 17.5, e) * (1.0 - smoothstep(25.4, 25.6, e)) * smoothstep(0.04, 0.35, night);
		col = COLOR.a > 0.998 ? vec3(1.0, 0.50, 0.19) * 1.05 : vec3(1.0, 0.36, 0.06) * 1.5;
	}
	lamp = vec4(col, on);
}

// A furnished box behind the glass. p entry point, d ray (right, up, inwards).
vec3 room(vec2 p, vec3 d, vec3 size, vec3 h) {
	p.x += 0.7;
	vec3 inv = 1.0 / (abs(d) + 1e-4);
	float tx = (d.x > 0.0 ? size.x - p.x : p.x) * inv.x;
	float ty = (d.y > 0.0 ? size.y - p.y : p.y) * inv.y;
	float tz = size.z * inv.z;
	float t = min(tx, min(ty, tz));
	vec3 hit = vec3(p, 0.0) + d * t;
	float tm = size.z * (0.45 + 0.3 * h.y) * inv.z;
	vec3 m = vec3(p, 0.0) + d * tm;
	vec3 l = hit - vec3(size.x * (0.25 + 0.5 * h.x), 1.55, size.z * 0.55);
	float fall = 1.0 / (0.5 + dot(l, l) * 0.42);
	vec3 paint = mix(vec3(0.85, 0.76, 0.62), 0.45 + 0.45 * hash32(h.xy * 91.0), 0.45);
	vec3 c;
	float seat = 0.78 + 0.14 * step(0.5, fract(m.x * 0.8 + h.x));
	if (tm < t && m.y < seat && fract(m.x * 0.31 + h.y) > 0.35) { c = (0.10 + 0.3 * hash32(h.yz * 31.0)) * 0.55; }
	else if (t == ty) { c = d.y > 0.0 ? vec3(0.85) * fall : vec3(0.40, 0.28, 0.18) * fall; }
	else {
		vec2 q = t == tz ? hit.xy : hit.zy;
		c = paint * fall;
		vec2 a = fract(q * vec2(0.42, 0.40) + h.xy);
		c = mix(c, mix(vec3(0.35), hash32(floor(q * vec2(0.42, 0.40) + h.xy) + h.z), 0.45) * 0.6 * fall, step(0.3, a.x) * step(a.x, 0.72) * step(0.35, a.y) * step(a.y, 0.7) * step(1.0, q.y));
	}
	return c + vec3(1.0, 0.8, 0.55) * 1.6 * smoothstep(0.30, 0.10, length(hit - vec3(size.x * (0.25 + 0.5 * h.x), 1.45, size.z)) );
}

void fragment() {
	vec3 n = normalize(wn);
	float w = dim.x;
	float h = dim.y;
	int kind = int(dim.z + 0.5);
	vec2 p = UV;
	float fx = max(length(vec2(dFdx(p.x), dFdy(p.x))), 1e-4);
	float fy = max(length(vec2(dFdx(p.y), dFdy(p.y))), 1e-4);
	float px = max(fx, fy);
	vec3 tc = pow(tint.rgb, vec3(2.2));
	vec3 hs = hash32(vec2(who.y + 0.5, who.x + 11.0));
	vec3 T = normalize(cross(vec3(0.0, 1.0, 0.0), n));
	vec3 ray = normalize(wpos - CAMERA_POSITION_WORLD);
	vec3 rd = vec3(dot(ray, T), ray.y, max(-dot(ray, n), 0.04));

	// Shaped openings.
	if (kind == 8 || kind == 16) {
		float r = w * 0.5;
		if (p.y > h - r && length(vec2(p.x - r, p.y - h + r)) > r) { discard; }
	} else if (kind == 6) {
		if (length(p - vec2(w, h) * 0.5) > w * 0.5) { discard; }
	} else if (kind == 19) {
		float bars = max(pulse_aa(p.x, 0.115, 0.022, fx), max(line_aa(p.y - h + 0.03, 0.03, fy), line_aa(p.y - 0.08, 0.02, fy)));
		if (who.x > 31.0) { bars = max(line_aa(p.y - h + 0.03, 0.03, fy), max(pulse_aa(p.y, 0.16, 0.025, fy), pulse_aa(p.x, 1.4, 0.04, fx))); }
		if (bars < hash12(FRAGCOORD.xy + fract(TIME) * 57.0) * 0.9 + 0.05) { discard; }
	}

	vec3 base = tc;
	float rough = 0.55;
	float spec = 0.4;
	vec3 emit = vec3(0.0);
	vec3 nn = n;

	if (kind == 19) {
		base = tc * 0.9;
	} else if (kind == 11 || kind == 15) { // Garage doors.
		vec4 nz = texture(noise_tex, p / 3.0 + who.x * 0.1);
		base = tc * (0.90 + 0.14 * nz.r);
		if (kind == 11) {
			float rows = 4.0;
			vec2 cell = vec2(h / rows);
			cell.x = w / max(floor(w / 0.62), 1.0);
			vec2 q = mod(p, cell);
			vec2 e = min(q, cell - q);
			float edge = min(e.x, e.y);
			base *= 1.0 - 0.45 * line_aa(e.y, 0.008, fy);
			float up = step(q.y, cell.y * 0.5) * 2.0 - 1.0;
			base *= 1.0 + up * 0.35 * line_aa(edge - 0.07, 0.012, px);
			if (hs.x > 0.55 && p.y > h * 0.75) { // A row of lights in the top panel.
				float gl = smoothstep(0.07, 0.07 + px, edge);
				base = mix(base, vec3(0.02), gl);
				rough = mix(rough, 0.08, gl);
				emit = lamp.rgb * lamp.a * 0.25 * gl;
			}
		} else {
			float s = hs.y < 0.4 ? p.x : (hs.y < 0.7 ? abs(p.x - w * 0.5) + p.y : p.y);
			base *= 1.0 - 0.5 * pulse_aa(s, 0.14, 0.012, px);
			base *= 0.85 + 0.3 * texture(noise_tex, vec2(p.x * 3.0, p.y * 0.2)).r;
			base *= 1.0 - 0.5 * line_aa(p.x - w * 0.5, 0.012, fx) * step(4.0, w);
		}
		base *= 1.0 - 0.3 * smoothstep(0.35, 0.0, p.y) * nz.g;
		base *= 1.0 - 0.55 * smoothstep(0.16, 0.0, h - p.y);
		base *= 1.0 - 0.5 * smoothstep(0.06, 0.0, min(p.x, w - p.x));
	} else if (kind == 10 || kind == 14 || kind == 16) { // Front doors.
		base = tc * (0.88 + 0.2 * texture(noise_tex, vec2(p.x * 2.0, p.y * 0.4) + hs.xy).r);
		float leaf = w > 1.5 ? w * 0.5 : w;
		float qx = mod(p.x, leaf);
		float glass = 0.0;
		if (kind == 10) {
			vec2 cell = vec2(leaf * 0.5, h / 3.0);
			vec2 q = mod(vec2(qx, p.y), cell);
			vec2 e = min(q, cell - q);
			float edge = min(e.x, e.y);
			base *= 1.0 + (step(q.y, cell.y * 0.5) * 2.0 - 1.0) * 0.4 * line_aa(edge - 0.1, 0.015, px);
			glass = step(0.45, hs.x) * step(h * 0.70, p.y) * smoothstep(0.1, 0.1 + px, edge);
		} else if (kind == 14) {
			glass = hs.x < 0.35 ? line_aa(qx - leaf * 0.22, 0.07, fx) * step(0.25, p.y) * step(p.y, h - 0.25)
				: (hs.x < 0.7 ? line_aa(qx - leaf * 0.5, 0.13, fx) * pulse_aa(p.y - 0.8, 0.42, 0.26, fy) * step(0.8, p.y) : 0.0);
			if (w > 1.5) { glass = smoothstep(0.08, 0.08 + px, min(min(qx, leaf - qx), min(p.y - 0.05, h - p.y))); }
		} else {
			base *= 1.0 - 0.6 * pulse_aa(qx, 0.15, 0.014, fx);
			base *= 1.0 - 0.6 * (line_aa(p.y - 0.4, 0.03, fy) + line_aa(p.y - h * 0.68, 0.03, fy));
			glass = line_aa(qx - leaf * 0.5, 0.11, fx) * line_aa(p.y - h * 0.80, 0.14, fy);
		}
		base = mix(base, vec3(0.03), glass);
		emit = lamp.rgb * max(lamp.a, 0.4 * night * step(0.4, hs.z)) * 0.55 * glass;
		rough = mix(0.45, 0.1, glass);
		float knob = smoothstep(0.035, 0.025, length(vec2(qx - leaf * 0.88, p.y - 1.0)));
		base = mix(base, vec3(0.65, 0.48, 0.20), knob);
		base *= 1.0 - 0.6 * smoothstep(0.05, 0.0, min(p.x, w - p.x)) - 0.4 * smoothstep(0.12, 0.0, h - p.y);
	} else if (kind == 17) {
		base = vec3(0.02);
	} else {
		// Glass. Work out the frame lines, then what is behind.
		float seed_i = who.y;
		vec4 lit = lamp;
		vec2 q = p;
		float ww = w;
		float hh = h;
		vec3 hr = hs;
		if (kind == 18) { // A tower face: windows tile over it.
			float bay = 3.4;
			vec2 c = floor(p / vec2(bay, h));
			q = p - c * vec2(bay, h) - vec2(0.35, 0.55);
			ww = bay - 0.7;
			hh = h - 0.95;
			hr = hash32(c * 1.7 + who * 3.1);
			float tv;
			float on = people(who.x + c.x * 3.0, fract(hr.x * 7.3 + c.y * 0.117), house_hour, tv);
			lit = vec4(mix(mix(vec3(1.0, 0.50, 0.18), vec3(1.0, 0.70, 0.40), hr.y) * (0.5 + 0.7 * hr.z), vec3(0.34, 0.52, 1.0) * 0.6, tv), on);
		}
		float deep = dim.w > 0.5 ? 0.17 : 0.05;
		vec2 s = q + rd.xy / rd.z * deep * (1.0 - smoothstep(0.05, 0.25, px)); // The pane sits back in the wall.
		vec2 in2 = min(s, vec2(ww, hh) - s);
		float reveal = smoothstep(0.0, px, min(in2.x, in2.y));
		if (kind == 8) { float r = ww * 0.5; if (s.y > hh - r) { reveal *= smoothstep(0.0, px, r - length(vec2(s.x - r, s.y - hh + r))); } }
		if (kind == 6) { reveal = smoothstep(0.0, px, ww * 0.5 - length(s - vec2(ww, hh) * 0.5)); }
		float fr = 0.055;
		float f = 1.0 - smoothstep(fr, fr + px, min(in2.x, in2.y));
		if (kind == 8) { float r = ww * 0.5; if (s.y > hh - r) { f = max(f, smoothstep(r - fr - px, r - fr, length(vec2(s.x - r, s.y - hh + r)))); } }
		if (kind == 6) { f = smoothstep(ww * 0.5 - fr - px, ww * 0.5 - fr, length(s - vec2(ww, hh) * 0.5)); f = max(f, line_aa(s.y - hh * 0.5, 0.02, fy)); }
		float spec_var = 0.0;
		vec3 frame = tc;
		if (kind == 0) {
			f = max(f, line_aa(s.y - hh * 0.5, 0.03, fy));
			if (who.x > 20.0) { f = max(f, max(pulse_aa(s.x + 0.012, ww / 3.0, 0.024, fx), pulse_aa(s.y + 0.012, hh / 4.0, 0.024, fy))); }
		} else if (kind == 1 || kind == 9) {
			f = max(f, line_aa(s.x - ww * 0.5, 0.035, fx));
		} else if (kind == 2) {
			f = max(f, max(line_aa(s.x - ww * 0.23, 0.03, fx), line_aa(s.x - ww * 0.77, 0.03, fx)));
			if (who.x > 40.0) { f = max(f, max(pulse_aa(s.x + 0.01, ww * 0.54 / 4.0, 0.022, fx), pulse_aa(s.y + 0.01, hh / 4.0, 0.022, fy))); }
		} else if (kind == 3 || kind == 8) {
			f = max(f, max(pulse_aa(s.x + 0.012, ww / max(floor(ww / 0.36), 1.0), 0.024, fx), pulse_aa(s.y + 0.012, hh / max(floor(hh / 0.36), 1.0), 0.024, fy)));
			f = max(f, line_aa(s.x - ww * 0.5, 0.032, fx));
		} else if (kind == 4) {
			f = max(f, line_aa(s.x - ww * 0.5, 0.03, fx) * step(1.3, ww));
			float sl = fract(s.y / 0.105);
			spec_var = (sl - 0.5) * 0.5 * (1.0 - smoothstep(0.03, 0.1, fy));
			f = max(f, 0.45 * pulse_aa(s.y, 0.105, 0.016, fy));
		} else if (kind == 5) {
			float c = max(floor(ww / 1.4 + 0.5), 1.0);
			f = max(f, pulse_aa(s.x + 0.025, ww / c, 0.05, fx));
			if (hh > 2.2) { f = max(f, line_aa(s.y - hh + 0.55, 0.025, fy)); }
		} else if (kind == 12) {
			f = max(f, max(pulse_aa(s.x + 0.03, ww / max(floor(ww / 1.7), 1.0), 0.06, fx), max(line_aa(s.y - 2.2, 0.03, fy), smoothstep(0.42, 0.40, s.y))));
		} else if (kind == 13) {
			vec2 r = vec2(s.x + s.y * 0.6, s.x - s.y * 0.6) / 0.17;
			vec2 dd = abs(fract(r) - 0.5);
			f = max(f, line_aa(s.x - ww * 0.5, 0.035, fx));
			f = max(f, 0.8 * smoothstep(0.42, 0.46, max(dd.x, dd.y)) * (1.0 - smoothstep(0.01, 0.05, px)) + 0.2 * smoothstep(0.01, 0.05, px));
		} else if (kind == 18) {
			f = max(f, line_aa(s.x - ww * 0.5, 0.04, fx));
		}
		// Behind the glass.
		float detail = 1.0 - smoothstep(0.015, 0.09, px);
		vec3 inside = vec3(0.34, 0.30, 0.25);
		vec3 cloth = mix(vec3(0.80, 0.70, 0.55), 0.35 + 0.5 * hash32(vec2(who.x, 4.0)), 0.4);
		if (kind == 7) { // Glass block.
			vec2 b = fract(s / 0.2) - 0.5;
			vec2 bi = floor(s / 0.2);
			float mortar = smoothstep(0.43, 0.47, max(abs(b.x), abs(b.y))) * (1.0 - smoothstep(0.02, 0.1, px));
			float gl = 0.6 + 0.5 * hash12(bi + hs.x * 40.0) + 0.5 * (b.x * b.y) * 4.0;
			base = mix(vec3(0.32, 0.40, 0.40) * gl, vec3(0.62), mortar);
			emit = lit.rgb * max(lit.a, 0.35 * night) * 0.6 * gl * (1.0 - mortar);
			nn = normalize(n + (T * b.x + vec3(0, b.y, 0)) * 0.5 * detail);
			rough = 0.12;
			spec = 0.7;
			f = 0.0;
		} else {
			float covered = 0.0;
			if (detail > 0.01) { inside = mix(inside, room(q, rd, vec3(ww + 1.4, 2.7, 4.2), hr), detail); }
			float shade = 0.0;
			if (kind != 12) {
				float ct = fract(hr.x * 13.7);
				float folds = 0.82 + 0.18 * sin(s.x * 55.0 + 2.0 * sin(s.x * 9.0)) * (1.0 - smoothstep(0.02, 0.06, fx));
				if (ct < 0.34) { shade = 1.0; cloth *= folds; }                                     // Drawn.
				else if (ct < 0.66) { shade = smoothstep(0.26, 0.29, abs(s.x / ww - 0.5)); cloth *= folds; } // Parted.
				else if (ct < 0.84) { shade = step(hh * fract(hr.y * 9.0), s.y); cloth = vec3(0.72, 0.69, 0.62) * (1.0 - 0.35 * pulse_aa(s.y, 0.05, 0.02, fy)); } // Blind.
			}
			vec3 light = lit.rgb * lit.a;
			if (kind == 12) { light = mix(vec3(0.95, 1.0, 0.82), vec3(1.0, 0.75, 0.45), step(0.6, hs.x)) * (0.10 + 0.9 * step(hs.y, 0.55)) * night * step(5.5, house_hour); }
			vec3 behind = mix(inside, cloth * 0.62, shade * 0.92);
			emit = light * behind * 1.55;
			// By day the curtain and the dark room show faintly.
			base = mix(vec3(0.015, 0.018, 0.02), cloth * 0.32, shade * 0.6);
			emit += inside * (1.0 - shade) * 0.035 * (1.0 - night) * detail;
			rough = 0.06;
			spec = 0.85;
			nn = normalize(n + (T * (hs.y - 0.5) + vec3(0, hs.z - 0.5 + spec_var * 6.0, 0)) * 0.03 + vec3(0.0, spec_var, 0.0));
			// Shadow of the head and jamb on the glass.
			float sh = smoothstep(0.0, 0.16 + deep, hh - s.y);
			base *= mix(0.35, 1.0, sh);
		}
		base = mix(base, frame * (0.9 + 0.1 * hs.x), f);
		emit *= 1.0 - f;
		rough = mix(rough, 0.5, f);
		spec = mix(spec, 0.4, f);
		nn = normalize(mix(nn, n, f));
		vec3 rev = dim.w > 0.5 ? vec3(0.62, 0.55, 0.45) : tc * 0.7;
		if (kind == 18) { rev = tc; reveal = smoothstep(0.0, px, min(min(q.x, ww - q.x), min(q.y, hh - q.y))); }
		base = mix(rev * (kind == 18 ? 0.95 : 0.55), base, reveal);
		emit = mix(emit * 0.0 + lit.rgb * lit.a * rev * 0.12 * (kind == 18 ? 0.0 : 1.0), emit, reveal);
		rough = mix(0.8, rough, reveal);
		spec = mix(0.3, spec, reveal);
	}
	ALBEDO = base * mix(1.0, 0.85, wetness);
	ROUGHNESS = rough;
	SPECULAR = spec;
	EMISSION = emit;
	NORMAL = normalize((VIEW_MATRIX * vec4(nn, 0.0)).xyz);
}
