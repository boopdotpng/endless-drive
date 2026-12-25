shader_type spatial;
// Clipped hedges and flat planting. UV metres, COLOR tint + seed, UV2.x: 0 hedge, 1 flowering hedge.
#include "res://src/atmosphere/shaders/common.gdshaderinc"
varying vec3 wn;
varying vec3 wp;
void vertex() {
	wn = normalize(mat3(MODEL_MATRIX) * NORMAL);
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz + vec3(world_origin.x, 0.0, world_origin.y);
}
void fragment() {
	vec3 n = normalize(wn);
	vec2 q = abs(n.y) > 0.6 ? wp.xz : vec2(abs(n.x) > abs(n.z) ? wp.z : wp.x, wp.y);
	float px = max(length(dFdx(q)), length(dFdy(q)));
	vec4 a = texture(noise_tex, q * 1.3);
	vec4 b = texture(noise_tex, q / 2.6);
	vec2 c = q * 13.0 + (vec2(a.g, b.g) - 0.5) * 5.0;
	vec2 id = floor(c);
	float d1 = 9.0;
	vec3 h = vec3(0.5);
	for (int i = -1; i <= 1; i++) for (int j = -1; j <= 1; j++) {
		vec3 k = hash32(id + vec2(float(i), float(j)));
		float d = length(id + vec2(float(i), float(j)) + 0.5 + (k.xy - 0.5) * 0.9 - c);
		if (d < d1) { d1 = d; h = k; }
	}
	float leaf = smoothstep(0.75, 0.15, d1);
	float near = 1.0 - smoothstep(0.02, 0.06, px);
	float lum = mix(0.75, 0.35 + 0.85 * leaf * (0.5 + 0.7 * h.z), near);
	vec3 base = pow(COLOR.rgb, vec3(2.2)) * lum * (0.55 + 0.7 * b.r + 0.3 * a.r);
	if (UV2.x > 0.5) { base = mix(base, vec3(0.75, 0.08, 0.32), step(0.62, h.z + b.g * 0.35) * leaf * 0.9); }
	base *= mix(0.55, 1.0, smoothstep(0.0, 0.5, UV.y));
	ALBEDO = base * (1.0 - 0.3 * wetness);
	ROUGHNESS = mix(0.8, 0.45, wetness);
	SPECULAR = 0.25;
	vec3 e = vec3(h.x - 0.5, h.y - 0.3, h.z - 0.5) * near + vec3(a.r - 0.5, 0.0, a.g - 0.5);
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(n + e * 0.9), 0.0)).xyz);
	BACKLIGHT = base * 0.25;
}
