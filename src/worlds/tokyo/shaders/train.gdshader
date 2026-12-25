shader_type spatial;
// Commuter cars, 20 m long: UV = metres (along, up) on the sides, UV2.x: 0 body, 1 side, 2 roof, 3 nose. INSTANCE_CUSTOM.rgb = stripe.
global uniform float night;
varying flat vec4 inst;
varying flat float part;
void vertex() { inst = INSTANCE_CUSTOM; part = UV2.x; }
void fragment() {
	vec3 steel = vec3(0.52, 0.54, 0.55);
	vec3 c = steel;
	METALLIC = 0.6;
	ROUGHNESS = 0.34;
	if (part > 0.5 && part < 1.5) {
		float y = UV.y;
		float x = UV.x;
		float band = step(0.95, y) * step(y, 1.25) + step(2.75, y) * step(y, 2.9);
		c = mix(steel * (0.85 + 0.15 * step(0.5, fract(y * 9.0))), inst.rgb, band);
		float door = abs(fract(x / 5.0) - 0.5) * 5.0;
		float isdoor = step(door, 0.66);
		float win = step(1.35, y) * step(y, 2.35) * step(0.10, abs(door - 0.0)) * mix(step(0.95, door) * step(door, 2.35), 1.0, isdoor);
		vec3 inner = vec3(0.95, 1.0, 0.93) * (0.55 + 0.45 * step(2.1, y));
		float head = step(y, 1.75) * step(0.55, fract(sin(floor(x * 2.2) * 12.9 + inst.a * 71.0) * 437.5));
		c = mix(c, vec3(0.02), win);
		c *= 1.0 - 0.4 * step(abs(door - 0.67), 0.02);
		EMISSION = inner * win * (1.0 - 0.8 * head) * 1.9 * mix(0.35, 1.0, night);
		METALLIC *= 1.0 - win;
	} else if (part > 2.5) {
		float glass = step(1.45, UV.y) * step(UV.y, 2.5) * step(abs(UV.x), 1.2);
		c = mix(mix(steel, inst.rgb, step(0.9, UV.y) * step(UV.y, 1.35)), vec3(0.02), glass);
		float lamp = step(abs(abs(UV.x) - 1.0), 0.16) * step(abs(UV.y - 0.75), 0.12);
		EMISSION = (inst.a > 0.5 ? vec3(1.0, 0.04, 0.02) : vec3(1.0, 0.95, 0.8)) * lamp * 9.0 + vec3(1.0, 0.6, 0.15) * step(abs(UV.y - 2.72), 0.1) * step(abs(UV.x), 0.55) * 2.2;
	} else {
		c = vec3(0.20, 0.21, 0.21);
		METALLIC = 0.0;
	}
	ALBEDO = c;
}
