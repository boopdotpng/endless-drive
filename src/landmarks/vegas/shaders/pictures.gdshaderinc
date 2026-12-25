// Original abstract pictures for the screens and the sphere.
global uniform float night;
// Lamps pierce haze better than walls do; this gives back part of what the fog takes at night.
float pierce(vec3 view_pos) { return mix(1.0, min(exp(max(length(view_pos) - 250.0, 0.0) / 1700.0), 12.0), night); }
#include "res://src/atmosphere/shaders/music.gdshaderinc"
uniform sampler2D noise_tex : filter_linear_mipmap_anisotropic, repeat_enable;
float fbm(vec2 p) { return textureLod(noise_tex, p * 0.25, 0.0).r * 0.6 + textureLod(noise_tex, p * 0.61 + 0.37, 0.0).r * 0.4; }
vec3 hue3(float h) { return clamp(abs(fract(h + vec3(0.0, 0.667, 0.333)) * 6.0 - 3.0) - 1.0, 0.0, 1.0); }
vec3 ramp(float x, vec3 a, vec3 b, vec3 c) { return x < 0.5 ? mix(a, b, x * 2.0) : mix(b, c, x * 2.0 - 1.0); }
float edge(float d, float w, float f) { return clamp((w - abs(d)) / max(f, 1e-3) + 0.5, 0.0, 1.0); }

vec3 pic_curtain(vec2 p, float t) { // Folded light.
	float x = p.x * 0.7 + 0.25 * sin(p.y * 1.3 + t * 0.21);
	float f = fbm(vec2(x * 1.7 + t * 0.03, p.y * 0.18 + t * 0.02));
	float g = fbm(vec2(x * 3.1 - t * 0.02, p.y * 0.10 + 3.0));
	float v = smoothstep(0.25, 0.8, f) * (0.5 + g);
	return ramp(clamp(f * 1.4 - 0.15 + 0.1 * p.y, 0.0, 1.0), vec3(0.01, 0.02, 0.10), vec3(0.02, 0.55, 0.50), vec3(0.85, 0.20, 0.80)) * (0.25 + 1.2 * v);
}
vec3 pic_dunes(vec2 p, float t, float f) { // Dunes under a big sun.
	vec3 c = mix(vec3(1.0, 0.32, 0.12), vec3(0.16, 0.03, 0.26), smoothstep(-0.2, 1.0, p.y));
	float sun = length(p - vec2(0.3 * sin(t * 0.03), 0.18));
	c = mix(c, vec3(1.0, 0.72, 0.22), 1.0 - smoothstep(0.42, 0.42 + f * 2.0 + 0.01, sun));
	for (float i = 0.0; i < 4.0; i++) {
		float h = -0.12 - i * 0.22 + 0.16 * sin(p.x * (1.4 - i * 0.2) + i * 2.1 + t * 0.05 * (i + 1.0)) + 0.05 * sin(p.x * 3.7 + i);
		float k = smoothstep(f + 0.01, 0.0, p.y - h);
		c = mix(c, mix(vec3(0.80, 0.16, 0.22), vec3(0.06, 0.01, 0.12), i / 3.0) * (0.75 + 0.8 * smoothstep(-0.25, 0.0, p.y - h)), k);
	}
	return c;
}
vec3 pic_petals(vec2 p, float t) { // A slow bloom.
	float r = length(p) + 1e-3;
	float a = atan(p.y, length(p) > 1e-5 ? p.x : 1.0);
	vec3 c = vec3(0.02, 0.0, 0.05);
	for (float i = 0.0; i < 5.0; i++) {
		float s = 0.35 + i * 0.33 + 0.08 * sin(t * 0.25 - i);
		float edge_r = s * (0.72 + 0.28 * cos(a * (5.0 + i) + t * 0.08 * (mod(i, 2.0) * 2.0 - 1.0) + i));
		float k = smoothstep(edge_r + 0.03, edge_r - 0.03, r);
		c = mix(c, hue3(0.90 + i * 0.045 + 0.02 * sin(t * 0.1)) * mix(0.25, 1.0, r / s), k * (1.0 - step(0.5, 0.0)) * (i == 0.0 ? 1.0 : smoothstep(edge_r * 0.45, edge_r, r)));
	}
	return c;
}
vec3 pic_ink(vec2 p, float t) { // Marbled ink.
	vec2 q = vec2(fbm(p * 0.5 + t * 0.012), fbm(p * 0.5 + 5.0 - t * 0.010));
	float v = fbm(p * 0.6 + q * 1.8);
	float w = fbm(p * 0.6 + q * 1.8 + 0.05);
	vec3 c = ramp(smoothstep(0.2, 0.8, v), vec3(0.02, 0.06, 0.30), vec3(0.0, 0.62, 0.86), vec3(1.0, 0.80, 0.45));
	return c * (0.55 + 5.0 * clamp(w - v + 0.1, 0.0, 0.25));
}
vec3 pic_bars(vec2 p, float t, float asp, float f) { // Level meter mountains.
	vec3 c = vec3(0.01, 0.01, 0.03);
	for (float i = 0.0; i < 5.0; i++) {
		float x = p.x / max(asp, 0.05) * 0.5 + 0.5 + i * 0.13;
		float idle = 0.35 + 0.25 * sin(x * 7.0 + t * 0.4 + i * 1.7) + 0.12 * sin(x * 17.0 - t * 0.3);
		float lvl = mix(idle, 0.1 + 0.9 * music_band(abs(fract(x) * 2.0 - 1.0)), music_active);
		float h = -0.85 + i * 0.22 + lvl * 0.75;
		vec3 k = mix(hue3(0.55 + i * 0.09), music_tint.rgb, 0.4 * music_active);
		c = mix(c, k * 0.10, smoothstep(f, -f, p.y - h));
		c += k * edge(p.y - h, 0.016, f) * 1.2 + k * 0.25 * exp(-abs(p.y - h) * 9.0);
	}
	return c;
}
vec3 pic_rings(vec2 p, float t, float f) { // Broad soft rings of two colours meeting. Low contrast on purpose: no fine stripes.
	vec2 a = p - vec2(0.55 * sin(t * 0.07), 0.25 * cos(t * 0.09));
	vec2 b = p + vec2(0.60 * cos(t * 0.05), 0.22 * sin(t * 0.08));
	float wa = 0.5 + 0.5 * sin(length(a) * 5.0 - t * 0.5);
	float wb = 0.5 + 0.5 * sin(length(b) * 4.0 + t * 0.4);
	vec3 c = mix(vec3(0.55, 0.04, 0.20), vec3(1.0, 0.36, 0.16), wa * wa);
	return mix(c, mix(vec3(0.06, 0.10, 0.55), vec3(0.35, 0.10, 0.75), wa), wb * 0.85);
}
vec3 pic_embers(vec2 p, float t) { // Red heat, slowly rising.
	float v = fbm(vec2(p.x * 0.9, p.y * 0.5 - t * 0.05) + 0.3 * fbm(p * 0.7 + t * 0.02));
	return ramp(smoothstep(0.25, 0.85, v), vec3(0.10, 0.0, 0.01), vec3(0.95, 0.03, 0.03), vec3(1.0, 0.45, 0.10)) * (0.6 + 0.6 * v);
}
vec3 pic_orbs(vec2 p, float t, float asp) { // Drifting lanterns.
	vec3 c = mix(vec3(0.01, 0.02, 0.08), vec3(0.10, 0.01, 0.14), 0.5 + 0.5 * p.y);
	for (float i = 0.0; i < 9.0; i++) {
		vec2 o = vec2((fract(i * 0.377 + t * 0.008 * (1.0 + mod(i, 3.0))) * 2.4 - 1.2) * asp, sin(i * 2.3 + t * 0.11) * 0.75);
		float r = 0.16 + 0.12 * fract(i * 0.71);
		float d = length(p - o) / r;
		c += hue3(i * 0.13 + 0.05) * (exp(-d * d * 1.2) * 0.9 + 0.35 * smoothstep(1.05, 0.95, d) * smoothstep(0.7, 1.0, d));
	}
	return c;
}
vec3 picture(vec2 p, float asp, float i, float f) {
	float t = TIME;
	int k = int(mod(i, 8.0));
	if (k == 0) { return pic_curtain(p, t); }
	if (k == 1) { return pic_dunes(p, t, f); }
	if (k == 2) { return pic_petals(p, t); }
	if (k == 3) { return pic_ink(p, t); }
	if (k == 4) { return pic_bars(p, t, asp, f); }
	if (k == 5) { return pic_rings(p, t, f); }
	if (k == 6) { return pic_embers(p, t); }
	return pic_orbs(p, t, asp);
}
// Channels 0..7 run through every picture with 4 s dissolves; 8 + n always shows picture n.
vec3 channel(vec2 p, float asp, float ch, float f) {
	if (ch > 7.5) { return picture(p, asp, ch - 8.0, f); }
	float s = TIME / 26.0 + ch * 0.37;
	float n = floor(s) * 3.0 + ch;
	float k = smoothstep(0.84, 1.0, fract(s));
	vec3 c = picture(p, asp, n, f);
	if (k > 0.0) { c = mix(c, picture(p, asp, n + 3.0, f), k); }
	return c;
}
