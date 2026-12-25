shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, shadows_disabled, depth_draw_never, skip_vertex_transform, fog_disabled;
// World-anchored rain wrapped around the camera, so speed gives real streaks and nothing respawns.
// VERTEX = random cell position 0..1, UV = corner, UV2.x = random.
global uniform vec4 world_origin;
uniform vec3 cam_vel = vec3(0.0);
uniform vec3 fall = vec3(0.8, -9.5, 0.4);
uniform vec3 travelled = vec3(0.0);   // Integral of fall, wrapped to the box.
uniform vec3 tint = vec3(0.1);
uniform float amount = 0.0;
const vec3 BOX = vec3(32.0, 16.0, 32.0);
varying float a;

void vertex() {
	vec3 cam = CAMERA_POSITION_WORLD;
	vec3 mid = cam + CAMERA_DIRECTION_WORLD * 9.0;
	vec3 org = vec3(world_origin.x, 0.0, world_origin.y);
	vec3 p = mod(VERTEX * BOX + travelled - org - mid, BOX) - BOX * 0.5 + mid;
	vec3 v = (fall * (0.85 + 0.3 * UV2.x) - cam_vel) / 45.0;
	v *= min(1.0, 0.65 / length(v));
	float dist = length(p - cam);
	float w = max(0.0045, dist * 0.0008);
	vec3 side = normalize(cross(v, p - cam)) * w;
	p += v * (UV.y - 0.5) + side * (UV.x - 0.5) * 2.0;
	a = 0.65 * step(UV2.y, amount) * 0.0045 / w * smoothstep(0.8, 4.5, dist) * smoothstep(16.0, 9.0, dist);
	VERTEX = (VIEW_MATRIX * vec4(p, 1.0)).xyz;
	if (a <= 0.0) { VERTEX = vec3(0.0); }
}
void fragment() {
	ALBEDO = tint;
	ALPHA = a * (1.0 - abs(UV.x * 2.0 - 1.0)) * smoothstep(0.0, 0.3, UV.y) * smoothstep(1.0, 0.7, UV.y);
}
