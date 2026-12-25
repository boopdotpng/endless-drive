shader_type spatial;
render_mode cull_disabled;
// UV = (across frond -1..1, along 0..1). COLOR.r: 0 trunk, 1 leaf. Instance custom.x is random per palm.
global uniform float night;
global uniform float music_mid;
varying flat float seed;
void vertex() {
	seed = INSTANCE_CUSTOM.x;
	float k = COLOR.r * UV.y * UV.y;
	VERTEX.y += sin(TIME * 1.3 + seed * 40.0 + VERTEX.x) * 0.16 * k;
	VERTEX.x += sin(TIME * 0.9 + seed * 71.0) * 0.12 * k;
}
void fragment() {
	ROUGHNESS = 0.85;
	if (COLOR.r > 0.5) {
		float near = 1.0 - smoothstep(25.0, 60.0, length(VERTEX));
		// Leaflets: comb the edges of the blade, less so far away.
		float comb = abs(fract(UV.y * 26.0 + abs(UV.x) * 2.0) - 0.5) * 2.0;
		if (near > 0.0 && abs(UV.x) > 0.16 && comb < 0.42 * near) { discard; }
		ALBEDO = mix(vec3(0.060, 0.105, 0.032), vec3(0.150, 0.165, 0.060), seed * 0.6 + 0.4 * abs(UV.x)) * (0.75 + 0.5 * UV.y);
		BACKLIGHT = vec3(0.10, 0.14, 0.03);
		EMISSION = vec3(1.0, 0.62, 0.30) * 0.035 * night * (1.0 - UV.y) * step(0.45, seed);
	} else {
		float ring = abs(fract(UV.y * 22.0) - 0.5);
		ALBEDO = vec3(0.20, 0.145, 0.095) * (0.7 + 0.7 * ring);
		// Fairy lights wound round about half the trunks.
		float fine = 1.0 - smoothstep(20.0, 70.0, length(VERTEX));
		vec2 g = vec2(UV.x * 6.0, UV.y * 34.0 + UV.x * 1.0);
		float bulb = smoothstep(0.20, 0.05, length(fract(g) - 0.5));
		EMISSION = vec3(1.0, 0.70, 0.36) * mix(0.35, bulb * 5.0, fine) * night * step(0.45, seed) * (0.85 + 0.3 * music_mid);
	}
}
