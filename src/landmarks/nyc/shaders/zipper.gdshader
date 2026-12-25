shader_type spatial;
render_mode unshaded, shadows_disabled;
// News ribbon of incandescent bulbs. UV.x metres along the band, UV.y 0 bottom .. 1 top.
global uniform float night;
uniform sampler2D message : filter_nearest, repeat_enable;     // 1 px per bulb, 9 rows
uniform float bulb = 0.17;                                     // metres between bulbs
void fragment() {
	float cols = float(textureSize(message, 0).x);
	vec2 p = vec2(UV.x / bulb, UV.y * 9.0);
	vec2 cell = floor(p);
	float s = floor(TIME * 13.0);
	float on = texture(message, vec2((cell.x + s + 0.5) / cols, 1.0 - (cell.y + 0.5) / 9.0)).r;
	float w = max(length(vec2(dFdx(p.x), dFdy(p.x))), length(vec2(dFdx(p.y), dFdy(p.y))));
	float dot_ = mix(smoothstep(0.46, 0.22, length(fract(p) - 0.5)) * 1.9, 0.75, smoothstep(0.35, 1.0, w));
	on = mix(on, 0.30, smoothstep(1.2, 4.0, w));
	ALBEDO = vec3(1.0, 0.62, 0.24) * (on * 5.0 * mix(0.6, 1.0, night) + 0.03) * dot_ + 0.004;
}
