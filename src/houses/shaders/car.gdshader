shader_type spatial;
// Parked cars. COLOR = paint (instance tint). UV2.x part: 0 paint, 1 glass, 2 rubber and black trim, 3 chrome, 4 head lamp, 5 tail lamp, 6 wheel, 7 vinyl or wood side.
global uniform float wetness;
global uniform float night;
varying flat float part;
void vertex() { part = UV2.x; }
void fragment() {
	vec3 c = pow(COLOR.rgb, vec3(2.2));
	float r = 0.28; float m = 0.0; float s = 0.6; vec3 e = vec3(0.0);
	if (part < 0.5) { CLEARCOAT = 0.6; CLEARCOAT_ROUGHNESS = 0.08; }
	else if (part < 1.5) { c = vec3(0.02, 0.022, 0.024); r = 0.05; s = 0.8; }
	else if (part < 2.5) { c = vec3(0.022); r = 0.75; }
	else if (part < 3.5) { c = vec3(0.62); r = 0.22; m = 0.9; }
	else if (part < 4.5) { c = vec3(0.65); r = 0.12; }
	else if (part < 5.5) { c = vec3(0.35, 0.02, 0.015); r = 0.2; }
	else if (part < 6.5) {
		float d = length(UV);
		c = d > 0.66 ? vec3(0.02) : (d > 0.6 ? vec3(0.05) : vec3(0.30) * (0.6 + 0.4 * step(0.35, fract(atan(UV.y, UV.x) * 1.592))));
		m = d > 0.66 ? 0.0 : 0.7; r = d > 0.66 ? 0.85 : 0.35;
	} else { c = vec3(0.20, 0.10, 0.045) * (0.8 + 0.3 * step(0.5, fract(UV.y * 22.0))); r = 0.5; }
	ALBEDO = c; ROUGHNESS = mix(r, r * 0.6, wetness); METALLIC = m; SPECULAR = s; EMISSION = e;
}
