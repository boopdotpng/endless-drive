shader_type spatial;
render_mode world_vertex_coords, unshaded, blend_add, depth_draw_never, fog_disabled, shadows_disabled, cull_disabled;
// Lights mirrored in water, laid on the water surface so that anything nearer hides them.
// VERTEX = the light, UV = corner (x -1..1, y 0 far .. 1 near), COLOR = tint, CUSTOM0 = width m, strength, seed, kind (0 office, 1 home, 2 always).
#include "skyline.gdshaderinc"
varying vec2 q;
varying flat vec4 col;
varying flat float seed;
varying vec2 on_water;

void vertex() {
	float hc = max(CAMERA_POSITION_WORLD.y - water_y, 0.4);
	vec3 to = VERTEX - CAMERA_POSITION_WORLD;
	float hl = max(VERTEX.y - water_y, 0.0);
	to.y = 0.0;
	float d = length(to);
	vec3 dir = to / max(d, 1.0);
	// Angle below the horizon of the mirror image; waves pull it towards the viewer.
	float a = (hl + hc) / d + drop(d) / d;
	float ang = mix(a * 0.45 + 0.0006, a * 2.1 + 0.035, UV.y);
	float t = min(hc / ang, d * 0.97);
	float w = (CUSTOM0.x / d + 0.0011) * (1.0 + 0.6 * UV.y);
	vec3 p = CAMERA_POSITION_WORLD + (dir + vec3(-dir.z, 0.0, dir.x) * UV.x * w) * t;
	p.y = water_y + 0.03;
	float lit = CUSTOM0.w < 0.5 ? office : (CUSTOM0.w < 1.5 ? home : 1.0);
	col = vec4(COLOR.rgb, CUSTOM0.y * 1.35 * lit * night * fade * exp(-d / light_m) * pow(3000.0 / max(d, 800.0), 0.7) * step(-9000.0, water_y));
	q = vec2(UV.x, UV.y);
	seed = CUSTOM0.z;
	on_water = p.xz;
	VERTEX = p;
	vec4 clip = PROJECTION_MATRIX * VIEW_MATRIX * vec4(p, 1.0);
	clip.z *= 1.004;
	POSITION = beyond(clip);
}

void fragment() {
	float x = exp(-q.x * q.x * 3.5) - 0.03;
	float y = smoothstep(0.0, 0.04, q.y) * pow(1.0 - q.y, 1.6);
	// Broken by ripples: short bright dashes that drift.
	float r = q.y * 34.0 / (0.35 + q.y);
	float a = sin(r * 2.3 + seed * 40.0 + TIME * 0.9) + sin(r * 5.1 - TIME * 1.7 + q.x * 2.0 + seed * 17.0);
	float dash = mix(0.55, 0.5 + 0.5 * a * 0.5, 0.75);
	ALBEDO = max(col.rgb * col.a * x * y * dash, 0.0);
}
