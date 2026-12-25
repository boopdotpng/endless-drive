shader_type spatial;
render_mode cull_disabled, depth_draw_never, shadows_disabled;
// Lawn sprinkler at dawn. The arc turns slowly; hidden at other hours.
global uniform float house_hour;
void vertex() {
	float o = fract(MODEL_MATRIX[3].x * 0.37 + MODEL_MATRIX[3].z * 0.61);
	float on = step(5.3 + o * 0.8, house_hour) * step(house_hour, 6.7 + o * 0.8);
	float a = sin(TIME * 0.7 + o * 6.28) * 1.1;
	VERTEX.xz = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * VERTEX.xz * on;
	VERTEX.y *= on;
}
void fragment() {
	float d = fract(UV.x * 3.0 - TIME * 1.6 + UV.y * 0.7);
	float a = smoothstep(0.0, 0.1, UV.x) * (1.0 - UV.x) * smoothstep(1.0, 0.2, abs(UV.y)) * (0.45 + 0.55 * d);
	ALBEDO = vec3(0.85, 0.92, 1.0);
	ALPHA = a * 0.34;
	ROUGHNESS = 0.4;
	BACKLIGHT = vec3(0.5);
}
