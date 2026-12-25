// Shared by every mountain material: seasons, layered aerial haze, valley fog. Values are pushed by mountain_kit.gd.
uniform float season = 0.0;              // 0 summer, 1 peak autumn, 2 bare. Everything between works.
uniform vec3 a_far = vec3(0.5, 0.65, 0.86);   // haze colour at the horizon
uniform vec3 a_near = vec3(0.12, 0.22, 0.45); // the blue that comes in first
uniform vec3 a_sun = vec3(0.0);          // sun colour x strength for forward scatter
uniform vec3 a_sun_dir = vec3(0.0, 1.0, 0.0);
uniform float a_density = 0.00005;       // per metre at 900 m altitude
uniform vec4 a_fog = vec4(0.0);          // amount 0..1, height over valley floor, softness, time
uniform vec3 a_fog_col = vec3(0.8);
uniform vec4 a_rect = vec4(0.0);         // scene xz of the floor map's corner, 1 / size
uniform vec2 a_wrap = vec2(0.0);         // map origin modulo 8192
uniform sampler2D floor_map : filter_linear, repeat_disable;
uniform sampler2D mist_noise : filter_linear_mipmap, repeat_enable;

vec2 map_xz(vec2 scene) { return scene + a_wrap; }

float valley_floor(vec2 xz) { return textureLod(floor_map, (xz - a_rect.xy) * a_rect.zw, 0.0).r; }

// Returns colour and opacity for FOG. p and cam are scene positions.
vec4 aerial(vec3 p, vec3 cam) {
	vec3 v = p - cam;
	float d = length(v);
	vec3 dir = v / max(d, 0.001);
	float mid = (p.y + cam.y) * 0.5;
	float k = a_density * exp(-(mid - 900.0) / 1700.0);
	float a = 1.0 - exp(-d * k);
	float s = max(dot(dir, a_sun_dir), 0.0);
	vec3 c = mix(a_near, a_far, smoothstep(0.10, 0.92, a));
	c += a_sun * (pow(s, 6.0) * 0.22 + pow(s, 48.0) * 0.35) * a;
	if (a_fog.x > 0.001) {
		vec2 m = map_xz(p.xz);
		vec4 n = textureLod(mist_noise, m / 4096.0 + vec2(a_fog.w * 0.0011, a_fog.w * 0.0004), 2.0);
		vec4 q = textureLod(mist_noise, m / 1024.0 - vec2(a_fog.w * 0.0021, 0.0), 1.0);
		float top = valley_floor(p.xz) + a_fog.y * (0.55 + 0.75 * n.r + 0.3 * (q.g - 0.5));
		float under = (top - p.y) / a_fog.z;
		// Length of the view ray below the fog's surface; its density grows with depth.
		float path = d * clamp((top - p.y) / max(cam.y - p.y, 1.0), 0.0, 1.0);
		float f = smoothstep(-0.15, 1.0, under) * (1.0 - exp(-path * 0.004)) * a_fog.x;
		f *= smoothstep(120.0, 900.0, d);
		vec3 fc = a_fog_col * (0.82 + 0.3 * n.g + 0.12 * q.r) + a_sun * pow(s, 4.0) * 0.18;
		// The fog sits at the far end of the ray, so the haze in front still tints it.
		c = mix(c, fc, f * (1.0 - a * 0.65) / max(f + a - f * a, 0.001));
		a = f + a - f * a;
	}
	return vec4(c, clamp(a, 0.0, 1.0));
}

// Local season: autumn comes first to the high ground.
float season_at(float y) { return season + clamp((y - 1000.0) / 1500.0, -0.4, 0.45) * smoothstep(0.1, 0.5, season) * (1.0 - smoothstep(1.7, 2.0, season)); }

// How much foliage a tree still carries.
float leaf_keep(float tree, float s) { return 1.0 - smoothstep(1.2, 1.78, s + (tree - 0.5) * 0.4) * (tree > 0.86 ? 0.55 : 0.97); }

vec3 leaf_color(float leaf, float tree, float s) {
	vec3 green = mix(vec3(0.028, 0.062, 0.012), vec3(0.085, 0.135, 0.028), leaf) * mix(vec3(0.75, 0.9, 0.9), vec3(1.25, 1.1, 0.8), fract(tree * 7.31));
	vec3 c = mix(vec3(0.50, 0.33, 0.055), vec3(0.50, 0.225, 0.04), smoothstep(0.24, 0.32, tree));
	c = mix(c, vec3(0.40, 0.115, 0.03), smoothstep(0.44, 0.52, tree));
	c = mix(c, vec3(0.29, 0.04, 0.03), smoothstep(0.64, 0.70, tree));
	c = mix(c, vec3(0.20, 0.095, 0.045), smoothstep(0.80, 0.86, tree));
	c = mix(c, vec3(0.17, 0.20, 0.045), smoothstep(0.90, 0.92, tree));
	c *= 0.62 + 0.62 * leaf;
	float turn = smoothstep(0.2, 0.85, s + (fract(tree * 3.7) - 0.5) * 0.5 + (leaf - 0.5) * 0.25);
	c = mix(c, vec3(0.19, 0.105, 0.05) * (0.7 + 0.5 * leaf), smoothstep(1.2, 1.7, s));
	return mix(green, c, turn);
}

// Whole-crown colour for distant forest, twigs included.
vec3 canopy_color(float tree, float fir, float s) {
	vec3 c = leaf_color(0.5, tree, s);
	c = mix(vec3(0.095, 0.082, 0.077) * (0.75 + 0.5 * fract(tree * 5.3)), c, leaf_keep(tree, s));
	return mix(c, vec3(0.016, 0.034, 0.018) * (0.8 + 0.6 * fract(tree * 9.1)), fir);
}
