shader_type spatial;
render_mode unshaded, blend_premul_alpha, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled, skip_vertex_transform;
// Everything a lamp does beyond its lens, without a real light: halo, pool on the road, wet reflection. UV2 = (kind, size).
global uniform float night;
global uniform float wetness;
uniform float halo = 1.0;
uniform float pool = 1.0;
uniform float min_angle = 0.003;   // Halos never shrink below this, so lamps still read at 500 m.
varying flat int kind;
varying vec2 q;
varying flat vec3 tint;
varying flat float amp;
varying flat float far;              // 0 near .. 1 where the halo is held at its smallest angle.

void vertex() {
	kind = int(UV2.x + 0.5);
	q = UV;
	vec4 st = INSTANCE_CUSTOM;
	float seed = fract(float(INSTANCE_ID) * 0.61803 + COLOR.r * 7.0);
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 to = CAMERA_POSITION_WORLD - wp;
	float d = length(to);
	vec3 tn = to / d;
	vec3 fwd = -normalize(MODEL_MATRIX[2].xyz);
	float face = dot(tn, fwd);
	float dark = mix(0.12, 1.0, night);
	float haze = exp(-d * 0.0007) * COLOR.a;
	amp = 0.0;
	tint = vec3(1.0);
	float grow = UV2.y;
	bool board = kind <= 3 || kind == 10;
	float blink = step(0.5, fract(TIME * 1.45 + seed));
	float lamp = min(st.b, 1.0);
	float hb = max(st.b - 1.0, 0.0);
	vec3 head_tint = mix(vec3(1.0, 0.88, 0.72), vec3(0.84, 0.93, 1.0), step(0.45, seed));
	if (kind == 0) {
		tint = head_tint;
		amp = (lamp + hb * 1.45) * smoothstep(-0.02, 0.4, face) * (0.9 + 3.2 * pow(max(face, 0.0), 24.0));
		grow *= 1.0 + 1.3 * pow(max(face, 0.0), 30.0) + hb * 0.65;
	} else if (kind == 1) {
		tint = vec3(1.0, 0.02, 0.05);
		amp = (lamp * 1.0 + st.g * 2.2) * smoothstep(-0.02, 0.35, -face);
		grow *= 1.0 + 0.5 * st.g;
	} else if (kind == 2 || kind == 3) {
		tint = vec3(1.0, 0.4, 0.03);
		float hazard = step(1.5, st.a);
		float on = max(hazard, kind == 2 ? step(st.a, -0.5) : step(0.5, st.a));
		amp = on * blink * 1.8;
	} else if (kind == 10) {
		tint = vec3(1.0, 0.55, 0.12);
		amp = lamp * 0.42;
	} else if (kind == 4) {
		tint = head_tint;
		amp = (lamp + hb * 0.9) * 0.036 * dark * pool;
	} else if (kind == 5) {
		amp = 1.0;
	} else if (kind == 6 || kind == 7) {
		tint = kind == 6 ? head_tint : vec3(1.0, 0.02, 0.05);
		float seen = smoothstep(0.0, 0.5, kind == 6 ? face : -face);
		amp = (kind == 6 ? (lamp + hb * 0.8) * 0.3 : lamp * 0.22 + st.g * 0.45) * seen * wetness * dark;
	} else if (kind == 8) {
		tint = vec3(1.0, 0.02, 0.04);
		amp = (lamp * 0.07 + st.g * 0.2) * dark * pool;
	} else if (kind == 9) {
		tint = seed < 0.4 ? vec3(0.0, 0.8, 1.0) : (seed < 0.75 ? vec3(1.0, 0.05, 0.6) : vec3(0.4, 0.2, 1.0));
		amp = lamp * 0.5;
	}
	if (kind != 5) amp *= haze;
	else amp = haze > 0.0 ? COLOR.a * (1.0 - smoothstep(60.0, 220.0, d)) : 0.0;
	if (board) amp *= halo;
	if (amp < 0.004) {
		VERTEX = vec3(0.0, 0.0, 1.0);
	} else if (board) {
		vec3 c = (VIEW_MATRIX * vec4(wp, 1.0)).xyz;
		c.xy += UV * max(grow, d * min_angle);
		far = smoothstep(0.5, 1.6, d * min_angle / grow);
		amp *= 1.0 + far;
		VERTEX = c * ((d - min(0.5, d * 0.3)) / d);
	} else {
		if (kind == 6 || kind == 7) {
			// The mirror point of a lamp h up seen from H up is h/(h+H) of the way to the eye.
			float h = max(UV2.y, 0.1);
			vec2 flat_to = vec2(to.x, to.z);
			float run = length(flat_to);
			vec2 dir = flat_to / max(run, 0.01);
			float hit = run * h / (h + max(to.y + 0.0, 0.3) + h);
			vec3 base = wp - MODEL_MATRIX[1].xyz * (h - 0.04);
			float along = mix(0.15, min(hit * 2.0, 22.0), UV.y);
			vec2 sidew = vec2(-dir.y, dir.x) * UV.x * (0.1 + along * 0.01 + d * 0.0012);
			// Stay in the road plane on slopes.
			vec3 run3 = vec3(dir.x, 0.0, dir.y);
			vec3 up = normalize(MODEL_MATRIX[1].xyz);
			run3 -= up * dot(run3, up);
			wp = base + run3 * along + vec3(sidew.x, 0.0, sidew.y);
		}
		// Nudge towards the eye so the road never wins the depth test.
		VERTEX = (VIEW_MATRIX * vec4(wp, 1.0)).xyz * 0.9975;
	}
}

void fragment() {
	float a = 0.0;
	if (kind <= 3 || kind == 10) {
		float r = dot(q, q);
		a = max(0.0, 1.0 - r);
		// Far off the core must cover whole pixels or it averages away to grey.
		a = (exp(-r * mix(22.0, 4.0, far)) * 2.4 + exp(-r * 4.5) * 0.28) * a;
	} else if (kind == 4) {
		float ahead = 1.0 - q.y;                     // 0 at the bumper, 1 at the far end.
		float beam = exp(-pow((abs(q.x) * 5.0 - 0.7 - ahead * 0.6) / (0.55 + ahead * 2.1), 2.0));
		a = beam * smoothstep(0.0, 0.1, ahead) * pow(1.0 - ahead, 1.6) * (1.0 - smoothstep(0.75, 1.0, abs(q.x)));
		a *= 1.6;
	} else if (kind == 5) {
		vec2 e = vec2(1.0 - abs(q.x), min(q.y, 1.0 - q.y) * 5.0);
		a = smoothstep(0.0, 0.45, e.x) * smoothstep(0.0, 0.72, e.y) * 0.84;
		ALBEDO = vec3(0.0);
		ALPHA = a * amp;
	} else if (kind == 6 || kind == 7) {
		// Broken up along its length, like light on a rough wet surface.
		a = exp(-q.x * q.x * 5.0) * pow(sin(clamp(q.y, 0.0, 1.0) * 3.14159), 1.5) * (1.0 - q.x * q.x);
	} else if (kind == 8) {
		a = smoothstep(0.0, 0.3, q.y) * pow(1.0 - q.y, 1.6) * pow(max(0.0, 1.0 - q.x * q.x), 2.0) * 1.6;
	} else if (kind == 9) {
		float e = min(1.0 - abs(q.x), min(q.y, 1.0 - q.y) * 3.4);
		a = smoothstep(0.0, 0.55, e);
		a *= a * a;
	}
	if (kind != 5) {
		ALBEDO = tint * a * amp;
		ALPHA = 0.0;
	}
}
