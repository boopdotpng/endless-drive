shader_type spatial;
// Hotel wall or curtain glass. UV metres (along, above ground); UV2 (metres above the terrace that lights it, fraction of the building);
// COLOR rgb tint, a = style index (vg_materials.gd). Box filtered, so it holds from 20 m to 10 km.
#include "res://src/atmosphere/shaders/common.gdshaderinc"
#include "res://src/atmosphere/shaders/music.gdshaderinc"
uniform vec4 styles[180];
float pierce(vec3 p) { return mix(1.0, min(exp(max(length(p) - 250.0, 0.0) / 2000.0), 6.0), night); }
varying flat vec4 v_col;
varying vec3 wn;
varying flat float seed;

void vertex() {
	v_col = COLOR;
	wn = NORMAL;
	seed = fract(dot(MODEL_MATRIX[3].xz + world_origin.xy, vec2(0.00731, 0.00517))) * 90.0;
}

void fragment() {
	int s = clamp(int(v_col.a * 255.0 + 0.5), 0, 29) * 6;
	vec4 a = styles[s];     // floor, bay, spandrel share, pier share
	vec4 g = styles[s + 1]; // glass rgb, metallic
	vec4 f = styles[s + 2]; // wall rgb, roughness
	vec4 l = styles[s + 3]; // share lit, warmth, bays per room, wall metallic
	vec4 led = styles[s + 4]; // rgb, mode: 0 none, 1 floor lines, 2 vertical lines, 3 wash only
	vec4 k = styles[s + 5]; // wash strength, wash height, line strength, stone joints
	float x = UV.x;
	float y = UV.y;
	float ax = max(a.x, 0.25);
	float ay = max(a.y, 0.25);
	float fx = max(fwidth(x), 1e-4) * 1.15;
	float fy = max(fwidth(y), 1e-4) * 1.15;
	float win_x = pulse_aa(x - ay * a.w * 0.5, ay, ay * (1.0 - a.w), fx);
	float win_y = pulse_aa(y - ax * a.z, ax, ax * (1.0 - a.z), fy);
	float win = win_x * win_y;
	float trim = 0.0;
	if (k.w < 0.0) { // Round-headed windows with a pale surround, drawn only where they can be seen.
		float sharp = 1.0 - smoothstep(0.10, 0.45, max(fx, fy));
		if (sharp > 0.0) {
			vec2 hs = max(vec2(ay * (1.0 - a.w), ax * (1.0 - a.z)) * 0.5, vec2(0.05));
			vec2 q = vec2(fract(x / ay) * ay - ay * 0.5, fract(y / ax) * ax - ax * a.z - hs.y);
			float r = hs.x * 0.98;
			float d = q.y > hs.y - r ? length(q - vec2(0.0, hs.y - r)) - r : max(abs(q.x) - hs.x, -q.y - hs.y);
			float px = max(fx, fy);
			win = mix(win, clamp(0.5 - d / px, 0.0, 1.0), sharp);
			trim = sharp * clamp(0.5 + d / px, 0.0, 1.0) * clamp((0.24 - d) / px + 0.5, 0.0, 1.0);
			trim = max(trim, sharp * (1.0 - win) * pulse_aa(y + 0.30, ax, 0.22, fy)); // String course at every floor.
		}
	}
	vec2 cell = floor(vec2(x / ay, y / ax));
	vec3 pane = hash32(cell + seed);
	float pane_k = 1.0 - smoothstep(0.3, 1.2, max(fx / ay, fy / ax));
	vec4 big = texture(noise_tex, vec2(x, y) / 170.0 + seed);
	float near = 1.0 - smoothstep(0.05, 0.25, max(fx, fy));
	float yy = fract(y / ax);
	// Grounded vertical tonal anchor + subtle recessed window soffit shadow for rich daylight/golden-hour depth.
	float ground_ao = mix(0.74, 1.0, smoothstep(0.0, 22.0, max(y, 0.0)));
	float recess = mix(1.0, mix(0.72, 1.0, smoothstep(0.97, 0.78, yy)), near);
	vec3 glass_c = pow(max(g.rgb, vec3(0.0)), vec3(1.7)) * (0.90 + 0.20 * mix(0.5, pane.x, pane_k)) * (0.88 + 0.24 * big.g) * recess * ground_ao;
	vec3 frame_c = pow(max(f.rgb * v_col.rgb, vec3(0.0)), vec3(2.0)) * (0.88 + 0.22 * big.r) * ground_ao;
	frame_c *= 1.0 + 0.42 * trim;
	if (k.w > 0.0) { // Coursed stone with staggered joints.
		float kw = max(k.w, 0.2);
		float row = floor(y / kw);
		float j = max(pulse_aa(y, kw, 0.05, fy), pulse_aa(x + mod(row, 2.0) * kw, kw * 2.0, 0.05, fx));
		vec3 bh = hash32(vec2(floor((x + mod(row, 2.0) * kw) / (kw * 2.0)), row) + 3.0);
		frame_c *= mix(1.0, 0.86 + 0.26 * bh.x, 1.0 - smoothstep(0.3, 1.0, fy / kw)) * (1.0 - 0.45 * j);
	}

	vec3 n = length(wn) > 1e-5 ? normalize(wn) : vec3(0.0, 0.0, 1.0);
	vec3 ref_up = abs(n.y) > 0.9 ? vec3(1.0, 0.0, 0.0) : vec3(0.0, 1.0, 0.0);
	vec3 t = normalize(cross(ref_up, n));
	vec3 b = cross(n, t);
	n = normalize(n + (t * (pane.y - 0.5) + b * (pane.z - 0.5)) * 0.016 * pane_k * win);
	vec3 view_n = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(n, 0.0)).xyz);
	NORMAL = view_n;

	// Mojave sunset & twilight Fresnel glass luster so golden/bronze/mirrored resorts glow in golden hour and dusk.
	float ndv = clamp(dot(view_n, normalize(VIEW)), 0.0, 1.0);
	float f1 = max(1.0 - ndv, 0.0);
	float fres = f1 * f1 * f1;
	vec3 desert_sheen = mix(vec3(1.0, 0.78, 0.48), vec3(0.62, 0.46, 0.82), night);
	glass_c = mix(glass_c, glass_c + desert_sheen * 0.24 * g.a, fres);

	ALBEDO = mix(frame_c, glass_c, win);
	METALLIC = mix(l.w, g.a, win);
	ROUGHNESS = mix(f.a, 0.07 + 0.10 * (1.0 - pane_k), win);
	SPECULAR = 0.55;

	// Rooms behind curtains: warm, uneven, a little brighter towards the ceiling.
	float room = max(ay * l.z, 0.25);
	vec3 rh = hash32(floor(vec2(x / room, y / ax)) * vec2(1.0, 1.7) + seed * 3.1 + 11.0);
	float fl_h = hash12(vec2(floor(y / ax), seed + 5.0));
	float on = step(rh.x, l.x * mix(0.65, 1.35, fl_h)) * smoothstep(0.0, 0.3, night * 1.3 - rh.z);
	vec3 warm = mix(vec3(1.0, 0.44, 0.13), vec3(1.0, 0.72, 0.36), rh.y);
	vec3 cool = mix(vec3(0.76, 0.90, 1.0), vec3(1.0, 0.94, 0.82), rh.y);
	vec3 lamp = mix(cool, warm, step(rh.z, l.y));
	float rfrac = fract(rh.x * 41.0);
	float level = 0.14 + 1.15 * rfrac * rfrac;
	if (near > 0.0) { // Drawn curtains at the sides, a lamp glow somewhere in the room, a dark sill.
		float xx = fract(x / room);
		float curtain = smoothstep(0.10, 0.16 + 0.18 * rh.y, xx) * smoothstep(0.90, 0.84 - 0.18 * rh.z, xx);
		vec2 lq = vec2(xx - 0.25 - 0.5 * rh.y, (yy - 0.55) * 0.8);
		float inside = mix(0.45, 1.0, curtain) * (0.35 + 1.5 * exp(-dot(lq, lq) * 14.0));
		inside *= 1.0 - 0.7 * pulse_aa(x + 0.03, ay * (l.z < 1.5 ? 0.5 : 1.0), 0.06, fx);
		level *= mix(1.0, inside, near);
	}
	// Farther off, rooms melt into clusters, then into floors, and only then into an even glow.
	float far = smoothstep(0.35, 0.9, max(fx / room, fy / ax));
	float far2 = smoothstep(0.35, 0.9, max(fx / room, fy / ax) / 3.5);
	vec3 ch = hash32(floor(vec2(x / (room * 3.0), y / (ax * 2.0))) + seed * 1.7);
	vec3 avg = mix(cool, vec3(1.0, 0.66, 0.34), l.y) * l.x * 0.88 * night * (0.45 + 1.1 * big.b) * mix(0.25 + 2.2 * ch.x * ch.x, 1.0, far2);
	vec3 e = mix(lamp * level * on * 1.30, avg, far) * win;
	// Subtle sunset-sky sheen on reflective glass in golden hour/dusk.
	e += desert_sheen * (0.040 * (1.0 - night * 0.65) * g.a * (0.35 + 0.65 * fres)) * win;
	e += 0.012 * lamp * win * (1.0 - night) * step(rh.x, 0.5);

	// Architectural light: lamps on the terrace wash the wall upwards in scallops + gentle crown highlight.
	float ky = max(k.y, 1.0);
	float up = exp(-UV2.x / ky) + 0.18 * exp(-UV2.x / (ky * 4.0));
	float sc_base = max(0.5 + 0.5 * cos(x * 6.2832 / 9.0), 0.0);
	float scallop = mix(1.0, 0.72 + 0.56 * sc_base * sc_base, exp(-UV2.x / (ky * 0.8)) * (1.0 - smoothstep(1.5, 5.0, fx)));
	float crown = smoothstep(0.82, 1.0, UV2.y) * smoothstep(0.08, 0.30, UV2.y) * 0.38;
	float breathe = mix(1.0, music_breathe(), 0.6);
	e += led.rgb * (up * scallop + crown) * k.x * night * breathe * mix(frame_c * 1.05 + 0.020, vec3(0.038), win);
	if (led.a > 0.5 && led.a < 1.5) {
		float sweep = 0.72 + 0.28 * sin(UV2.y * 9.0 - TIME * 0.35 + x * 0.01);
		e += led.rgb * pulse_aa(y, ax, ax * 0.10, fy) * sweep * k.z * night * breathe;
	} else if (led.a > 1.5 && led.a < 2.5) {
		float sweep = 0.72 + 0.28 * sin(UV2.y * 6.0 - TIME * 0.3);
		e += led.rgb * pulse_aa(x + ay * 0.06, ay * 4.0, ay * 0.16, fx) * sweep * k.z * night * breathe;
	}
	// Warm sodium/marquee bounce light on the lowest floors.
	e += frame_c * vec3(1.0, 0.64, 0.36) * 0.46 * exp(-max(y, 0.0) / 18.0) * night * (1.0 - win);
	e *= pierce(VERTEX);
	EMISSION = any(isnan(e)) || any(isinf(e)) ? vec3(0.0) : clamp(e, vec3(0.0), vec3(18.0));
}
