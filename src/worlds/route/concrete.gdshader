shader_type spatial;
// Weathered concrete or steel. COLOR.rgb tint, COLOR.a roughness, UV2 night floodlight (strength, teal to pink). Local positions, triplanar.
global uniform float wetness;
global uniform float night;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap_anisotropic;
varying vec3 lp;
varying vec3 ln;
void vertex() { lp = VERTEX; ln = NORMAL; }
void fragment() {
	vec3 b = abs(ln);
	vec2 side = b.x > b.z ? lp.zy : lp.xy;
	vec2 uv = b.y > 0.7 ? lp.xz : side;
	vec4 a = texture(noise_tex, uv / 7.0);
	vec4 s = texture(noise_tex, vec2(uv.x / 2.5, uv.y / 14.0));
	float board = b.y > 0.7 ? 1.0 : 0.93 + 0.07 * smoothstep(0.02, 0.06, abs(fract(uv.y / 1.2) - 0.5));
	float stain = smoothstep(0.42, 0.75, s.a * 0.7 + a.r * 0.3);
	ALBEDO = COLOR.rgb * (0.75 + 0.45 * a.a) * mix(1.0, 0.74, stain) * board * (1.0 - 0.35 * wetness);
	ROUGHNESS = mix(COLOR.a, COLOR.a * 0.55, wetness);
	SPECULAR = 0.4;
	EMISSION = ALBEDO * mix(vec3(0.12, 0.75, 1.0), vec3(1.0, 0.16, 0.42), UV2.y) * UV2.x * night * (0.6 + 0.4 * abs(ln.x));
}
