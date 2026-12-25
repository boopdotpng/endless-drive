shader_type spatial;
render_mode unshaded, cull_disabled, depth_test_disabled, depth_draw_never, fog_disabled, shadows_disabled;
// Low morning fog: exponential in height, integrated along the view ray over the depth buffer.
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform float density = 0.006;
uniform float scale_height = 17.0;
uniform vec3 tint = vec3(0.8);
uniform vec3 sun_dir = vec3(0.0, 1.0, 0.0);
uniform vec3 sun_tint = vec3(0.0);
void vertex() { POSITION = vec4(VERTEX.xy * 2.0, 1.0, 1.0); }
void fragment() {
	float z = texture(depth_tex, SCREEN_UV).r;
	vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, max(z, 1e-6), 1.0);
	vec3 ray = v.xyz / v.w;
	float dist = min(length(ray), 20000.0);
	vec3 dir = (INV_VIEW_MATRIX * vec4(normalize(ray), 0.0)).xyz;
	float y0 = max(CAMERA_POSITION_WORLD.y - 3.0, 0.0);
	float k = dir.y * dist / scale_height;
	float along = abs(k) < 1e-3 ? 1.0 : (1.0 - exp(-clamp(k, -60.0, 60.0))) / k;
	float tau = density * exp(-y0 / scale_height) * dist * along;
	float s = pow(max(dot(dir, sun_dir), 0.0), 9.0);
	ALBEDO = tint + sun_tint * s;
	ALPHA = 1.0 - exp(-max(tau, 0.0));
}
