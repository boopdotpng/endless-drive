shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never, cull_front, depth_test_disabled, fog_disabled, shadows_disabled;
// Light of one sign or frontage on whatever stands in front of it: road, pavement, cars. A box volume that reads the depth
// buffer and treats the sign as one rectangular lamp, with a soft wash and, on wet ground, a long blurred reflection.
// VERTEX box corner, NORMAL the way the lamp faces, UV lamp half size m, UV2 (reach m, corner 0..7), COLOR rgb, a = energy / 8.
global uniform float night;
global uniform float wetness;
#include "res://src/atmosphere/shaders/music.gdshaderinc"
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
global uniform vec4 world_origin;
varying flat vec3 centre;
varying flat vec3 nrm;
varying flat vec3 right;
varying flat vec2 half_s;
varying flat float reach;
varying flat vec4 col;
void vertex() {
	half_s = max(UV, vec2(0.1));
	reach = max(UV2.x, 1.0);
	int c = int(UV2.y + 0.5);
	vec3 n = length(NORMAL) > 1e-5 ? normalize(NORMAL) : vec3(0.0, 0.0, 1.0);
	vec3 ref_up = abs(n.y) > 0.9 ? vec3(1.0, 0.0, 0.0) : vec3(0.0, 1.0, 0.0);
	vec3 r = normalize(cross(ref_up, n));
	vec3 off = r * ((c & 1) == 1 ? 1.0 : -1.0) * (half_s.x + reach) + vec3(0.0, ((c & 2) == 2 ? 1.0 : -1.0) * (half_s.y + reach), 0.0) + n * ((c & 4) == 4 ? reach : -1.0);
	centre = VERTEX - off;
	col = COLOR;
	centre = (MODELVIEW_MATRIX * vec4(centre, 1.0)).xyz;
	nrm = normalize((MODELVIEW_MATRIX * vec4(n, 0.0)).xyz);
	right = normalize((MODELVIEW_MATRIX * vec4(r, 0.0)).xyz);
}
void fragment() {
	float z = textureLod(depth_tex, SCREEN_UV, 0.0).r;
	vec4 q = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, z, 1.0);
	float qw = abs(q.w) > 1e-5 ? q.w : 1e-5;
	vec3 p = q.xyz / qw;
	// Clamp reconstructed position BEFORE screen-space derivatives so sky edges never explode dFdx/dFdy into Inf/NaN.
	float p_len = length(p);
	vec3 p_safe = p_len > 2000.0 ? p * (2000.0 / max(p_len, 1e-4)) : p;
	vec3 dpx = dFdx(p_safe);
	vec3 dpy = dFdy(p_safe);
	vec3 fn = cross(dpx, dpy);
	float fn_len = length(fn);

	vec3 e = vec3(0.0);
	if (z > 1e-6 && p_len > 0.05 && p_len < 1800.0 && length(p - centre) < reach * 2.0 + half_s.x) {
		vec3 up = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
		vec3 d = p - centre;
		float h = dot(d, up);
		float a = dot(d, nrm);
		float x = dot(d, right);
		// Nearest point on the lamp to the surface.
		float ex = max(abs(x) - half_s.x, 0.0);
		float ey = max(abs(h) - half_s.y, 0.0);
		float r2 = a * a + ex * ex + ey * ey;
		float fade = clamp(1.0 - sqrt(max(r2, 0.0)) / reach, 0.0, 1.0);
		float area = min(half_s.x, 14.0) * min(half_s.y, 14.0);
		float wash = area / max(area + r2 * 3.0, 1e-4) * fade * fade * smoothstep(0.4, 3.0, a);
		vec3 lamp = pow(max(col.rgb, vec3(0.0)), vec3(2.2)) * clamp(col.a, 0.0, 1.0) * 8.0 * night * mix(1.0, music_breathe(), 0.5);
		e = lamp * wash * 0.055;
		// Wet mirror: only on surfaces that face up and have a well-behaved finite normal.
		vec3 fn_n = (fn_len > 1e-6 && fn_len < 1e8) ? (fn / fn_len) : vec3(0.0, 0.0, 0.0);
		float flat_k = smoothstep(0.90, 0.99, abs(dot(fn_n, up)));
		vec3 v = p / p_len;
		vec3 rf = reflect(v, up);
		float dn = dot(rf, nrm);
		if (dn < -0.01 && wetness > 0.02 && flat_k > 0.001) {
			float t = clamp(-a / dn, 0.0, 400.0);
			vec2 hit = vec2(x + dot(rf, right) * t, h + dot(rf, up) * t);
			float blur = 1.2 + 0.10 * t;
			vec2 wide = max(half_s + vec2(blur, blur * 2.0 + 1.5), vec2(0.25));
			vec2 o = hit / wide;
			vec2 w = (INV_VIEW_MATRIX * vec4(p, 1.0)).xz + world_origin.xy;
			float pud = texture(noise_tex, w / 64.0).g * 0.65 + texture(noise_tex, w / 16.0).r * 0.35;
			float ripple = 0.55 + 0.9 * texture(noise_tex, vec2(hit.x / 9.0, 0.37)).r;
			float f1 = clamp(1.0 - clamp(dot(-v, up), 0.0, 1.0), 0.0, 1.0);
			float fres = 0.05 + 0.75 * (f1 * f1 * f1 * f1 * f1);
			e += lamp * exp(-2.0 * dot(o, o)) * (half_s.x * half_s.y) / (wide.x * wide.y) * fres * flat_k * fade
				* wetness * mix(0.10, 1.0, smoothstep(0.42, 0.66, pud)) * ripple * 0.62;
		}
	}
	bool bad = any(isnan(e)) || any(isinf(e));
	ALBEDO = bad ? vec3(0.0) : clamp(e, vec3(0.0), vec3(14.0));
}
