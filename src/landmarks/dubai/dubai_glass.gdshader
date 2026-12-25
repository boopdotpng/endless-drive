shader_type spatial;
// Curtain wall. UV metres (along, above ground); UV2 (metres above the terrace that lights it, fraction of the building);
// COLOR rgb tint, a = style index. Everything is box filtered so it holds up from 10 km.
#include "res://src/atmosphere/shaders/common.gdshaderinc"
#include "res://src/atmosphere/shaders/music.gdshaderinc"
uniform vec4 styles[160];
varying flat vec4 v_col;
varying vec3 wp;
varying vec3 wn;
varying flat float seed;

void vertex() {
	v_col = COLOR;
	wp = VERTEX;
	wn = NORMAL;
	seed = fract(dot(MODEL_MATRIX[3].xz + world_origin.xy, vec2(0.00731, 0.00517))) * 90.0;
}

void fragment() {
	int s = clamp(int(v_col.a * 255.0 + 0.5), 0, 31) * 5;
	vec4 a = styles[s];
	vec4 g = styles[s + 1];
	vec4 f = styles[s + 2];
	vec4 l = styles[s + 3];
	vec4 led = styles[s + 4];
	float x = UV.x;
	float y = UV.y;
	float ax = max(a.x, 0.2);
	float ay = max(a.y, 0.2);
	float fx = max(fwidth(x), 1e-4);
	float fy = max(fwidth(y), 1e-4);
	float win_x = pulse_aa(x - ay * a.w * 0.5, ay, ay * (1.0 - a.w), fx);
	float win_y = pulse_aa(y - ax * a.z, ax, ax * (1.0 - a.z), fy);
	float win = win_x * win_y;
	// A thin frame line inside the opening gives the glass an edge close up.
	float near = 1.0 - smoothstep(0.05, 0.25, max(fx, fy));
	float inner = win * mix(1.0, pulse_aa(x - ay * a.w * 0.5 - 0.05, ay, ay * (1.0 - a.w) - 0.1, fx), near);

	vec2 cell = floor(vec2(x / ay, y / ax));
	vec3 pane = hash32(cell + seed);
	float pane_k = 1.0 - smoothstep(0.12, 0.45, max(fx / ay, fy / ax));
	vec4 big = texture(noise_tex, vec2(x, y) / 170.0 + seed);
	// Grounded vertical tonal anchor: subtly richer near street level, luminous towards the crown.
	float ground_ao = mix(0.76, 1.0, smoothstep(0.0, 26.0, max(y, 0.0)));
	float yy = fract(y / ax);
	// Subtle recessed spandrel lip shadow at the top of each glass opening.
	float recess = mix(1.0, mix(0.74, 1.0, smoothstep(0.98, 0.80, yy)), near);
	vec3 glass_c = pow(max(g.rgb, vec3(0.0)), vec3(1.6)) * (0.90 + 0.18 * mix(0.5, pane.x, pane_k)) * (0.88 + 0.22 * big.g) * recess * ground_ao;
	vec3 frame_c = pow(max(f.rgb * v_col.rgb, vec3(0.0)), vec3(2.0)) * (0.90 + 0.18 * big.r) * ground_ao;
	// Subtle metallic sheen along spandrel edges so horizontal bands catch sunset light.
	float spandrel_lip = (1.0 - win) * pulse_aa(y - ax * a.z + 0.08, ax, 0.16, fy) * near;
	frame_c *= 1.0 + 0.18 * spandrel_lip;

	vec3 n = length(wn) > 1e-5 ? normalize(wn) : vec3(0.0, 0.0, 1.0);
	vec3 ref_up = abs(n.y) > 0.9 ? vec3(1.0, 0.0, 0.0) : vec3(0.0, 1.0, 0.0);
	vec3 t = normalize(cross(ref_up, n));
	vec3 b = cross(n, t);
	n = normalize(n + (t * (pane.y - 0.5) + b * (pane.z - 0.5)) * 0.018 * pane_k * inner);
	vec3 view_n = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(n, 0.0)).xyz);
	NORMAL = view_n;

	// Warm desert-gold sunset Fresnel sheen on luxury curtain glass; twilight violet-champagne at dusk/night.
	float ndv = clamp(dot(view_n, normalize(VIEW)), 0.0, 1.0);
	float fres = pow(max(1.0 - ndv, 0.0), 3.0);
	vec3 desert_sheen = mix(vec3(1.0, 0.80, 0.56), vec3(0.54, 0.58, 0.82), night);
	glass_c = mix(glass_c, glass_c + desert_sheen * 0.26 * g.a, fres);

	ALBEDO = mix(frame_c, glass_c, inner);
	METALLIC = mix(l.w, g.a, inner);
	ROUGHNESS = mix(f.a, 0.06 + 0.09 * (1.0 - pane_k), inner);
	SPECULAR = 0.55;

	// Rooms: sparse, grouped, with a brighter ceiling and warm hospitality depth.
	float room = max(ay * l.z, 0.2);
	vec2 rc = floor(vec2(x / room, y / ax));
	vec3 rh = hash32(rc * vec2(1.0, 1.7) + seed * 3.1 + 11.0);
	float fl_h = hash12(vec2(rc.y, seed + 5.0));
	float share = l.x * mix(0.18, 1.15, fl_h * fl_h);
	share = mix(share, l.x * 2.5, step(0.96, fl_h));
	float open_plan = step(0.9, l.x);
	share = max(share, open_plan);
	float on = step(rh.x, share) * smoothstep(0.0, 0.3, night * 1.3 - rh.z);
	vec3 warm = mix(vec3(1.0, 0.54, 0.22), vec3(1.0, 0.80, 0.48), rh.y);
	vec3 cool = mix(vec3(0.80, 0.92, 1.0), vec3(1.0, 0.94, 0.82), rh.y);
	rh.y = mix(rh.y, 0.6, open_plan);
	vec3 lamp = mix(cool, warm, step(rh.z, l.y));
	float level = (0.35 + 1.1 * fract(rh.x * 41.0)) * mix(1.0, 0.45 + 0.9 * yy * yy, near);
	float far = smoothstep(0.35, 1.0, max(fx / room, fy / ax));
	float people = step(yy * ax, 1.0 + 0.8 * step(0.5, hash12(vec2(floor(x * 1.6), rc.y + seed)))) * near;
	level = mix(level, (0.16 + 0.34 * yy + 0.10 * fract(rh.x * 7.0)) * (1.0 - 0.6 * people), open_plan);
	vec3 rooms = lamp * level * on * 1.55;
	vec3 avg = mix(cool, vec3(1.0, 0.72, 0.40), l.y) * l.x * 0.82 * night * (0.4 + 1.2 * big.b);
	vec3 e = mix(rooms, avg, far) * inner;
	// Soft warm desert-sky bounce reflected on high-mirror glass at golden hour & dusk.
	e += desert_sheen * (0.045 * (1.0 - night * 0.65) * g.a * (0.35 + 0.65 * fres)) * inner;
	// Offices keep a faint glow by day through the glass.
	e += 0.014 * lamp * inner * (1.0 - night) * step(rh.x, 0.5);

	// Architectural light: terrace uplights + luminous skyline crown wash.
	vec3 led_c = led.rgb;
	float up = exp(-UV2.x / 10.0) * 2.3 + exp(-UV2.x / 42.0) * 0.65;
	up *= 1.0 - 0.42 * inner;
	float crown = smoothstep(0.78, 1.0, UV2.y) * smoothstep(0.05, 0.30, UV2.y);
	float breathe = 1.0 + music_active * 0.38 * (music_bass - 0.4);
	e += led_c * (up + crown * 0.68) * night * (0.40 + 0.60 * dot(f.rgb, vec3(0.33))) * breathe;
	if (led.a > 0.5) {
		float phase = UV2.y * 4.0 - TIME * 0.045 - music_active * music_bass * 0.18;
		float sweep = 0.5 + 0.5 * sin(phase * 6.2832);
		sweep = 0.32 + 0.68 * sweep * sweep;
		if (led.a < 1.5) {
			e += led_c * pulse_aa(y, ax, 0.24, fy) * sweep * 1.55 * night * breathe;
		} else if (led.a < 2.5 || led.a > 3.5) {
			float gap = ay * 6.0;
			float line = pulse_aa(x + ay * 0.25, gap, ay * 0.52, fx);
			vec3 ribbon_col = mix(vec3(1.0, 0.88, 0.68), led_c, 0.5 + 0.5 * sin(UV2.y * 6.2832 - TIME * 0.12));
			e += ribbon_col * line * sweep * 1.05 * night * breathe;
			// Burj Khalifa calm luxury shimmer: slow (<0.4 Hz) champagne & pearl glints along the vertical fins.
			vec2 lc = floor(vec2(x / gap, y / (ax * 3.0)));
			vec2 lp = vec2(pulse_aa(x + ay * 0.25, gap, 0.72, fx), pulse_aa(y, ax * 3.0, 0.72, fy));
			float ph = hash12(lc) * 6.2832 + UV2.y * 10.0;
			float pearl = 0.5 + 0.5 * sin(TIME * 1.8 + ph);
			pearl = smoothstep(0.84, 0.99, pearl);
			float band_glint = 0.5 + 0.5 * sin(UV2.y * 18.0 - TIME * 0.38);
			vec3 pearl_col = mix(vec3(1.0, 0.88, 0.66), vec3(0.92, 0.96, 1.0), hash12(lc + 7.3));
			e += pearl_col * lp.x * lp.y * night * (0.45 + (3.2 + 2.5 * band_glint) * pearl * breathe);
		}
	}
	// Warm sodium/champagne street light washes the lowest floors.
	e += frame_c * vec3(1.0, 0.74, 0.44) * 0.42 * exp(-max(y, 0.0) / 28.0) * night * (1.0 - inner);
	EMISSION = clamp(e, vec3(0.0), vec3(18.0));
}
