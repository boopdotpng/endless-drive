shader_type spatial;
// Driverless metro car. UV = (metres along, metres up); COLOR.r: 1 side wall, 0.5 nose, 0 roof and floor.
global uniform float night;
void fragment() {
	vec3 c = vec3(0.72, 0.75, 0.78);
	EMISSION = vec3(0.0);
	ROUGHNESS = 0.35;
	METALLIC = 0.4;
	if (COLOR.r > 0.25) {
		float win = step(1.05, UV.y) * step(UV.y, 2.35) * (COLOR.r > 0.75 ? step(0.10, fract(UV.x / 2.8)) : 1.0);
		c = mix(c, vec3(0.05, 0.22, 0.42), step(abs(UV.y - 0.72), 0.14));
		c = mix(c, vec3(0.02), win);
		ROUGHNESS = mix(ROUGHNESS, 0.08, win);
		EMISSION = vec3(0.92, 0.96, 1.0) * win * (COLOR.r > 0.75 ? 1.5 : 0.5) * max(night, 0.06);
	}
	ALBEDO = c;
}
