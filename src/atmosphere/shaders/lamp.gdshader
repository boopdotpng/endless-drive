shader_type spatial;
render_mode shadows_disabled;
// Street lamp lens: strikes as night falls, dead by day. Does not follow the music.
global uniform float night;
uniform vec3 tube : source_color = vec3(1.0, 0.5, 0.15);
uniform float energy = 9.0;
void fragment() {
	ALBEDO = vec3(0.45);
	ROUGHNESS = 0.4;
	EMISSION = tube * energy * smoothstep(0.35, 0.75, night);
}
