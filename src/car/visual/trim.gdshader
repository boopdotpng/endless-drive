shader_type spatial;
render_mode cull_disabled;
#include "body.gdshaderinc"
// UV.y marks cabin surfaces, which catch a dim warm glow after dark.
uniform vec3 cabin_light : source_color = vec3(1.0, 0.62, 0.32);
uniform float cabin = 0.0;
void vertex() {
	VERTEX = pop_pos(VERTEX, UV.x);
	NORMAL = pop_dir(NORMAL, UV.x);
}
void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = UV2.x;
	METALLIC = UV2.y;
	EMISSION = (COLOR.rgb + 0.01) * cabin_light * cabin * UV.y;
}
