shader_type spatial;
render_mode cull_back;
#include "body.gdshaderinc"
#include "res://src/atmosphere/shaders/music.gdshaderinc"
// COLOR: r running tail, g brake, b head, a reverse. UV2.x: 0..1 accent glow, 2 amber lens.
// UV.y: >0.5 cabin instruments (0.5..1.5 dials/RPM, 1.5..2.5 stereo EQ, 2.5..3.5 high-beam, 3.5..4.5 left signal, >4.5 right signal).
uniform float tail = 0.0;
uniform float brake = 0.0;
uniform float head = 0.0;
uniform float highbeam = 0.0;
uniform float reverse = 0.0;
uniform float dash_rev = 0.0;
uniform float signal_l = 0.0;
uniform float signal_r = 0.0;
uniform vec3 head_color : source_color = vec3(0.86, 0.93, 1.0);
uniform vec3 accent : source_color = vec3(0.1, 0.8, 1.0);
varying flat vec4 ch;
varying vec2 eq_uv;
varying float side_x;
void vertex() {
	VERTEX = pop_pos(VERTEX, UV.x);
	NORMAL = pop_dir(NORMAL, UV.x);
	ch = COLOR;
	eq_uv = UV2;
	side_x = VERTEX.x;
}
void fragment() {
	float cabin_inst = step(0.5, UV.y);
	float is_eq = step(1.5, UV.y) * (1.0 - step(2.5, UV.y));
	float is_hb_lamp = step(2.5, UV.y) * (1.0 - step(3.5, UV.y));
	float is_sig_l = step(3.5, UV.y) * (1.0 - step(4.5, UV.y));
	float is_sig_r = step(4.5, UV.y);
	float amber = step(1.5, UV2.x) * (1.0 - cabin_inst);
	float red = max(ch.r, ch.g);
	float white = max(ch.b, ch.a) * (1.0 - amber);
	vec3 ext_albedo = mix(vec3(0.30, 0.004, 0.006) * red + vec3(0.42) * min(white * 3.0, 1.0) * (1.0 - red), vec3(0.75, 0.16, 0.005), amber);
	ALBEDO = mix(ext_albedo, mix(vec3(0.014, 0.015, 0.018), vec3(0.008, 0.011, 0.014), is_eq), cabin_inst);
	ROUGHNESS = mix(0.08, mix(0.25, 0.12, is_eq), cabin_inst);
	SPECULAR = 0.6;
	vec3 hc = mix(head_color, vec3(1.0, 0.28, 0.02), amber);
	float acc_k = UV2.x * (1.0 - amber);
	vec3 ext_acc = accent * acc_k * (0.2 + tail) * 1.2 * (1.0 - cabin_inst);

	// Classic instrument dials + 8-segment RPM bar.
	float std_inst = cabin_inst * (1.0 - is_eq) * (1.0 - is_hb_lamp) * (1.0 - is_sig_l) * (1.0 - is_sig_r);
	float is_bar = step(0.05, UV2.y);
	float bar_lit = smoothstep(UV2.y - 0.10, UV2.y + 0.02, dash_rev);
	float redzone = smoothstep(0.68, 0.88, UV2.y);
	vec3 bar_col = mix(accent, vec3(1.0, 0.22, 0.06), redzone);
	vec3 dial_col = mix(accent, vec3(1.0, 0.56, 0.18), smoothstep(0.70, 1.0, dash_rev) * 0.45);
	float inst_amp = mix(0.32 + 0.48 * dash_rev, 0.06 + 1.15 * bar_lit, is_bar) * mix(0.55, 1.0, tail);
	vec3 cab_acc = mix(dial_col, bar_col, is_bar) * acc_k * inst_amp * std_inst;

	// Cobalt-blue 1986 high-beam telltale indicator pip.
	vec3 hb_em = vec3(0.14, 0.46, 1.0) * (0.04 + 1.85 * highbeam) * is_hb_lamp;

	// ~1.45 Hz relay turn signal flasher: exterior amber corners + green dash arrow telltales.
	float blink = step(0.45, fract(TIME * 1.45));
	float ext_sig = mix(signal_l, signal_r, step(0.0, side_x)) * blink;
	vec3 sig_ext_em = vec3(1.0, 0.42, 0.02) * ext_sig * 9.5 * amber;
	vec3 sig_dash_em = vec3(0.08, 0.98, 0.30) * ((0.03 + 2.85 * signal_l * blink) * is_sig_l + (0.03 + 2.85 * signal_r * blink) * is_sig_r);

	// 1986 7-band VFD car stereo spectrum EQ / cassette readout.
	vec3 eq_em = vec3(0.0);
	if (is_eq > 0.5) {
		float cols = 7.0;
		float rows = 6.0;
		float gx = eq_uv.x * cols;
		float gy = eq_uv.y * rows;
		float col = floor(clamp(gx, 0.0, cols - 0.001));
		float row = floor(clamp(gy, 0.0, rows - 0.001));
		float cx = fract(gx);
		float cy = fract(gy);
		float pip = smoothstep(0.11, 0.20, cx) * (1.0 - smoothstep(0.80, 0.89, cx))
			* smoothstep(0.16, 0.26, cy) * (1.0 - smoothstep(0.74, 0.84, cy));
		float band_u = (col + 0.5) / cols;
		float row_f = (row + 0.5) / rows;
		float spec = clamp(music_band(band_u) * 1.18 + music_beat * 0.14 * (1.0 - band_u * 0.5), 0.10, 1.0);
		// Calm slow standby readout wave when music is quiet (< 0.4 Hz).
		float idle = 0.24 + 0.12 * sin(band_u * 4.5 + TIME * 0.55) * cos(band_u * 2.2 - TIME * 0.30);
		float level = mix(idle, spec, music_active);
		float lit = smoothstep(row_f - 0.16, row_f - 0.02, level);
		vec3 low_col = mix(vec3(0.06, 0.86, 0.92), accent, 0.35);
		vec3 mid_col = vec3(1.0, 0.62, 0.14);
		vec3 hi_col = vec3(1.0, 0.22, 0.08);
		vec3 seg_col = row_f < 0.52 ? low_col : (row_f < 0.84 ? mid_col : hi_col);
		vec3 standby_col = mix(vec3(1.0, 0.58, 0.16), low_col, step(0.32, row_f));
		vec3 led_col = mix(standby_col, seg_col, max(music_active, 0.35));
		float bright = mix(0.75, 1.35, max(tail, 0.40));
		// Subtle warm bezel frame + lit LED pips + faint unlit VFD matrix ghost.
		float frame = step(eq_uv.x, 0.025) + step(0.975, eq_uv.x) + step(eq_uv.y, 0.05) + step(0.95, eq_uv.y);
		eq_em = led_col * pip * (0.045 + 1.05 * lit) * bright + vec3(0.18, 0.12, 0.06) * clamp(frame, 0.0, 1.0) * 0.25 * bright;
	}

	EMISSION = vec3(1.0, 0.006, 0.018) * (ch.r * tail * 1.0 + ch.g * brake * 2.0)
		+ hc * ch.b * (head * 7.0 + highbeam * 11.5)
		+ vec3(1.0, 0.97, 0.92) * ch.a * reverse * 5.0
		+ ext_acc + cab_acc + hb_em + sig_ext_em + sig_dash_em + eq_em;
}
