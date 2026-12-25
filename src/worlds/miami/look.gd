extends RefCounted
## Materials and colours of Miami. warm() runs once on the main thread; workers read the finished dictionary.

const Shared := preload("res://src/worlds/shared_gen/gen_materials.gd")
const NEON := {
	"neon_pink": Color(1.0, 0.10, 0.42), "neon_aqua": Color(0.04, 0.85, 0.95), "neon_lemon": Color(1.0, 0.78, 0.10),
	"neon_violet": Color(0.50, 0.16, 1.0), "neon_coral": Color(1.0, 0.26, 0.10), "neon_white": Color(1.0, 0.86, 0.66), "neon_mint": Color(0.12, 1.0, 0.55),
}
const SODIUM := Color(1.0, 0.50, 0.13)
const WARM := Color(1.0, 0.62, 0.28)

const WALL := """shader_type spatial;
// Painted stucco: soft weathering, rain streaks under ledges, damp at the foot. COLOR linear rgb, UV.x roughness.
global uniform float wetness;
global uniform float night;
uniform sampler2D noise_tex : filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 p;
varying vec3 q;
void vertex(){ p = VERTEX; q = NORMAL; }
void fragment(){
	vec2 uv = abs(q.y) > 0.6 ? p.xz : vec2(p.x * abs(q.z) + p.z * abs(q.x), p.y);
	float big = texture(noise_tex, uv / 13.0).r;
	float fine = texture(noise_tex, uv / 1.7).g;
	float streak = abs(q.y) > 0.6 ? 0.5 : texture(noise_tex, vec2(uv.x / 9.0, uv.y / 70.0)).g;
	vec3 c = COLOR.rgb * (0.84 + 0.22 * big + 0.10 * (fine - 0.5));
	c *= 1.0 - 0.10 * smoothstep(0.55, 0.85, streak);
	ALBEDO = c;
	ROUGHNESS = mix(UV.x, UV.x * 0.55, wetness * (0.4 + 0.6 * big));
	METALLIC = UV.y;
	SPECULAR = 0.4;
}"""

const GLASS := """shader_type spatial;
// Casement window or shopfront. UV 0..1, UV2 size in metres, COLOR.rgb lamp, COLOR.a seed.
global uniform float night;
varying flat vec4 c;
varying flat vec2 z;
float h(float x){ return fract(sin(x * 91.17) * 4375.85); }
void vertex(){ c = COLOR; z = UV2; }
void fragment(){
	vec2 m = UV * z;
	vec2 f = max(fwidth(m), vec2(1e-4));
	float shop = step(2.45, z.y);
	vec2 e = min(m, z - m);
	float frame = 1.0 - smoothstep(0.05, 0.05 + f.x, e.x) * smoothstep(0.05, 0.05 + f.y, e.y);
	float step_y = mix(0.46, 9.0, shop);
	float step_x = mix(z.x * 0.5, 1.6, shop);
	float bars = max(1.0 - smoothstep(0.02, 0.02 + f.y, abs(fract(m.y / step_y + 0.5) - 0.5) * step_y), 1.0 - smoothstep(0.025, 0.025 + f.x, abs(fract(m.x / step_x + 0.5) - 0.5) * step_x));
	frame = max(frame, bars * (1.0 - smoothstep(0.02, 0.10, max(f.x, f.y))));
	float s = c.a;
	float lit = max(step(h(s), 0.46), shop) * smoothstep(0.0, 0.3, night * 1.3 - h(s + 0.3) * 0.7);
	float drape = smoothstep(0.17 + 0.2 * h(s + 0.7), 0.15 + 0.2 * h(s + 0.7), abs(UV.x - 0.5) < 0.0 ? 1.0 : min(UV.x, 1.0 - UV.x));
	float fold = 0.75 + 0.25 * sin(UV.x * z.x * 46.0);
	float blind = step(0.72, h(s + 0.9)) * (1.0 - shop);
	// Look past the glass: the back wall slides against the frame.
	vec3 v = normalize(VIEW);
	vec2 in_uv = UV - v.xy / max(v.z, 0.25) * vec2(0.35, 0.18);
	float lamp = exp(-6.0 * length((in_uv - vec2(0.3 + 0.4 * h(s + 0.2), 0.72)) * vec2(1.0, 1.3)));
	float room = 0.30 + 0.45 * smoothstep(-0.1, 1.0, in_uv.y) + 1.5 * lamp;
	float things = step(in_uv.y, 0.22 + 0.22 * h(floor(in_uv.x * z.x * 1.6) + s * 9.0)) * 0.7;
	vec3 em = c.rgb * room * (1.0 - things * 0.75);
	em = mix(em, c.rgb * 0.62 * fold, max(drape * (1.0 - shop), blind));
	if (shop > 0.5) {
		// Shelves of small goods at the back, a dressed window in front.
		vec2 g = in_uv * z / vec2(0.34, 0.46);
		vec2 id = floor(g);
		vec3 goods = 0.35 + 0.65 * fract(sin(vec3(1.0, 2.0, 3.0) * (id.x * 12.7 + id.y * 31.1 + s * 57.0)) * 437.5);
		float item = step(0.14, fract(g.x)) * step(0.10, fract(g.y)) * step(fract(g.y), 0.45 + 0.5 * goods.r) * step(id.y, 4.0);
		em = c.rgb * mix(0.34 + 0.9 * lamp, 0.55 * mix(1.0, goods.g, 0.6), item * 0.75) * mix(vec3(1.0), goods, item * 0.7);
		float fig = step(length((vec2(fract(m.x / 1.55 + s) - 0.5, (m.y - 1.45) * 0.60)) * vec2(1.55, 1.0)), 0.13) + step(abs(fract(m.x / 1.55 + s) - 0.5) * 1.55, 0.17 + 0.09 * smoothstep(1.2, 0.3, m.y)) * step(m.y, 1.25);
		em *= 1.0 - 0.80 * min(fig, 1.0) * step(0.45, h(floor(m.x / 1.55 + s) + s));
	}
	ALBEDO = mix(vec3(0.012, 0.018, 0.022), vec3(0.62, 0.62, 0.58), frame);
	ROUGHNESS = mix(0.05, 0.5, frame);
	SPECULAR = 0.65;
	EMISSION = em * lit * (1.0 - frame) * mix(0.95, 1.15, shop);
}"""

const HALO := """shader_type spatial;
// Neon spill on a wall. UV.x -1..1 across the tube, UV2.x strength. Breathes with the tubes.
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, cull_disabled, skip_vertex_transform;
global uniform float night;
#include "res://src/atmosphere/shaders/music.gdshaderinc"
void vertex(){ VERTEX = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz * 0.9985; }
void fragment(){
	float r = abs(UV.x);
	float g = (exp(-r * 5.0) - 0.0067) * (1.0 - r);
	float far = smoothstep(620.0, 260.0, length(VERTEX));
	ALBEDO = COLOR.rgb * g * UV2.x * mix(0.05, 0.85, night) * far * music_breathe();
	ALPHA = 1.0;
}"""

const FLOOD := """shader_type spatial;
// Wall painted by floodlights from below. COLOR.rgb light, UV.x 0 at the lamp to 1 at the top of its throw. UV2 = bay width m, metres along.
render_mode unshaded, shadows_disabled, fog_disabled;
global uniform float night;
global uniform float music_active;
global uniform vec4 music_tint : source_color;
varying flat vec4 c;
void vertex(){ c = COLOR; }
void fragment(){
	float bay = UV2.x;
	float x = fract(UV2.y / bay);
	float fx = fwidth(UV2.y) / bay;
	float fin = mix(smoothstep(0.30, 0.40, abs(x - 0.5)), 0.35, smoothstep(0.1, 0.5, fx));
	float y = UV.y / 3.9;
	float fy = fwidth(y);
	float slab = mix(smoothstep(0.36, 0.42, abs(fract(y) - 0.5)), 0.2, smoothstep(0.1, 0.5, fy));
	vec3 stone = mix(vec3(0.10, 0.11, 0.13), vec3(0.62, 0.60, 0.57), max(fin, slab));
	vec3 day = stone * vec3(0.50, 0.50, 0.55) * (1.0 - night * 0.96);
	// Slow serene pastel drift across Miami Tower's tiers (magenta -> cyan -> warm gold, ~35 s period).
	float drift = 0.5 + 0.5 * sin(TIME * 0.18 + UV.y * 0.018);
	vec3 pastel = mix(vec3(0.95, 0.18, 0.65), vec3(0.12, 0.78, 1.0), drift);
	vec3 shifted = mix(c.rgb, mix(pastel, vec3(1.0, 0.62, 0.22), 0.35 * (0.5 + 0.5 * cos(TIME * 0.14 + UV.y * 0.012))), 0.38);
	vec3 col = mix(shifted, music_tint.rgb, 0.45 * music_active * c.a);
	float fall = exp(-UV.x * 1.5) * 0.9 + 0.22;
	float office = step(0.80, fract(sin(floor(y) * 12.99 + floor(UV2.y / bay) * 78.2) * 43758.5)) * (1.0 - max(fin, slab));
	vec3 lit = day + (col * stone * fall * 1.9 + vec3(0.80, 0.95, 0.72) * office * 0.35) * night;
	float air = exp(-length(VERTEX) * 0.00013);
	ALBEDO = mix(mix(vec3(0.42, 0.40, 0.46), vec3(0.10, 0.045, 0.085), night), lit, air);
}"""

const TERRAZZO := """shader_type spatial;
global uniform float wetness;
varying vec3 p;
float h(vec2 v){ return fract(sin(dot(v, vec2(12.9898, 78.233))) * 43758.5453); }
void vertex(){ p = VERTEX; }
void fragment(){
	vec2 q = p.xz;
	float f = max(fwidth(q.x), fwidth(q.y));
	vec2 cell = floor(q / 0.035);
	float chip = mix(h(mod(cell, 512.0)), 0.5, smoothstep(0.02, 0.06, f));
	vec2 g = abs(fract(q / 1.2) - 0.5) * 1.2;
	float brass = (1.0 - smoothstep(0.012, 0.012 + f, 0.6 - max(g.x, g.y))) * (1.0 - smoothstep(0.02, 0.2, f));
	vec3 c = COLOR.rgb * (0.80 + 0.35 * chip);
	ALBEDO = mix(c, vec3(0.55, 0.38, 0.14), brass);
	METALLIC = brass * 0.8;
	ROUGHNESS = mix(0.22, 0.10, wetness);
}"""

const SAND := """shader_type spatial;
// Beach: raked dry sand inland, dark and mirror-smooth at the waterline (COLOR.r = 1 there).
global uniform float wetness;
global uniform vec4 world_origin;
uniform sampler2D noise_tex : filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 w;
void vertex(){ w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz + vec3(world_origin.x, 0.0, world_origin.y); }
void fragment(){
	float a = texture(noise_tex, w.xz / 64.0).r;
	float b = texture(noise_tex, w.xz / 4.0).g;
	float d = texture(noise_tex, w.xz / 1.0).a;
	float wet = smoothstep(0.42, 0.62, COLOR.r + (a - 0.5) * 0.25);
	vec3 c = mix(vec3(0.60, 0.50, 0.37), vec3(0.70, 0.60, 0.46), a) * (0.80 + 0.28 * b + 0.12 * (d - 0.5));
	c *= mix(1.0, 0.72, wetness * 0.8);
	ALBEDO = mix(c, vec3(0.17, 0.14, 0.11), wet);
	ROUGHNESS = mix(0.95, 0.12, wet);
	SPECULAR = mix(0.2, 0.5, wet);
	float e = (b - 0.5) * 0.5 * (1.0 - wet);
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(vec3(e, 1.0, (a - 0.5) * 0.4 * (1.0 - wet))), 0.0)).xyz);
}"""

const SURF := """shader_type spatial;
// Low breakers rolling up the sand. UV = (0 offshore .. 1 up the beach, metres along the shore).
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
global uniform float night;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
void fragment(){
	float n = texture(noise_tex, vec2(UV.y / 90.0, 0.3)).r - 0.5;
	float n2 = texture(noise_tex, vec2(UV.y / 17.0, UV.x * 1.5 + TIME * 0.03)).g;
	float foam = 0.0;
	for (int i = 0; i < 3; i++) {
		float ph = fract(TIME * 0.075 + float(i) / 3.0 + n * 0.55);
		float at = 1.0 - pow(1.0 - ph, 1.6);
		float d = at * 0.93 - UV.x;
		float crest = smoothstep(-0.006, 0.006, d) * exp(-max(d, 0.0) * mix(26.0, 9.0, ph));
		foam += crest * smoothstep(0.0, 0.12, ph) * smoothstep(1.0, 0.72, ph) * (0.35 + 0.95 * smoothstep(0.32, 0.62, n2 + 0.25 * crest));
	}
	ALBEDO = vec3(0.78, 0.84, 0.86);
	ROUGHNESS = 0.6;
	EMISSION = vec3(0.10, 0.14, 0.20) * foam * night * 0.5;
	ALPHA = clamp(foam, 0.0, 0.9) * smoothstep(0.0, 0.08, UV.x);
}"""

const FROND := """shader_type spatial;
// Palm fronds. UV.x -1..1 across the leaflets, UV.y 0 at the stalk .. 1 at the tip. COLOR.r sway, COLOR.g shade.
render_mode cull_disabled;
global uniform float night;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform float comb = 34.0;
void vertex(){
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 o = MODEL_MATRIX[3].xyz;
	float ph = dot(o.xz, vec2(0.37, 0.23));
	float gust = 0.55 + 0.45 * sin(TIME * 0.37 + ph * 0.05);
	vec2 b = vec2(sin(TIME * 1.15 + ph) + 0.4 * sin(TIME * 2.9 + ph * 2.0 + UV.y * 3.0), 0.6 * cos(TIME * 0.93 + ph));
	w.xz += b * COLOR.r * 0.17 * gust;
	w.y += sin(TIME * 2.3 + ph + UV.y * 5.0 + COLOR.b * 6.3) * COLOR.r * UV.y * 0.07 * gust;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(w, 1.0)).xyz;
}
void fragment(){
	if (UV.y >= 0.0) {
		float e = abs(UV.x);
		float k = UV.y * comb + e * 2.6;
		float f = fwidth(k);
		float leaf = abs(fract(k) - 0.5) * 2.0;
		// Far off the comb is finer than a pixel: a narrower blade with a ragged edge reads the same and does not sparkle.
		float ragged = 0.52 + 0.22 * abs(fract(UV.y * 19.0 + e * 1.5) - 0.5) * 2.0;
		float cut = f < 0.75 ? step(leaf, 0.72 - 0.35 * e) : step(e, ragged);
		if (e > 0.07 && cut < 0.5) discard;
		ALBEDO = mix(vec3(0.035, 0.085, 0.030), vec3(0.10, 0.15, 0.045), COLOR.g) * (1.0 - 0.35 * e);
		BACKLIGHT = vec3(0.05, 0.08, 0.02);
		ROUGHNESS = 0.55;
	} else {
		float rings = 0.8 + 0.2 * step(0.18, fract(UV.x * 7.0));
		ALBEDO = vec3(0.24, 0.205, 0.165) * rings * (0.7 + 0.5 * COLOR.g);
		ROUGHNESS = 0.9;
	}
}"""

const PAINT := """shader_type spatial;
// Parked cars. COLOR.a > 0.5 takes the instance paint, otherwise the vertex colour. UV = roughness, metallic.
global uniform float wetness;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
varying flat vec3 paint;
varying vec3 p;
void vertex(){ paint = INSTANCE_CUSTOM.rgb; p = VERTEX + MODEL_MATRIX[3].xyz * 0.13; }
void fragment(){
	float body = step(0.5, COLOR.a);
	ALBEDO = mix(COLOR.rgb, paint, body);
	ROUGHNESS = mix(UV.x, 0.24, body);
	METALLIC = mix(UV.y, 0.15, body);
	CLEARCOAT = body;
	CLEARCOAT_ROUGHNESS = 0.05;
	// Beads of water.
	float d = texture(noise_tex, p.xz * 2.7 + p.y).a;
	ROUGHNESS *= mix(1.0, 0.6 + 0.8 * d, wetness);
}"""

const POOLW := """shader_type spatial;
global uniform float night;
global uniform vec4 world_origin;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
varying vec3 w;
void vertex(){ w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz + vec3(world_origin.x, 0.0, world_origin.y); }
void fragment(){
	float a = texture(noise_tex, w.xz / 8.0 + vec2(TIME * 0.02, TIME * 0.013)).r;
	float b = texture(noise_tex, w.zx / 8.0 - vec2(TIME * 0.017, TIME * 0.021)).r;
	float c = pow(1.0 - abs(a - b) * 3.0, 6.0);
	ALBEDO = vec3(0.01, 0.16, 0.18);
	EMISSION = vec3(0.02, 0.62, 0.66) * (0.30 + 0.6 * clamp(c, 0.0, 1.0)) * mix(0.35, 1.0, night);
	ROUGHNESS = 0.06;
}"""

## Distant lights: a point that never shrinks below a pixel or two. UV corner -1..1, UV2 = (metres, blink phase or -1).
const SPARK := """shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;
global uniform float night;
varying float dim;
void vertex(){
	vec4 v = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	float d = length(v.xyz);
	float r = max(UV2.x, d * 0.0011);
	dim = clamp(UV2.x / (d * 0.0011), 0.12, 1.0) * exp(-d * 0.00012);
	if (UV2.y >= 0.0) dim *= 0.04 + 0.96 * smoothstep(0.35, 0.8, sin((TIME * 0.42 + UV2.y) * 6.2832));
	v.xy += UV * r;
	v.xyz *= 0.999;
	VERTEX = v.xyz;
}
void fragment(){
	float r = clamp(1.0 - dot(UV, UV), 0.0, 1.0);
	ALBEDO = COLOR.rgb * r * r * (0.5 + r) * dim * COLOR.a * 12.0 * smoothstep(0.02, 0.6, night);
	ALPHA = 1.0;
}"""

const CLOUD := """shader_type spatial;
// Thunderheads standing on the sea horizon. UV 0..1. A rare, slow glow inside one of them; never a flash.
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
global uniform float night;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform float seed = 0.0;
uniform vec3 lit = vec3(1.0, 0.45, 0.36);
uniform vec3 shade = vec3(0.16, 0.12, 0.25);
uniform float low_sun = 1.0;
float dens(vec2 q){ return texture(noise_tex, q * 0.55).r * 0.50 + texture(noise_tex, q * 1.4 + 0.3).r * 0.32 + texture(noise_tex, q * 3.7 + 0.6).r * 0.18; }
void fragment(){
	vec2 u = vec2(UV.x, 1.0 - UV.y);
	vec2 q = u * vec2(1.0, 0.5) + seed * 0.37 + vec2(TIME * 0.0002, 0.0);
	float n = dens(q);
	float fine = texture(noise_tex, q * 5.3).r;
	// Heaped domes: a broad base, two or three towers, the tallest flattening into an anvil.
	float x = (u.x - 0.5) * 2.0;
	vec2 p = vec2(x * 1.15, u.y);
	float d = -1.0;
	float shade_y = 0.0;
	for (int i = 0; i < 14; i++) {
		float fi = float(i);
		vec3 r = fract(sin(vec3(1.0, 2.3, 4.1) * (seed * 7.1 + fi * 3.7)) * 43.7);
		float tower = floor(fi / 5.0);                       // three stacks of about five
		float up = mod(fi, 5.0) / 4.0;
		float tall = tower < 0.5 ? 0.62 : (tower < 1.5 ? 0.40 : 0.27);
		vec2 c = vec2((tower < 0.5 ? 0.06 : (tower < 1.5 ? -0.34 : 0.42)) + (r.x - 0.5) * 0.16 * (1.2 - up), 0.05 + tall * up + 0.03 * r.y);
		float rad = mix(0.21, 0.11, up) * (0.8 + 0.4 * r.z);
		d = max(d, 1.0 - length((p - c) * vec2(1.0, 1.15)) / rad);
	}
	vec2 an = (p - vec2(0.10, 0.76)) / vec2(0.52, 0.055);
	d = max(d, (1.0 - dot(an, an)) * 0.6);
	d += (n - 0.5) * 0.9 + (fine - 0.5) * 0.35;
	float al = smoothstep(0.0, 0.16, d);
	float relief = clamp(0.5 + (n - dens(q + vec2(-0.02, 0.018))) * 5.5, 0.0, 1.0);
	float top = smoothstep(0.0, 0.85, u.y);
	vec3 col = mix(shade, lit, clamp(relief * (0.35 + 0.65 * top), 0.0, 1.0));
	col = mix(vec3(0.020, 0.012, 0.034) * (0.7 + relief), col, low_sun);
	float cyc = fract(TIME / 23.0 + seed * 0.31);
	float glow = smoothstep(0.0, 0.05, cyc) * smoothstep(0.17, 0.06, cyc);
	vec2 g = u - vec2(0.42 + 0.2 * sin(seed * 5.0), 0.42);
	col += vec3(0.42, 0.40, 0.70) * glow * exp(-dot(g, g) * 14.0) * (0.35 + n) * 0.5 * night;
	ALBEDO = col;
	ALPHA = al * smoothstep(0.03, 0.30, u.y) * mix(0.45, 0.8, top) * mix(0.45, 1.0, low_sun) * (1.0 - smoothstep(0.30, 0.92, abs(x))) * (1.0 - smoothstep(0.86, 0.97, u.y));
}"""

## The far city: window lights on boxes, shown past the range where facades resolve. UV = metres along and up, UV2 = (height, seed).
const SKY := """shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, fog_disabled, skip_vertex_transform;
global uniform float night;
varying flat vec2 k;
float h2(vec2 p){ return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
void vertex(){ VERTEX = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz * 0.9988; k = UV2; }
void fragment(){
	vec2 cell = vec2(3.6, 3.7);
	vec2 q = UV / cell;
	vec2 f = fwidth(q);
	// Group windows until a group covers a pixel and a half, keeping mean light the same.
	float lod = max(0.0, ceil(log2(max(max(f.x, f.y) * 1.6, 1.0))));
	q /= exp2(lod);
	vec2 id = floor(q);
	float r = h2(id + k.y * 13.0);
	float floor_on = step(0.30, h2(vec2(id.y, k.y)));
	float lit = smoothstep(mix(0.70, 0.30, min(lod * 0.3, 1.0)), 1.0, r) * mix(0.3, 1.0, floor_on);
	vec2 e = abs(fract(q) - 0.5);
	float pane = smoothstep(0.42, 0.30, e.x) * smoothstep(0.36, 0.24, e.y);
	pane = mix(pane, 0.6, smoothstep(0.3, 0.8, max(f.x, f.y) / exp2(lod)));
	vec3 c = mix(vec3(1.0, 0.60, 0.26), vec3(0.72, 1.0, 0.70), step(0.62, fract(k.y * 7.7)));
	float d = length(VERTEX);
	float haze = exp(-d * 0.00010);
	ALBEDO = c * lit * pane * haze * smoothstep(0.15, 0.85, night) * smoothstep(700.0, 1300.0, d) * 2.4;
	ALPHA = 1.0;
}"""

const DOME := """shader_type spatial;
// Light a city throws on wet air. UV -1..1, v up.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
global uniform float night;
void fragment(){
	vec2 u = vec2(UV.x * 2.0 - 1.0, 1.0 - UV.y);
	float g = exp(-u.y * 4.2) * exp(-u.x * u.x * 3.2) * (1.0 - smoothstep(0.7, 1.0, abs(u.x))) * (1.0 - smoothstep(0.75, 1.0, u.y));
	ALBEDO = mix(vec3(1.0, 0.46, 0.20), vec3(0.75, 0.22, 0.42), u.y) * g * 0.16 * night * smoothstep(0.05, 0.55, abs(dot(normalize(NORMAL), normalize(VIEW))));
	ALPHA = 1.0;
}"""

static var all := {}

static func warm() -> Dictionary:
	if not all.is_empty():
		return all
	var m := Shared.warm().duplicate()
	for k: String in NEON:
		m[k] = CityMaterials.neon(NEON[k], 5.0)
	for e in [["stucco", WALL], ["glass", GLASS], ["halo", HALO], ["flood", FLOOD], ["terrazzo", TERRAZZO], ["sand", SAND], ["surf", SURF], ["frond", FROND], ["paint", PAINT], ["poolwater", POOLW], ["spark", SPARK], ["cloud", CLOUD], ["shadow", SHADOW], ["sky", SKY], ["dome", DOME]]:
		var sh := Shader.new()
		sh.code = e[1]
		var mat := ShaderMaterial.new()
		mat.shader = sh
		mat.set_shader_parameter("noise_tex", load("res://src/atmosphere/textures/noise.res"))
		m[e[0]] = mat
	m["prop"] = load("res://src/worlds/shared_gen/gen_materials.gd").warm()["prop"]   # Manhole covers.
	m["halo"].render_priority = 1
	m["spark"].render_priority = 4
	m["dome"].render_priority = -10
	m["cloud"].render_priority = -20
	all = m
	return all

static func lin(hex: String) -> Color:
	return Color(hex).srgb_to_linear()

const SHADOW := """shader_type spatial;
render_mode unshaded, blend_mul, depth_draw_never, shadows_disabled, fog_disabled;
void fragment(){
	vec2 q = max(abs(UV) - vec2(0.45, 0.72), 0.0) / vec2(0.55, 0.28);
	float a = 1.0 - smoothstep(0.0, 1.0, length(q));
	ALBEDO = vec3(1.0 - 0.72 * a);
}"""
