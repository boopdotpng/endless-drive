// Shared by every plant shader. Colour is made here from three painted numbers: shade, leaf id and mask.
// The palette comes from Plants.SPECIES. Seasons come from the global plant_season:
// x: -1 blossom, 0 summer, 1 peak autumn, 2 bare. y: added per metre above z (autumn starts on high ground).
global uniform float wetness;
global uniform float night;
global uniform vec4 world_origin;
global uniform vec4 plant_season;

uniform vec3 c_dark;                     // shaded side of the crown
uniform vec3 c_light;                    // lit side
uniform vec3 c_flower = vec3(0.8, 0.5, 0.6);
uniform vec3 c_wood = vec3(0.12, 0.10, 0.085);
uniform vec3 c_fall_a = vec3(0.45, 0.24, 0.04);
uniform vec3 c_fall_b = vec3(0.34, 0.08, 0.03);
uniform float falls = 0.0;               // 1: deciduous
uniform float blooms = 9.0;              // blossom shows while the season is below this, else it paints as leaf
uniform float vary = 0.5;                // tree to tree difference
uniform float translucent = 0.5;
uniform vec2 lod_in = vec2(-2.0, -1.0);  // metres over which this level fades in
uniform vec2 lod_out = vec2(1e6, 1.1e6); // and out

float tree_hash(vec2 xz, float k) {
	vec2 p = floor((xz + world_origin.xy) * 2.0 + 0.25);
	p -= floor(p / 8192.0) * 8192.0;     // world_origin wraps at 4096 m
	vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973) + k * 0.137);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float season_here(float y) {
	float s = plant_season.x;
	return s + clamp((y - plant_season.z) * plant_season.y, -0.4, 0.45) * smoothstep(0.1, 0.5, s) * (1.0 - smoothstep(1.7, 2.0, s));
}

// Share of the leaves still on the tree.
float plant_leaf_keep(float rnd, float s) { return 1.0 - falls * smoothstep(1.2, 1.8, s + (rnd - 0.5) * 0.4) * 1.03; }

vec3 leaf_paint(float shade, float hue, float rnd, float s) {
	// Two painter's moves: lit leaves turn warm, shaded ones cool; each tree leans its own way.
	float t = clamp(shade * 1.25 - 0.12, 0.0, 1.0);
	vec3 c = mix(c_dark, c_light, t * t * (3.0 - 2.0 * t));
	c *= mix(vec3(0.86, 0.96, 1.08), vec3(1.16, 1.04, 0.78), hue * 0.55 + rnd * 0.45);
	c *= 1.0 + (rnd - 0.5) * vary * 0.7;
	if (falls > 0.0 && s > 0.1) {
		vec3 f = mix(c_fall_a, c_fall_b, smoothstep(0.25, 0.75, fract(rnd * 3.7) + (hue - 0.5) * 0.35)) * (0.30 + 1.15 * t);
		f = mix(f, vec3(0.17, 0.095, 0.05) * (0.4 + t), smoothstep(1.25, 1.75, s));
		c = mix(c, f, falls * smoothstep(0.2, 0.85, s + (fract(rnd * 5.3) - 0.5) * 0.5 + (hue - 0.5) * 0.3));
	}
	return c;
}

vec3 flower_paint(float shade, float hue, float rnd) {
	return c_flower * (0.35 + 0.95 * shade) * mix(vec3(0.92, 0.88, 1.06), vec3(1.08, 1.06, 0.96), hue) * (0.9 + 0.2 * rnd);
}

// Still, fine pattern for cross-fading levels; a different phase per frame is left to the upscaler's jitter.
float fade_noise(vec2 px) { return fract(52.9829189 * fract(dot(px, vec2(0.06711056, 0.00583715)))); }

float lod_fade(float d) { return smoothstep(lod_in.x, lod_in.y, d) - smoothstep(lod_out.x, lod_out.y, d); }

// True where a pixel belongs to another level. Neighbouring levels use opposite halves of the pattern.
bool lod_cut(float d, vec2 px) {
	float n = fade_noise(px);
	return n >= smoothstep(lod_in.x, lod_in.y, d) || n < smoothstep(lod_out.x, lod_out.y, d);
}
