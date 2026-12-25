// Near plants: trunk, leaf cards, fronds and foot in one surface.
// COLOR: r shade, g leaf id, b sway, a part (0 bark, 0.25 plain leaf colour, 0.5 ground tuft, 0.75 plain flower colour, 0.875 card in flower colour, 1 card).
// UV: atlas, or metres round and along for bark. UV2: card corner in metres; such cards turn to the viewer round VERTEX.
#include "plant_common.gdshaderinc"
uniform sampler2D leaves : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform float bark_style = 0.0;          // 0 furrowed, 1 palm rings, 2 patches (plane), 3 pale peeling (eucalyptus), 4 ribs
uniform float stiff = 1.0;               // divides the wind
uniform float fairy = 0.0;               // lights wound round the trunk
uniform vec3 c_ground_dark = vec3(0.028, 0.045, 0.014);
uniform vec3 c_ground_light = vec3(0.13, 0.15, 0.045);
varying flat float rnd;
varying flat float dist;
varying flat float p_season;
varying flat float part;
varying float foot;
#ifdef AERIAL
varying vec4 air;
#endif

#ifdef BAKE
uniform int bake_pass = 0;               // 0 shade, id, mask; 1 normal; 2 bare wood only
vec3 raw(vec3 c) { return mix(pow((c + vec3(0.055)) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(0.04045))); }
#endif

void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz;
	vec3 cam = MAIN_CAM_INV_VIEW_MATRIX[3].xyz;
	float size = length(MODEL_MATRIX[1].xyz);
#ifdef BAKE
	rnd = 0.5;
	p_season = 0.0;
#else
	rnd = tree_hash(o.xz, 0.0);
	p_season = season_here(o.y);
#endif
	part = COLOR.a;
	dist = distance(o, cam);
	foot = VERTEX.y * size;
	vec3 p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// One wind for the whole world: a slow gust rolling across the land, the trunk's lean, and flutter in the leaves.
	vec2 w = o.xz + world_origin.xy;
	float gust = 0.55 + 0.45 * sin(TIME * 0.55 - dot(w, vec2(0.0245, 0.0184)));
	float ph = rnd * 6.28;
	float bend = max(p.y - o.y, 0.0);
	vec2 lean = vec2(0.8, 0.6) * (0.35 + 0.65 * sin(TIME * 0.95 + ph)) * gust * bend * bend * 0.00055;
	vec3 flutter = vec3(sin(TIME * 2.1 + ph + VERTEX.y * 1.7), 0.6 * sin(TIME * 2.7 + VERTEX.x * 2.3 + ph), cos(TIME * 1.8 + VERTEX.z * 2.1)) * COLOR.b * 0.13 * (0.35 + 0.65 * gust);
#ifndef BAKE
	p += (vec3(lean.x, 0.0, lean.y) + flutter * size) / stiff;
#endif
	vec3 n = normalize(mat3(MODEL_MATRIX) * NORMAL);
	if (abs(UV2.x) + abs(UV2.y) > 0.0001) {
		vec3 side = INV_VIEW_MATRIX[0].xyz;
		vec3 up = INV_VIEW_MATRIX[1].xyz;
		vec3 q = (side * UV2.x + up * UV2.y) * size;
		// Each clump is lit as a small ball of its own inside the big one.
		n = normalize(n + q / (length(UV2) * size) * 0.62);
		p += q;
		if (IN_SHADOW_PASS) p -= INV_VIEW_MATRIX[2].xyz * length(UV2) * size * (0.8 + 0.6 * COLOR.g);
	}
#ifdef BAKE
	bool gone = (part > 0.4 && part < 0.6) || (part > 0.6 && (bake_pass == 2) == (COLOR.g > 0.001));
#else
	bool gone = !IN_SHADOW_PASS && (dist <= lod_in.x || dist >= lod_out.y);
	gone = gone || (IN_SHADOW_PASS && dist >= lod_out.y);
	// Twigs (leaf id 0) only show once the leaves thin out.
	if (part > 0.95 && (COLOR.g > plant_leaf_keep(rnd, p_season) || (COLOR.g < 0.001 && p_season < 1.15))) gone = true;
#endif
	if (gone) p = o;
	VERTEX = (VIEW_MATRIX * vec4(p, 1.0)).xyz;
	NORMAL = mat3(VIEW_MATRIX) * n;
#ifdef AERIAL
	air = aerial(p, CAMERA_POSITION_WORLD);
#endif
}

void fragment() {
#ifndef BAKE
	if (!IN_SHADOW_PASS && lod_cut(dist, FRAGCOORD.xy)) discard;
#endif
	vec3 col;
	vec3 made = vec3(0.0);               // what the bake keeps: shade, leaf id, mask
	float k = COLOR.r;
	float glow = 0.0;
	if (part < 0.1) {
		vec3 b = c_wood;
		vec4 a = texture(noise_tex, vec2(UV.x * 0.9, UV.y * 0.11) + rnd);
		vec4 q = texture(noise_tex, UV * vec2(0.35, 0.21) + rnd * 3.0);
		float ink = 1.0;
		if (bark_style > 3.5) { ink = 0.62 + 0.55 * abs(sin(UV.x * 21.0)); }
		else if (bark_style > 2.5) { b = mix(b, b * vec3(0.55, 0.47, 0.42), smoothstep(0.50, 0.62, a.r)); ink = 0.85 + 0.3 * q.g; }
		else if (bark_style > 1.5) { b = mix(b * vec3(0.52, 0.50, 0.42), b * vec3(1.35, 1.32, 1.12), smoothstep(0.44, 0.56, texture(noise_tex, UV * vec2(0.30, 0.17) + rnd).g)); }
		else if (bark_style > 0.5) { float r = fract(UV.y * 5.5 + a.r * 0.35); ink = mix(0.66 + 0.5 * smoothstep(0.05, 0.4, r), 0.95, smoothstep(12.0, 40.0, dist)); }
		else { ink = 0.62 + 0.85 * smoothstep(0.32, 0.68, a.r); }
		col = b * k * ink * (0.75 + 0.5 * q.r);
		made = vec3(k * ink * (0.75 + 0.5 * q.r) * 0.7, 0.5, 0.5);
		// Moss and damp at the foot.
		col = mix(col, col * vec3(0.55, 0.62, 0.42), smoothstep(1.4, 0.0, foot) * 0.6);
		if (fairy > 0.0) {
			vec2 g = vec2(UV.x * 5.0, UV.y * 5.0 + UV.x * 0.8);
			glow = mix(smoothstep(0.22, 0.05, length(fract(g) - 0.5)) * 5.0, 0.35, smoothstep(18.0, 55.0, dist)) * step(0.45, rnd) * fairy * night * step(0.4, foot);
		}
		BACKLIGHT = vec3(0.0);
	} else {
		vec4 c = vec4(0.6, COLOR.g, 0.0, 1.0);
		if (part > 0.8 || (part > 0.4 && part < 0.6)) {
			c = texture(leaves, UV);
			float lod = textureQueryLod(leaves, UV).x;
			float a = c.a * (1.0 + max(lod, 0.0) * 0.06);
			// A branch right in front of the lens melts away instead of filling the screen.
#ifndef BAKE
			a *= smoothstep(0.7, 2.6, length(VERTEX));
#endif
			if (a < 0.45) discard;
		}
		float hue = clamp(c.g * 0.6 + COLOR.g * 0.4, 0.0, 1.0);
		float shade = c.r * (0.42 + 0.72 * k);
		made = vec3(shade, hue, part > 0.7 && part < 0.95 ? 1.0 : c.b);
		if (part > 0.4 && part < 0.6) {
			col = mix(c_ground_dark, c_ground_light, clamp(shade * 1.2, 0.0, 1.0)) * mix(vec3(0.85, 1.0, 0.9), vec3(1.25, 1.05, 0.8), hue);
			col = mix(col, flower_paint(shade, hue, rnd), step(0.75, c.b));
		} else {
			col = leaf_paint(shade, hue, rnd, p_season);
			float f = part > 0.7 && part < 0.95 ? 1.0 : smoothstep(0.7, 0.8, c.b) * step(plant_season.x, blooms);
			col = mix(col, flower_paint(shade, hue, rnd), f);
			col = mix(col, c_wood * (0.4 + shade), smoothstep(0.3, 0.45, c.b) * (1.0 - smoothstep(0.55, 0.7, c.b)));
		}
		BACKLIGHT = col * translucent;
		if (!FRONT_FACING) NORMAL = -NORMAL;
	}
	// Contact darkening where the plant meets the ground, tinted so shade never turns grey.
	float low = part > 0.4 && part < 0.6 ? 1.0 : smoothstep(-0.2, 1.1, foot);
	col *= mix(vec3(0.42, 0.40, 0.50), vec3(1.0), low);
	ALBEDO = col * (1.0 - 0.25 * wetness);
	AO = clamp(0.35 + 0.75 * k, 0.0, 1.0) * mix(0.5, 1.0, low);
	AO_LIGHT_AFFECT = 0.25;
	ROUGHNESS = 0.75;                    // with the wrapped light this is the softness of the shaded side
	EMISSION = vec3(1.0, 0.70, 0.36) * glow;
#ifdef AERIAL
	FOG = air;
#endif
#ifdef BAKE
	ALBEDO = raw(bake_pass == 1 ? NORMAL * 0.5 + 0.5 : made);
	EMISSION = vec3(0.0);
#endif
}
