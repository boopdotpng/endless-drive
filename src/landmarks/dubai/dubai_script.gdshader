shader_type spatial;
// Brushed steel skin cut by flowing window strokes: an invented pattern, not letters. UV metres on the skin.
#include "res://src/atmosphere/shaders/common.gdshaderinc"
#include "res://src/atmosphere/shaders/music.gdshaderinc"
float stroke(float d, float w, float f) { return clamp((w - abs(d)) / f + 0.5, 0.0, 1.0) * smoothstep(0.0, 0.012, w); }
// One flowing line of marks, 1 unit tall: tapered sweeps, thick-bottomed crescents, tall leaning stems and diamonds.
float line_marks(vec2 p, float row, float f) {
	float m = 0.0;
	float c = floor(p.x + row * 0.43);
	for (float i = -1.0; i < 1.5; i += 1.0) {
		vec3 h = hash32(vec2(c + i, row * 7.0 + 2.0));
		vec3 g = hash32(vec2(c + i, row * 7.0 + 53.0));
		vec2 o = vec2(p.x + row * 0.43 - (c + i + 0.5), p.y);
		float b = 0.26 + 0.16 * h.x;
		// Long sweep, thick in the middle.
		float t = o.x / (0.50 + 0.20 * h.y);
		float bow = (h.z - 0.5) * 0.40;
		m = max(m, stroke(o.y - b - bow * (t * t - 0.5), 0.085 * sqrt(max(1.0 - t * t, 0.0)) * (0.7 + 0.5 * g.x), f) * step(abs(t), 1.0));
		// Crescent.
		float r = 0.17 + 0.09 * g.y;
		vec2 q = o - vec2((g.z - 0.5) * 0.7, b + (h.y > 0.5 ? r : -0.02));
		float w = 0.085 * clamp(0.55 - 0.75 * q.y / r + 0.3 * (h.x - 0.5) * q.x / r, 0.0, 1.0);
		m = max(m, stroke(length(q) - r, w, f));
		// Stem.
		if (h.z > 0.35) {
			float sx = (g.x - 0.5) * 0.8;
			float u = clamp((o.y - b) / (0.40 + 0.25 * h.x), 0.0, 1.0);
			m = max(m, stroke(o.x - sx - 0.12 * u * u, 0.065 * (0.35 + 0.65 * u) , f) * step(b - 0.02, o.y) * step(o.y, b + 0.40 + 0.25 * h.x));
		}
		vec2 k = abs(o - vec2((g.y - 0.5) * 0.9, h.y > 0.4 ? b + 0.50 : b - 0.20));
		m = max(m, clamp((0.068 - k.x - k.y) / f + 0.5, 0.0, 1.0));
	}
	return m;
}
void fragment() {
	vec2 p = UV / vec2(11.0, 9.4);
	p.y += 0.12 * sin(p.x * 0.9) + 0.05 * sin(p.x * 2.1 + 1.0);
	float f = max(max(fwidth(p.x), fwidth(p.y)), 1e-3);
	float row = floor(p.y);
	float m = max(line_marks(vec2(p.x, p.y - row), row, f), line_marks(vec2(p.x, p.y - row + 1.0), row - 1.0, f));
	m = mix(m, 0.34, smoothstep(0.10, 0.45, f));
	vec2 panel = UV / vec2(4.2, 2.6);
	float pf = max(fwidth(panel.x), fwidth(panel.y));
	float seam = max(pulse_aa(panel.x, 1.0, 0.012, pf), pulse_aa(panel.y, 1.0, 0.016, pf));
	float ndv = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float fres = pow(max(1.0 - ndv, 0.0), 2.8);
	vec3 steel = mix(vec3(0.68, 0.67, 0.66), vec3(0.84, 0.74, 0.60), fres * (1.0 - night * 0.6)) * (1.0 - 0.32 * seam);
	ALBEDO = mix(steel, vec3(0.05, 0.07, 0.09), m);
	METALLIC = mix(0.92, 0.5, m);
	ROUGHNESS = mix(0.22, 0.08, m);
	float breathe = 1.0 + music_active * 0.35 * (music_bass - 0.4);
	float flow = 0.85 + 0.15 * sin(UV.x * 0.08 - TIME * 0.28);
	vec3 script_col = mix(vec3(1.0, 0.92, 0.78), vec3(0.88, 0.96, 1.0), 0.35);
	EMISSION = clamp(script_col * m * 2.1 * flow * night * breathe + vec3(0.05, 0.05, 0.065) * night + vec3(0.10, 0.08, 0.05) * fres * (1.0 - night * 0.5), vec3(0.0), vec3(14.0));
}
