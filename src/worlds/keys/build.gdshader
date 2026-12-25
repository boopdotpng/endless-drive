shader_type spatial;
// Houses, shops and boats. COLOR rgb tint, a roughness. UV metres. UV2.x surface kind (keys_mesh.gd), +16 for things afloat. UV2.y seed.
#include "res://src/atmosphere/shaders/common.gdshaderinc"
varying flat float kind;
varying flat float seed;
varying vec3 lp;

void vertex() {
	kind = UV2.x;
	seed = UV2.y;
	if (kind > 15.5) {
		kind -= 16.0;
		VERTEX.y += (sin(TIME * 0.9 + seed * 6.28) * 0.07 + sin(TIME * 0.53 + seed * 17.0 + VERTEX.x * 0.25) * 0.05) * step(-0.5, VERTEX.y);
	}
	lp = VERTEX;
}

void fragment() {
	int k = int(kind + 0.5);
	vec3 col = COLOR.rgb;
	float rough = COLOR.a;
	float metal = 0.0;
	vec4 n = texture(noise_tex, vec2(lp.x + lp.z, lp.y) / 9.0 + seed);
	float fy = length(vec2(dFdx(UV.y), dFdy(UV.y)));
	float fx = length(vec2(dFdx(UV.x), dFdy(UV.x)));
	col *= 0.86 + 0.28 * n.r;
	float ly = length(vec2(dFdx(lp.y), dFdy(lp.y)));
	vec3 e = vec3(0.0);
	if (k == 1) {
		col *= 1.0 - 0.42 * pulse_aa(lp.y, 0.19, 0.03, ly);
	} else if (k == 2) {
		col *= 1.0 - 0.35 * pulse_aa(UV.x, 0.45, 0.045, fx);
		col = mix(col, vec3(0.20, 0.09, 0.045), smoothstep(0.62, 0.8, n.g) * 0.5);
		rough = 0.62;
		metal = 0.1;
	} else if (k == 3) {
		vec4 s = texture(noise_tex, vec2(UV.x * 0.9, UV.y * 0.07));
		col *= 0.45 + 0.9 * s.a;
		col *= 1.0 - 0.45 * pulse_aa(UV.y, 0.55, 0.12, fy);
	} else if (k == 4) {
		float lit = step(hash12(vec2(seed * 91.7, floor(lp.x * 0.37) + floor(lp.z * 0.41) * 7.0 + floor(lp.y / 2.4) * 3.0)), 0.62);
		float bar = max(pulse_aa(UV.x - 0.02, 0.5, 0.05, fx), pulse_aa(UV.y - 0.02, 0.62, 0.05, fy));
		vec3 warm = mix(vec3(1.0, 0.56, 0.22), vec3(1.0, 0.75, 0.45), hash11(seed * 37.0 + floor(lp.x * 0.3)));
		e = warm * lit * night * (1.5 + 1.6 * smoothstep(0.0, 1.3, UV.y)) * (1.0 - 0.8 * bar);
		col = mix(col, vec3(0.6), bar * 0.8);
		rough = mix(0.06, 0.5, bar);
	} else if (k == 5) {
		e = COLOR.rgb * 7.0 * mix(0.05, 1.0, night);
		rough = 0.4;
	} else if (k == 6) {
		col *= 1.0 - 0.5 * pulse_aa(lp.y, 0.09, 0.03, ly);
	} else if (k == 7) {
		col *= (0.8 + 0.4 * hash11(floor(UV.y / 0.16) + seed * 9.0)) * (1.0 - 0.55 * pulse_aa(UV.y, 0.16, 0.012, fy));
	} else if (k == 8) {
		e = COLOR.rgb * 9.0 * mix(0.16, 1.0, night);
	}
	ALBEDO = col * (1.0 - 0.3 * wetness);
	ROUGHNESS = mix(rough, rough * 0.6, wetness);
	METALLIC = metal;
	SPECULAR = 0.4;
	EMISSION = e;
}
