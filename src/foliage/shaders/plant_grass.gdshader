shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap, specular_disabled;
// Painted grass tufts. INSTANCE_CUSTOM: x dry..green, y phase. They sink into the ground with distance.
global uniform float wetness;
global uniform vec4 world_origin;
uniform sampler2D leaves : filter_linear_mipmap, repeat_disable;
uniform vec2 focus;                      // scene xz of the car
uniform float reach = 70.0;
uniform vec3 c_dry = vec3(0.30, 0.24, 0.10);
uniform vec3 c_green = vec3(0.10, 0.16, 0.04);
uniform vec3 c_petal = vec3(0.85, 0.5, 0.1);
uniform float flowers = 0.1;
varying flat vec3 tone;
varying flat float bloom;

float hash(vec2 p) { vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973)); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }

void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz;
	vec2 w = o.xz + world_origin.xy;
	float f = 1.0 - smoothstep(reach * 0.45, reach, distance(o.xz, focus) * (0.85 + 0.3 * INSTANCE_CUSTOM.y));
	float h = 1.0 - UV.y;
	// Which tuft: short, tall and dry, or flowering in drifts.
	float pick = hash(floor(w * 3.0));
	float drift = hash(floor(w / 14.0 + pick * 0.6));
	bloom = step(1.0 - flowers, drift) * step(0.35, pick);
	float cell = bloom > 0.5 ? 18.0 : (pick + INSTANCE_CUSTOM.x * 0.6 < 0.55 ? 17.0 : (pick > 0.6 ? 23.0 : 16.0));
	UV = (vec2(mod(cell, 4.0), floor(cell / 4.0)) + clamp(UV, 0.012, 0.988)) / vec2(4.0, 6.0);
	float gust = 0.5 + 0.5 * sin(TIME * 0.9 - dot(w, vec2(0.061, 0.046)));
	VERTEX.xz += (vec2(0.8, 0.6) * gust * 0.16 + vec2(sin(TIME * 2.3 + w.x), cos(TIME * 1.9 + w.y)) * 0.035) * h * h;
	VERTEX.y = VERTEX.y * f - (1.0 - f) * 0.08;
	if (f <= 0.01) VERTEX = vec3(0.0, -2.0, 0.0);
	tone = mix(c_dry, c_green, clamp(INSTANCE_CUSTOM.x + (pick - 0.5) * 0.3, 0.0, 1.0)) * (0.85 + 0.3 * drift);
	NORMAL = vec3(0.0, 1.0, 0.0);        // lit like the ground it grows from
}

void fragment() {
	vec4 c = texture(leaves, UV);
	float lod = max(textureQueryLod(leaves, UV).x, 0.0);
	if (c.a * (1.0 + lod * 0.08) < 0.42) discard;
	vec3 col = tone * (0.35 + 1.15 * c.r) * mix(vec3(0.9, 0.98, 1.05), vec3(1.12, 1.03, 0.85), c.g);
	col = mix(col, c_petal * (0.4 + 0.8 * c.r) * mix(vec3(1.0, 0.8, 0.9), vec3(1.0, 1.15, 1.1), c.g), smoothstep(0.7, 0.8, c.b));
	ALBEDO = col * (1.0 - 0.3 * wetness);
	AO = clamp(0.3 + 1.1 * c.r, 0.0, 1.0);
	ROUGHNESS = 0.7;
	BACKLIGHT = col * 0.45;
	if (!FRONT_FACING) NORMAL = -NORMAL;
}
