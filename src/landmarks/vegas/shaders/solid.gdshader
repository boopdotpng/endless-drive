shader_type spatial;
// Stone, steel, stucco, tile. COLOR rgb is sRGB; a: 0 unlit, up to 0.5 floodlit from below, above 0.5 self-lit. UV2 (roughness, metal).
#include "res://src/atmosphere/shaders/common.gdshaderinc"
#include "res://src/atmosphere/shaders/music.gdshaderinc"
varying vec3 lp;
varying vec3 ln;
void vertex() { lp = VERTEX; ln = NORMAL; }
void fragment() {
	vec3 c = pow(max(COLOR.rgb, vec3(0.0)), vec3(2.2));
	vec4 n = texture(noise_tex, lp.xz / 37.0 + lp.y / 53.0);
	float ao = mix(0.74, 1.0, smoothstep(0.0, 14.0, max(lp.y, 0.0)));
	vec3 b = c * (0.86 + 0.26 * n.g) * ao;
	ALBEDO = b;
	ROUGHNESS = clamp(UV2.x, 0.05, 1.0);
	METALLIC = clamp(UV2.y, 0.0, 1.0);
	float flood = min(COLOR.a, 0.5) * 2.0 * step(COLOR.a, 0.505);
	float strip = max(COLOR.a - 0.505, 0.0) * 2.0;
	// Warm amber key + twilight violet-blue fill projectors keep sculpted forms rich at dusk and night.
	vec3 q = length(ln) > 1e-5 ? normalize(ln) : vec3(0.0, 1.0, 0.0);
	float d1 = max(dot(q, normalize(vec3(0.70, -0.32, 0.64))), 0.0);
	float d2 = max(dot(q, normalize(vec3(-0.80, -0.36, -0.48))), 0.0);
	vec3 side_col = vec3(0.18, 0.16, 0.24) + vec3(1.12, 0.90, 0.66) * 1.15 * d1 + vec3(0.78, 0.78, 1.08) * 0.82 * d2 + vec3(1.0, 0.80, 0.55) * 0.18 * max(-q.y, 0.0);
	vec3 vn = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(q, 0.0)).xyz);
	float f1 = max(1.0 - clamp(dot(vn, normalize(VIEW)), 0.0, 1.0), 0.0);
	float fres = f1 * f1 * f1;
	vec3 sheen = b * vec3(1.0, 0.80, 0.52) * fres * METALLIC * 0.14 * (1.0 - night * 0.6);
	vec3 em = b * night * (flood * 1.15 * side_col + strip * 5.8 * mix(1.0, music_breathe(), 0.5))
		+ b * vec3(1.0, 0.62, 0.36) * 0.20 * night * exp(-max(lp.y, 0.0) / 16.0) * max(1.0 - q.y, 0.15)
		+ sheen;
	EMISSION = any(isnan(em)) || any(isinf(em)) ? vec3(0.0) : clamp(em, vec3(0.0), vec3(18.0));
}
