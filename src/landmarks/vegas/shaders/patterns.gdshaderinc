// Bulb patterns. All of them are waves: no pattern switches a whole field, none passes 2.2 Hz at any one lamp.
global uniform float night;
// Lamps pierce haze better than walls do; this gives back part of what the fog takes at night.
float pierce(vec3 view_pos) { return mix(1.0, min(exp(max(length(view_pos) - 250.0, 0.0) / 1700.0), 12.0), night); }
#include "res://src/atmosphere/shaders/music.gdshaderinc"
uniform vec4 pat[32]; // two per preset: (kind, cycles per second, wavelength in lamps, duty), (second colour rgb, amount left when off)
float hash12(vec2 p) { vec3 q = fract(vec3(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
float pint(float x, float w) { float k = floor(x); return k * w + min(x - k, w); }
// Soft box pulse train of period 1, filtered over f: tends to its mean when a wave is smaller than a pixel.
float wave_aa(float x, float w, float f) {
	f = max(f, 1e-3);
	x = fract(x);
	return clamp((pint(x + 0.5 * f, w) - pint(x - 0.5 * f, w)) / f, 0.0, 1.0);
}
// x: level of the lamp 0..1, y: share of the second colour. p phase in lamps, dp its pixel footprint, id lamp, len run length (fill).
vec2 lamp_level(int preset, float p, float dp, vec2 id, float detail) {
	vec4 a = pat[preset * 2];
	float off = pat[preset * 2 + 1].a;
	int kind = int(a.x);
	float lam = max(a.z, 1.0);
	float t = TIME * a.y;
	float s = p / lam - t;
	float ds = dp / lam;
	if (kind == 1) { // Chase: a soft-edged train of lit lamps.
		return vec2(mix(off, 1.0, wave_aa(s, a.w, max(ds, 0.30))), 0.0);
	} else if (kind == 2) { // Ripple: a slow swell.
		float m = (0.5 + 0.5 * sin(s * 6.2832)) ;
		return vec2(mix(off, 1.0, mix(m, 0.5, smoothstep(0.3, 1.0, ds))), 0.0);
	} else if (kind == 3) { // Sparkle: each lamp swells on its own, about once in four seconds.
		float h = hash12(id);
		float q = fract(t * (0.8 + 0.4 * h) + h * 17.0);
		float m = smoothstep(0.0, 0.16, q) * (1.0 - smoothstep(0.24, 0.55, q));
		return vec2(mix(off, 1.0, mix(a.w, m * 1.6, detail)), 0.0);
	} else if (kind == 4) { // Fill: lamps light one after another along the run, hold, then empty the same way.
		float q = fract(t) * 2.6;
		float x = p / lam;
		float up = smoothstep(-0.04, 0.04, q - x);
		float down = smoothstep(-0.04, 0.04, q - 1.5 - x);
		return vec2(mix(off, 1.0, up - down), 0.0);
	} else if (kind == 5) { // Two colours changing places as a travelling wave.
		return vec2(1.0, wave_aa(s, a.w, max(ds, 0.35)));
	} else if (kind == 7) { // Poses of a moving figure: each swells in as the last one fades.
		return vec2(mix(off, 1.0, smoothstep(0.35, 0.85, 0.5 + 0.5 * sin(s * 6.2832))), 0.0);
	} else if (kind == 6) { // Level meter: follows the spectrum, breathes slowly without music.
		float idle = 0.55 + 0.35 * sin(TIME * 0.7 + id.x * 0.35);
		float lvl = mix(idle, 0.1 + 0.9 * music_band(fract(id.x / 16.0)), music_active);
		return vec2(mix(off, 1.0, 1.0 - smoothstep(lvl - 0.05, lvl + 0.05, p / lam)), clamp(p / lam, 0.0, 1.0));
	}
	return vec2(1.0, 0.0);
}
