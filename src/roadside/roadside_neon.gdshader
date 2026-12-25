shader_type spatial;
render_mode cull_disabled;
// Lettering, tubes and bulbs of a roadside stop. CUSTOM0: kind (0 word, 1 tube, 2 bulb), health, phase.
#include "res://src/signs/neon_common.gdshaderinc"
#include "res://src/atmosphere/shaders/music.gdshaderinc"
uniform sampler2DArray words : filter_linear_mipmap_anisotropic, repeat_disable;
uniform float energy = 3.5;
varying flat vec4 k0;
varying flat vec4 tint;
varying float thin;

void vertex() {
	k0 = CUSTOM0;
	tint = COLOR;
	thin = 1.0;
	if (k0.x > 0.5) {
		// Far tubes grow to about a pixel and dim to match, so they never crawl.
		float dist = length((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
		float px = dist * 2.0 / (PROJECTION_MATRIX[1][1] * VIEWPORT_SIZE.y);
		if (PROJECTION_MATRIX[1][1] < 0.0) { px = -px; }
		float r = max(UV2.y, px * (k0.x > 1.5 ? 1.1 : 0.75));
		VERTEX += NORMAL * (r - UV2.y);
		thin = sqrt(UV2.y / r);
	}
}

void fragment() {
	vec3 col = pow(tint.rgb, vec3(2.2));
	float day = mix(0.05 + 0.45 * tint.a, 1.0, night);
	float lit = neon_level(k0.y, k0.z, TIME) * day * mix(1.0, music_breathe(), 0.5);
	vec3 glass = mix(vec3(0.42), col, 0.35) * 0.5;
	if (k0.x < 0.5) {
		float em = UV2.y;
		// LAYER is 512x64 at 40 px/em: UV.x spans 12.8 em, UV.y spans 1.6 em.
		vec2 uv_m = UV * vec2(512.0 / 40.0, 64.0 / 40.0) * em;
		float raw_px = mix(max(length(dFdx(uv_m)), length(dFdy(uv_m))), min(length(dFdx(uv_m)), length(dFdy(uv_m))), 0.5);
		float px = min(raw_px, 0.052 * em);
		float d = textureLod(words, vec3(UV, UV2.x), 0.0).r * 0.20 * em;
		vec4 t = neon_tube(d, max(0.024 * em, 0.013), px);
		float far_dim = clamp(0.060 * em / max(raw_px, 0.001), 0.35, 1.0);
		ALBEDO = glass * (0.4 + 0.6 * t.y);
		EMISSION = neon_color(col, t.z) * energy * lit * t.w * far_dim;
		ALPHA = t.x;
		ALPHA_SCISSOR_THRESHOLD = 0.45;
	} else {
		float core = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
		if (!FRONT_FACING) { core = 0.4; }
		float on = lit;
		vec3 c = neon_color(col, smoothstep(0.45, 1.0, core));
		if (k0.x > 1.5) {
			// Slow chase: each bulb swells for about a third of a 1.7 s round.
			float w = 0.5 + 0.5 * cos(6.28318 * (TIME * 0.6 - k0.z));
			on = day * mix(1.0, 0.22 + 1.1 * w * w, UV.x);
			c = mix(col, vec3(1.0), 0.35) * 1.7;
		} else {
			on *= UV.y;
		}
		ALBEDO = glass;
		EMISSION = c * energy * 0.85 * on * thin;
	}
	ROUGHNESS = 0.15;
}
