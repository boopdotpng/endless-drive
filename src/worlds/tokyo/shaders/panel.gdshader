shader_type spatial;
render_mode cull_disabled;
// Barriers. COLOR.r: 0.25 sound-absorbing metal, 0.5 railway fence, 0.75 slats with gaps, 1 striped road end. COLOR.g random.
#include "res://src/atmosphere/shaders/common.gdshaderinc"
varying flat vec2 kind;
void vertex() { kind = COLOR.rg; }
void fragment() {
	vec2 f = fwidth(UV);
	float post = line_aa(abs(fract(UV.x / 4.0 + 0.5) - 0.5) * 4.0, 0.07, f.x);
	vec3 c;
	ROUGHNESS = 0.5;
	if (kind.x < 0.4) {
		float rib = pulse_aa(UV.y, 0.5, 0.40, f.y);
		c = mix(vec3(0.30, 0.33, 0.33), vec3(0.24, 0.31, 0.35), kind.y) * mix(0.55, 1.0, rib);
		METALLIC = 0.4;
	} else if (kind.x < 0.6) {
		float slab = line_aa(abs(fract(UV.x / 2.0 + 0.5) - 0.5) * 2.0, 0.03, f.x);
		c = vec3(0.38, 0.38, 0.35) * (1.0 - 0.6 * slab) * mix(0.6, 1.0, smoothstep(0.0, 0.8, UV.y));
		ROUGHNESS = 0.9;
	} else if (kind.x < 0.9) {
		float slat = pulse_aa(UV.y, 0.34, 0.15, f.y);
		if (max(slat, post) < 0.45) { discard; }
		c = vec3(0.33, 0.34, 0.33);
		METALLIC = 0.4;
	} else {
		float s = step(0.5, fract((UV.x + UV.y) * 0.7));
		c = mix(vec3(0.6, 0.03, 0.02), vec3(0.7), s);
		EMISSION = c * 0.25 * night;
	}
	ALBEDO = c * (1.0 - 0.4 * post) * mix(1.0, 0.75, wetness);
	ROUGHNESS *= mix(1.0, 0.6, wetness);
}
