shader_type spatial;
render_mode cull_disabled;
// Mid-distance trees: one camera-facing card each, baked from the near trees (textures/cards.png).
// Atlas: 6 kinds across, leafy row above bare row. R shade, G leaf id, B wood. INSTANCE_CUSTOM: tree id, phase, kind.
#include "mountain.gdshaderinc"
global uniform float wetness;
uniform sampler2D cards : source_color, filter_linear_mipmap, repeat_disable;
uniform vec2 focus;
uniform float reach = 78.0;
uniform float limit = 620.0;
varying flat float tree;
varying flat float kind;
varying flat float alt;
varying vec2 q;
varying float row;
varying vec4 air;

void vertex() {
	vec3 o = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	tree = INSTANCE_CUSTOM.x;
	kind = floor(INSTANCE_CUSTOM.z + 0.5);
	alt = season_at(o.y);
	vec2 s = vec2(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz));
	float d = distance(o.xz, focus);
	vec3 back = INV_VIEW_MATRIX[2].xyz;
	vec3 side = normalize(cross(vec3(0.0, 1.0, 0.0), back) + vec3(1e-4, 0.0, 0.0));
	// Lean with the view so crowns still cover the ground when seen from above.
	vec3 up = normalize(mix(vec3(0.0, 1.0, 0.0), cross(back, side), 0.55 * clamp(back.y, 0.0, 1.0)));
	float show = step(reach + INSTANCE_CUSTOM.y * 14.0, d) * (1.0 - smoothstep(limit - 60.0, limit, d));
	vec3 p = o + side * VERTEX.x * s.x + up * VERTEX.y * s.y;
	q = vec2(VERTEX.x / 6.5, VERTEX.y / 13.0 - 0.75);
	if (show <= 0.0) p = o - vec3(0.0, 3.0, 0.0);
	VERTEX = (inverse(MODEL_MATRIX) * vec4(p, 1.0)).xyz;
	vec3 n = normalize(side * q.x * 0.9 + vec3(0.0, 0.35 + q.y * 0.6, 0.0) + back * 0.55);
	NORMAL = normalize(transpose(mat3(MODEL_MATRIX)) * n);
	row = UV.y;
	UV = vec2((kind + 0.004 + UV.x * 0.992) / 6.0, UV.y * 0.5);
	air = aerial(p, CAMERA_POSITION_WORLD);
}

void fragment() {
	float keep = kind > 2.5 ? 1.0 : leaf_keep(tree, alt);
	vec4 c = texture(cards, UV);
	vec4 b = texture(cards, UV + vec2(0.0, 0.5));
	float lod = textureQueryLod(cards, UV).x;
	if (row < 0.02 + exp2(max(lod, 0.0)) * 2.5 / 384.0) discard;       // mipmaps mix in the trunks of the row above
	float g = c.g;
	bool leafy = c.a > 0.3 && (c.b > 0.55 || g < keep * 1.15 - 0.05);
	if (!leafy) c = b;
	float a = c.a;
	vec3 col = kind > 2.5 ? mix(vec3(0.016, 0.034, 0.016), vec3(0.042, 0.07, 0.032), c.r) * (0.8 + 0.5 * fract(tree * 9.1)) : leaf_color(clamp(g, 0.0, 1.0), tree, alt);
	col = mix(col, vec3(0.085, 0.074, 0.068), smoothstep(0.4, 0.8, c.b));
	ALPHA = a;
	ALPHA_SCISSOR_THRESHOLD = 0.42;
	ALBEDO = col * (0.25 + 1.0 * c.r) * (1.0 - 0.22 * wetness);
	AO = 0.35 + 0.65 * c.r;
	ROUGHNESS = 0.85;
	SPECULAR = 0.12;
	BACKLIGHT = col * (kind > 2.5 ? 0.1 : 0.35);
	if (!FRONT_FACING) NORMAL = -NORMAL;
	FOG = air;
}
