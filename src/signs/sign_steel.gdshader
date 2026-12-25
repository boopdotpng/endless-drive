shader_type spatial;
// Painted steel behind the song sign: posts, lattice, cabinet. Catches a little of the neon.
#include "neon_common.gdshaderinc"
uniform vec3 tint : source_color = vec3(1.0, 0.1, 0.5);
uniform float appear = 1.0;
uniform float glow = 0.0;       // Neon power reaching the steel.
uniform float face_y = 6.0;     // Height of the lettering, scene metres.
varying vec3 lp;
void vertex() { lp = vec3(VERTEX.x, (MODEL_MATRIX * vec4(VERTEX, 1.0)).y, VERTEX.z); }
void fragment() {
	if (appear < 0.999) {
		float n = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
		if (n > appear) { discard; }
	}
	ALBEDO = COLOR.rgb * COLOR.rgb;
	METALLIC = 0.35;
	ROUGHNESS = 0.42;
	EMISSION = tint * COLOR.rgb * glow * exp(-abs(lp.y - face_y) * 0.40) * 0.22;
}
