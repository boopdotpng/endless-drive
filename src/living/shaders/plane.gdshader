shader_type spatial;
render_mode unshaded, blend_mix, shadows_disabled, cull_disabled, depth_draw_never, fog_disabled;
// Distant aircraft: single-draw-call silhouette, dusk/golden-hour contrail, and camera-facing nav/landing/strobe lights.
// Encodings:
//   COLOR.r: 0.0 = silhouette, 0.25 = contrail, 0.50 = warm landing light, 0.75 = wingtip nav (g=0 red, g=1 green), 1.0 = calm strobe
//   INSTANCE_CUSTOM: r = phase (0..1), g = strobe_hz (0.42..0.58 Hz, strictly < 1 Hz), b = contrail_strength, a = scale
global uniform float night;
global uniform vec4 sky_horizon_g;
global uniform vec4 sun_dir_g;

varying float v_part;
varying float v_sub;
varying float v_dist;
varying float v_phase;
varying float v_hz;
varying float v_trail_k;
varying float v_approach;
varying vec2 v_uv;

void vertex() {
	v_part = COLOR.r;
	v_sub = COLOR.g;
	v_phase = INSTANCE_CUSTOM.r;
	v_hz = INSTANCE_CUSTOM.g;
	v_trail_k = INSTANCE_CUSTOM.b;
	v_uv = UV;

	vec3 world_origin = MODEL_MATRIX[3].xyz;
	vec3 cam_pos = INV_VIEW_MATRIX[3].xyz;
	vec3 to_cam = normalize(cam_pos - world_origin);
	vec3 fwd_world = normalize((MODEL_MATRIX * vec4(0.0, 0.0, -1.0, 0.0)).xyz);
	v_approach = smoothstep(-0.25, 0.72, dot(fwd_world, to_cam));

	if (v_part >= 0.40) {
		// Camera-facing light point: VERTEX holds local anchor, UV holds quad corner (0..1).
		vec3 world_pt = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		vec4 view_pt = VIEW_MATRIX * vec4(world_pt, 1.0);
		float d = length(view_pt.xyz);
		v_dist = d;
		float base_r = v_part < 0.62 ? 2.8 : (v_part < 0.88 ? 2.0 : 2.5);
		float ang_r = v_part < 0.62 ? 0.0029 : (v_part < 0.88 ? 0.0020 : 0.0025);
		float rad = max(base_r, d * ang_r);
		vec2 corner = UV * 2.0 - 1.0;
		view_pt.xy += corner * rad;
		POSITION = PROJECTION_MATRIX * view_pt;
	} else {
		vec4 view_pt = VIEW_MATRIX * (MODEL_MATRIX * vec4(VERTEX, 1.0));
		v_dist = length(view_pt.xyz);
		POSITION = PROJECTION_MATRIX * view_pt;
	}
}

void fragment() {
	float dist_fade = exp(-v_dist / 10500.0) * smoothstep(220.0, 650.0, v_dist);
	if (dist_fade < 0.005) {
		discard;
	}

	if (v_part < 0.12) {
		// Distant aircraft silhouette: calm atmospheric tone, vanishes into deep night.
		float day_vis = (1.0 - smoothstep(0.45, 0.92, night)) * (1.0 - 0.5 * sky_horizon_g.w);
		float a = 0.72 * day_vis * dist_fade;
		if (a < 0.01) {
			discard;
		}
		vec3 haze = sky_horizon_g.rgb * 0.65 + vec3(0.08, 0.10, 0.16);
		ALBEDO = mix(vec3(0.14, 0.16, 0.22), haze, clamp(v_dist / 4500.0, 0.2, 0.85));
		ALPHA = a;
	} else if (v_part < 0.38) {
		// Subtle sunlit contrail at golden hour / dusk / crisp day; fades out in deep night.
		float cross_d = abs(v_uv.x - 0.5) * 2.0;
		float profile = exp(-cross_d * cross_d * 5.2);
		float along = smoothstep(0.0, 0.08, v_uv.y) * pow(max(0.0, 1.0 - v_uv.y), 1.65);
		float sunset_boost = smoothstep(-0.14, 0.20, sun_dir_g.y) * (1.0 - smoothstep(0.28, 0.65, sun_dir_g.y));
		float twilight_boost = smoothstep(0.08, 0.45, night) * (1.0 - smoothstep(0.76, 0.96, night));
		float dusk_k = clamp(sunset_boost + twilight_boost * 0.9, 0.0, 1.0);
		float day_vis = (1.0 - smoothstep(0.68, 0.96, night)) * (1.0 - 0.75 * sky_horizon_g.w);
		float a = profile * along * day_vis * v_trail_k * mix(0.18, 0.36, dusk_k) * dist_fade;
		if (a < 0.006) {
			discard;
		}
		vec3 day_col = vec3(0.92, 0.93, 0.97);
		vec3 dusk_col = vec3(1.25, 0.78, 0.68) + sky_horizon_g.rgb * 0.35;
		ALBEDO = mix(day_col, dusk_col, dusk_k);
		ALPHA = clamp(a, 0.0, 0.46);
	} else {
		// Camera-facing light glow (landing light, port/starboard nav, calm <1 Hz strobe).
		vec2 p = v_uv * 2.0 - 1.0;
		float r2 = dot(p, p);
		if (r2 > 1.0) {
			discard;
		}
		float core = exp(-r2 * 5.8) - 0.003;
		if (core <= 0.0) {
			discard;
		}
		float night_k = mix(0.24, 1.0, smoothstep(0.10, 0.78, night));
		vec3 col = vec3(1.0);
		float energy = 1.0;

		if (v_part < 0.62) {
			// Warm tungsten-white landing light: brighter when approaching.
			col = vec3(1.0, 0.90, 0.70);
			energy = mix(1.3, 4.6, night_k) * (0.45 + 0.75 * v_approach);
		} else if (v_part < 0.88) {
			// Port (red) and starboard (green) wingtip navigation lights.
			col = v_sub < 0.5 ? vec3(1.0, 0.14, 0.09) : vec3(0.16, 1.0, 0.48);
			energy = mix(0.35, 3.4, night_k);
		} else {
			// Slow calm anti-collision strobe/beacon: strictly < 1 Hz (0.42..0.58 Hz).
			float wave = sin((TIME * v_hz + v_phase) * 6.2831853);
			float pulse = pow(max(0.0, wave), 8.0);
			col = mix(vec3(1.0, 0.16, 0.08), vec3(1.0, 0.93, 0.82), 0.32);
			energy = pulse * mix(0.6, 5.2, night_k);
		}

		float alpha = clamp(core * min(1.0, energy * 0.85) * dist_fade, 0.0, 1.0);
		if (alpha < 0.008) {
			discard;
		}
		ALBEDO = col * energy;
		ALPHA = alpha;
	}
}
