shader_type spatial;
render_mode fog_disabled;
// The Valley beyond the streamed tiles. inner = 1: baked aerial view, open where real tiles stand. inner = 0: relief and city to the horizon.
#include "res://src/atmosphere/shaders/common.gdshaderinc"
#include "far.gdshaderinc"
uniform float inner = 0.0;
uniform sampler2D aerial : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D loaded : filter_nearest;
uniform vec4 grid;       // corner x, z and size of the tile mask, map metres
uniform vec2 origin;     // map position of the scene origin
varying vec3 at;
varying float dist;
varying vec4 col;
void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz + vec3(origin.x, 0.0, origin.y);
	col = COLOR;
	vec3 v = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	dist = length(v);
	if (inner < 0.5) VERTEX = (inverse(MODELVIEW_MATRIX) * vec4(squeeze(v), 1.0)).xyz;
}
void fragment() {
	vec3 c;
	vec3 e = vec3(0.0);
	vec4 n = texture(noise_tex, at.xz / 1024.0);
	vec4 m = texture(noise_tex, at.xz / 128.0);
	if (inner > 0.5) {
		if (texture(loaded, (at.xz - grid.xy) / grid.zw).r > 0.5) discard;
		vec4 t = texture(aerial, UV);
		c = t.rgb * (0.85 + 0.3 * m.r);
		e = vec3(1.0, 0.45, 0.13) * t.a * t.a * night * 0.55;
	} else {
		vec3 town = mix(vec3(0.17, 0.155, 0.125), vec3(0.075, 0.095, 0.045), smoothstep(0.35, 0.65, m.r));
		vec2 f = fwidth(at.xz);
		float road = max(pulse_aa(at.x + 14.0, 804.6, 28.0, f.x), pulse_aa(at.z + 14.0, 804.6, 28.0, f.y));
		town = mix(town, vec3(0.16, 0.15, 0.14), road * 0.6);
		vec3 hill = mix(vec3(0.17, 0.125, 0.065), vec3(0.055, 0.058, 0.032), smoothstep(0.35, 0.62, n.g * 0.5 + m.r * 0.5));
		c = mix(hill, town, col.r);
		e = vec3(1.0, 0.45, 0.13) * col.r * night * (0.012 + road * 0.11);
	}
	float h = haze_at(dist);
	ALBEDO = c * (1.0 - h);
	EMISSION = e * (1.0 - h) + haze * h;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
