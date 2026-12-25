shader_type spatial;
// Terrain from about 7 km to 98 km: a snapped grid lifted by a regional height map, so every ridge is the real one.
#include "mountain.gdshaderinc"
global uniform float night;
uniform sampler2D heights : filter_linear, repeat_disable;
uniform vec4 h_rect;                     // scene xz of the corner, 1 / size
uniform vec2 h_texel;
uniform vec2 focus;
uniform float fir_line = 1640.0;
varying vec3 wp;

float height(vec2 xz) { return textureLod(heights, (xz - h_rect.xy) * h_rect.zw, 0.0).r; }

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float d = distance(w.xz, focus);
	w.y = height(w.xz) + 14.0;
	w.y -= mix(70.0, 0.0, smoothstep(10500.0, 15500.0, d));   // stays under the detailed tiles
	w.y -= d * d / 14700000.0;                                 // the Earth curves away, less refraction
	wp = w;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(w, 1.0)).xyz;
}

void fragment() {
	vec2 e = vec2(150.0, 0.0);
	vec2 g = vec2(height(wp.xz - e.xy) - height(wp.xz + e.xy), height(wp.xz - e.yx) - height(wp.xz + e.yx)) / 300.0;
	vec3 n = normalize(vec3(g.x * 1.25, 1.0, g.y * 1.25));
	vec2 m = map_xz(wp.xz);
	vec4 a = texture(mist_noise, m / 1024.0);
	vec4 b = texture(mist_noise, m / 4096.0);
	float s = season_at(wp.y);
	float fir = smoothstep(fir_line - 60.0, fir_line + 90.0, wp.y + (b.r - 0.5) * 240.0);
	vec3 col = canopy_color(clamp(b.g * 0.4 + a.r * 0.8 - 0.1, 0.0, 1.0), fir, s) * (0.5 + 0.35 * a.b);
	// Fields and towns on the valley floors.
	float lift = wp.y - valley_floor(wp.xz);
	float flat_g = 1.0 - smoothstep(0.05, 0.16, length(g));
	float field = smoothstep(0.42, 0.55, a.b * 0.6 + b.a * 0.5) * flat_g * smoothstep(260.0, 90.0, lift);
	col = mix(col, mix(vec3(0.10, 0.13, 0.04), vec3(0.20, 0.17, 0.08), smoothstep(0.5, 1.6, s)), field);
	ALBEDO = col;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	vec4 air = aerial(wp, CAMERA_POSITION_WORLD);
	FOG = air;
	// A few warm points far below at night; never enough to wash out the stars.
	if (night > 0.05) {
		vec2 c = floor(m / 256.0);
		vec3 h = fract(sin(vec3(dot(mod(c, 32.0), vec2(127.1, 311.7)), dot(mod(c, 32.0), vec2(269.5, 183.3)), dot(mod(c, 32.0), vec2(419.2, 371.9)))) * 43758.5);
		float px = max(length(fwidth(m)), 1.0);
		float dd = length(m - (c + 0.2 + 0.6 * h.xy) * 256.0);
		float town = smoothstep(0.55, 0.75, b.b) * 0.42 + 0.03;
		float lamp = exp(-dd * dd / (px * px * 0.9 + 60.0)) * step(h.z, town) * smoothstep(300.0, 80.0, lift) * flat_g;
		EMISSION = mix(vec3(1.0, 0.55, 0.22), vec3(1.0, 0.85, 0.65), h.x) * lamp * night * 9.0 * (1.0 - air.a * 0.5);
	}
}
