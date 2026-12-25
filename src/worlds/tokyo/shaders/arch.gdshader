shader_type spatial;
// Brick railway viaduct with bars and workshops in its arches. UV = metres (along, up), UV2 = (height, random per arch).
#include "res://src/atmosphere/shaders/common.gdshaderinc"
varying flat vec2 info;
void vertex() { info = UV2; }
void fragment() {
	const float BAY = 8.0;
	vec2 f = fwidth(UV);
	float id = floor(UV.x / BAY);
	float r = hash11(id + 13.0);
	float x = (fract(UV.x / BAY) - 0.5) * BAY;
	float y = UV.y - 0.4;
	float top = min(info.x - 1.9, 4.6);
	float rad = 2.9;
	float spring = max(top - 1.7, 1.4);
	float inside = step(abs(x), rad) * step(y, spring);
	float arc = 1.0 - pow(x / rad, 2.0);
	inside = max(inside, step(spring, y) * step(y, spring + 1.7 * sqrt(max(arc, 0.0))) * step(abs(x), rad));
	float ring = step(abs(x), rad + 0.45) * step(y, spring + (1.7 + 0.45) * sqrt(max(1.0 - pow(x / (rad + 0.45), 2.0), 0.0))) - inside;
	vec4 n = texture(noise_tex, UV / 16.0);
	float near = 1.0 - smoothstep(0.02, 0.07, max(f.x, f.y));
	float row = floor(y / 0.075);
	float mortar = max(line_aa(abs(fract(y / 0.075 + 0.5) - 0.5) * 0.075, 0.006, f.y), line_aa(abs(fract(UV.x / 0.22 + 0.5 * mod(row, 2.0)) - 0.5) * 0.22, 0.006, f.x)) * near;
	vec3 brick = mix(vec3(0.24, 0.10, 0.07), vec3(0.16, 0.075, 0.06), n.r) * mix(1.0, 0.8 + 0.4 * hash12(vec2(row, floor(UV.x / 0.22))), near);
	vec3 c = mix(brick, vec3(0.20, 0.18, 0.16), mortar * 0.7) * mix(1.0, 0.4, smoothstep(0.4, 0.9, n.g));
	c = mix(c, vec3(0.34, 0.31, 0.27), clamp(ring, 0.0, 1.0) * 0.8);
	vec3 e = vec3(0.0);
	float rough = 0.85;
	if (inside > 0.5) {
		if (r < 0.46) {                                   // a bar: warm, curtained, bottles at the back
			vec3 warm = mix(vec3(1.0, 0.52, 0.18), vec3(1.0, 0.72, 0.42), fract(r * 9.0));
			float curtain = step(1.75, y) * step(y, 2.45) * step(0.12, fract(x * 1.1)) * step(abs(x), 2.2);
			float bottles = hash12(floor(vec2(x * 9.0, y * 3.0)));
			vec3 inner = warm * (0.35 + 0.8 * bottles * step(y, 2.4)) * mix(0.6, 1.2, y / 3.0);
			inner = mix(inner, (fract(r * 31.0) > 0.5 ? vec3(0.45, 0.02, 0.02) : vec3(0.03, 0.07, 0.30)) * 0.9, curtain);
			float seat = step(y, 1.0) * step(0.45, fract(x * 1.25));
			e = inner * (1.0 - 0.85 * seat) * 1.3 * mix(0.25, 1.0, night);
			c = vec3(0.03);
		} else if (r < 0.62) {                            // a workshop under fluorescent tubes
			e = vec3(0.75, 1.0, 0.88) * (0.25 + 0.5 * line_aa(y - 2.9, 0.08, f.y) * 6.0) * mix(0.4, 1.0, hash12(floor(vec2(x * 2.0, y * 2.0)))) * 0.5 * mix(0.25, 1.0, night);
			c = vec3(0.04);
		} else {                                          // shutter
			c = vec3(0.20, 0.21, 0.20) * mix(0.6, 1.0, pulse_aa(y, 0.12, 0.08, f.y)) * mix(0.6, 1.0, n.r);
			rough = 0.5;
		}
	}
	ALBEDO = c * mix(1.0, 0.7, wetness);
	EMISSION = e;
	ROUGHNESS = rough;
}
