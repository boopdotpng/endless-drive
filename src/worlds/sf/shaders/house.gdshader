shader_type spatial;
// San Francisco house walls. UV: metres from the viewer's left, metres above the pavement at the door. COLOR: tint and seed.
// UV2.x = floor(height * 10) + width / 64; UV2.y = style (+10 on street fronts, -1 on roofs). Styles as in tools/mapdata/sf/tiles.py.
#include "house.gdshaderinc"
varying flat vec4 tint;
varying flat vec2 dim;
varying vec3 wp;
void vertex() {
	tint = COLOR;
	dim = UV2;
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz + vec3(world_origin.x, 0.0, world_origin.y);
}
void fragment() {
	vec3 paint = pow(clamp(tint.rgb, 0.0, 1.0), vec3(2.2));
	float seed = tint.a;
	vec3 col;
	vec3 emit = vec3(0.0);
	float rough = 0.88;
	if (dim.y < -0.5) {
		// Tar and gravel, some of it silvered.
		col = mix(vec3(0.13, 0.12, 0.125), vec3(0.34, 0.33, 0.32), step(0.62, fract(seed * 13.7)));
		col *= 0.75 + 0.45 * texture(noise_tex, wp.xz / 32.0).g;
	} else {
		float H = floor(dim.x) * 0.1;
		float W = max(fract(dim.x) * 64.0, 1.0);
		bool front = dim.y > 9.5;
		float style = floor(dim.y - (front ? 10.0 : 0.0) + 0.5);
		float x = UV.x;
		float y = UV.y;
		vec2 f = vec2(fwidth(x), fwidth(y)) + 1e-4;
		bool shop = style > 5.5;
		float f0 = shop ? 3.9 : 2.95;
		float fl = max(floor((H - f0) / 3.1 + 0.5), 1.0);
		float fh = max(H - f0 - 0.55, 1.0) / fl;
		vec3 trim = fract(seed * 23.0) < 0.7 ? paint * 0.35 + 0.42 : paint * 0.35;
		col = paint * (0.82 + 0.26 * texture(noise_tex, vec2(x / 40.0, y / 24.0) + seed * 3.3).r);
		float near = 1.0 - smoothstep(0.03, 0.12, f.y);
		if (front && style < 1.5) { col *= 1.0 - 0.28 * pulse_aa(y, 0.15, 0.022, f.y) * near; }
		float side = fract(seed * 7.0) < 0.5 ? 1.0 : -1.0;
		if (front && style != 5.0) {
			float n = W < 8.2 ? 1.0 : floor(W / 2.6);
			float cx = W < 8.2 ? W * (0.5 + side * 0.27) : (floor(x / (W / n)) + 0.5) * W / n;
			float row = clamp(floor((y - f0) / fh), 0.0, fl - 1.0);
			if (y > f0 && y < H - 0.55) {
				window(vec2(x - cx, y - f0 - (row + 0.5) * fh + 0.1), vec2(min(0.52, W * 0.09), min(0.92, fh * 0.31)), vec2(floor(x / 2.6) + seed * 91.0, row + seed * 37.0), f, trim, col, emit, rough);
			}
			col = mix(col, trim * 0.9, line_aa(y - f0, 0.11, f.y));
			if (shop) {
				shopfront(vec2(x, y), W, seed, f, col, emit, rough);
			} else if (y < f0) {
				// Garage under the bay; the hillside cuts it off below. The entry is on the other side.
				if (W > 4.6) {
					float gx = W < 11.0 ? W * (0.5 - side * 0.2) : (floor(x / 5.2) + 0.5) * 5.2;
					float gw = min(1.32, W * 0.2);
					vec2 pane = abs(fract(vec2((x - gx + gw) / (gw * 0.5), y / 0.56)) - 0.5);
					vec3 door = mix(trim * 0.85, paint * 0.55, step(0.5, fract(seed * 41.0))) * (1.0 - 0.35 * smoothstep(0.40, 0.46, max(pane.x, pane.y)) * near);
					col = mix(col, trim, line_aa(x - gx, gw + 0.13, f.x) * line_aa(y + 1.5, 3.98, f.y));
					col = mix(col, door, line_aa(x - gx, gw, f.x) * line_aa(y + 1.5, 3.85, f.y));
				}
				if (W < 11.0) {
					float ex = W < 4.6 ? W * 0.5 : W * (0.5 + side * 0.30);
					float e = line_aa(x - ex, 0.62, f.x) * line_aa(y + 0.6, 3.05, f.y);
					vec3 inside = y < 0.9 ? vec3(0.42, 0.38, 0.34) * (1.0 - 0.4 * pulse_aa(y, 0.17, 0.05, f.y)) : paint * 0.2;
					inside = mix(inside, vec3(0.05, 0.04, 0.035), line_aa(x - ex, 0.42, f.x) * step(0.9, y));
					col = mix(col, inside, e);
					emit += vec3(1.0, 0.58, 0.24) * night * e * step(0.35, fract(seed * 61.0)) * 0.4 * (0.25 + col);
				}
			}
		} else if (y > 0.4 && y < H - 0.5) {
			vec2 id = vec2(floor(x / 3.4) + seed * 53.0, floor(y / 3.0) + seed * 19.0);
			if (hash12(id) < 0.45 && x > 0.8 && x < W - 0.8) {
				window(vec2(mod(x, 3.4) - 1.7, mod(y, 3.0) - 1.6), vec2(0.5, 0.68), id, f, trim, col, emit, rough);
			}
		}
		// Seated in the scene: darker towards the ground and under the cornice.
		col *= 1.0 - 0.38 * exp(-max(y + 0.6, 0.0) * 0.75);
		if (front) { col *= 1.0 - 0.30 * smoothstep(H - 1.9, H - 0.4, y); }
		emit += street_glow(wp.xz) * night * col * exp(-max(y, 0.0) * 0.12) * 0.6;
	}
	ALBEDO = col * mix(1.0, 0.65, wetness * 0.6);
	EMISSION = emit;
	ROUGHNESS = rough;
	SPECULAR = 0.4;
}
