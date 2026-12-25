// Far plants: one upright card per tree that turns to the viewer, painted from the near mesh by tests/foliage_bake.
// cards: r shade, g leaf id, b mask, a cover. cards_n: rg normal seen by the camera, b cover of the bare tree.
// INSTANCE_CUSTOM.w: (variant + 1) / 8, or 0 to pick one from the position.
#include "plant_common.gdshaderinc"
uniform sampler2D cards : filter_linear_mipmap, repeat_disable;
uniform sampler2D cards_n : filter_linear_mipmap, repeat_disable;
uniform float first = 0.0;               // atlas cell of variant 0
uniform vec2 grid = vec2(16.0, 10.0);
uniform vec2 card = vec2(10.0, 10.0);    // metres covered by one cell
uniform float sink = 0.4;                // metres of the cell below the ground
uniform float fairy = 0.0;
varying flat float rnd;
varying flat float dist;
varying flat float p_season;
varying flat vec3 ax;
varying flat vec3 ay;
varying float foot;
#ifdef AERIAL
varying vec4 air;
#endif

void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz;
	vec3 cam = MAIN_CAM_INV_VIEW_MATRIX[3].xyz;
	vec2 s = vec2(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz));
	rnd = tree_hash(o.xz, 0.0);
	p_season = season_here(o.y);
	dist = distance(o, cam);
	vec3 back = INV_VIEW_MATRIX[2].xyz;
	vec3 side = normalize(cross(vec3(0.0, 1.0, 0.0), back) + vec3(1e-4, 0.0, 0.0));
	// Lean with the view so crowns still cover the ground from above.
	vec3 up = normalize(mix(vec3(0.0, 1.0, 0.0), cross(back, side), 0.5 * clamp(abs(back.y), 0.0, 1.0)));
	float v = INSTANCE_CUSTOM.w > 0.01 ? floor(INSTANCE_CUSTOM.w * 8.0 - 0.5) : floor(tree_hash(o.xz, 5.0) * 3.999);
	float flip = tree_hash(o.xz, 9.0) > 0.5 ? 1.0 : -1.0;
	vec2 q = vec2((UV.x - 0.5) * card.x, (1.0 - UV.y) * card.y - sink);
	float sway = sin(TIME * 0.95 + rnd * 6.28) * q.y * q.y * 0.0004;
	vec3 p = o + side * (q.x * s.x + sway) + up * q.y * s.y;
	if (IN_SHADOW_PASS) p -= back * card.x * 0.30 * s.x;
	if (dist <= lod_in.x || dist >= lod_out.y) p = o;
	foot = q.y * s.y;
	float cell = first + v;
	UV = (vec2(mod(cell, grid.x), floor(cell / grid.x)) + clamp(vec2(flip > 0.0 ? UV.x : 1.0 - UV.x, UV.y), 0.008, 0.992)) / grid;
	ax = side * flip;
	ay = up;
	VERTEX = (VIEW_MATRIX * vec4(p, 1.0)).xyz;
	NORMAL = mat3(VIEW_MATRIX) * back;
#ifdef AERIAL
	air = aerial(p, CAMERA_POSITION_WORLD);
#endif
}

void fragment() {
	vec4 c = texture(cards, UV);
	vec4 m = texture(cards_n, UV);
	float lod = max(textureQueryLod(cards, UV).x, 0.0);
	float grow = 1.0 + lod * 0.08;
	float wood = smoothstep(0.3, 0.45, c.b) * (1.0 - smoothstep(0.55, 0.7, c.b));
	if (falls > 0.0 && p_season > 1.0) {
		float keep = plant_leaf_keep(rnd, p_season);
		if (c.a < 0.3 || (wood < 0.5 && c.g > keep * 1.12 - 0.06)) { c.a = m.b; wood = 1.0; c.r = 0.45; }
	}
	if (c.a * grow < 0.45 || lod_cut(dist, FRAGCOORD.xy)) discard;
	float shade = c.r;
	vec3 col = leaf_paint(shade, c.g, rnd, p_season);
	float f = smoothstep(0.7, 0.8, c.b);
	f *= step(plant_season.x, blooms);
	col = mix(col, flower_paint(shade, c.g, rnd), f);
	col = mix(col, c_wood * (0.35 + 1.1 * shade), wood);
	vec3 n = vec3(m.rg * 2.0 - 1.0, 0.0);
	n.z = sqrt(max(0.05, 1.0 - dot(n.xy, n.xy)));
	vec3 w = ax * n.x + ay * n.y + cross(ax, ay) * n.z * sign(dot(cross(ax, ay), INV_VIEW_MATRIX[2].xyz));
	NORMAL = normalize(mat3(VIEW_MATRIX) * w);
	float low = smoothstep(-0.2, 1.3, foot);
	col *= mix(vec3(0.42, 0.40, 0.50), vec3(1.0), low);
	ALBEDO = col * (1.0 - 0.25 * wetness);
	BACKLIGHT = col * translucent * (1.0 - wood);
	AO = clamp(0.35 + 0.9 * shade, 0.0, 1.0) * mix(0.5, 1.0, low);
	AO_LIGHT_AFFECT = 0.25;
	ROUGHNESS = 0.75;
	EMISSION = vec3(1.0, 0.70, 0.36) * wood * 0.35 * fairy * night * step(0.45, rnd);
#ifdef AERIAL
	FOG = air;
#endif
}
