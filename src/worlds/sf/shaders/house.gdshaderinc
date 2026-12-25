#include "res://src/atmosphere/shaders/common.gdshaderinc"
// A sash window with a painted frame. p from its centre, h half size, id picks who is home.
void window(vec2 p, vec2 h, vec2 id, vec2 f, vec3 trim, inout vec3 col, inout vec3 emit, inout float rough) {
	float outer = line_aa(p.x, h.x + 0.13, f.x) * line_aa(p.y, h.y + 0.13, f.y);
	float sill = line_aa(p.x, h.x + 0.2, f.x) * line_aa(p.y + h.y + 0.12, 0.06, f.y);
	float glass = line_aa(p.x, h.x, f.x) * line_aa(p.y, h.y, f.y);
	glass *= 1.0 - line_aa(p.y, 0.035, f.y);
	vec3 r = hash32(id);
	float shade = step(h.y * (1.0 - 1.5 * r.y), p.y) * step(0.35, r.z);
	vec3 pane = mix(vec3(0.030, 0.036, 0.045), vec3(0.36, 0.32, 0.26) * (0.5 + 0.5 * r.x), 0.55 * shade);
	pane = mix(pane, vec3(0.30, 0.27, 0.24), 0.45 * smoothstep(0.55, 1.0, abs(p.x) / h.x) * step(0.5, r.x));
	col = mix(col, trim, max(outer, sill));
	col = mix(col, pane * (1.0 - 0.4 * smoothstep(0.5, 1.0, p.y / h.y)), glass);
	float on = step(r.x, 0.46) * smoothstep(0.0, 0.3, night * 1.2 - r.z * 0.8);
	vec3 lamp = mix(vec3(1.0, 0.46, 0.14), vec3(1.0, 0.70, 0.38), r.y);
	emit += lamp * glass * on * (0.55 + 0.75 * r.z) * mix(1.0, 0.55, shade);
	rough = mix(rough, 0.10, glass * (1.0 - 0.6 * shade));
}
// Glazed shop front with a plain painted fascia; words belong to real signs.
void shopfront(vec2 p, float W, float seed, vec2 f, inout vec3 col, inout vec3 emit, inout float rough) {
	if (p.y > 3.9) { return; }
	float w = W / max(floor(W / 5.0), 1.0);
	float k = floor(p.x / w);
	float x = p.x - (k + 0.5) * w;
	vec3 r = hash32(vec2(k + seed * 61.0, seed * 17.0));
	vec3 hue = r.x < 0.4 ? vec3(0.10, 0.20, 0.16) : (r.x < 0.75 ? vec3(0.42, 0.07, 0.05) : vec3(0.07, 0.12, 0.26));
	vec3 lamp = mix(vec3(1.0, 0.70, 0.40), vec3(0.82, 1.0, 0.80), step(0.6, r.y));
	col = mix(col * 0.75, hue, 0.4);
	float glass = line_aa(x, w * 0.5 - 0.3, f.x) * line_aa(p.y - 1.55, 1.05, f.y) * (1.0 - pulse_aa(x + w * 0.5 - 0.3, (w - 0.6) / 3.0, 0.07, f.x));
	vec3 goods = hash32(floor(vec2(x * 2.6, p.y * 2.2)) + seed * 50.0);
	vec3 room = (0.06 + 0.22 * goods * step(p.y, 1.7)) * (0.6 + 0.2 * p.y);
	float open = step(r.y, 0.7);
	col = mix(col, room * 0.6, glass);
	emit += lamp * room * glass * mix(0.4, 5.0 * open + 0.4, night);
	rough = mix(rough, 0.09, glass);
	float band = line_aa(p.y - 3.25, 0.32, f.y) * line_aa(x, w * 0.5 - 0.12, f.x);
	vec3 plate = mix(hue * 1.6 + 0.05, vec3(0.75, 0.68, 0.52), step(0.55, r.z));
	col = mix(col, plate, band);
	emit += plate * lamp * band * night * open * 0.8;
}
