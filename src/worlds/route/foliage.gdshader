shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;
// Leaf cards. COLOR.rgb tints, COLOR.a is how far the vertex may sway. INSTANCE_CUSTOM: tint, phase.
global uniform float wetness;
uniform sampler2D tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float sway = 0.25;
varying vec3 tint;

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float ph = INSTANCE_CUSTOM.y * 6.28;
	float t = TIME * 1.3 + ph;
	VERTEX.xz += vec2(sin(t), cos(t * 0.83)) * sway * COLOR.a + sin(TIME * 4.1 + VERTEX.y * 1.7 + ph) * sway * 0.12 * COLOR.a;
	tint = COLOR.rgb * mix(vec3(0.72, 0.8, 0.75), vec3(1.25, 1.12, 0.9), INSTANCE_CUSTOM.x);
}

void fragment() {
	vec4 c = texture(tex, UV);
	float lod = textureQueryLod(tex, UV).x;
	ALPHA = clamp(c.a * (1.0 + max(lod, 0.0) * 0.28), 0.0, 1.0);
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	ALBEDO = c.rgb * tint * (1.0 - 0.25 * wetness);
	ROUGHNESS = mix(0.85, 0.5, wetness);
	SPECULAR = 0.25;
	BACKLIGHT = c.rgb * tint * 0.45;
	if (!FRONT_FACING) NORMAL = -NORMAL;   // normals already point out of the crown
}
