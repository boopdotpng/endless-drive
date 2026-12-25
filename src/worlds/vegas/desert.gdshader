shader_type spatial;
// Mojave ground at walking distance: gravel, washes, caliche crust. World space, needs only positions and normals.
#include "res://src/atmosphere/shaders/common.gdshaderinc"
varying vec3 wp;
varying vec3 wn;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz + vec3(world_origin.x, 0.0, world_origin.y);
	wn = normalize(mat3(MODEL_MATRIX) * NORMAL);
}

void fragment() {
	vec4 macro = texture(noise_tex, wp.xz / 512.0);
	vec4 big = texture(noise_tex, wp.xz / 64.0);
	vec4 mid = texture(noise_tex, wp.xz / 8.0 + 0.4);
	vec4 fine = texture(asphalt_tex, wp.xz);
	vec3 col = mix(vec3(0.205, 0.140, 0.085), vec3(0.265, 0.195, 0.125), smoothstep(0.3, 0.7, big.r * 0.6 + macro.r * 0.4));
	col = mix(col, vec3(0.33, 0.27, 0.195), smoothstep(0.60, 0.80, macro.g) * 0.6);              // Pale crust.
	float wash = smoothstep(0.10, 0.02, abs(texture(noise_tex, wp.xz / vec2(256.0, 128.0) + 0.13).r - 0.5)); // Dry rills.
	col = mix(col, vec3(0.30, 0.235, 0.165), wash * 0.5);
	float d = length(VERTEX);
	float stones = step(0.80, texture(noise_tex, wp.xz / 2.0).a) * (1.0 - smoothstep(12.0, 45.0, d));
	col *= (0.70 + 0.35 * mid.g + 0.25 * fine.b) * (1.0 - 0.45 * stones);
	vec2 bump = (mid.rg - 0.5) * 0.16 + (fine.rg - 0.5) * 0.7;
	float damp = wetness * (0.5 + 0.4 * smoothstep(0.4, 0.7, big.r));
	ALBEDO = col * mix(1.0, 0.55, damp);
	ROUGHNESS = mix(0.96, 0.6, damp);
	SPECULAR = 0.25;
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(normalize(wn) + vec3(bump.x, 0.0, bump.y)), 0.0)).xyz);
}
