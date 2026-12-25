shader_type spatial;
render_mode cull_disabled;
// Near trees and shrubs. Wood and leaves share one surface and one atlas (textures/foliage.png).
// COLOR: r shade, g leaf id offset, b 0 bark / 0.5 twig / 1 leaf, a sway. UV2.x: 1 evergreen, 2 flowering evergreen, 3 fern.
// INSTANCE_CUSTOM: tree id, phase, 0, 0.
#include "mountain.gdshaderinc"
global uniform float wetness;
uniform sampler2D atlas : filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec2 focus;
uniform float reach = 78.0;              // cards take over beyond this, tree by tree
varying float tree;
varying float keep;
varying float alt;
varying vec3 crown_n;
varying vec4 air;

void vertex() {
	vec3 o = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	tree = INSTANCE_CUSTOM.x;
	alt = season_at(o.y);
	keep = UV2.x > 0.5 && UV2.x < 2.5 ? 1.0 : leaf_keep(tree, alt);
	float ph = INSTANCE_CUSTOM.y * 6.28;
	float t = TIME * 1.1 + ph + o.x * 0.05;
	VERTEX.xz += (vec2(sin(t), cos(t * 0.83)) * 0.16 + sin(TIME * 3.7 + VERTEX.y * 1.3 + ph + VERTEX.x) * 0.035) * COLOR.a;
	if (distance(o.xz, focus) > reach + INSTANCE_CUSTOM.y * 14.0 || (COLOR.b > 0.75 && COLOR.g > keep)) VERTEX = vec3(0.0, -1.0, 0.0);
	air = aerial((MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz, CAMERA_POSITION_WORLD);
}

void fragment() {
	vec3 col;
	float a = 1.0;
	if (COLOR.b < 0.25) {
		vec4 n = texture(mist_noise, UV * vec2(1.0, 0.16));
		vec4 q = texture(mist_noise, UV * vec2(3.0, 0.9));
		col = mix(vec3(0.075, 0.06, 0.05), vec3(0.19, 0.17, 0.145), smoothstep(0.35, 0.75, n.b * 0.6 + q.a * 0.4));
		col = mix(col, vec3(0.055, 0.075, 0.03), smoothstep(0.55, 0.8, q.r) * smoothstep(5.0, 0.0, UV.y) * 0.7);
	} else {
		vec4 c = texture(atlas, UV);
		a = c.a * (1.0 - 0.3 * step(0.5, c.b) * (UV2.x < 0.5 ? 1.0 : 0.0));
		float id = clamp(c.g * 0.7 + COLOR.g * 0.3, 0.0, 1.0);
		if (UV2.x < 0.5) {
			col = leaf_color(id, tree, alt);
			if (c.g > keep + 0.12) a *= smoothstep(0.35, 0.0, 1.0 - keep) + step(COLOR.b, 0.75);
		} else if (UV2.x < 1.5) {
			col = mix(vec3(0.016, 0.034, 0.016), vec3(0.045, 0.075, 0.034), c.r) * (0.8 + 0.5 * fract(tree * 9.1));
		} else if (UV2.x < 2.5) {
			col = mix(vec3(0.014, 0.034, 0.012), vec3(0.055, 0.095, 0.03), id);
			float bloom = step(0.9, c.g) * (1.0 - smoothstep(0.2, 0.5, alt));
			col = mix(col, vec3(0.55, 0.20, 0.42) * (0.7 + 0.5 * tree), bloom);
		} else {
			col = mix(mix(vec3(0.03, 0.075, 0.014), vec3(0.09, 0.15, 0.03), id), vec3(0.28, 0.14, 0.04) * (0.6 + 0.6 * id), smoothstep(0.4, 1.0, alt));
		}
		col = mix(col, vec3(0.085, 0.074, 0.068), c.b);
		col *= 0.45 + 0.8 * c.r;
		// Leaf cards seen edge-on would read as shards.
		vec3 ng = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
		a *= smoothstep(0.12, 0.34, abs(dot(ng, normalize(VERTEX))) + (UV2.x > 0.5 && UV2.x < 1.5 ? 0.14 : 0.0));
		BACKLIGHT = col * 0.42 * (1.0 - c.b);
	}
	ALPHA = a;
	ALPHA_SCISSOR_THRESHOLD = 0.45;
	ALBEDO = col * COLOR.r * (1.0 - 0.22 * wetness);
	AO = COLOR.r;
	ROUGHNESS = mix(0.86, 0.55, wetness);
	SPECULAR = 0.18;
	if (!FRONT_FACING) NORMAL = COLOR.b < 0.25 ? -NORMAL : mix(-NORMAL, NORMAL, 0.8);
	FOG = air;
}
