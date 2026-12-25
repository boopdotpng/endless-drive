shader_type spatial;
render_mode shadows_disabled;
// Abstract spectrum screen on UV 0..1 (v grows downwards). Without music the bars drift on slow sines.
#include "music.gdshaderinc"
global uniform float night;
varying flat float seed;

float cover(float d, float f) { return clamp(0.5 - d / max(f, 1e-4), 0.0, 1.0); }

void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz;
	seed = fract(float(INSTANCE_ID) * 0.37 + length(MODEL_MATRIX[1].xyz) * 3.1 + o.y * 0.173);
}

void fragment() {
	vec2 uv = vec2(UV.x, 1.0 - UV.y);
	vec2 f = vec2(length(vec2(dFdx(uv.x), dFdy(uv.x))), length(vec2(dFdx(uv.y), dFdy(uv.y))));
	float t = TIME * 0.35 + seed * 40.0;
	vec3 ca = mix(vec3(1.0, 0.05, 0.42), vec3(0.45, 0.10, 1.0), 0.5 + 0.5 * sin(t * 0.21 + seed * 6.0));
	vec3 cb = mix(vec3(0.0, 0.62, 1.0), vec3(0.08, 0.16, 1.0), 0.5 + 0.5 * sin(t * 0.17 + seed * 9.0));
	ca = mix(ca, music_tint.rgb, 0.65 * music_active);
	const float BARS = 24.0;
	float bx = floor(uv.x * BARS);
	float cx = (bx + 0.5) / BARS;
	float idle = 0.30 + 0.16 * sin(t * 1.3 + bx * 0.55) + 0.12 * sin(t * 0.9 - bx * 0.93);
	float lvl = mix(idle, 0.06 + 0.86 * music_band(abs(cx * 2.0 - 1.0)), music_active);
	float bar = cover(abs(uv.x - cx) - 0.36 / BARS, f.x);
	// Mirrored about the centre line.
	float h = abs(uv.y - 0.5) * 2.0;
	bar *= cover(h - lvl * 0.92, f.y * 2.0);
	vec3 col = mix(cb, ca, clamp(h * 1.6, 0.0, 1.0)) * bar * (0.75 + 0.5 * h);
	// Backdrop: slow colour field and drifting rings.
	float r = length((uv - 0.5) * vec2(1.6, 1.0));
	float rings = 0.5 + 0.5 * sin(r * 26.0 - t * 2.2);
	col += (ca * 0.10 * smoothstep(0.75, 0.1, r) + cb * 0.07 * rings * smoothstep(0.08, 0.02, max(f.x, f.y))) * (1.0 - bar);
	// LED rows, only where they resolve.
	vec2 led = abs(fract(uv * vec2(192.0, 108.0)) - 0.5);
	col *= mix(1.0, 1.35 * step(max(led.x, led.y), 0.40), 1.0 - smoothstep(0.0015, 0.004, max(f.x, f.y)));
	float frame = cover(min(min(uv.x, 1.0 - uv.x), min(uv.y, 1.0 - uv.y)) - 0.012, max(f.x, f.y));
	ALBEDO = vec3(0.012);
	ROUGHNESS = 0.25;
	EMISSION = col * (1.0 - frame) * 2.0 * mix(0.55, 1.0, night) * mix(1.0, music_breathe(), 0.5);
}
