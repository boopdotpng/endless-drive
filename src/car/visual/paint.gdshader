shader_type spatial;
render_mode cull_back;
#include "body.gdshaderinc"
uniform vec3 paint : source_color = vec3(0.1);
uniform vec3 tone : source_color = vec3(0.015);
uniform float tone_y = -9.0;      // Car-space height below which the second tone starts.
uniform float metallic = 0.45;
uniform float flake = 0.6;
uniform float gloss = 1.0;        // 0 chalky old enamel .. 1 deep clear coat.
uniform float travel = 0.0;       // Metres driven, slides the fake street reflections.
uniform float neon_reflection = 0.0;
uniform float city_warmth = 0.5;  // 0 coastal/moonlit .. 1 warm sodium city.
uniform vec3 neon_a : source_color = vec3(1.0, 0.08, 0.55);
uniform vec3 neon_b : source_color = vec3(0.05, 0.75, 1.0);
global uniform float night;
varying vec3 op;
float hash(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}
float h1(float n) { return fract(sin(n * 12.9898) * 43758.5453); }
void vertex() {
	VERTEX = pop_pos(VERTEX, UV.x);
	NORMAL = pop_dir(NORMAL, UV.x);
	op = VERTEX;
}
void fragment() {
	float w = max(fwidth(op.y), 0.0005);
	float two = 1.0 - smoothstep(tone_y - w, tone_y + w, op.y);
	float ndv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	// Flake sparkle fades out before it can alias.
	float px = length(fwidth(op)) * 900.0;
	float sp = hash(floor(op * 900.0)) * flake * (1.0 - smoothstep(0.4, 1.5, px));
	vec3 c = paint * mix(0.75, 1.1, ndv);
	ALBEDO = mix(c * (1.0 + sp * 0.5), tone, two);
	METALLIC = mix(metallic, 0.0, two) * gloss;
	ROUGHNESS = mix(mix(0.62, 0.36, gloss) - sp * 0.12, 0.45, two);
	SPECULAR = 0.5;
	CLEARCOAT = mix(0.35, 1.0, gloss);
	CLEARCOAT_ROUGHNESS = mix(0.28, 0.03, gloss);
	vec3 em = vec3(0.0);
	vec3 r = (INV_VIEW_MATRIX * vec4(reflect(-VIEW, NORMAL), 0.0)).xyz;
	if (night > 0.001) {
		// Night sky-band & Fresnel clearcoat sheen so body lines and paint colour read after dark.
		vec3 wn = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
		float fr = pow(1.0 - ndv, 3.2);
		float up = smoothstep(-0.10, 0.55, r.y);
		float horizon = exp(-abs(r.y - 0.14) * 5.2);
		vec3 sky_col = mix(vec3(0.055, 0.088, 0.22), vec3(0.085, 0.085, 0.23), city_warmth);
		vec3 hor_col = mix(vec3(0.11, 0.17, 0.36), vec3(0.30, 0.16, 0.10), city_warmth);
		vec3 coat = (sky_col * up * 0.48 + hor_col * horizon * 0.52) * (0.14 + 0.86 * fr) * mix(0.28, 1.0, gloss);
		vec3 body_lift = ALBEDO * mix(vec3(0.038, 0.052, 0.095), vec3(0.055, 0.048, 0.075), city_warmth) * (0.30 + 0.70 * max(wn.y, 0.0));
		em += (coat + body_lift) * night;
	}
	// Signs sliding over the clear coat at night. Screen-space reflections cannot see them.
	if (neon_reflection > 0.001) {
		vec3 m = transpose(mat3(MODEL_MATRIX)) * r;
		float side = abs(m.x);
		float along = (m.z / max(side, 0.18)) * 7.0 - travel;
		float cell = floor(along / 9.0);
		float f = fract(along / 9.0);
		float bar = smoothstep(0.0, 0.10, f) * (1.0 - smoothstep(0.22, 0.42, f));
		float band = smoothstep(0.02, 0.15, m.y) * (1.0 - smoothstep(0.45, 0.85, m.y));
		float k = h1(cell + (m.x > 0.0 ? 31.0 : 0.0));
		vec3 col = mix(neon_a, neon_b, step(0.5, h1(cell * 3.1))) * step(0.35, k) * k;
		float fr = 0.12 + 0.88 * pow(1.0 - ndv, 3.0);
		em += col * bar * band * smoothstep(0.15, 0.4, side) * fr * neon_reflection * gloss * night;
	}
	EMISSION = em;
}
