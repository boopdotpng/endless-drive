shader_type spatial;
// Lamp runs, lamp fields and neon tube, all on flat strips: one quad carries any number of lamps.
// UV lamps (along, across). UV2 (phase in lamps, code) with code = preset + 16 * tube + 32 * round(half width in cm).
// TANGENT.xyz points from the strip's axis to this vertex, so a strip never gets thinner than about a pixel; it dims instead.
// COLOR rgb lamp colour, a = energy / 12.
#include "patterns.gdshaderinc"
varying flat vec4 v_col;
varying flat float code;
varying float thin;

void vertex() {
	v_col = COLOR;
	code = UV2.y;
	float hw = floor(max(UV2.y, 0.0) / 32.0) * 0.01;
	vec4 v = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	float px = max(-v.z, 0.1) * 2.0 / max(abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y, 1.0);
	// Stepped in 1/128 m: the depth prepass and the colour pass must land on the very same vertex, or whole strips drop out.
	float want = max(hw, ceil(px * 96.0) / 128.0);
	thin = hw > 0.0 ? pow(clamp(hw / max(want, 1e-5), 0.0, 1.0), 0.6) : 1.0; // The haze round a far tube carries part of what its width loses.
	if (hw > 0.0 && want > hw) { VERTEX += TANGENT * (want - hw); }
}

void fragment() {
	float c = mod(max(code, 0.0), 32.0);
	bool tube = c > 15.5;
	int preset = clamp(int(mod(c, 16.0) + 0.5), 0, 15);
	vec3 col_a = pow(max(v_col.rgb, vec3(0.0)), vec3(2.2));
	vec3 col_b = max(pat[preset * 2 + 1].rgb, vec3(0.0));
	float energy = clamp(v_col.a, 0.0, 1.0) * 12.0;
	vec2 fw = max(fwidth(UV), vec2(1e-4)) * 1.2;
	float dp = fwidth(UV2.x) * 1.2;
	float px = max(fw.x, fw.y);
	vec2 id = floor(UV);
	vec2 q = fract(UV) - 0.5;
	float detail = 1.0 - smoothstep(0.35, 0.8, px);
	vec2 lv = lamp_level(preset, UV2.x, dp, id, detail);
	vec3 hue = mix(col_a, col_b, lv.y);
	// Rich warm glow already wakes up during golden hour/dusk so vintage marquees shine at 18:30 as well as midnight.
	float day = mix(0.52, 1.0, night);
	float beat = mix(1.0, music_breathe(), 0.45);
	float lit = lv.x * day * beat * pierce(VERTEX);
	vec3 face = vec3(0.018, 0.015, 0.018) + hue * 0.016;
	vec3 em = vec3(0.0);
	if (tube) {
		// Glass tube: white-hot core, saturated edge.
		float across = abs(fract(UV.y) - 0.5) * 2.0;
		float d = 1.0 - smoothstep(0.35, 1.6, fw.y);
		float core = max(mix(0.55, 1.0 - smoothstep(0.0, 0.75, across), d), 0.0);
		vec3 gas = mix(hue * 1.25, mix(hue, vec3(1.0, 0.96, 0.90), 0.52) * 1.65, core * core);
		ALBEDO = mix(vec3(0.32), hue, 0.45) * 0.5;
		em = gas * energy * lit * thin * 0.62;
		ROUGHNESS = 0.15;
	} else {
		float r = length(q);
		float disc = 1.0 - smoothstep(0.30 - px * 0.5, 0.30 + px * 0.5, r);
		float hot = 1.0 - smoothstep(0.02, 0.24, r);
		float halo = exp(-r * r * 10.0);
		vec3 glass = mix(vec3(0.38, 0.33, 0.26), hue, 0.38);
		vec3 near_e = hue * disc * (0.78 + 2.0 * hot) * energy + mix(hue, vec3(1.0, 0.96, 0.88), 0.35) * disc * hot * energy * 0.58 + hue * halo * energy * 0.085;
		vec3 far_e = hue * energy * 0.48;
		ALBEDO = mix(face + hue * 0.018, glass, disc * detail);
		em = mix(far_e, near_e, detail) * lit * thin;
		ROUGHNESS = mix(0.48, 0.12, disc * detail);
		if (detail > 0.2) {
			vec3 n0 = length(NORMAL) > 1e-5 ? normalize(NORMAL) : vec3(0.0, 0.0, 1.0);
			vec3 ref_up = abs(n0.y) > 0.9 ? vec3(1.0, 0.0, 0.0) : vec3(0.0, 1.0, 0.0);
			vec3 t = normalize(cross(ref_up, n0));
			vec3 b = cross(n0, t);
			NORMAL = normalize(n0 + (t * -q.x + b * -q.y) * disc * detail * 0.95);
		}
	}
	EMISSION = any(isnan(em)) || any(isinf(em)) ? vec3(0.0) : clamp(em, vec3(0.0), vec3(24.0));
}
