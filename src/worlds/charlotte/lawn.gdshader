shader_type spatial;
// Piedmont ground: green lawns and leaf litter, red clay where the cut banks are steep.
#include "res://src/atmosphere/shaders/common.gdshaderinc"
varying vec3 wp;
varying vec3 wn;
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz + vec3(world_origin.x, 0.0, world_origin.y);
	wn = normalize(mat3(MODEL_MATRIX) * NORMAL);
}
void fragment() {
	vec4 macro = texture(noise_tex, wp.xz / 256.0);
	vec4 mid = texture(noise_tex, wp.xz / 16.0);
	vec4 fine = texture(asphalt_tex, wp.xz * 0.5);
	vec3 grass = mix(vec3(0.050, 0.092, 0.022), vec3(0.105, 0.130, 0.040), smoothstep(0.3, 0.8, macro.r * 0.6 + mid.r * 0.5));
	grass *= 0.65 + 0.6 * mid.g + 0.2 * fine.b;
	vec3 litter = vec3(0.105, 0.068, 0.036) * (0.6 + 0.7 * fine.b);
	vec3 clay = vec3(0.24, 0.092, 0.045) * (0.7 + 0.5 * mid.g);
	vec3 col = mix(grass, litter, smoothstep(0.58, 0.74, mid.g * 0.6 + macro.g * 0.45) * 0.75);
	// The baked normals point up, so take the slope from the surface itself.
	vec3 g = normalize(cross(dFdy(wp), dFdx(wp)));
	float slope = 1.0 - abs(g.y);
	col = mix(col, clay, smoothstep(0.035, 0.10, slope + (mid.r - 0.5) * 0.05) * 0.8);
	ALBEDO = col * mix(1.0, 0.6, wetness);
	ROUGHNESS = mix(0.95, 0.62, wetness);
	SPECULAR = 0.25;
	vec2 b = (fine.rg - 0.5) * 0.7 + (mid.rg - 0.5) * 0.2;
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(wn + vec3(b.x, 0.0, b.y)), 0.0)).xyz);
}
