shader_type spatial;
render_mode cull_back, shadows_disabled;
// Stylized harbour ferries, riverboats and night yachts.
// COLOR.a encodes material band:
//   0.00 = warm glowing cabin windows
//   0.25 = port red nav light
//   0.50 = starboard green nav light
//   0.75 = warm masthead / stern light
//   1.00 = hull / deck / superstructure
global uniform float night;

varying flat float v_seed;
varying flat float v_kind;

void vertex() {
	v_seed = INSTANCE_CUSTOM.r;
	v_kind = INSTANCE_CUSTOM.g;
	float t = TIME * (0.75 + 0.25 * v_seed) + v_seed * 25.0;
	float bob = sin(t) * 0.005;
	float roll = sin(t * 0.73 + 1.3) * 0.022;
	float pitch = cos(t * 0.61) * 0.010;
	float y0 = VERTEX.y;
	VERTEX.y += bob + VERTEX.x * roll + VERTEX.z * pitch;
	VERTEX.x -= y0 * roll;
}

void fragment() {
	float a = COLOR.a;
	vec3 col = COLOR.rgb;
	// Subtle per-vessel hull paint variation (navy, slate, burgundy, cream) so fleet feels hand-painted.
	if (a > 0.88) {
		vec3 hull_alt = mix(vec3(0.11, 0.15, 0.24), vec3(0.22, 0.11, 0.13), step(0.62, v_seed));
		float is_lower = step(col.r + col.g + col.b, 0.75);
		ALBEDO = mix(col, mix(col, hull_alt, 0.55), is_lower);
		ROUGHNESS = mix(0.42, 0.30, is_lower);
		METALLIC = 0.06;
		EMISSION = vec3(0.0);
	} else if (a < 0.12) {
		// Warm tungsten cabin windows, glowing gently from dusk through night.
		float glow = smoothstep(0.10, 0.68, night);
		vec3 warm = mix(vec3(1.0, 0.72, 0.32), vec3(1.0, 0.84, 0.52), v_seed);
		ALBEDO = mix(vec3(0.06, 0.09, 0.14), warm * 0.5, glow);
		ROUGHNESS = 0.12;
		EMISSION = warm * (2.60 + 0.75 * v_kind) * glow;
	} else if (a < 0.38) {
		// Port red nav light.
		float glow = mix(0.18, 1.0, smoothstep(0.10, 0.65, night));
		ALBEDO = vec3(0.95, 0.12, 0.08);
		ROUGHNESS = 0.15;
		EMISSION = vec3(1.0, 0.14, 0.07) * 4.5 * glow;
	} else if (a < 0.62) {
		// Starboard green nav light.
		float glow = mix(0.18, 1.0, smoothstep(0.10, 0.65, night));
		ALBEDO = vec3(0.12, 0.95, 0.44);
		ROUGHNESS = 0.15;
		EMISSION = vec3(0.15, 1.0, 0.48) * 4.5 * glow;
	} else {
		// Warm white masthead / anchor light.
		float glow = mix(0.20, 1.0, smoothstep(0.10, 0.65, night));
		ALBEDO = vec3(1.0, 0.94, 0.80);
		ROUGHNESS = 0.15;
		EMISSION = vec3(1.0, 0.90, 0.64) * 4.2 * glow;
	}
}
