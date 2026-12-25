shader_type spatial;
render_mode cull_disabled;
// Palms, desert plants, poles and parked cars. COLOR.rgb albedo, COLOR.a = how much the instance tint applies.
// UV2.x: 0 solid, 1 leaf, 2 car paint, 3 glass or chrome, 4 lamp, 5 reflector. UV2.y = sway in metres per unit of gust.
global uniform float night;
global uniform float wetness;
varying flat vec4 inst;
varying flat float kind;

void vertex() {
	inst = INSTANCE_CUSTOM;
	kind = UV2.x;
	vec3 o = MODEL_MATRIX[3].xyz;
	float gust = sin(TIME * 0.9 + inst.w * 40.0) * 0.6 + sin(TIME * 2.3 + inst.w * 90.0 + VERTEX.x) * 0.25 + 0.3;
	VERTEX.x += gust * UV2.y;
	VERTEX.y -= abs(gust) * UV2.y * 0.3;
}

void fragment() {
	vec3 c = COLOR.rgb * mix(vec3(1.0), inst.rgb, COLOR.a);
	ROUGHNESS = 0.85;
	SPECULAR = 0.3;
	if (kind > 4.5) {
		// Glass beads throw the headlights straight back.
		vec3 q = VERTEX;
		float cone = smoothstep(0.80, 0.97, dot(normalize(q), vec3(0.0, 0.0, -1.0)));
		ALBEDO = inst.rgb * 0.5;
		EMISSION = inst.rgb * cone * night * 2.6 * exp(q.z / 150.0);
	} else if (kind > 3.5) {
		ALBEDO = vec3(0.6);
		EMISSION = mix(vec3(1.0, 0.93, 0.82), vec3(1.0, 0.62, 0.25), step(0.5, inst.w)) * 9.0 * smoothstep(0.2, 0.6, night);
	} else {
		if (kind > 2.5) { ROUGHNESS = 0.12; SPECULAR = 0.7; }
		else if (kind > 1.5) { ROUGHNESS = 0.28; SPECULAR = 0.6; }
		else if (kind > 0.5) { BACKLIGHT = c * 0.5; ROUGHNESS = 0.7; if (!FRONT_FACING) { NORMAL = -NORMAL; } }
		ALBEDO = c * mix(1.0, 0.75, wetness * step(kind, 1.5));
	}
}
