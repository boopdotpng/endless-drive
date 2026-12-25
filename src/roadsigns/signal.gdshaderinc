// The state of one lamp of a traffic light. Same sum as SignalControl.state(). c = start, green, cycle, flags; part 1 red, 2 amber, 3 green.
uniform float clock = 0.0;      // RoadControl.now()
uniform float late = 0.0;       // 1 while minor junctions blink

float glow(float t, float cycle, float a, float b, float rise, float fall) {
	float s = mod(t - a, cycle);
	return smoothstep(0.0, rise, s) * (1.0 - smoothstep(b - a, b - a + fall, s)) + (1.0 - smoothstep(0.0, fall, s + cycle - (b - a)));
}

void lamp(vec4 c, float part, out float lit, out vec3 lens) {
	int flags = int(c.w + 0.5);
	bool led = (flags & 4) != 0;
	float t = mod(clock - c.x, c.z);
	float g = c.y;
	float up = led ? 0.05 : 0.16;       // Filaments warm up and cool down; diodes barely.
	float down = led ? 0.10 : 0.34;
	bool sleeping = (flags & 16) != 0 || (late > 0.5 && (flags & 2) != 0);
	if (sleeping) {
		bool mine = (flags & 1) != 0 ? part == 2.0 : part == 1.0;
		float s = mod(clock * 0.62 + c.x * 0.137, 1.0);     // 0.62 Hz, a slow breath
		lit = mine ? smoothstep(0.0, 0.16, s) * (1.0 - smoothstep(0.52, 0.76, s)) : 0.0;
	} else if (part == 3.0) { lit = glow(t, c.z, 0.0, g, up, down); }
	else if (part == 2.0) { lit = glow(t, c.z, g, g + 3.0, up, down); }
	else { lit = glow(t, c.z, g + 3.0, c.z, up, down); }
	if (part == 1.0) { lens = led ? vec3(1.0, 0.035, 0.02) : vec3(1.0, 0.075, 0.018); }
	else if (part == 2.0) { lens = led ? vec3(1.0, 0.40, 0.02) : vec3(1.0, 0.36, 0.03); }
	else { lens = (flags & 8) != 0 ? vec3(0.03, 0.95, 0.62) : (led ? vec3(0.02, 1.0, 0.45) : vec3(0.10, 0.95, 0.42)); }
}
