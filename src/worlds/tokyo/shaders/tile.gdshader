shader_type spatial;
// Tunnel lining. UV = metres (along, up); ceilings have COLOR.g = 1 and UV.y = 20 + across.
#include "res://src/atmosphere/shaders/common.gdshaderinc"
#include "res://src/worlds/tokyo/shaders/tk.gdshaderinc"
varying flat float ceil_part;
void vertex() { ceil_part = COLOR.g; }
void fragment() {
	vec4 n = texture(noise_tex, UV / vec2(16.0, 8.0));
	vec2 f = fwidth(UV);
	vec3 c;
	float h = UV.y;
	if (ceil_part > 0.5) {
		c = vec3(0.10, 0.095, 0.09) * mix(0.6, 1.1, n.r);
		h = 5.0;
		float duct = line_aa(UV.y - 20.0, 0.55, f.y);
		c *= 1.0 - 0.5 * duct;
		ROUGHNESS = 0.9;
	} else {
		float near = 1.0 - smoothstep(0.03, 0.12, max(f.x, f.y));
		float gx = line_aa(abs(fract(UV.x / 0.3 + 0.5) - 0.5) * 0.3, 0.007, f.x);
		float gy = line_aa(abs(fract(UV.y / 0.15 + 0.5) - 0.5) * 0.15, 0.006, f.y);
		float id = hash12(floor(UV / vec2(0.3, 0.15)));
		c = vec3(0.62, 0.60, 0.53) * mix(1.0, 0.86 + 0.2 * id, near);
		c = mix(c, vec3(0.05, 0.24, 0.20), step(3.1, h) * step(h, 3.45));
		c = mix(c, vec3(0.17, 0.165, 0.16), step(h, 0.95) + step(4.35, h));
		c *= 1.0 - 0.5 * max(gx, gy) * near;
		c *= mix(1.0, 0.45, smoothstep(0.35, 0.9, n.g + 0.3 * n.r) * 0.8) * mix(0.55, 1.0, smoothstep(0.6, 2.2, h));
		float panel = line_aa(abs(fract(UV.x / 12.0 + 0.5) - 0.5) * 12.0, 0.05, f.x);
		c *= 1.0 - 0.6 * panel;
		ROUGHNESS = mix(0.24, 0.5, n.r);
	}
	ALBEDO = c;
	EMISSION = c * tunnel_light(UV.x, h) * 0.85;
	AO = 0.06;
	AO_LIGHT_AFFECT = 0.0;
	SPECULAR = 0.5;
}
