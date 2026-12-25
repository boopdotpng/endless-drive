shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled, unshaded;
// Table Mountain "Tablecloth" Cloud Veil: painterly translucent drifting orographic mist spilling softly
// over the flat summit plateau of Table Mountain toward Camps Bay & the City Bowl.
#include "res://src/atmosphere/shaders/common.gdshaderinc"

varying vec2 v_uv;
varying float v_spill;
varying float v_dist;

void vertex() {
	v_uv = UV;
	v_spill = COLOR.r; // 1.0 on summit plateau, fades down the sheer cascading lip
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// Gentle organic breathing undulation along the cloud top (calm < 0.2 Hz motion)
	float wave = sin(UV.x * 9.0 + TIME * 0.22) * cos(UV.y * 7.0 - TIME * 0.18) * 14.0;
	VERTEX.y += wave * (0.4 + 0.6 * v_spill);
	v_dist = length(wp - CAMERA_POSITION_WORLD);
}

void fragment() {
	// Drift gently SE -> NW across the flat summit lip like the real Cape Doctor southeaster!
	vec2 drift1 = v_uv * vec2(2.6, 1.9) + vec2(TIME * 0.014, TIME * 0.009);
	vec2 drift2 = v_uv * vec2(5.2, 3.8) + vec2(TIME * 0.024, -TIME * 0.011);
	float n1 = texture(noise_tex, drift1).r;
	float n2 = texture(noise_tex, drift2).g;
	float n3 = texture(noise_tex, v_uv * 1.4 - vec2(TIME * 0.006, 0.0)).b;
	float wisp = n1 * 0.55 + n2 * 0.30 + n3 * 0.15;

	// Soft oval edge feathering so zero polygon boundary is ever visible
	vec2 d = (v_uv - 0.5) * 2.0;
	float edge = 1.0 - smoothstep(0.32, 0.96, length(d) + (n1 - 0.5) * 0.35);
	float density = smoothstep(0.28, 0.78, wisp) * edge * v_spill;

	// Painterly palette following time of day: warm peach-gold sunlit top & rose-violet underside at golden hour,
	// cool silver-blue mist at night!
	float sun_up = clamp(sun_dir_g.y * 2.4 + 0.25, 0.0, 1.0);
	float golden = smoothstep(0.0, 0.55, 1.0 - abs(sun_dir_g.y - 0.12) * 3.5) * (1.0 - night * 0.7);
	vec3 day_col = mix(vec3(0.90, 0.92, 0.96), vec3(1.0, 0.98, 0.94), wisp);
	vec3 gold_col = mix(vec3(0.88, 0.58, 0.52), vec3(1.0, 0.84, 0.62), wisp);
	vec3 night_col = mix(vec3(0.14, 0.18, 0.28), vec3(0.30, 0.36, 0.50), wisp);
	vec3 col = mix(day_col, gold_col, golden * 0.82);
	col = mix(col, night_col, smoothstep(0.15, 0.85, night));

	// Gentle atmospheric distance blend
	float far_fade = exp(-max(v_dist - 1500.0, 0.0) * 0.000030);
	ALBEDO = col;
	ALPHA = clamp(density * 0.74 * far_fade, 0.0, 0.78);
}
