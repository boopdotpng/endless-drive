shader_type spatial;
render_mode unshaded, blend_mix, shadows_disabled, cull_disabled, depth_draw_never;
// Subtle stern V-wake ribbon and soft water-reflected cabin & nav light shimmer under drifting boats.
// UV.x = -1..+1 across beam, UV.y = 0 at bow .. 1 at wake tail.
global uniform float night;
global uniform vec4 sky_horizon_g;

varying flat float v_seed;
varying flat float v_speed_k;

void vertex() {
	v_seed = INSTANCE_CUSTOM.r;
	v_speed_k = INSTANCE_CUSTOM.b;
}

void fragment() {
	float x = UV.x;
	float y = UV.y;
	float ax = abs(x);

	// 1. Soft V-shaped stern wake foam trailing behind the vessel (y > 0.18).
	float w_along = clamp((y - 0.18) / 0.82, 0.0, 1.0);
	float arm_x = 0.10 + w_along * 0.68;
	float arm_w = 0.065 + w_along * 0.11;
	float arm = exp(-pow((ax - arm_x) / arm_w, 2.0));
	float core_wash = exp(-pow(ax / (0.14 + w_along * 0.16), 2.0)) * 0.45 * (1.0 - w_along);
	float ripple = 0.72 + 0.28 * sin(w_along * 34.0 - TIME * 2.4 + v_seed * 19.0 + ax * 8.0);
	float wake_env = smoothstep(0.16, 0.28, y) * pow(max(0.0, 1.0 - w_along), 1.45);
	float wake = (arm * 0.85 + core_wash) * ripple * wake_env * v_speed_k;
	vec3 foam_col = mix(vec3(0.84, 0.90, 0.94), sky_horizon_g.rgb * 1.1 + vec3(0.14, 0.18, 0.28), night);
	float wake_alpha = wake * mix(0.46, 0.24, night);

	// 2. Soft shimmering water reflection of warm cabin windows & port/starboard lights around hull (y < 0.42).
	float glow = smoothstep(0.15, 0.75, night);
	float shimmer = 0.62 + 0.38 * sin(y * 55.0 + TIME * 2.1 + v_seed * 11.0) * cos(x * 18.0 - TIME * 1.5);
	float hull_ref = exp(-pow(ax / 0.34, 2.0)) * exp(-pow((y - 0.15) / 0.18, 2.0)) * glow * shimmer;
	float port_ref = exp(-pow((x + 0.24) / 0.18, 2.0)) * exp(-pow((y - 0.14) / 0.14, 2.0)) * glow * shimmer;
	float stbd_ref = exp(-pow((x - 0.24) / 0.18, 2.0)) * exp(-pow((y - 0.14) / 0.14, 2.0)) * glow * shimmer;

	vec3 warm_ref = mix(vec3(1.0, 0.68, 0.28), vec3(1.0, 0.78, 0.46), v_seed);
	vec3 ref_col = warm_ref * hull_ref * 0.95 + vec3(1.0, 0.15, 0.08) * port_ref * 0.55 + vec3(0.14, 1.0, 0.45) * stbd_ref * 0.55;
	float ref_alpha = clamp((hull_ref * 0.42 + (port_ref + stbd_ref) * 0.22), 0.0, 0.55);

	float total_alpha = clamp(wake_alpha + ref_alpha, 0.0, 0.70);
	if (total_alpha < 0.008) {
		discard;
	}
	vec3 col = (foam_col * wake_alpha + ref_col * (1.2 + 0.6 * glow)) / max(total_alpha, 0.001);
	ALBEDO = col;
	ALPHA = total_alpha;
}
