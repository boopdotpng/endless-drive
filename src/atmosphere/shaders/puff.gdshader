shader_type spatial;
render_mode blend_mix, cull_disabled, shadows_disabled, depth_draw_never, skip_vertex_transform, specular_disabled, diffuse_lambert_wrap, vertex_lighting;
// Stateless smoke and spray. Instance basis: x = velocity, y = (size, growth, life), z = (drag, lift, opacity).
// Custom: birth time, seed, whiteness.
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
uniform float now = 0.0;
varying float a;
varying float white;
varying vec2 nuv;

void vertex() {
	vec3 vel = MODEL_MATRIX[0].xyz;
	vec3 sz = MODEL_MATRIX[1].xyz;
	vec3 mo = MODEL_MATRIX[2].xyz;
	float age = now - INSTANCE_CUSTOM.x;
	float k = age / max(sz.z, 0.01);
	vec3 p = MODEL_MATRIX[3].xyz + vel * (1.0 - exp(-mo.x * age)) / max(mo.x, 0.01);
	p.y += mo.y * age * (mo.y < 0.0 ? age : 1.0);
	float s = sz.x + sz.y * sqrt(max(age, 0.0));
	float r = INSTANCE_CUSTOM.y * 6.283 + age * (INSTANCE_CUSTOM.y - 0.5) * 1.5;
	vec2 c = VERTEX.xy * s;
	vec3 vp = (VIEW_MATRIX * vec4(p, 1.0)).xyz;
	a = mo.z * smoothstep(0.0, 0.08, k) * (1.0 - k) * (1.0 - k) * smoothstep(1.2, 4.0, -vp.z);
	if (k >= 1.0 || k < 0.0) { a = 0.0; }
	VERTEX = a > 0.0 ? vp + vec3(c.x * cos(r) - c.y * sin(r), c.x * sin(r) + c.y * cos(r), 0.0) : vec3(0.0);
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz + vec3(0.0, 0.0, 0.8));
	nuv = UV * 0.16 + vec2(INSTANCE_CUSTOM.y * 7.3, INSTANCE_CUSTOM.y * 3.1 + age * 0.02);
	white = INSTANCE_CUSTOM.z;
}
void fragment() {
	float d = texture(depth_tex, SCREEN_UV).r;
	vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, d, 1.0);
	float soft = clamp((VERTEX.z - v.z / v.w) / 0.35, 0.0, 1.0);
	float r = length(UV * 2.0 - 1.0);
	float n = texture(noise_tex, nuv).r;
	ALBEDO = vec3(mix(0.55, 0.85, white));
	ROUGHNESS = 1.0;
	ALPHA = a * soft * smoothstep(1.0, 0.15, r + (n - 0.5) * 0.7);
}
