shader_type spatial;
render_mode cull_disabled;
// Rubble masonry, cast concrete, bare rock and old timber for parkway structures.
// UV metres. COLOR.rgb tint, COLOR.a: 0 masonry, 0.25 concrete, 0.5 timber, 0.75 tunnel lining (no sky, no sun).
// UV2.x on the lining: metres to the nearest portal.
#include "kit/mountain.gdshaderinc"
global uniform float wetness;
uniform vec3 daylight = vec3(0.0);        // sky light reaching into a tunnel mouth
global uniform float night;
uniform sampler2D stone : filter_linear_mipmap_anisotropic, repeat_enable;
varying vec4 air;
varying flat float mode;

void vertex() {
	mode = floor(COLOR.a * 4.0 + 0.5);
	air = mode > 2.5 ? vec4(0.0) : aerial((MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz, CAMERA_POSITION_WORLD);
}

void fragment() {
	vec4 n = texture(mist_noise, UV / 7.0);
	vec4 f = texture(mist_noise, UV / 1.6);
	vec3 col;
	float rough = 0.92, ao = 1.0;
	vec2 bump = vec2(0.0);
	if (mode < 0.5) {
		vec2 u = UV / 4.0;
		vec4 s = texture(stone, u);
		float e = 0.006;
		bump = vec2(s.r - texture(stone, u + vec2(e, 0.0)).r, s.r - texture(stone, u + vec2(0.0, e)).r) * 1.6;
		col = mix(vec3(0.17, 0.16, 0.145), vec3(0.33, 0.30, 0.255), s.g) * mix(vec3(0.92, 0.97, 1.05), vec3(1.12, 1.0, 0.86), fract(s.g * 5.7));
		col *= 0.35 + 0.8 * s.r;
		col = mix(col, vec3(0.13, 0.15, 0.09), smoothstep(0.55, 0.75, n.r) * 0.5);
		ao = 0.4 + 0.6 * s.r;
	} else if (mode < 1.5) {
		float streak = texture(mist_noise, vec2(UV.x / 2.0, UV.y / 30.0)).b;
		col = vec3(0.29, 0.275, 0.25) * (0.75 + 0.35 * f.a) * (1.0 - 0.35 * smoothstep(0.5, 0.8, streak * 0.7 + n.g * 0.3));
	} else if (mode < 2.5) {
		float grain = texture(mist_noise, vec2(UV.x / 3.0, UV.y * 1.4)).a;
		col = mix(vec3(0.10, 0.085, 0.07), vec3(0.24, 0.215, 0.185), grain);
	} else {
		// Drilled rock sealed with old concrete: seeps, soot over the lanes.
		vec4 r = texture(mist_noise, UV / vec2(11.0, 6.0));
		float seep = smoothstep(0.6, 0.78, texture(mist_noise, vec2(UV.x / 5.0, UV.y / 40.0 + r.r * 0.05)).g);
		col = mix(vec3(0.20, 0.19, 0.175), vec3(0.40, 0.385, 0.35), r.b * 0.6 + f.a * 0.4) * (1.0 - 0.55 * seep);
		rough = mix(0.85, 0.28, seep);
		bump = (vec2(r.b, f.b) - 0.5) * 0.8;
		ao = 0.0;
	}
	col *= COLOR.rgb * (mode < 2.5 ? 1.0 - 0.3 * wetness : 1.0);
	ALBEDO = col;
	NORMAL = normalize((FRONT_FACING ? NORMAL : -NORMAL) + (dFdx(UV.x) >= 0.0 ? 1.0 : -1.0) * vec3(bump.x, bump.y, 0.0) * 0.8);
	ROUGHNESS = mode < 2.5 ? mix(rough, rough * 0.6, wetness) : rough;
	SPECULAR = 0.3;
	AO = ao;
	AO_LIGHT_AFFECT = 0.0;
	if (mode > 2.5) EMISSION = col * (daylight * exp(-UV2.x / 9.0) * (1.0 + 2.0 * exp(-UV2.x / 2.5)) + vec3(0.013, 0.0125, 0.013));
	FOG = air;
}

void light() {
	float nl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	float sun = LIGHT_IS_DIRECTIONAL && mode > 2.5 ? 0.0 : 1.0;
	DIFFUSE_LIGHT += nl * ATTENUATION * LIGHT_COLOR / PI * sun;
	vec3 h = normalize(LIGHT + VIEW);
	float p = mix(8.0, 90.0, 1.0 - ROUGHNESS);
	SPECULAR_LIGHT += pow(clamp(dot(NORMAL, h), 0.0, 1.0), p) * (p + 8.0) / 25.0 * 0.04 * nl * ATTENUATION * LIGHT_COLOR * sun * SPECULAR_AMOUNT;
}
