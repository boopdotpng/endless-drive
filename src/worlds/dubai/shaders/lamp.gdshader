shader_type spatial;
// COLOR.a < 0.5 marks the lens. Custom: x style, y random.
global uniform float night;
varying flat float seed;
void vertex() {
	seed = INSTANCE_CUSTOM.y;
	if (COLOR.a < 0.5) {
		// The lens keeps a visible size far away: a lit road is a string of lights.
		vec3 c = vec3(0.0, 8.36, -2.4);
		float d = length((MODELVIEW_MATRIX * vec4(c, 1.0)).xyz);
		float want = min(d * 0.0011, 0.55) * smoothstep(0.1, 0.5, night);
		VERTEX = c + (VERTEX - c) * max(vec3(1.0), vec3(want) / vec3(0.10, 0.035, 0.40));
	}
}
void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.45;
	METALLIC = 0.3;
	if (COLOR.a < 0.5) {
		float lit = smoothstep(0.12, 0.4, night + seed * 0.15) * step(0.01, seed);
		EMISSION = mix(vec3(0.86, 0.94, 1.0), vec3(1.0, 0.86, 0.68), step(0.8, fract(seed * 13.0))) * 11.0 * lit;
	}
}
