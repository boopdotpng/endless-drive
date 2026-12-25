// Glass tube shading shared by the song sign, NeonText and the roadside kit.
// Everything that moves here stays under 3 Hz with soft edges.
global uniform float night;

float neon_noise(float x) { float i = floor(x); float f = fract(x); f = f * f * (3.0 - 2.0 * f);
	return mix(fract(sin(i * 127.1) * 43758.5), fract(sin((i + 1.0) * 127.1) * 43758.5), f); }

// Brightness of one letter. health 0 dead, ~0.5 tired, 1 good; phase is a random number per letter.
float neon_level(float health, float phase, float t) {
	float buzz = 0.955 + 0.045 * neon_noise(t * 1.7 + phase * 91.0);
	// A tired tube sags for a second or two every so often and never quite goes out.
	float tired = mix(0.22, 0.80, smoothstep(0.30, 0.62, neon_noise(t * 0.55 + phase * 53.0)));
	return mix(tired * smoothstep(0.1, 0.4, health), buzz, smoothstep(0.6, 0.95, health));
}

// Ignition: level 0..1 is the sign's power. Letters catch one after the other, with a slow stutter.
float neon_ignite(float power, float phase) {
	float k = clamp(power * 2.2 - phase * 1.1, 0.0, 1.0);
	float stutter = 0.5 + 0.5 * cos(k * 9.4);
	return smoothstep(0.0, 1.0, k) * mix(stutter, 1.0, smoothstep(0.45, 0.95, k));
}

// d: distance to the tube axis, r: radius, px: metres per pixel. x coverage, y height across the tube, z hot core, w thinning loss.
vec4 neon_tube(float d, float r, float px) {
	float re = max(r, px * 0.85);
	float a = clamp((re - d) / max(px, 1e-4) + 0.5, 0.0, 1.0);
	float c = sqrt(clamp(1.0 - d * d / (re * re), 0.0, 1.0));
	return vec4(a, c, smoothstep(0.50, 1.0, c) * mix(0.35, 1.0, r / re), sqrt(r / re));
}

vec3 neon_color(vec3 tint, float core) {
	// The gas looks near white in the middle of the glass; the hue lives at the edge and in the glow.
	return mix(tint, mix(tint, vec3(1.0), 0.50) * 1.7, core);
}
