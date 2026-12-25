shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, shadows_disabled, depth_draw_never, skip_vertex_transform, fog_disabled;
// Drop crowns on the road plane under the car.
global uniform vec4 world_origin;
uniform vec3 plane_point = vec3(0.0);
uniform vec3 plane_normal = vec3(0.0, 1.0, 0.0);
uniform vec3 tint = vec3(0.1);
uniform float amount = 0.0;
uniform float clock = 0.0;
varying float a;
varying float age;

float h1(float p) { p = fract(p * 0.1031); p *= p + 33.33; p *= p + p; return fract(p); }

void vertex() {
	float t = clock * 5.0 + UV2.x * 40.0;
	float k = mod(floor(t), 777.0);
	age = fract(t);
	vec2 rnd = vec2(h1(k * 3.1 + VERTEX.x * 913.0), h1(k * 7.7 + VERTEX.z * 717.0));
	vec2 mid = CAMERA_POSITION_WORLD.xz + CAMERA_DIRECTION_WORLD.xz * 9.0;
	vec2 p = mod(rnd * 32.0 - world_origin.xy - mid, 32.0) - 16.0 + mid;
	vec2 q = p - plane_point.xz;
	float y = plane_point.y - dot(q, plane_normal.xz) / max(plane_normal.y, 0.3);
	vec3 wp = vec3(p.x, y, p.y);
	float dist = length(wp - CAMERA_POSITION_WORLD);
	float s = mix(0.008, 0.024, age);
	VERTEX = (VIEW_MATRIX * vec4(wp, 1.0)).xyz + vec3((UV.x - 0.5) * s * 1.8, UV.y * s, 0.0);
	a = step(UV2.y, amount) * smoothstep(16.0, 8.0, dist) * smoothstep(1.5, 5.0, dist) * (1.0 - age);
	if (a <= 0.0) { VERTEX = vec3(0.0); }
}
void fragment() {
	vec2 c = vec2(UV.x * 2.0 - 1.0, UV.y);
	float crown = smoothstep(0.55, 0.0, abs(length(c) - 0.45));
	ALBEDO = tint * 0.45;
	ALPHA = a * crown;
}
