shader_type spatial;
// Steel, concrete, stone and fabric. COLOR rgb is sRGB. a = 0 unlit; up to 0.5 floodlit; above 0.5 a light strip. UV2 (roughness, metal).
#include "res://src/atmosphere/shaders/common.gdshaderinc"
#include "res://src/atmosphere/shaders/music.gdshaderinc"
varying vec3 lp;
varying vec3 ln;
void vertex() { lp = VERTEX; ln = NORMAL; }
void fragment() {
	vec3 c = pow(max(COLOR.rgb, vec3(0.0)), vec3(2.2));
	vec4 n = texture(noise_tex, lp.xz / 37.0 + lp.y / 53.0);
	// Grounded vertical contact AO so podiums, towers and bridges sit firmly in the light.
	float ao = mix(0.74, 1.0, smoothstep(0.0, 18.0, max(lp.y, 0.0)));
	vec3 base = c * (0.88 + 0.22 * n.g) * ao;
	ALBEDO = base;
	ROUGHNESS = clamp(UV2.x, 0.05, 1.0);
	METALLIC = clamp(UV2.y, 0.0, 1.0);
	float breathe = 1.0 + music_active * 0.40 * (music_bass - 0.4);
	float flood = min(COLOR.a, 0.5) * 2.0 * step(COLOR.a, 0.505);
	float strip = max(COLOR.a - 0.505, 0.0) * 2.0;
	// Warm amber key + twilight sapphire fill projectors keep sculpted silhouettes rich at night.
	vec3 nn = length(ln) > 1e-5 ? normalize(ln) : vec3(0.0, 1.0, 0.0);
	float key = pow(max(dot(nn, normalize(vec3(0.58, -0.34, 0.74))), 0.0), 1.15);
	float fill = pow(max(dot(nn, normalize(vec3(-0.80, -0.40, -0.45))), 0.0), 1.15);
	float under = max(-nn.y, 0.0);
	vec3 proj = vec3(0.18, 0.19, 0.24) + vec3(1.06, 0.92, 0.76) * 0.68 * key + vec3(0.78, 0.88, 1.06) * 0.52 * fill + vec3(1.0, 0.84, 0.64) * 0.28 * under;
	vec3 flood_e = c * proj * flood * (0.82 + 0.36 * n.r) * 3.1;
	// Smooth diagonal sweep (<0.05 Hz) across light strips: Ain Dubai rim, The Link, Frame aperture.
	float wave = 0.68 + 0.32 * sin(lp.y * 0.025 + lp.x * 0.018 - TIME * 0.30);
	vec3 strip_e = c * strip * 4.8 * wave * breathe;
	// Subtle warm golden-hour rim glint on polished metals (gold cladding, spires, Link truss).
	vec3 vn = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(nn, 0.0)).xyz);
	float fres = pow(max(1.0 - clamp(dot(vn, normalize(VIEW)), 0.0, 1.0), 0.0), 3.0);
	vec3 metal_sheen = c * vec3(1.0, 0.84, 0.58) * fres * METALLIC * 0.14 * (1.0 - night * 0.6);
	vec3 street = c * vec3(1.0, 0.72, 0.42) * 0.14 * night * exp(-max(lp.y, 0.0) / 28.0);
	EMISSION = clamp(night * (flood_e + strip_e) + street + metal_sheen, vec3(0.0), vec3(18.0));
}
