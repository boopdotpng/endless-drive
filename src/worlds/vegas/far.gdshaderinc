// Shared by the far-away meshes. Vertices are in scene space (world_vertex_coords).
global uniform float night;
uniform vec3 haze = vec3(0.05, 0.03, 0.04);  // Horizon colour, from the environment's fog colour.
uniform vec3 sun_side = vec3(0.0);           // Extra haze towards the low sun.
uniform vec3 sun_dir = vec3(0.0, 1.0, 0.0);
uniform vec3 glow_at = vec3(0.0);            // Centre of the Strip in scene space.
uniform float clear_m = 42000.0;             // Desert air: distance at which contrast falls to 1/e.

float h12(vec2 p) { vec3 q = fract(vec3(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
// The ground falls away with distance, refraction included.
float drop(float d) { return d * d / 1.48e7; }
// Hot ground bends the light by day; at night only a little.
float shimmer(vec3 p, float d) {
	float k = smoothstep(900.0, 7000.0, d) * mix(0.00055, 0.00010, night);
	return k * (sin(TIME * 2.3 + p.x * 0.021 + p.y * 0.05) + sin(TIME * 3.7 - p.z * 0.017 + p.y * 0.09)) * 0.5;
}
// Keeps geometry past the far plane, still sorted by distance (reversed depth).
vec4 beyond(vec4 clip) { clip.z = max(clip.z, 0.0005); return clip; }
vec3 air(vec3 dir) { return haze + sun_side * pow(max(dot(normalize(vec3(dir.x, 0.0, dir.z)), normalize(vec3(sun_dir.x, 0.001, sun_dir.z))), 0.0), 6.0); }
