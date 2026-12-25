shader_type spatial;
render_mode cull_disabled;
// Leaf cards for trees and shrubs. COLOR rgb tint (instance tint included), a = sway.
global uniform float wetness;
uniform sampler2D tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform bool frond = false; // Draw a palm frond instead: UV.x along the rib, UV.y -1..1 across.
varying vec3 tint;
void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz;
	float t = TIME * 1.2 + o.x * 0.7 + o.z;
	VERTEX.xz += vec2(sin(t), cos(t * 0.83)) * 0.16 * COLOR.a + sin(TIME * 3.7 + VERTEX.y * 1.7 + o.x) * 0.03 * COLOR.a;
	float r = fract(sin(dot(floor(o.xz * 3.0), vec2(12.9, 78.2))) * 437.5);
	tint = COLOR.rgb * mix(vec3(0.78, 0.86, 0.75), vec3(1.2, 1.08, 0.9), r);
}
void fragment() {
	vec3 c;
	if (frond) {
		float along = UV.x;
		float env = 0.95 * sqrt(clamp(1.0 - along, 0.0, 1.0)) * smoothstep(0.0, 0.16, along);
		float ax = abs(UV.y);
		float s = fract((along - ax * 0.16) * 26.0);
		float f = max(fwidth((along - ax * 0.16) * 26.0), 0.001);
		float leaf = mix(smoothstep(0.0, 0.1, s) * smoothstep(0.80, 0.62, s), 0.62, clamp(f * 1.6 - 0.3, 0.0, 1.0));
		ALPHA = max(step(ax, env) * step(0.42, leaf + (0.2 - ax * 0.2)), step(ax, 0.045));
		c = tint * (0.7 + 0.4 * s) * (1.0 - 0.3 * ax);
	} else {
		vec4 k = texture(tex, UV);
		float lod = textureQueryLod(tex, UV).x;
		ALPHA = clamp(k.a * (1.0 + max(lod, 0.0) * 0.28), 0.0, 1.0);
		// Flowering shrubs: most of the card takes the bloom colour, some leaves show through.
		float bloom = max(smoothstep(1.3, 2.0, tint.r / max(tint.g, 0.01)), smoothstep(1.4, 1.9, tint.b / max(tint.g, 0.01)));
		c = mix(k.rgb * tint, mix(k.rgb * 0.7, tint * dot(k.rgb, vec3(1.6)), smoothstep(0.35, 0.6, fract(UV.x * 5.0 + UV.y * 3.0 + k.g * 4.0))), bloom);
	}
	if (!frond) { c *= vec3(0.98, 1.12, 1.02); }
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	ALBEDO = c * (1.0 - 0.25 * wetness);
	ROUGHNESS = mix(0.8, 0.45, wetness);
	SPECULAR = 0.25;
	BACKLIGHT = c * (frond ? 0.15 : 0.35);
	if (!FRONT_FACING) { NORMAL = -NORMAL; } // Undo the engine's flip: normals follow the crown, not the card.
}
