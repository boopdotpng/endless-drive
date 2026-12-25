shader_type spatial;
// Everything solid in a roadside stop. Inputs are written by RoadsideMesh: UV metres, COLOR tint (sRGB) and a spare,
// UV2 = (kind, parameter), CUSTOM0 rgb = baked light from neon, lamps and shop windows.
#include "res://src/atmosphere/shaders/common.gdshaderinc"
varying flat vec2 kp;
varying vec3 baked;
varying vec3 wp;
varying vec3 wn;

void vertex() {
	kp = UV2;
	baked = CUSTOM0.rgb;
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz + vec3(world_origin.x, 0.0, world_origin.y);
	wn = mat3(MODEL_MATRIX) * NORMAL;
}

// A room behind plate glass. p across/up in metres, rd ray (across, up, in). Returns linear light.
vec3 shop_room(vec2 p, vec3 rd, float width, vec3 tone, float style) {
	vec3 inv = 1.0 / (abs(rd) + 1e-4);
	const float H = 3.1; const float D = 4.6;
	float tx = (rd.x > 0.0 ? width - p.x : p.x) * inv.x;
	float ty = (rd.y > 0.0 ? H - p.y : p.y) * inv.y;
	float tz = D * inv.z;
	float t = min(tx, min(ty, tz));
	vec3 h = vec3(p, 0.0) + rd * t;
	vec3 c;
	if (t == ty) {
		if (rd.y > 0.0) {
			vec2 g = abs(fract(vec2(h.x / 2.4, h.z / 1.5)) - 0.5);
			c = tone * 0.55 + vec3(2.4, 2.35, 2.2) * step(g.x, 0.36) * step(g.y, 0.07);
		} else {
			float chk = mod(floor(h.x / 0.4) + floor(h.z / 0.4), 2.0);
			c = mix(vec3(0.05), vec3(0.62), chk) * 0.6;
		}
	} else {
		vec2 q = t == tz ? h.xy : vec2(h.z, h.y);
		c = tone * (0.55 + 0.35 * q.y / H);
		if (style < 0.34) {                 // Shelves.
			vec2 k = q / vec2(0.16, 0.40);
			vec3 item = hash32(floor(k));
			float s = step(0.14, fract(k.y)) * step(0.12, fract(k.x)) * step(fract(k.y), 0.45 + 0.5 * item.x) * step(q.y, 2.1);
			c = mix(c, item * item * 1.1 + 0.05, s);
		} else if (style < 0.67) {          // Diner: mirror band, pie case, menu board.
			c = mix(c, vec3(0.75, 0.78, 0.8), step(abs(q.y - 1.65), 0.32) * (0.6 + 0.4 * sin(q.x * 7.0)));
			vec2 k = vec2(q.x / 1.3, 0.0);
			float menu = step(abs(q.y - 2.45), 0.26) * step(abs(fract(k.x) - 0.5), 0.40);
			float row = q.y * 11.0;
			float ink = step(0.45, fract(row)) * step(0.35, hash12(vec2(floor(q.x * 7.0), floor(row))));
			c = mix(c, mix(vec3(1.05, 0.95, 0.72), vec3(0.35, 0.10, 0.06), ink * 0.7), menu);
		} else {                            // Laundromat: a wall of round doors.
			vec2 k = vec2(q.x / 0.72, q.y / 0.95);
			vec2 f = (fract(k) - vec2(0.5, 0.48)) * vec2(0.72, 0.95);
			float r = length(f);
			float in_row = step(q.y, 1.9);
			vec3 m = mix(vec3(0.80, 0.82, 0.84), vec3(0.95, 0.72, 0.25), step(0.95, k.y));
			m = mix(m, vec3(0.45), smoothstep(0.27, 0.25, r));
			m = mix(m, vec3(0.05, 0.07, 0.10) + 0.25 * hash32(floor(k)), smoothstep(0.21, 0.19, r));
			m *= step(0.03, fract(k.x)) * step(0.03, fract(k.y));
			c = mix(c, m, in_row);
		}
	}
	// Counter, stools or a row of machines in the middle of the room, as dark shapes.
	float tm = D * 0.52 * inv.z;
	vec3 m = vec3(p, 0.0) + rd * tm;
	if (tm < t) {
		if (style >= 0.34 && style < 0.67) {
			float stool = step(abs(fract(m.x / 0.75) - 0.5) * 0.75, 0.17) * step(abs(m.y - 0.74), 0.06) + step(abs(fract(m.x / 0.75) - 0.5) * 0.75, 0.03) * step(m.y, 0.7);
			vec3 front = mix(vec3(0.55, 0.07, 0.08), vec3(0.7), step(abs(fract(m.y * 6.0) - 0.5), 0.12));
			if (m.y < 1.05) { c = m.y > 0.98 ? vec3(0.8) : front * 0.6; }
			c = mix(c, vec3(0.75, 0.10, 0.10), min(stool, 1.0));
			// A few people at the counter.
			float cell = floor(m.x / 0.75);
			float who = hash11(cell + floor(width * 7.0));
			vec2 b = vec2((fract(m.x / 0.75) - 0.5) * 0.75, m.y);
			if (who < 0.28) {
				b.x += 0.05 * (who * 7.0 - 1.0);
				float wide = 0.20 - 0.10 * smoothstep(1.28, 1.42, b.y);
				float body = step(abs(b.x), wide) * step(b.y, 1.42) + step(length((b - vec2(0.0, 1.55)) / vec2(0.085, 0.115)), 1.0);
				vec3 coat = 0.04 + 0.20 * hash32(vec2(cell, 4.0));
				c = mix(c, b.y > 1.42 ? vec3(0.10, 0.06, 0.04) : coat, min(body, 1.0));
			}
		} else if (m.y < 0.95) {
			c = mix(tone, vec3(0.5), 0.4) * 0.35;
		}
	}
	float fall = 1.0 / (1.0 + 0.05 * t * t);
	return c * fall;
}

void fragment() {
	vec3 tint = pow(clamp(COLOR.rgb, 0.0, 1.0), vec3(2.2));
	int kind = int(kp.x + 0.5);
	float param = kp.y;
	vec2 m = UV;
	vec2 fw = max(fwidth(m), vec2(1e-4));
	float f = max(fw.x, fw.y);
	float detail = 1.0 - smoothstep(0.02, 0.10, f);
	vec4 big = texture(noise_tex, wp.xz / 24.0 + wp.y / 17.0);
	vec4 fine = texture(noise_tex, m / 3.0);
	vec3 base = tint;
	float rough = 0.7;
	float metal = 0.0;
	vec3 emit = vec3(0.0);
	float take = 1.0;            // How much baked light shows.
	vec3 nn = normalize(wn);
	// Weather: streaks under edges, dust near the ground.
	float grime = (0.86 + 0.22 * big.r) * (1.0 - 0.18 * exp(-m.y * 2.2) * step(abs(nn.y), 0.5));

	if (kind == 1) {            // Stucco.
		base *= grime * (0.94 + 0.12 * fine.a);
		rough = 0.92;
	} else if (kind == 2) {     // Lap siding.
		float g = pulse_aa(m.y, 0.16, 0.018, fw.y);
		base *= grime * (1.0 - 0.45 * g) * (0.95 + 0.1 * hash11(floor(m.y / 0.16)));
	} else if (kind == 3) {     // Rubble stone.
		vec2 q = m / vec2(0.46, 0.27);
		q.x += 0.5 * mod(floor(q.y), 2.0) + 0.3 * hash11(floor(q.y));
		vec3 h = hash32(floor(q));
		vec2 e = min(fract(q), 1.0 - fract(q)) * vec2(0.46, 0.27);
		float joint = 1.0 - smoothstep(0.008, 0.022 + f, min(e.x, e.y));
		base *= mix(0.95, 0.60 + 0.65 * h.x, detail) * (0.8 + 0.4 * fine.a);
		base = mix(base, base * vec3(1.1, 0.95, 0.82), h.y);
		base = mix(base, vec3(0.16, 0.15, 0.14), joint * 0.8 * detail);
		rough = 0.88;
	} else if (kind == 4) {     // Painted block.
		float g = max(pulse_aa(m.y, 0.2, 0.012, fw.y), pulse_aa(m.x + 0.2 * mod(floor(m.y / 0.2), 2.0), 0.4, 0.012, fw.x) * detail);
		base *= grime * (1.0 - 0.28 * g);
	} else if (kind == 5) {     // Stainless, fluted when param > 0.
		float flute = param > 0.0 ? abs(fract(m.y / param) - 0.5) * 2.0 : 0.5;
		base = mix(vec3(0.60, 0.61, 0.63), tint, 0.35) * mix(1.0, 0.72 + 0.4 * flute, detail);
		metal = 0.85; rough = 0.22;
		if (param > 0.0) { nn = normalize(nn + vec3(0.0, (fract(m.y / param) - 0.5) * 0.7 * detail, 0.0)); }
	} else if (kind == 6) {     // Room window: curtains in front of a lamp. param is a seed, COLOR.a above 0.5 = occupied.
		float on = step(0.5, COLOR.a) * smoothstep(0.15, 0.6, night);
		vec3 h = hash32(vec2(param * 91.0, 3.0));
		float fold = 0.5 + 0.5 * sin(m.x * 46.0 + 2.0 * sin(m.x * 9.0));
		vec3 cloth = tint * (0.55 + 0.45 * mix(0.6, fold, detail));
		float gap = smoothstep(0.03, 0.0, abs(m.x - (0.4 + 0.9 * h.x)) - 0.10 * h.y);
		vec3 lamp = mix(vec3(1.0, 0.52, 0.20), vec3(1.0, 0.70, 0.42), h.z);
		float spot = exp(-dot(m - vec2(0.3 + 1.1 * h.y, 0.55), m - vec2(0.3 + 1.1 * h.y, 0.55)) * 1.4);
		// The odd room has the television on: blue, drifting slowly.
		if (h.z > 0.72) {
			float s = TIME * 0.7 + h.x * 40.0; float i = floor(s);
			float tv = mix(hash11(i), hash11(i + 1.0), smoothstep(0.0, 1.0, fract(s)));
			lamp = mix(vec3(0.25, 0.45, 1.0), vec3(0.55, 0.65, 1.0), tv) * (0.45 + 0.5 * tv);
		}
		emit = lamp * cloth * (0.35 + 1.9 * spot) * on * 1.5 + lamp * gap * on * 1.2;
		base = mix(cloth * 0.35, vec3(0.03), 0.35);
		rough = 0.06; take = 0.25;
	} else if (kind == 7) {     // Plate glass with a room behind. param = room width, COLOR.a = style.
		vec3 T = normalize(cross(vec3(0.0, 1.0, 0.0), nn));
		vec3 ray = -(INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz;
		vec3 rd = vec3(dot(ray, T), ray.y, max(-dot(ray, nn), 0.03));
		vec3 room = shop_room(vec2(clamp(m.x, 0.0, param), m.y), rd, param, tint, COLOR.a);
		vec3 lamp = COLOR.a < 0.34 || COLOR.a > 0.67 ? vec3(0.92, 1.0, 0.94) : vec3(1.0, 0.80, 0.55);
		emit = room * lamp * mix(0.12, 1.15, night);
		base = vec3(0.02); rough = 0.05; take = 0.05;
	} else if (kind == 8) {     // Shingles.
		float row = floor(m.y / 0.18);
		float g = pulse_aa(m.y, 0.18, 0.02, fw.y);
		base *= mix(1.0, 0.72 + 0.5 * hash12(vec2(floor(m.x / 0.3 + row * 0.37), row)), detail) * (1.0 - 0.4 * g) * (0.8 + 0.4 * big.g);
		rough = 0.9;
	} else if (kind == 9) {     // Standing seam.
		base *= grime * (1.0 - 0.35 * pulse_aa(m.x, 0.45, 0.05, fw.x));
		metal = 0.4; rough = 0.42;
	} else if (kind == 10) {    // Asphalt lot.
		vec4 a = texture(asphalt_tex, wp.xz * 0.5);
		base *= (0.75 + 0.5 * big.g) * (0.8 + 0.5 * a.b);
		base *= 1.0 - 0.5 * smoothstep(0.62, 0.8, big.b) * detail;
		float puddle = smoothstep(1.05 - 0.55 * wetness, 1.15 - 0.55 * wetness, big.r) * smoothstep(0.1, 0.4, wetness);
		base *= mix(1.0, 0.5, wetness);
		rough = mix(mix(0.92, 0.45, wetness), 0.04, puddle);
		nn = normalize(nn + vec3(a.r - 0.5, 0.0, a.g - 0.5) * 0.25 * (1.0 - puddle) * detail);
	} else if (kind == 11) {    // Lamp glass.
		emit = tint * param * mix(0.10, 1.0, night);
		base = vec3(0.7); take = 0.0;
	} else if (kind == 12) {    // Pool, lit from inside.
		vec2 p = m * 1.6;
		float w = texture(noise_tex, p * 0.10 + TIME * 0.012).r + texture(noise_tex, p.yx * 0.13 - TIME * 0.015).r;
		float ca = smoothstep(0.10, 0.0, abs(w - 1.0));
		base = vec3(0.02, 0.22, 0.27);
		emit = vec3(0.03, 0.55, 0.62) * (0.30 + 0.75 * ca) * mix(0.35, 1.0, night);
		nn = normalize(nn + vec3(w - 1.0, 0.0, 1.0 - w) * 0.12);
		rough = 0.04; take = 0.3;
	} else if (kind == 13) {    // Gravel, grass, sand by tint.
		vec4 a = texture(asphalt_tex, wp.xz * 0.35);
		base *= (0.65 + 0.7 * a.b) * (0.75 + 0.5 * big.g) * mix(1.0, 0.65, wetness);
		rough = 0.95;
	} else if (kind == 14) {    // Car paint.
		metal = 0.25; rough = 0.22;
	} else if (kind == 15) {    // Dark glass.
		base = vec3(0.015); rough = 0.05; take = 0.4;
	} else if (kind == 16) {    // Drive-in picture: big soft shapes, changing over many seconds.
		vec2 p = m / vec2(param, param * 0.55);
		float t = TIME * 0.05;
		vec3 a = texture(noise_tex, p * vec2(0.11, 0.07) + vec2(t * 0.21, 0.13)).rgb;
		float reel = 0.5 + 0.5 * sin(t * 2.1);
		vec3 sky = mix(vec3(0.95, 0.42, 0.22), vec3(0.16, 0.26, 0.62), clamp(p.y * 1.3 - 0.15 + 0.3 * sin(t), 0.0, 1.0));
		float hill = smoothstep(0.02, -0.02, p.y - 0.30 - 0.22 * (a.r - 0.5) - 0.05 * sin(p.x * 7.0 + t));
		vec3 pic = mix(sky * (0.8 + 0.5 * a.g), vec3(0.05, 0.04, 0.09), hill);
		vec2 s = (p - vec2(0.30 + 0.25 * sin(t * 0.7), 0.46)) * vec2(1.0, 0.55);
		pic += vec3(1.0, 0.75, 0.45) * smoothstep(0.075, 0.065, length(s)) * (1.0 - hill);
		// Two heads in the front row of the picture, leaning together.
		vec2 q = (p - vec2(0.62, 0.0)) * vec2(1.0, 0.55);
		float head = smoothstep(0.004, -0.004, length(q - vec2(-0.045, 0.20)) - 0.052) + smoothstep(0.004, -0.004, length(q - vec2(0.05, 0.185)) - 0.047);
		head += smoothstep(0.004, -0.004, length((q - vec2(0.0, 0.02)) * vec2(0.75, 1.0)) - 0.115);
		pic = mix(pic, vec3(0.03, 0.02, 0.04), clamp(head, 0.0, 1.0) * smoothstep(0.25, 0.75, reel));
		float edge = smoothstep(0.0, 0.03, p.x) * smoothstep(1.0, 0.97, p.x) * smoothstep(0.0, 0.05, p.y) * smoothstep(1.0, 0.95, p.y);
		emit = pic * edge * 1.15 * smoothstep(0.35, 0.9, night);
		base = vec3(0.62) * (0.92 + 0.08 * step(0.02, fract(m.x / 1.2))); rough = 0.95; take = 0.4;
	} else if (kind == 17) {    // Logs.
		float g = abs(fract(m.y / 0.27) - 0.5) * 2.0;
		base *= (1.0 - 0.75 * g * g * g) * (0.75 + 0.5 * texture(noise_tex, vec2(m.x / 6.0, floor(m.y / 0.27) * 0.37 + m.y * 0.6)).r);
		nn = normalize(nn + vec3(0.0, (0.5 - fract(m.y / 0.27)) * 1.1 * detail, 0.0));
		rough = 0.85;
	} else if (kind == 18) {    // Corrugated sheet, rusting.
		float g = 0.5 + 0.5 * sin(m.x * 82.0) * detail;
		base *= 0.78 + 0.3 * g;
		base = mix(base, vec3(0.20, 0.075, 0.03), smoothstep(0.50, 0.72, big.g + 0.25 * (fine.r - 0.5)) * param);
		metal = 0.3; rough = 0.55;
	} else if (kind == 19) {    // Leaves.
		base *= 0.7 + 0.5 * fine.r;
		rough = 0.75;
	} else if (kind == 20) {    // Panelled door.
		vec2 q = abs(fract(vec2(m.x / 0.90 * 1.0, m.y / 2.05 * 2.0)) - 0.5);
		float line = smoothstep(0.03, 0.0, abs(max(q.x * 1.15, q.y) - 0.38));
		base *= grime * (1.0 - 0.35 * line * detail);
		rough = 0.45;
	} else {
		base *= grime;
		rough = param > 0.0 ? param : 0.6;
	}
	if (nn.y > 0.7 && kind != 10 && kind != 12) { base *= mix(1.0, 0.75, wetness); rough = mix(rough, rough * 0.55, wetness); }
	ALBEDO = base;
	ROUGHNESS = rough;
	METALLIC = metal;
	SPECULAR = 0.5;
	vec3 lum = baked * take * night;
	EMISSION = emit + lum * (base * 1.15 + metal * base * 0.5 + 0.012);
	NORMAL = normalize((VIEW_MATRIX * vec4(nn, 0.0)).xyz);
}
