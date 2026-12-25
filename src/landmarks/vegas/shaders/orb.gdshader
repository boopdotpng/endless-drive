shader_type spatial;
// The great LED ball: the whole skin is one picture. NORMAL doubles as the direction from the centre.
// Original pictures: a banded world, a blooming flower, contour hills, a lantern sky, a music tide. 40 s each with 6 s dissolves.
#include "pictures.gdshaderinc"
varying vec3 dir;
varying vec3 at;
void vertex() { dir = NORMAL; at = VERTEX; }
float safe_atan(float y, float x) { return atan(y, abs(x) + abs(y) > 1e-5 ? x : 1.0); }
float n3(vec3 d, float s) { // Noise on the ball without a seam.
	vec3 a = abs(d);
	vec3 w = a * a * a * a;
	w /= max(w.x + w.y + w.z, 1e-5);
	return textureLod(noise_tex, d.yz * s, 0.0).r * w.x + textureLod(noise_tex, d.xz * s + 0.3, 0.0).r * w.y + textureLod(noise_tex, d.xy * s + 0.6, 0.0).r * w.z;
}
vec3 spin(vec3 d, float a) { float c = cos(a), s = sin(a); return vec3(d.x * c - d.z * s, d.y, d.x * s + d.z * c); }
vec3 ball(int k, vec3 d0, float f) {
	float t = TIME;
	if (k == 0) { // Banded world with slow storms.
		vec3 d = spin(d0, t * 0.05);
		float lat = d.y + 0.10 * (n3(d, 0.7) - 0.5) + 0.05 * (n3(spin(d, t * 0.01), 1.9) - 0.5);
		float b = 0.5 + 0.5 * sin(lat * 17.0);
		vec3 c = mix(vec3(0.95, 0.42, 0.13), vec3(0.98, 0.86, 0.62), b);
		c = mix(c, vec3(0.55, 0.10, 0.16), smoothstep(0.55, 0.75, 0.5 + 0.5 * sin(lat * 6.0 + 2.0)) * 0.8);
		vec3 o = normalize(vec3(0.7, -0.28, 0.65));
		float st = length((d - o) * vec3(1.0, 1.9, 1.0));
		c = mix(c, mix(vec3(1.0, 0.16, 0.06), vec3(1.0, 0.75, 0.5), 0.5 + 0.5 * sin(st * 26.0 + 2.0 * safe_atan(d.y - o.y, d.x - o.x) - t * 0.25)), smoothstep(0.30, 0.22, st));
		return c * (0.60 + 0.80 * textureLod(noise_tex, vec2(safe_atan(d.z, d.x) / 6.2832 * 2.0, d.y * 2.7), 0.0).r);
	} else if (k == 1) { // Flower opening from the crown.
		float lat = acos(clamp(d0.y, -1.0, 1.0));
		float lon = safe_atan(d0.z, d0.x);
		vec3 c = vec3(0.05, 0.0, 0.10);
		for (float i = 5.0; i >= 0.0; i--) {
			float s = 0.35 + i * 0.42 + 0.10 * sin(t * 0.18 - i * 0.7);
			float e = max(s * (0.80 + 0.20 * cos(lon * 9.0 + i * 3.1416 + t * 0.03)), 1e-3);
			float m = smoothstep(e + 0.02 + f, e - f, lat);
			vec3 p = mix(hue3(0.80 + i * 0.035), vec3(1.0, 0.85, 0.35), smoothstep(0.7, 0.1, lat / e) * 0.6);
			c = mix(c, p * (0.25 + 0.85 * smoothstep(0.3, 1.0, lat / e)), m);
		}
		return c;
	} else if (k == 2) { // Contour hills of light.
		vec3 d = spin(d0, -t * 0.03);
		float h = n3(d, 0.55) + 0.35 * n3(d, 1.3) + t * 0.006;
		float l = fract(h * 11.0);
		float w = clamp(fwidth(h) * 11.0, 0.001, 0.5);
		float line = 1.0 - smoothstep(0.07, 0.07 + w * 1.5, min(l, 1.0 - l));
		vec3 c = ramp(fract(h * 1.7), vec3(0.0, 0.85, 0.75), vec3(0.35, 0.20, 1.0), vec3(0.0, 0.85, 0.75));
		return c * (0.16 + mix(1.1 * line, 0.35, smoothstep(0.25, 0.5, w)));
	} else if (k == 3) { // Lantern sky: drifting warm discs on blue.
		vec3 c = mix(vec3(0.03, 0.05, 0.24), vec3(0.02, 0.18, 0.34), 0.5 - 0.5 * d0.y);
		for (float i = 0.0; i < 16.0; i++) {
			float y = clamp(fract(i * 0.618 + t * 0.006) * 2.0 - 1.0, -0.999, 0.999);
			float a = i * 2.4 + t * 0.02;
			float sr = sqrt(max(1.0 - y * y, 0.0));
			vec3 o = vec3(cos(a) * sr, y, sin(a) * sr);
			float q = distance(d0, o) / (0.13 + 0.09 * fract(i * 0.31));
			c += mix(vec3(1.0, 0.45, 0.10), vec3(1.0, 0.18, 0.40), fract(i * 0.47)) * (exp(-q * q) + 0.5 * smoothstep(1.0 + f * 6.0, 0.9, q));
		}
		return c;
	}
	// Tide: bands of the spectrum wrap the ball; with no music it breathes by itself.
	float lon = safe_atan(d0.z, d0.x) / 6.2832 + 0.5;
	float seg = abs(fract(lon * 3.0 + t * 0.004) * 2.0 - 1.0);
	float idle = 0.45 + 0.20 * sin(seg * 9.0 + t * 0.35) + 0.10 * sin(seg * 21.0 - t * 0.27);
	float lvl = mix(idle, 0.12 + 0.86 * music_band(seg), music_active);
	float y = d0.y * 0.5 + 0.5;
	vec3 k2 = mix(ramp(y, vec3(0.05, 0.10, 1.0), vec3(0.85, 0.05, 0.75), vec3(1.0, 0.65, 0.20)), music_tint.rgb, 0.4 * music_active);
	return k2 * (0.10 + 0.95 * smoothstep(0.03 + f, -0.03, y - lvl) + 0.6 * exp(-abs(y - lvl) * 22.0));
}
void fragment() {
	vec3 d = length(dir) > 1e-5 ? normalize(dir) : vec3(0.0, 1.0, 0.0);
	float f = fwidth(d.y) + fwidth(d.x);
	float s = TIME / 40.0;
	int k = int(mod(floor(s), 5.0));
	vec3 c = ball(k, d, f);
	float m = smoothstep(0.85, 1.0, fract(s));
	if (m > 0.0) { c = mix(c, ball((k + 1) % 5, d, f), m); }
	// Lamp pucks every 0.23 m, seen only from the street below.
	vec2 uv = vec2(safe_atan(d.z, d.x) * 78.0 * sqrt(max(1.0 - d.y * d.y, 0.02)), at.y) / 0.23;
	float px = max(length(fwidth(at)), 0.001) / 0.23;
	float dots = 1.0 - smoothstep(0.15, 0.45, px);
	c *= mix(1.0, 2.6 * (1.0 - smoothstep(0.20, 0.34, length(fract(uv) - 0.5))), dots * 0.8);
	ALBEDO = vec3(0.02);
	ROUGHNESS = 0.4;
	vec3 em = pow(max(c, vec3(0.0)), vec3(1.9)) * mix(1.1, 1.35, night) * pierce(VERTEX) * mix(1.0, music_breathe(), 0.5);
	EMISSION = any(isnan(em)) || any(isinf(em)) ? vec3(0.0) : clamp(em, vec3(0.0), vec3(18.0));
}
