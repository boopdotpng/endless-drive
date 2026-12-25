// Shared by the distant city shaders. Vertices are in scene space (world_vertex_coords).
#include "res://src/atmosphere/shaders/music.gdshaderinc"
global uniform float night;
uniform vec3 haze = vec3(0.05, 0.03, 0.04);  // Horizon colour, from the environment's fog colour.
uniform vec3 warm = vec3(1.0, 0.46, 0.14);   // City light scattered in the haze.
uniform float clear_m = 9000.0;              // Distance at which daylight contrast falls to 1/e.
uniform float light_m = 26000.0;             // Same for bright lights at night.
uniform float office = 1.0;                  // Share of windows lit, by building use.
uniform float home = 1.0;
uniform float shop = 1.0;
instance uniform float fade = 1.0;
instance uniform float water_y = -10000.0;

float h11(float p) { p = fract(p * 0.1031); p *= p + 33.33; p *= p + p; return fract(p); }
float h12(vec2 p) { vec3 q = fract(vec3(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
float ign(vec2 p) { return fract(52.9829189 * fract(dot(p, vec2(0.06711056, 0.00583715)))); }

// The ground falls away with distance (refraction included): 10 m at 12 km, 61 m at 30 km.
float drop(float d) { return d * d / 1.48e7; }

// Slow turbulence near the horizon, in radians. Stronger over hot ground by day.
float shimmer(vec3 p, float d, float t) {
	float k = smoothstep(2500.0, 12000.0, d) * mix(0.00030, 0.00012, night);
	return k * (sin(t * 2.1 + p.x * 0.021 + p.y * 0.05) + sin(t * 3.3 - p.z * 0.017 + p.y * 0.09)) * 0.5;
}

// Keeps geometry past the far plane, still sorted by distance (reversed depth).
vec4 beyond(vec4 clip) { clip.z = max(clip.z, 0.0003); return clip; }
