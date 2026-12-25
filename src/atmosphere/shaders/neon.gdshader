shader_type spatial;
render_mode shadows_disabled;
#include "music.gdshaderinc"
global uniform float night;
uniform vec3 tube : source_color = vec3(1.0, 0.1, 0.6);
uniform float energy = 4.0;
uniform float follow_tint = 0.0; // Set by materials.gd on a minority of colours.
void fragment() {
	vec3 c = mix(tube, music_tint.rgb, follow_tint * music_active);
	ALBEDO = c * 0.25;
	ROUGHNESS = 0.35;
	EMISSION = c * energy * mix(0.40, 1.0, night) * music_breathe();
}
