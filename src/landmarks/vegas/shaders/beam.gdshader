shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;
// A searchlight column that turns to face the camera. UV (-1..1 across, 0..1 up), UV2 (half width m, energy).
global uniform float night;
global uniform float wetness;
varying float w;
void vertex() {
	vec3 cam = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
	vec3 to_cam = cam - VERTEX;
	to_cam.y = 0.0;
	float tc_len = length(to_cam);
	vec3 side = tc_len > 1e-4 ? normalize(cross(vec3(0.0, 1.0, 0.0), to_cam / tc_len)) : vec3(1.0, 0.0, 0.0);
	float px = length((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz) * 2.0 / max(abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y, 1.0);
	float base_hw = max(UV2.x, 0.05);
	float hw = max(base_hw, px * 1.5);
	w = base_hw / hw;
	VERTEX += side * UV.x * hw;
}
void fragment() {
	float x = clamp(abs(UV.x), 0.0, 1.0);
	// Tight luminous champagne-white beam core + silky twilight outer atmospheric scatter.
	float core = max(exp(-x * x * 16.0) - 0.0001, 0.0);
	float halo = max(exp(-x * x * 3.2) - 0.041, 0.0) * 0.34;
	float dust = 0.86 + 0.14 * sin(UV.y * 70.0 - TIME * 0.45) * sin(UV.y * 29.0 + TIME * 0.25);
	float up = exp(-UV.y * 2.8) * (1.0 - smoothstep(0.68, 1.0, UV.y));
	vec3 core_col = mix(COLOR.rgb, vec3(1.0, 0.97, 0.90), 0.45);
	vec3 halo_col = COLOR.rgb * vec3(0.84, 0.90, 1.08);
	vec3 col = (core_col * core + halo_col * halo) * up * dust * UV2.y * w * night * (0.78 + 0.5 * wetness);
	ALBEDO = clamp(col, vec3(0.0), vec3(12.0));
}
