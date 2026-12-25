shader_type spatial;
// Pale metal and glass crowns washed by floodlights at their foot. COLOR = light, UV.y = 0 at the lamps, 1 at the top.
#include "res://src/atmosphere/shaders/music.gdshaderinc"
global uniform float night;
uniform float follow = 0.45; // How far the light leans to the colour of the song.
void fragment() {
	vec3 lamp = mix(pow(COLOR.rgb, vec3(2.2)), music_tint.rgb, follow * music_active);
	float fall = mix(1.0, 0.35, smoothstep(0.0, 1.0, UV.y));
	ALBEDO = vec3(0.52, 0.54, 0.57);
	METALLIC = 0.35;
	ROUGHNESS = 0.38;
	EMISSION = lamp * fall * 1.5 * night * music_breathe();
}
