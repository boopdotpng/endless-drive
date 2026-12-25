shader_type spatial;
// Vending machines and lanterns: UV2.x = 1 marks printed faces, which take their picture from the sign sheet by INSTANCE_CUSTOM.x.
global uniform float night;
uniform sampler2D atlas : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec4 cells[4];
uniform float sway = 0.0;
uniform float energy = 4.2;
varying flat vec4 cell;
varying float printed;
void vertex() {
	cell = cells[int(INSTANCE_CUSTOM.x + 0.5) & 3];
	printed = UV2.x;
	VERTEX.x += sway * sin(TIME * 1.3 + INSTANCE_CUSTOM.y * 40.0) * max(0.35 - VERTEX.y, 0.0);
}
void fragment() {
	if (printed > 0.5) {
		vec4 t = texture(atlas, mix(cell.xy, cell.zw, UV));
		ALBEDO = t.rgb * 0.6;
		EMISSION = t.rgb * t.a * t.a * energy * mix(0.12, 1.0, night);
	} else {
		ALBEDO = COLOR.rgb;
	}
	ROUGHNESS = 0.45;
}
