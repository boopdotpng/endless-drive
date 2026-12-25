shader_type spatial;
render_mode world_vertex_coords, fog_disabled, shadows_disabled, specular_disabled;
// Hotel towers of the Strip and downtown from afar. UV metres, UV2 = (height, use), COLOR = tint + seed.
#include "far.gdshaderinc"
varying flat vec4 tint;
varying flat vec2 dim;
varying float away;

void vertex() {
	away = distance(VERTEX, CAMERA_POSITION_WORLD);
	tint = COLOR;
	dim = UV2;
	VERTEX.y += shimmer(VERTEX, away) * away - drop(away);
	POSITION = beyond(PROJECTION_MATRIX * VIEW_MATRIX * vec4(VERTEX, 1.0));
}

void fragment() {
	// The streamed buildings take over nearby.
	bool hand_made = dim.y > 9.0; // Their own models carry further than the generated blocks.
	float use = hand_made ? dim.y - 10.0 : dim.y;
	if (smoothstep(hand_made ? 5200.0 : 2100.0, hand_made ? 6400.0 : 2700.0, away) <= fract(52.98 * fract(dot(FRAGCOORD.xy, vec2(0.0671, 0.00584))))) { discard; }
	vec2 cell = vec2(4.4, 3.2);
	vec2 fw = max(fwidth(UV), vec2(1e-3));
	vec2 lv = floor(max(log2(fw * 1.6 / cell), 0.0));
	vec2 id = floor(UV / (cell * exp2(lv)));
	float a = h12(id + tint.a * 511.0);
	float b = h12(id * 1.7 + 31.0);
	float share = mix(0.55, 0.40, step(2.5, use));
	float on = mix(step(a, share), share * (0.5 + b), clamp((lv.x + lv.y) * 0.22, 0.0, 0.9));
	vec2 p = abs(fract(UV / cell) - 0.5);
	float pane = mix(step(p.x, 0.36) * step(p.y, 0.30), 0.42, smoothstep(0.3, 0.8, max(fw.x / cell.x, fw.y / cell.y)));
	vec3 lamp = mix(vec3(1.0, 0.62, 0.30), vec3(0.95, 0.95, 1.0), step(0.62, b));
	// Crown: a band of light in the house colour; half the towers are also washed from below.
	float h = fract(tint.a * 7.31);
	vec3 hue = h < 0.3 ? vec3(1.0, 0.72, 0.30) : (h < 0.5 ? vec3(0.95, 0.12, 0.30) : (h < 0.68 ? vec3(0.25, 0.45, 1.0) : (h < 0.84 ? vec3(0.9, 0.95, 1.0) : vec3(0.65, 0.18, 1.0))));
	float band = smoothstep(dim.x - 5.5, dim.x - 4.5, UV.y);
	vec3 glow = lamp * on * pane * 2.6 + hue * band * 5.0 + hue * step(0.45, fract(tint.a * 3.7)) * (0.10 + 0.55 * exp(-UV.y / 45.0));
	vec3 to = (INV_VIEW_MATRIX * vec4(VERTEX, 0.0)).xyz;
	float veil = 1.0 - exp(-away / clear_m);
	ALBEDO = tint.rgb * mix(1.0, 0.5, pane) * (1.0 - veil);
	EMISSION = air(to) * veil + glow * mix(0.03, 1.0, night) * exp(-away / 40000.0);
	ROUGHNESS = 0.9;
}
