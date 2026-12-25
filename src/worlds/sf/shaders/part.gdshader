shader_type spatial;
// Bays, cornices, gables, stoops: unit meshes stretched by their instance. INSTANCE_CUSTOM = paint, style + seed.
// COLOR.r * 5 picks the part: 0 bay wall, 1 cornice, 2 gable front, 3 roof, 4 clay tiles, 5 steps.
// UV 0..1 on the face, UV2 = the face's width as (x, z) before stretching.
#include "house.gdshaderinc"
varying flat vec4 inst;
varying flat vec2 size;
varying flat float kind;
varying vec3 wp;
void vertex() {
	inst = INSTANCE_CUSTOM;
	vec3 s = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	size = vec2(length(UV2 * s.xz), s.y);
	kind = COLOR.r * 5.0;
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz + vec3(world_origin.x, 0.0, world_origin.y);
}
void fragment() {
	float seed = fract(inst.w);
	float style = floor(inst.w);
	vec3 paint = pow(clamp(inst.rgb, 0.0, 1.0), vec3(2.2));
	vec3 trim = fract(seed * 23.0) < 0.7 ? paint * 0.35 + 0.42 : paint * 0.35;
	vec2 p = UV * size;
	vec2 f = fwidth(p) + 1e-4;
	vec3 col = paint;
	vec3 emit = vec3(0.0);
	float rough = 0.85;
	float near = 1.0 - smoothstep(0.03, 0.12, f.y);
	if (kind < 0.5) {
		float fl = max(floor(size.y / 3.1 + 0.5), 1.0);
		float fh = size.y / fl;
		float row = clamp(floor(p.y / fh), 0.0, fl - 1.0);
		float cell = size.x / (size.x > 2.4 ? 2.0 : 1.0);
		float k = floor(p.x / cell);
		vec2 q = vec2(p.x - (k + 0.5) * cell, p.y - (row + 0.5) * fh - 0.08);
		window(q, vec2(max(cell * 0.5 - 0.24, 0.16), min(0.92, fh * 0.31)), vec2(k + seed * 77.0, row + seed * 31.0), f, trim, col, emit, rough);
		float lines = line_aa(p.y - row * fh, 0.10, f.y) + line_aa(p.x, 0.07, f.x) + line_aa(p.x - size.x, 0.07, f.x);
		col = mix(col, trim, clamp(lines, 0.0, 1.0) * step(style, 1.5));
		col *= 1.0 - 0.25 * smoothstep(size.y - 0.8, size.y, p.y);
	} else if (kind < 1.5) {
		float bracket = pulse_aa(p.x, style < 0.5 ? 0.62 : 0.4, 0.16, f.x) * near;
		col = trim * (1.0 - 0.32 * line_aa(p.y - size.y * 0.32, size.y * 0.3, f.y) * (1.0 - bracket));
	} else if (kind < 2.5) {
		col = trim * (1.0 - 0.2 * pulse_aa(p.y, 0.2, 0.05, f.y) * near);
		window(vec2(p.x - size.x * 0.5, p.y - size.y * 0.3), vec2(0.4, size.y * 0.16), vec2(seed * 71.0, 9.0), f, trim, col, emit, rough);
	} else if (kind < 3.5) {
		col = mix(vec3(0.10, 0.095, 0.10), vec3(0.17, 0.11, 0.085), step(0.6, seed));
	} else if (kind < 4.5) {
		col = vec3(0.40, 0.155, 0.075) * (0.85 + 0.25 * sin(p.x * 14.0) * near);
	} else {
		col = vec3(0.33, 0.30, 0.28);
	}
	ALBEDO = col * mix(1.0, 0.65, wetness * 0.6);
	EMISSION = emit + street_glow(wp.xz) * night * col * 0.25;
	ROUGHNESS = rough;
	SPECULAR = 0.4;
}
