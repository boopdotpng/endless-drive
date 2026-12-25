shader_type spatial;
// Dry pavement inside a tunnel: no sky, no sun, only headlights. UV = metres across and along, UV2.x metres to a portal.
#include "kit/mountain.gdshaderinc"
uniform vec3 daylight = vec3(0.0);
void fragment() {
	vec4 a = texture(mist_noise, UV / 3.0);
	vec4 b = texture(mist_noise, UV / vec2(5.0, 23.0));
	vec3 col = vec3(0.10) * (0.65 + 0.7 * a.a) * (0.8 + 0.4 * b.b);
	float w = max(fwidth(UV.x), 0.004);
	float x = abs(UV.x);
	float yellow = smoothstep(0.055 + w, 0.055, abs(x - 0.11));
	float white = smoothstep(0.05 + w, 0.05, abs(x - 3.42));
	col = mix(col, vec3(0.62, 0.40, 0.05) * (0.7 + 0.4 * a.b), yellow * 0.9);
	col = mix(col, vec3(0.55), white * 0.75);
	ALBEDO = mix(col, vec3(0.16, 0.15, 0.135) * (0.6 + 0.6 * a.b), smoothstep(3.62, 3.7, x));
	ROUGHNESS = 0.75;
	SPECULAR = 0.35;
	EMISSION = ALBEDO * (daylight * exp(-UV2.x / 13.0) * (1.0 + 2.0 * exp(-UV2.x / 3.0)) + vec3(0.014));
	AO = 0.0;
	FOG = vec4(0.0);
}
void light() {
	if (!LIGHT_IS_DIRECTIONAL) DIFFUSE_LIGHT += clamp(dot(NORMAL, LIGHT), 0.0, 1.0) * ATTENUATION * LIGHT_COLOR / PI;
}
