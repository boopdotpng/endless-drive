shader_type spatial;
render_mode world_vertex_coords, fog_disabled, shadows_disabled, specular_disabled;
// Towers and other solids. COLOR = rgb tint, a seed. UV = metres (facade) or 0..1 up the part (others).
// UV2 = (use: 0 masonry, 1 office, 2 glass, 3 homes and hotels; share lit).
// CUSTOM0 = emission rgb, mode: 0 facade, 1 glowing part, 2 floodlit from below, 3 plain, 4 lit ground.
#include "skyline.gdshaderinc"
varying vec4 emit;
varying flat vec4 tint;
varying flat vec2 kind;
varying float above;

void vertex() {
	emit = CUSTOM0;
	tint = COLOR;
	kind = UV2;
	float d = distance(VERTEX, CAMERA_POSITION_WORLD);
	above = VERTEX.y;
	VERTEX.y += shimmer(VERTEX, d, TIME) * d - drop(d);
	vec4 clip = PROJECTION_MATRIX * VIEW_MATRIX * vec4(VERTEX, 1.0);
	if (emit.w > 3.5) { // Ground sits a little deep, so its coarse facets never cover the lights on it.
		clip.z -= PROJECTION_MATRIX[3][2] * 0.035;
		clip.z = max(clip.z, 0.0004);
	}
	POSITION = beyond(clip);
}

// One size of window cell. Bigger cells stand in for groups of windows once single ones are too small to see.
vec3 cells(vec2 uv, vec2 cell, vec2 lv, vec2 fw, float share, float use, float seed) {
	vec2 c = uv / (cell * exp2(lv));
	vec2 id = floor(c);
	float s = seed * 511.0 + lv.x * 17.0 + lv.y * 31.0;
	float a = h12(id + s);
	float b = h12(id * 1.7 + s + 71.3);
	float fl = h12(vec2(id.y * 3.1 + s, seed * 97.0));
	// Offices light by the floor, homes by the room.
	float by_floor = use > 0.5 && use < 2.5 ? 0.75 : 0.15;
	float p = clamp(share * mix(1.0, fl * fl * 3.0, by_floor), 0.0, 0.97);
	float on = smoothstep(a - 0.03, a + 0.03, p) * (0.18 + 1.9 * b * b * b);
	// Groups never go fully dark or fully lit.
	float n = lv.x + lv.y;
	float v = mix(on, p * (0.2 + 1.7 * b * b), clamp(n * 0.12, 0.0, 0.6));
	// Panes only show when they are bigger than a pixel.
	vec2 w = use > 1.5 && use < 2.5 ? vec2(0.86, 0.70) : (use > 0.5 && use < 1.5 ? vec2(0.92, 0.46) : vec2(0.52, 0.50));
	vec2 e = max(fw / cell, 1e-3);
	vec2 q = abs(fract(uv / cell) - 0.5);
	vec2 cov = clamp((w * 0.5 - q) / e + 0.5, 0.0, 1.0);
	cov = mix(cov, w, smoothstep(vec2(0.35), vec2(0.9), e));
	// A group reads as one soft point of light, not as a tile.
	vec2 g = abs(fract(uv / (cell * exp2(lv))) - 0.5) * 2.0;
	vec2 dot2 = 1.75 * (1.0 - smoothstep(0.15, 1.0, g));
	cov *= mix(vec2(1.0), dot2, clamp(lv, 0.0, 1.0));
	vec3 cool = mix(vec3(0.74, 1.0, 0.84), vec3(0.95, 1.0, 0.92), b);
	vec3 lamp = mix(vec3(1.0, 0.50, 0.17), vec3(1.0, 0.76, 0.45), b);
	float mercury = use < 0.5 ? 0.25 : (use < 2.5 ? 0.66 : 0.10);
	return mix(lamp, cool, step(fract(b * 7.3 + fl), mercury)) * v * cov.x * cov.y;
}

void fragment() {
	float h = above;
	float d = length(VERTEX);
	vec3 base = tint.rgb;
	vec3 glow = vec3(0.0);
	if (emit.w < 0.5) {
		vec2 uv = UV;
		vec2 fw = max(fwidth(UV), vec2(1e-3));
		float use = kind.x;
		vec2 cell = use < 0.5 ? vec2(3.4, 3.7) : (use < 2.5 ? vec2(4.6, 3.9) : vec2(4.2, 3.1));
		float share = kind.y * (use < 0.5 ? mix(office, home, 0.5) : (use < 2.5 ? office : home));
		vec2 lv = max(log2(fw * 1.9 / cell), 0.0);
		vec2 lo = floor(lv);
		vec2 f = smoothstep(0.0, 1.0, lv - lo);
		vec3 w = mix(mix(cells(uv, cell, lo, fw, share, use, tint.a), cells(uv, cell, lo + vec2(1.0, 0.0), fw, share, use, tint.a), f.x),
			mix(cells(uv, cell, lo + vec2(0.0, 1.0), fw, share, use, tint.a), cells(uv, cell, lo + 1.0, fw, share, use, tint.a), f.x), f.y);
		glow += w * 3.1;
		// By day the glass bands are darker than the walls.
		vec2 q = abs(fract(uv / cell) - 0.5);
		float pane = clamp((0.27 - q.y) / max(fw.y / cell.y, 1e-3) + 0.5, 0.0, 1.0);
		pane = mix(pane, 0.54, smoothstep(0.35, 0.9, fw.y / cell.y));
		base *= mix(1.0, use > 1.5 && use < 2.5 ? 0.45 : 0.40, pane);
		// Street light washes up the lowest floors.
		glow += warm * 0.16 * exp(-max(uv.y, 0.0) / 16.0);
		glow += emit.rgb;
	} else if (emit.w < 1.5) {
		glow = emit.rgb * mix(1.0, music_breathe(), 0.6);
	} else if (emit.w < 2.5) {
		glow = emit.rgb * (0.30 + 0.90 * exp(-UV.y * 2.2)) * mix(1.0, music_breathe(), 0.35);
	} else if (emit.w > 3.5) {
		// Ground: light pools along the avenues, UV in metres on the 805 m grid.
		vec2 g = abs(fract(UV / 805.0 + 0.5) - 0.5) * 805.0;
		vec2 fw = fwidth(UV);
		vec2 line = mix(exp(-g / 26.0), vec2(0.065), smoothstep(80.0, 400.0, fw));
		// By day: roofs, lawns and trees by the block, pale avenues.
		float near = 1.0 - smoothstep(60.0, 260.0, max(fw.x, fw.y));
		vec2 lot = floor(UV / 201.25);
		float a = h12(lot + 40.0);
		vec3 land = mix(vec3(0.10, 0.12, 0.065), vec3(0.25, 0.22, 0.18), h12(floor(lot / 8.0) + 7.0) * 0.6 + a * 0.4);
		base = mix(vec3(0.16, 0.16, 0.12), land * (0.75 + 0.5 * h12(floor(UV / 50.3))), near);
		base = mix(base, vec3(0.26, 0.25, 0.24), near * clamp(exp(-g.x / 14.0) + exp(-g.y / 14.0), 0.0, 1.0) * 0.6);
		base *= mix(1.0, 0.25, night);
		glow = emit.rgb * (0.30 + 0.9 * (line.x + line.y) + 1.2 * line.x * line.y);
	}
	glow *= mix(0.05, 1.0, smoothstep(0.0, 0.6, night));
	// Haze is thickest near the ground.
	float veil = 1.0 - exp(-d / clear_m * (0.55 + 0.45 * exp(-max(h, 0.0) / 260.0)));
	float dark = mix(1.0, 0.55, night); // Silhouettes stand out against the lit haze behind them.
	ALBEDO = base * (1.0 - veil);
	EMISSION = haze * veil * dark + warm * 0.040 * night * exp(-max(h, 0.0) / 180.0) * smoothstep(1200.0, 8000.0, d)
		+ glow * exp(-d / light_m) * fade;
	ROUGHNESS = 0.9;
	NORMAL = normalize(NORMAL);
}
