shader_type spatial;
// Large LED screens with abstract pictures made here. UV metres from the screen's centre, UV2 (half width, half height).
// COLOR.r = channel / 16 (which picture comes first), COLOR.g = brightness, COLOR.b = edge frame. Pictures dissolve slowly; nothing blinks.
#include "pictures.gdshaderinc"
void fragment() {
	vec2 half_s = max(UV2, vec2(0.05));
	vec2 p = UV / half_s.y;
	float asp = half_s.x / half_s.y;
	float px = max(fwidth(UV.x), fwidth(UV.y));
	float ch = floor(COLOR.r * 16.0 + 0.5);
	vec3 c = channel(p, asp, ch, px / half_s.y);
	// Lamp grid, only up close.
	vec2 g = fract(UV / 0.05) - 0.5;
	float grid = 1.0 - smoothstep(0.10, 0.35, px / 0.05);
	c *= mix(1.0, 2.0 * (1.0 - smoothstep(0.22, 0.42, length(g))), grid * 0.7);
	vec2 e = half_s - abs(UV);
	float inside = smoothstep(0.0, max(px, 0.02), min(e.x, e.y) - COLOR.b);
	ALBEDO = vec3(0.012);
	ROUGHNESS = 0.35;
	vec3 em = pow(max(c, vec3(0.0)), vec3(1.5)) * inside * COLOR.g * 2.5 * mix(0.75, 1.0, night) * pierce(VERTEX);
	EMISSION = any(isnan(em)) || any(isinf(em)) ? vec3(0.0) : clamp(em, vec3(0.0), vec3(18.0));
}
