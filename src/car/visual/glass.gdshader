shader_type spatial;
render_mode cull_disabled, depth_draw_never;
global uniform float night;
uniform vec3 tint : source_color = vec3(0.012, 0.014, 0.018);
uniform float opacity = 0.62;
uniform float cockpit_rain = 0.0;
uniform float car_speed = 0.0;
uniform float rain_time = 0.0;
uniform float highbeam_k = 0.0;
uniform vec3 ws_origin = vec3(0.0, 0.65, -0.70);
uniform vec3 ws_up = vec3(0.0, 0.55, 0.835);
uniform vec2 ws_size = vec2(0.70, 0.80);
uniform vec2 wiper_pivots = vec2(-0.32, 0.05);
uniform float wiper_len = 0.50;
uniform vec4 wiper_state = vec4(0.0, 0.0, 0.5, 4.0); // (w_u, mode +1/0/-1, wipe_dur, pause_or_park)

varying vec3 local_p;
varying vec3 local_n;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

vec2 hash22(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.xx + p3.yz) * p3.zy);
}

float wipe_age(float u) {
	float wu = wiper_state.x;
	float mode = wiper_state.y;
	float dur = max(wiper_state.z, 0.15);
	float pause = wiper_state.w;
	if (mode > 0.5) {
		return u <= wu ? (wu - u) * dur : (wu + u) * dur + pause;
	} else if (mode < -0.5) {
		return u >= wu ? (u - wu) * dur : (2.0 - wu - u) * dur;
	}
	return u * dur + pause;
}

float wiper_arc_wet(vec2 wp, float px, float py, float refill) {
	vec2 d = wp - vec2(px, py);
	float r = length(d);
	float ang = atan(d.y, d.x);
	float in_r = smoothstep(wiper_len * 0.14, wiper_len * 0.20, r) * (1.0 - smoothstep(wiper_len * 0.96, wiper_len * 1.03, r));
	float in_a = smoothstep(0.02, 0.09, ang) * (1.0 - smoothstep(1.66, 1.74, ang));
	float mask = in_r * in_a;
	if (mask < 0.001) {
		return 1.0;
	}
	float u = clamp((ang - 0.07) / (1.66 - 0.07), 0.0, 1.0);
	float age = wipe_age(u);
	float wet = clamp(age / refill, 0.0, 1.0);
	return mix(1.0, wet, mask);
}

// Returns (body_alpha, catchlight_spec, refract_crescent, side_bias)
vec4 bead_layer(vec2 p, float scale, float density, float seed_off) {
	vec2 gp = p * scale;
	vec2 id = floor(gp);
	vec2 gv = fract(gp) - 0.5;
	vec2 rnd = hash22(id + seed_off);
	float appear = smoothstep(rnd.x * 0.94, rnd.x * 0.94 + 0.06, density);
	if (appear < 0.001) {
		return vec4(0.0);
	}
	vec2 off = (rnd - 0.5) * 0.58;
	vec2 d = gv - off;
	d.y *= 0.86;
	float rad = mix(0.085, 0.165, hash21(id + seed_off + 19.3));
	float dist = length(d);
	float body = smoothstep(rad, rad * 0.58, dist) * appear;
	if (body < 0.001) {
		return vec4(0.0);
	}
	vec2 n2 = d / max(rad, 0.001);
	float r2 = min(dot(n2, n2), 0.99);
	float nz = sqrt(1.0 - r2);
	vec3 n3 = vec3(n2.x, n2.y, nz);
	// Pinpoint top-left specular + soft bottom internal-refraction crescent (real glass bead, never a flat ring).
	float spec = pow(max(dot(n3, normalize(vec3(-0.28, 0.58, 0.76))), 0.0), 18.0) * body;
	float cres = smoothstep(0.18, 0.88, -n2.y) * smoothstep(0.22, 0.86, sqrt(r2)) * body;
	return vec4(body, spec, cres, rnd.y);
}

// Slender speed-streaked rivulets: trickle slowly down at rest, slide UP the windshield at speed.
vec3 rivulet_layer(vec2 wp, float density, float spd, float t) {
	float v_flow = spd > 4.5 ? clamp((spd - 4.0) * 0.030, 0.0, 0.72) : -0.055;
	vec2 q = wp * vec2(34.0, 4.4);
	float col_id = floor(q.x);
	float h = hash21(vec2(col_id, 7.13));
	float col_x = fract(q.x) - 0.5;
	float wobble = sin(wp.y * 19.0 + h * 6.283 + col_id * 1.7) * 0.13;
	float y_scroll = q.y - t * v_flow * 4.4 * (0.65 + 0.7 * h);
	float row_id = floor(y_scroll);
	float row_y = fract(y_scroll);
	float cell_h = hash21(vec2(col_id, row_id));
	float active = smoothstep(cell_h * 0.96, cell_h * 0.96 + 0.04, density);
	if (active < 0.001) {
		return vec3(0.0);
	}
	float head_y = v_flow >= 0.0 ? 0.80 : 0.20;
	float dx = col_x - wobble - (cell_h - 0.5) * 0.24;
	float dy = (row_y - head_y) * 3.0;
	float hd = length(vec2(dx, dy));
	float head = smoothstep(0.11, 0.04, hd);
	float head_spec = smoothstep(0.09, 0.02, length(vec2(dx + 0.02, dy - 0.025))) * head;
	float behind = v_flow >= 0.0 ? clamp((head_y - row_y) / 0.72, 0.0, 1.0) : clamp((row_y - head_y) / 0.72, 0.0, 1.0);
	float in_trail = v_flow >= 0.0 ? step(row_y, head_y) : step(head_y, row_y);
	float trail_w = mix(0.042, 0.008, behind);
	float trail = smoothstep(trail_w, trail_w * 0.25, abs(dx)) * (1.0 - behind) * in_trail * 0.45;
	return vec3(max(head, trail) * active, (head_spec * 1.2 + trail * 0.28) * active, h);
}

void vertex() {
	local_p = VERTEX;
	local_n = normalize(NORMAL);
}

void fragment() {
	if (FRONT_FACING) {
		float f = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
		ALBEDO = tint;
		ALPHA = mix(opacity, 0.96, f);
		ROUGHNESS = 0.03;
		METALLIC = 0.0;
		SPECULAR = 0.7;
	} else {
		if (cockpit_rain < 0.01) {
			discard;
		}
		float is_ws = smoothstep(-0.20, -0.38, local_n.z);
		float is_side = smoothstep(0.45, 0.70, abs(local_n.x)) * (1.0 - is_ws);
		float glass_k = max(is_ws, is_side * 0.48);
		if (glass_k < 0.01) {
			discard;
		}
		// Windshield plane coordinates (metres: x across, y up along glass).
		vec2 wp = is_ws > 0.5
			? vec2(local_p.x, dot(local_p - ws_origin, ws_up))
			: vec2(local_p.z * sign(local_n.x) - (local_p.y - ws_origin.y) * clamp(abs(car_speed) * 0.015, 0.0, 0.35), local_p.y - ws_origin.y);
		float refill = mix(3.8, 1.35, clamp(cockpit_rain, 0.0, 1.0));
		float wet_mask = 1.0;
		if (is_ws > 0.5) {
			float w0 = wiper_arc_wet(wp, wiper_pivots.x, 0.020, refill);
			float w1 = wiper_arc_wet(wp, wiper_pivots.y, -0.004, refill);
			wet_mask = min(w0, w1);
		}
		float density = clamp(cockpit_rain * wet_mask, 0.0, 1.0);
		vec4 b_med = bead_layer(wp, 38.0, density * 0.92, 1.3);
		vec4 b_fine = bead_layer(wp, 74.0, clamp(density * 1.12, 0.0, 1.0), 47.9);
		vec3 riv = rivulet_layer(wp, density * smoothstep(0.18, 0.85, cockpit_rain), abs(car_speed), rain_time);

		float body = clamp(max(max(b_med.x, b_fine.x * 0.72), riv.x * 0.85), 0.0, 1.0);
		float glint_k = clamp(b_med.y * 1.15 + b_med.z * 0.55 + b_fine.y * 0.85 + b_fine.z * 0.35 + riv.y * 0.80, 0.0, 1.4);
		// Subtle wet sheen outside the freshly wiped twin arcs.
		float mist = smoothstep(0.50, 1.0, wet_mask) * cockpit_rain * 0.042 * is_ws;
		float a = (body * 0.16 + glint_k * 0.24 + mist) * glass_k;
		if (a < 0.004) {
			discard;
		}
		// Delicate 1986 night sodium/cyan & daylight sky catchlights on droplets.
		float tint_mix = clamp(0.45 + local_p.x * 0.6 + (b_med.w - 0.5) * 0.5, 0.0, 1.0);
		vec3 night_glint = mix(vec3(0.48, 0.68, 0.98), vec3(1.0, 0.72, 0.40), tint_mix);
		vec3 day_glint = vec3(0.80, 0.87, 0.96);
		vec3 glint = mix(day_glint, night_glint, night);
		glint += vec3(0.86, 0.93, 1.0) * highbeam_k * 0.38;
		ALBEDO = mix(vec3(0.05, 0.06, 0.09), glint * 0.55, clamp(glint_k, 0.0, 1.0));
		EMISSION = glint * (glint_k * mix(0.22, 0.72, night) + body * mix(0.03, 0.10, night)) * glass_k;
		ROUGHNESS = 0.04;
		METALLIC = 0.0;
		SPECULAR = 0.85;
		ALPHA = clamp(a, 0.0, 0.44);
	}
}
