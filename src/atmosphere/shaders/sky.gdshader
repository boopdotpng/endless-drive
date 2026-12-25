shader_type sky;
// Colours come from atmosphere.gd keyframes. No TIME here: it would refresh the radiance map every frame.
#include "music.gdshaderinc"
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform vec3 zenith = vec3(0.01, 0.01, 0.03);
uniform vec3 horizon = vec3(0.06, 0.02, 0.08);
uniform vec3 glow = vec3(0.0);       // Around the sun and on lit cloud edges.
uniform vec3 cloud_lit = vec3(0.1);
uniform vec3 cloud_dark = vec3(0.02);
uniform vec3 sun_dir = vec3(0.0, 1.0, 0.0);
uniform vec3 moon_dir = vec3(0.0, 1.0, 0.0);
uniform vec3 city_a = vec3(0.30, 0.05, 0.22);
uniform vec3 city_b = vec3(0.05, 0.10, 0.28);
uniform vec3 ground = vec3(0.02);
uniform float night_k = 1.0;
uniform float city_k = 1.0;
uniform vec3 lit_dir = vec3(0.0);      // Towards a lit area, length 0..1. Set through atmosphere.gd light_dome.
uniform vec3 dome = vec3(0.42, 0.19, 0.06);
uniform float cover = 0.45;
uniform float overcast = 0.0;
uniform vec2 drift = vec2(0.0);

float hash13(vec3 p) { p = fract(p * 0.1031); p += dot(p, p.zyx + 31.32); return fract((p.x + p.y) * p.z); }

void sky() {
	vec3 d = EYEDIR;
	float up = max(d.y, 0.0);
	float mu = dot(d, sun_dir);
	// Gradient, warmer and wider towards the sun.
	vec3 col = mix(horizon, zenith, 1.0 - exp(-up * 4.2));
	float toward = pow(clamp(dot(normalize(vec3(d.x, 0.0, d.z) + 1e-5), lit_dir), 0.0, 1.0), 4.0);
	float side = pow(clamp(mu * 0.5 + 0.5, 0.0, 1.0), 3.0);
	col += glow * (0.55 * side * exp(-up * 5.5) + 0.35 * pow(max(mu, 0.0), 12.0) + 0.5 * pow(max(mu, 0.0), 180.0));
	// City light in the haze, uneven around the compass.
	float az = d.x * 0.7 + d.z * 0.5;
	vec3 city = mix(city_a, city_b, 0.5 + 0.5 * sin(az * 3.1 + 0.8)) * city_k * (1.0 + 0.30 * music_active * music_level);
	city += dome * 2.2 * toward * exp(-up * 3.0);
	col += city * night_k * (0.42 * exp(-up * 11.0) + 0.05 * exp(-up * 3.0));

	if (!AT_CUBEMAP_PASS && up > 0.0 && night_k > 0.02) {
		vec3 q = d * 190.0;
		vec3 c = floor(q);
		float h = hash13(c);
		float r = length(q - c - 0.5);
		float star = smoothstep(0.9955, 1.0, h) * smoothstep(0.42, 0.05, r);
		col += star * 1.6 * mix(vec3(1.0, 0.85, 0.7), vec3(0.75, 0.85, 1.0), fract(h * 9173.0)) * night_k * smoothstep(0.05, 0.4, up) * (1.0 - overcast);
	}
	if (!AT_CUBEMAP_PASS) {
		// Sun and moon discs. The light itself handles their shading.
		col += smoothstep(0.99994, 0.99997, mu) * (glow * 12.0 + 2.0) * step(-0.02, sun_dir.y) * (1.0 - overcast);
		float mm = dot(d, moon_dir);
		if (mm > 0.99) {
			vec3 mx = normalize(cross(moon_dir, vec3(0.0, 1.0, 0.0)));
			vec2 mp = vec2(dot(d, mx), dot(d, cross(mx, moon_dir))) / 0.0115;
			float r2 = dot(mp, mp);
			float face = 0.62 + 0.38 * texture(noise_tex, mp * 0.09 + 0.2).r;
			float lit = smoothstep(-0.15, 0.55, dot(vec3(mp, sqrt(max(1.0 - r2, 0.0))), normalize(vec3(-0.65, 0.25, 0.75))));
			col = mix(col, vec3(1.5, 1.45, 1.35) * face * (0.03 + lit), smoothstep(1.0, 0.93, sqrt(r2)) * night_k * (1.0 - overcast));
			col += vec3(0.10, 0.11, 0.17) * exp(-r2 * 0.05) * night_k * (1.0 - overcast);
		}
	}

	// Clouds on a flat deck, sheared by a second octave set.
	if (d.y > 0.005) {
		vec2 p = d.xz / (d.y + 0.10);
		vec4 a = texture(noise_tex, p * 0.055 + drift);
		vec4 b = texture(noise_tex, p * 0.21 + drift * 1.7 + a.rg * 0.03);
		float n = a.r * 0.62 + b.r * 0.28 + b.g * 0.10;
		float th = 1.0 - cover;
		float dens = smoothstep(th, th + 0.30, n);
		// Offset sample towards the light for cheap self-shadowing.
		vec3 ld = sun_dir.y > -0.12 ? sun_dir : moon_dir;
		vec2 lp = p + normalize(ld.xz + 1e-3) * 0.35;
		float n2 = texture(noise_tex, lp * 0.055 + drift).r * 0.62 + texture(noise_tex, lp * 0.21 + drift * 1.7 + a.rg * 0.03).r * 0.38;
		float lit = clamp(0.55 + (n - n2) * 2.6, 0.0, 1.0) * (1.0 - 0.45 * dens);
		vec3 cc = mix(cloud_dark, cloud_lit, lit);
		cc += glow * (0.55 * side * lit + 0.8 * pow(max(mu, 0.0), 10.0) * (1.0 - dens));
		cc += city * night_k * (0.07 + 0.50 * exp(-up * 5.0)) * (0.55 + 0.6 * n);
		float haze = smoothstep(0.0, 0.16, d.y);
		col = mix(col, cc, dens * haze * 0.94);
	}
	// Below the horizon the haze continues (distant fog and grazing reflections sample it), then turns to ground bounce.
	col = mix(col, ground + city * night_k * 0.08, smoothstep(-0.04, -0.45, d.y));
	COLOR = col;
}
