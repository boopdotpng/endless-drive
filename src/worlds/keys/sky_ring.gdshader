shader_type spatial;
render_mode unshaded, blend_premul_alpha, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;
// Far clouds, a swollen setting sun and its green flash, on a cylinder round the camera.
#include "clouds.gdshaderinc"
varying vec3 dir;
void vertex() { dir = VERTEX; }
void fragment() {
	vec3 d = normalize(dir);
	vec2 px = vec2(length(dFdx(d)), length(dFdy(d)));
	float lod = log2(max(max(px.x, px.y) * 8192.0 / 6.2831853, 1.0));
	vec4 c = far_clouds(d, lod);
	vec3 col = c.rgb * c.a;
	float alpha = c.a;
	// Sun disc: swells and flattens as it sinks, banded by the air.
	float low = 1.0 - smoothstep(0.02, 0.35, sun_dir.y);
	if (sun_dir.y > -0.06 && low > 0.0 && d.y > 0.0) {
		vec2 h = normalize(sun_dir.xz);
		vec2 q = vec2(dot(normalize(d.xz), vec2(-h.y, h.x)), d.y - sun_dir.y);
		float r = mix(0.006, 0.023, low);
		q.y *= mix(1.0, 1.22, low);
		float m = length(q) / r;
		if (dot(d.xz, h) > 0.0) {
			float disc = smoothstep(1.03, 0.97, m) * (1.0 - overcast);
			float up = (q.y / r) * 0.5 + 0.5;
			vec3 hot = mix(vec3(1.7, 0.20, 0.03), vec3(2.7, 0.98, 0.13), smoothstep(0.0, 1.0, up));
			hot = mix(vec3(6.0, 4.2, 2.0), hot, low);
			float band = 1.0 - 0.45 * low * smoothstep(0.35, 0.0, up) * (0.5 + 0.5 * sin(up * 34.0));
			// The last sliver turns green.
			float flash = smoothstep(0.004, -0.012, sun_dir.y) * smoothstep(-0.03, -0.018, sun_dir.y);
			float cap = smoothstep(0.55, 0.95, q.y / r);
			hot = mix(hot, vec3(0.25, 4.5, 1.1), cap * flash);
			col += hot * disc * band * (1.0 - c.a);
			alpha += disc * (1.0 - c.a);         // replaces the sky's own small white disc
			col += c_glow * 0.3 * exp(-m * 0.55) * low * (1.0 - c.a * 0.7);
			col += vec3(0.05, 0.9, 0.3) * flash * exp(-m * 1.1) * 0.6 * (1.0 - c.a);
		}
	}
	ALBEDO = col;
	ALPHA = alpha;
}
