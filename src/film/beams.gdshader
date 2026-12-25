shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, depth_test_disabled, cull_front, shadows_disabled, fog_disabled;
// Two headlight beams hanging in the haze. A short march through a box in front of the car; every term is smooth,
// so it needs no jitter and leaves nothing for the upscaler to smear.
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
uniform float strength = 0.0;
uniform vec3 tint = vec3(1.0, 0.80, 0.52);
uniform vec3 half_size = vec3(6.0, 2.0, 15.0);
uniform vec3 lamp = vec3(0.62, -1.35, 15.0); // right lamp in box space; the left one mirrors it
varying vec3 local;

void vertex() { local = VERTEX; }

void fragment() {
	vec4 vp = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, textureLod(depth_tex, SCREEN_UV, 0.0).r, 1.0);
	mat4 to_local = inverse(MODEL_MATRIX) * INV_VIEW_MATRIX;
	vec3 eye = (to_local * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec3 ray = local - eye;
	float reach = length(ray);
	ray /= reach;
	reach = min(reach, length(vp.xyz / vp.w));
	vec3 inv = 1.0 / (ray + vec3(1e-5));
	vec3 t0 = min((-half_size - eye) * inv, (half_size - eye) * inv);
	float start = max(max(t0.x, max(t0.y, t0.z)), 0.0);
	float len = reach - start;
	float sum = 0.0;
	if (len > 0.0) {
		for (float i = 0.5; i < 12.0; i++) {
			vec3 p = eye + ray * (start + len * i / 12.0);
			float d = lamp.z - p.z;
			float w = 0.10 + max(d, 0.0) * 0.17;
			float y = (p.y - lamp.y + d * 0.025) / (w * 0.55);
			vec2 x = (vec2(p.x) - vec2(lamp.x, -lamp.x) * (1.0 + d * 0.02)) / w;
			vec2 cone = exp(-(x * x + y * y) * 1.6);
			sum += (cone.x + cone.y) * smoothstep(0.0, 0.5, d) * exp(-d * 0.13) / (1.0 + d * 0.35);
		}
		sum *= len / 12.0;
	}
	ALBEDO = tint * min(sum, 3.0) * strength;
}
