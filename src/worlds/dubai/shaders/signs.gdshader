shader_type spatial;
render_mode cull_disabled, shadows_disabled;
// Shop signs for UV.y < 1, overhead road signs from the second atlas for UV.y > 1.
global uniform float night;
uniform sampler2D atlas : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D road_atlas : source_color, filter_linear_mipmap_anisotropic;
void fragment() {
	if (UV.y > 1.0) {
		vec3 t = texture(road_atlas, UV - vec2(0.0, 1.0)).rgb;
		ALBEDO = t * 0.8;
		EMISSION = t * mix(0.02, 0.75, night);
		ROUGHNESS = 0.5;
	} else {
		vec4 t = texture(atlas, UV);
		ALBEDO = mix(vec3(0.012), t.rgb * 0.5, t.a * 0.6);
		EMISSION = t.rgb * t.a * t.a * mix(1.0, 3.2, night);
		ROUGHNESS = 0.4;
	}
}
