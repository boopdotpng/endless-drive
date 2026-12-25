shader_type spatial;
// Parking seas: old asphalt with stalls. The city's streets run north, so rows do too: 18.5 m bays along x,
// 2.75 m stalls along z, the same lattice that dress.py parks its cars on.
#include "res://src/atmosphere/shaders/common.gdshaderinc"
uniform vec2 origin = vec2(0.0);   // Exact map origin, wrapped to the lattice.
varying vec3 wp;
varying vec3 sp;

void vertex() {
	sp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wp = sp + vec3(world_origin.x, 0.0, world_origin.y);
	sp += vec3(origin.x, 0.0, origin.y);
}

void fragment() {
	vec4 big = texture(noise_tex, wp.xz / 64.0);
	vec4 mid = texture(noise_tex, wp.xz / 16.0 + 0.2);
	vec4 fine = texture(asphalt_tex, wp.xz / 2.0);
	float tone = (0.060 + 0.045 * (big.r - 0.5) + 0.02 * (mid.g - 0.5)) * (0.62 + 0.76 * fine.b) * (1.0 - 0.5 * mid.b * smoothstep(0.4, 0.7, big.g));
	float fx = length(vec2(dFdx(sp.x), dFdy(sp.x)));
	float fz = length(vec2(dFdx(sp.z), dFdy(sp.z)));
	float u = sp.x - floor(sp.x / 18.5) * 18.5;
	float in_row = clamp((5.4 - min(u, 18.5 - u)) / max(fx, 0.01) + 0.5, 0.0, 1.0);
	float paint = in_row * pulse_aa(sp.z, 2.75, 0.10, fz) + line_aa(min(u, 18.5 - u), 0.05, fx) * 0.0;
	paint *= smoothstep(0.95, 0.5, mid.g * 0.5 + big.g * 0.3 + (1.0 - fine.b) * 0.3);
	float field = big.r * 0.6 + mid.r * 0.4;
	float level = 1.08 - 0.5 * wetness;
	float puddle = smoothstep(level, level + 0.05, field) * smoothstep(0.05, 0.3, wetness);
	float damp = smoothstep(0.2, 0.9, wetness) * 0.8;
	vec3 col = mix(vec3(tone) * vec3(1.0, 0.98, 0.95), vec3(0.50), paint * 0.75) * mix(1.0, 0.5, damp);
	ALBEDO = col;
	ROUGHNESS = mix(mix(0.92, 0.34, damp), 0.03, puddle);
	SPECULAR = 0.45;
	vec3 n = vec3((fine.r - 0.5) * 0.7 * (1.0 - puddle), 1.0, (fine.g - 0.5) * 0.7 * (1.0 - puddle));
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(n), 0.0)).xyz);
	EMISSION = street_glow(wp.xz) * col * night * 0.3;
}
