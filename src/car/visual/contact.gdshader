shader_type spatial;
render_mode unshaded, blend_mul, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// Soft occlusion on the road under the car: a broad pool plus four tire patches.
uniform vec2 size = vec2(2.4, 5.0);
uniform vec2 body = vec2(0.8, 2.0);
uniform vec2 axle = vec2(0.8, 1.3);
uniform float strength = 0.8;
void fragment() {
	vec2 p = abs((UV - 0.5) * size);
	vec2 d = max(p - body + 0.35, 0.0);
	float pool = 1.0 - smoothstep(0.0, 0.62, length(d));
	vec2 t = (p - axle) / vec2(0.19, 0.30);
	float tire = exp(-dot(t, t) * 1.3);
	float a = clamp(pool * 0.8 + tire * 0.6, 0.0, 0.96) * strength;
	ALBEDO = vec3(1.0 - a);
}
