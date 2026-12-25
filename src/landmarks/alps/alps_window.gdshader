shader_type spatial;
// Warm tungsten alpine chalet & hotel windows: dark reflective glass by day,
// cozy amber-gold glow rising through golden hour, dusk, and night.
// COLOR.rgb = warm tungsten tint, COLOR.a = room lit probability / brightness (0..1).
global uniform float night;
global uniform vec4 sky_horizon_g;

void fragment() {
	float lit = smoothstep(0.18, 0.85, COLOR.a);
	// Warm alpine hotels & chalets turn lights on early in golden hour (even before full night)
	float dusk_glow = clamp(night * 1.25 + 0.42, 0.0, 1.0);
	float energy = lit * dusk_glow;

	// Subtle mullion crossbars inside each window pane
	vec2 f = abs(fract(UV * vec2(2.0, 2.0)) - 0.5);
	float bar = smoothstep(0.42, 0.48, max(f.x, f.y));

	vec3 glass = mix(vec3(0.04, 0.06, 0.10), sky_horizon_g.rgb * 0.30, 0.42);
	vec3 warm = COLOR.rgb * (1.0 - bar * 0.60);

	ALBEDO = mix(glass, warm * 0.55, energy);
	ROUGHNESS = mix(0.12, 0.35, bar);
	SPECULAR = 0.8;
	METALLIC = 0.12;
	EMISSION = warm * energy * (3.2 + 2.2 * night);
}
