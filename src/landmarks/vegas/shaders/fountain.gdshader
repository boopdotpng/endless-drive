shader_type spatial;
render_mode blend_mix, unshaded, depth_draw_never, cull_disabled, shadows_disabled;
// Water jets of the lake show. VERTEX nozzle; UV (-1..1 across, 0..1 up); UV2 (place along the arc 0..1, kind: 0 line, 1 ring, 2 cannon).
// The choreography is slow swells and travelling waves. The music lifts it gently.
global uniform float night;
#include "res://src/atmosphere/shaders/music.gdshaderinc"
uniform sampler2D noise_tex : filter_linear_mipmap_anisotropic, repeat_enable;
varying vec2 uv;
varying float power;
varying flat float sd;
void vertex() {
	float s = UV2.x;
	float t = TIME;
	float act = fract(t / 75.0);                       // One piece lasts 75 s, then the lake rests a moment.
	float show = smoothstep(0.0, 0.06, act) * (1.0 - smoothstep(0.90, 0.97, act));
	float wave = 0.5 + 0.5 * sin(s * 12.566 - t * 0.55);
	float wide = 0.5 + 0.5 * sin(abs(s - 0.5) * 9.0 - t * 0.33);
	float mixk = smoothstep(0.35, 0.65, 0.5 + 0.5 * sin(t * 0.085));
	float h = mix(wave * wave, wide, mixk);
	float beat = mix(0.6, 0.25 + 1.0 * music_band(abs(s * 2.0 - 1.0)), music_active);
	float height = UV2.y < 0.5 ? 7.5 + 27.0 * h * (0.55 + beat * 0.6) : (UV2.y < 1.5 ? 5.5 + 18.0 * (0.5 + 0.5 * sin(t * 0.4 + s * 6.2832)) : 24.0 + 50.0 * pow(max(h, 0.0), 1.5) * (0.4 + 0.8 * beat));
	height *= show;
	power = show;
	float sway = UV2.y < 0.5 ? sin(t * 0.65 + s * 9.0) * 0.16 : (UV2.y < 1.5 ? 0.24 : 0.0);
	vec3 p = VERTEX;
	vec3 lean = NORMAL * sway * height * UV.y * (1.0 + UV.y * 0.6);
	vec3 cam = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
	vec3 to_cam = cam - p;
	to_cam.y = 0.0;
	float tc_len = length(to_cam);
	vec3 side = tc_len > 1e-4 ? normalize(cross(vec3(0.0, 1.0, 0.0), to_cam / tc_len)) : vec3(1.0, 0.0, 0.0);
	float w = (0.32 + height * 0.038 * (0.30 + 1.45 * UV.y)) * (UV2.y > 1.5 ? 1.28 : 1.0);
	VERTEX = p + lean + side * UV.x * w + vec3(0.0, UV.y * height * 1.06, 0.0);
	uv = UV;
	sd = s * 37.0 + UV2.y * 5.0;
}
void fragment() {
	float x = abs(uv.x);
	vec2 q = vec2(uv.x * 0.30 + sd, uv.y * 0.58 - TIME * 0.36);
	float n = texture(noise_tex, q).r * 0.58 + texture(noise_tex, q * 2.4 + 0.4).r * 0.42;
	float core = exp(-x * x * mix(9.5, 2.8, uv.y));
	float mist = exp(-x * x * 1.8) * 0.28 * smoothstep(0.15, 0.85, uv.y);
	float a = (core + mist) * smoothstep(0.14, 0.72, n + 0.34 * (1.0 - uv.y)) * (1.0 - smoothstep(0.80, 1.0, uv.y + 0.16 * n)) * (1.0 - smoothstep(0.72, 1.0, x));
	// Sunlit golden-champagne water spray by day/golden hour; warm golden underwater floodlights rising into pearlescent mist at night.
	vec3 day = mix(vec3(0.96, 0.88, 0.78), vec3(0.98, 0.94, 0.88), uv.y) * (0.85 + 0.25 * n);
	vec3 base_gold = vec3(1.0, 0.76, 0.42);
	vec3 tip_pearl = vec3(1.0, 0.92, 0.78);
	vec3 lamp = mix(base_gold, tip_pearl, smoothstep(0.1, 0.8, uv.y)) * (0.28 + 1.65 * exp(-uv.y * 2.0)) * mix(1.0, music_breathe(), 0.45);
	ALBEDO = mix(day, lamp, night);
	ALPHA = clamp(a * power * 0.62, 0.0, 0.85);
}
