shader_type spatial;
render_mode cull_back;
// Signal heads. INSTANCE_CUSTOM = start, green, cycle, flags (1 main road, 2 blinks at night, 4 LED, 8 Japanese green, 16 always blinks).
// UV2.x = part: 0 housing, 1 red, 2 amber, 3 green, 5 backplate (LED heads only). Lens UV = metres from the lens centre.
global uniform float wetness;
global uniform float night;
#include "signal.gdshaderinc"
varying flat vec3 lens;
varying flat float lit;
varying flat float part;
varying vec2 at;

void vertex() {
	int flags = int(INSTANCE_CUSTOM.w + 0.5);
	bool led = (flags & 4) != 0;
	part = floor(UV2.x + 0.5);
	at = UV;
	lit = 0.0;
	lens = vec3(0.0);
	if (part == 5.0 && !led) { VERTEX = vec3(0.0); }
	if (part > 0.5 && part < 3.5) {
		lamp(INSTANCE_CUSTOM, part, lit, lens);
		// Keep a lit lamp a pixel or two wide a long way off.
		float d = length((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
		VERTEX.xy += UV * clamp(d / 150.0 - 1.0, 0.0, 1.9) * lit;
	}
}

void fragment() {
	if (part > 0.5 && part < 3.5) {
		float r = length(at) / 0.15;
		float ribs = 0.86 + 0.14 * sin(at.x * 210.0) * sin(at.y * 210.0);
		ALBEDO = lens * 0.10 + 0.02;
		ROUGHNESS = 0.25;
		EMISSION = lens * lit * mix(4.2, 2.6, night) * ribs * mix(1.3, 0.8, smoothstep(0.0, 1.0, r));
	} else {
		ALBEDO = part == 5.0 ? vec3(0.012) : COLOR.rgb * (part == 4.0 ? 0.35 : 1.0);
		ROUGHNESS = mix(0.55, 0.22, wetness);
		METALLIC = 0.0;
	}
}
