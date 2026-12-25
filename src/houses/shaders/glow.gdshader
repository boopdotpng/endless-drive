shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// Fake light on walls and paving. UV -1..1. UV2.x: 0 porch halo, 1 pool on the ground, 2 neon spill, 3 steady warm uplight.
global uniform float night;
global uniform float house_hour;
varying flat vec4 col;
varying flat float kind;

void vertex() {
	col = vec4(pow(COLOR.rgb, vec3(2.2)), 1.0);
	kind = UV2.x;
	float on = smoothstep(0.08, 0.4, night);
	if (kind < 1.5) { // Same rule as the lantern in wall.gdshader.
		float e = house_hour < 12.0 ? house_hour + 24.0 : house_hour;
		float r1 = fract((COLOR.a * 63.0 + 3.1) * 0.1031); r1 *= r1 + 33.33; r1 *= r1 + r1; r1 = fract(r1);
		on *= step(0.22, r1) * step(17.4 + r1, e) * step(e, mix(23.0, 31.0, step(0.55, fract(r1 * 7.0))));
	}
	col.a = on;
	if (on < 0.01) { VERTEX = vec3(0.0); }
}

void fragment() {
	float d = length(UV);
	float a = kind > 1.5 && kind < 2.5 ? pow(max(1.0 - abs(UV.y), 0.0), 3.0) * smoothstep(1.0, 0.75, abs(UV.x)) : pow(max(1.0 - d, 0.0), 2.4);
	if (kind > 2.5) { a = pow(max(1.0 - length(vec2(UV.x * (1.0 + 0.5 * (1.0 - UV.y)), (UV.y + 1.0) * 0.5)), 0.0), 1.5) * 1.6; }
	if (kind < 0.5) { a *= mix(0.35, 1.0, smoothstep(0.15, -0.35, UV.y)); }
	ALBEDO = col.rgb * a * col.a * (kind > 1.5 && kind < 2.5 ? 0.35 : 0.55);
	ALPHA = 1.0;
}
