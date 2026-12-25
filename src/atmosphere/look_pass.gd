extends CompositorEffect
## Semi-ray-traced lighting & subtle motion blur over the finished opaque picture, before glass, sprites and fog cards:
## Pass 0 (GI_DOWN_SRC, 1/4 res ~1.3 MB L2-resident): downsamples scene color + linear depth into a pre-filtered radiance+depth buffer.
## Pass 1 (LOOK_SRC, in-place):
## - contact shade (4-tap horizon AO) + 1-bounce screen-space indirect color bleeding (4 L2-cached 1/4-res SSGI taps);
## - screen-space ray-marched sun contact shadows (4 short steps, first ~28 m in daylight / golden hour);
## - street lamp light pools (light_field.gd) + distance haze horizon lift + vignette (when motion blur is idle).
## Pass 2 (MBLUR_SRC, on-demand only when driving at speed):
## - subtle 4-tap depth-aware camera velocity motion blur (player car z < 7.5 m & sky protected) + vignette.

const FIELD := 224               ## Texels of the lamp field, 2 m each.
const FIELD_M := 448.0
const GRADE := 40
const MAX_LAMPS := 384

const GI_DOWN_SRC := """#version 450
layout(local_size_x = 8, local_size_y = 8) in;
layout(set = 0, binding = 0, rgba16f) writeonly uniform image2D dst_gi;
layout(set = 0, binding = 1) uniform sampler2D color_tex;
layout(set = 0, binding = 2) uniform sampler2D depth_tex;
layout(set = 0, binding = 3, std140) uniform U {
	mat4 cam;
	vec4 lens;           // 1/P00, 1/P11, near, far
	vec4 size;           // full pixels, 1/full pixels
	vec4 ambient;
	vec4 haze;
	vec4 shade;
	vec4 field;
	vec4 misc;
	vec4 pale;
	vec4 sun_view;
	mat4 curr_to_prev;
	vec4 prev_lens;      // prev 1/P00, prev 1/P11, max_blur_px, gi_w
	vec4 gi_dim;         // gi_w, gi_h, 1/gi_w, 1/gi_h
} u;
float lin_z(float d) {
	return u.lens.z * u.lens.w / (u.lens.z + d * (u.lens.w - u.lens.z));
}
void main() {
	ivec2 at = ivec2(gl_GlobalInvocationID.xy);
	ivec2 gsz = ivec2(u.gi_dim.xy);
	if (any(greaterThanEqual(at, gsz))) return;
	// Hardware bilinear tap on 1/4-res grid gives smooth pre-filtered radiance at 1/4 the memory bandwidth.
	vec2 base_uv = (vec2(at) + 0.5) * u.gi_dim.zw;
	vec3 c = textureLod(color_tex, base_uv, 0.0).rgb;
	// Soft HDR compression keeps neon & brake lights vibrant without ringing or fireflies.
	float pk = max(c.r, max(c.g, c.b));
	vec3 rad = c / (1.0 + 0.40 * pk);
	ivec2 fpx = clamp(ivec2(base_uv * u.size.xy), ivec2(0), ivec2(u.size.xy) - 1);
	float raw = texelFetch(depth_tex, fpx, 0).r;
	float z = raw > 0.0 ? lin_z(raw) : 0.0;
	imageStore(dst_gi, at, vec4(rad, z));
}"""

const LOOK_SRC := """#version 450
layout(local_size_x = 8, local_size_y = 8) in;
layout(set = 0, binding = 0, rgba16f) uniform image2D img;
layout(set = 0, binding = 1) uniform sampler2D depth_tex;
layout(set = 0, binding = 2) uniform sampler2D field_tex;
layout(set = 0, binding = 3) uniform sampler2D gi_tex;
layout(set = 0, binding = 4, std140) uniform U {
	mat4 cam;            // view to world
	vec4 lens;           // 1 / P00, 1 / P11, near, far
	vec4 size;           // pixels, 1 / pixels
	vec4 ambient;        // rgb estimate, a lamp strength
	vec4 haze;           // rgb, a density
	vec4 shade;          // rgb colour of full shade, a strength
	vec4 field;          // origin xz, 1 / metres, vignette (0 here when pass 2 applies it)
	vec4 misc;           // frame, near fade of lamp field, radius m, gi_k
	vec4 pale;           // rgb far haze target, a mblur_k
	vec4 sun_view;       // xyz view-space sun dir, w contact shadow strength
	mat4 curr_to_prev;   // current view -> previous view
	vec4 prev_lens;      // prev 1/P00, prev 1/P11, max_blur_px, vig_in_pass1
	vec4 gi_dim;         // gi_w, gi_h, 1/gi_w, 1/gi_h
} u;
float dist(ivec2 p) {
	float d = texelFetch(depth_tex, clamp(p, ivec2(0), ivec2(u.size.xy) - 1), 0).r;
	return u.lens.z * u.lens.w / (u.lens.z + d * (u.lens.w - u.lens.z));
}
vec3 view(vec2 px, float z) {
	vec2 n = (px + 0.5) * u.size.zw * 2.0 - 1.0;
	return vec3(n.x * u.lens.x * z, -n.y * u.lens.y * z, -z);
}
void main() {
	ivec2 at = ivec2(gl_GlobalInvocationID.xy);
	if (any(greaterThanEqual(at, ivec2(u.size.xy)))) return;
	vec4 col = imageLoad(img, at);
	vec3 c = col.rgb;
	vec2 q = (vec2(at) + 0.5) * u.size.zw - 0.5;
	q.x *= u.size.x * u.size.w;
	float vig = 1.0 - u.prev_lens.w * smoothstep(0.12, 1.1, dot(q, q));
	float raw = texelFetch(depth_tex, at, 0).r;
	if (raw > 0.0) {
		float z = dist(at);
		float seen = exp(-u.haze.a * z);
		float reach = u.misc.z / (u.lens.y * z) * 0.5 * u.size.y;
		float near = 1.0 - smoothstep(50.0, 110.0, z);
		float gi_near = 1.0 - smoothstep(28.0, 56.0, z);
		bool do_shade = near > 0.0 && reach > 2.2;
		bool do_lamp = u.ambient.a > 0.001 && z < 240.0;
		bool do_cshadow = u.sun_view.w > 0.01 && z < 18.0;
		if (do_shade || do_lamp || do_cshadow) {
			vec3 p = view(vec2(at), z);
			// Normal from the closer neighbour on each axis, so edges stay clean.
			float zl = dist(at - ivec2(1, 0)), zr = dist(at + ivec2(1, 0)), zu = dist(at - ivec2(0, 1)), zd = dist(at + ivec2(0, 1));
			vec3 dx = abs(zl - z) < abs(zr - z) ? p - view(vec2(at) - vec2(1, 0), zl) : view(vec2(at) + vec2(1, 0), zr) - p;
			vec3 dy = abs(zu - z) < abs(zd - z) ? view(vec2(at) - vec2(0, 1), zu) - p : p - view(vec2(at) + vec2(0, 1), zd);
			vec3 n = normalize(cross(dx, dy));
			float cmax = max(c.r, max(c.g, c.b));
			float em_fade = 1.0 - smoothstep(0.95, 2.5, cmax);

			if (do_shade) {
				float r = min(reach, 68.0);
				float world_r = u.misc.z * r / reach;
				float inv_r2 = 1.0 / (world_r * world_r * 1.6);
				float turn = fract(52.9829189 * fract(dot(vec2(at) + u.misc.x * vec2(5.588, 3.117), vec2(0.06711056, 0.00583715)))) * 6.2831853;
				float sum = 0.0;
				bool do_gi = u.misc.w > 0.01 && gi_near > 0.0;
				float r_gi = min(reach * 3.1, 132.0);
				float gi_world_r = max(world_r * 3.2, 5.2);
				float inv_gi_r2 = 1.0 / (gi_world_r * gi_world_r);
				ivec2 gmax = ivec2(u.gi_dim.xy) - 1;
				vec2 gi_scale = u.size.zw * u.gi_dim.xy;
				vec3 gi_sum = vec3(0.0);
				// Share trig (cos/sin) between Contact AO (4 taps) and L2-cached 1/4-res 1-bounce SSGI (2 rotated TAA taps).
				for (int i = 0; i < 4; i++) {
					float a = turn + float(i) * 2.3999632;
					vec2 d2d = vec2(cos(a), sin(a));
					float k = sqrt((float(i) + 0.5) * 0.25);
					ivec2 s = at + ivec2(d2d * (k * r));
					vec3 v = view(vec2(s), dist(s)) - p;
					float d2 = dot(v, v);
					sum += max(dot(v, n) - 0.02 - 0.0015 * z, 0.0) / (d2 + 0.03) * max(1.0 - d2 * inv_r2, 0.0);
					if (do_gi && i < 2) {
						float g_rad = (i == 0 ? 0.40 : 0.94) * r_gi;
						vec2 spx = clamp(vec2(at) + d2d * g_rad, vec2(0.0), u.size.xy - 1.0);
						vec4 g = texelFetch(gi_tex, clamp(ivec2(spx * gi_scale), ivec2(0), gmax), 0);
						if (g.a > 0.01) {
							vec3 gv = view(spx, g.a) - p;
							float gd2 = dot(gv, gv);
							if (gd2 > 0.02 && gd2 < gi_world_r * gi_world_r) {
								float cos_r = smoothstep(0.10, 0.54, dot(n, gv * inversesqrt(gd2)));
								float fall = (1.0 - gd2 * inv_gi_r2) / (1.0 + gd2 * 0.13);
								gi_sum += g.rgb * (cos_r * fall);
							}
						}
					}
				}
				float open = clamp(1.0 - sum * u.shade.a * 0.25, 0.0, 1.0);
				open = mix(1.0, open, near);
				open = mix(open, 1.0, 1.0 - em_fade);
				c = c * mix(u.shade.rgb * 0.34, vec3(1.0), open);
				if (do_gi) {
					vec3 bounce = gi_sum * (u.misc.w * 0.28);
					vec3 recv = mix(vec3(0.28), min(c * 0.85, vec3(0.75)), 0.45);
					c += bounce * recv * gi_near * seen * em_fade;
				}
			}

			// Screen-space ray-marched sun contact shadows (3 jittered quadratic steps, first ~20 m in daylight / golden hour).
			if (do_cshadow) {
				float ndl = dot(n, u.sun_view.xyz);
				if (ndl > 0.10) {
					float csh_fade = (1.0 - smoothstep(12.0, 18.0, z)) * smoothstep(0.10, 0.25, ndl);
					float max_len = mix(0.36, 0.85, smoothstep(4.0, 17.0, z));
					float jit = fract(52.9829189 * fract(dot(vec2(at) + u.misc.x * vec2(7.13, 2.89), vec2(0.06711056, 0.00583715))));
					float min_th = 0.032 + 0.0024 * z;
					float max_th = 0.38 + 0.014 * z;
					float sh = 0.0;
					for (int i = 0; i < 3; i++) {
						float frac = (float(i) + 0.25 + 0.75 * jit) * 0.3333333;
						float t = frac * frac * max_len + 0.025;
						vec3 sp = p + u.sun_view.xyz * t;
						float sz = -sp.z;
						if (sz <= u.lens.z) break;
						vec2 suv = vec2(sp.x / (u.lens.x * sz), -sp.y / (u.lens.y * sz)) * 0.5 + 0.5;
						if (any(lessThan(suv, vec2(0.0))) || any(greaterThan(suv, vec2(1.0)))) break;
						ivec2 spx = clamp(ivec2(suv * u.size.xy), ivec2(0), ivec2(u.size.xy) - 1);
						float sraw = texelFetch(depth_tex, spx, 0).r;
						if (sraw > 0.0) {
							float diff = sz - dist(spx);
							if (diff > min_th && diff < max_th) {
								float occ = smoothstep(min_th, min_th + 0.04, diff) * (1.0 - smoothstep(max_th * 0.62, max_th, diff));
								sh = max(sh, occ * (1.0 - frac * 0.32));
							}
						}
					}
					vec3 sh_col = mix(vec3(0.42, 0.44, 0.58), u.shade.rgb * 0.52, 0.45);
					c *= mix(vec3(1.0), sh_col, sh * u.sun_view.w * csh_fade * em_fade);
				}
			}

			if (do_lamp) {
				vec3 w = (u.cam * vec4(p, 1.0)).xyz;
				vec2 f = (w.xz - u.field.xy) * u.field.z;
				vec2 e = abs(f - 0.5);
				if (max(e.x, e.y) < 0.5) {
					vec4 lamp = textureLod(field_tex, f, 0.0);
					vec3 wn = normalize(mat3(u.cam) * n);
					float h = lamp.a - w.y;
					float fall = smoothstep(-0.8, 1.5, h) * (1.0 - smoothstep(13.0, 28.0, h));
					vec3 air = u.haze.rgb * (1.0 - seen);
					vec3 albedo = min(max(c - air, 0.0) / (u.ambient.rgb * max(seen, 0.2)), vec3(0.58));
					float edge = 1.0 - smoothstep(0.40, 0.5, max(e.x, e.y));
					vec3 add = albedo * lamp.rgb * fall * (0.44 + 0.56 * clamp(wn.y, 0.0, 1.0)) * edge * seen;
					c += add * u.ambient.a * mix(u.misc.y, 1.0, smoothstep(28.0, 85.0, z));
				}
			}
		}
		// The engine's fog runs darker than the sky behind it: lift distance to the horizon's own colour, never past it.
		c += clamp(u.pale.rgb - c, vec3(0.0), max(u.pale.rgb - u.haze.rgb, vec3(0.0)) * (1.0 - seen));
	}
	imageStore(img, at, vec4(c * vig, col.a));
}"""

const COPY_SRC := """#version 450
layout(local_size_x = 8, local_size_y = 8) in;
layout(set = 0, binding = 0, rgba16f) writeonly uniform image2D dst_img;
layout(set = 0, binding = 1) uniform sampler2D src_tex;
void main() {
	ivec2 at = ivec2(gl_GlobalInvocationID.xy);
	ivec2 sz = imageSize(dst_img);
	if (any(greaterThanEqual(at, sz))) return;
	imageStore(dst_img, at, texelFetch(src_tex, at, 0));
}"""

const MBLUR_SRC := """#version 450
layout(local_size_x = 8, local_size_y = 8) in;
layout(set = 0, binding = 0, rgba16f) writeonly uniform image2D dst_img;
layout(set = 0, binding = 1) uniform sampler2D src_tex;
layout(set = 0, binding = 2) uniform sampler2D depth_tex;
layout(set = 0, binding = 3, std140) uniform U {
	mat4 cam;
	vec4 lens;
	vec4 size;
	vec4 ambient;
	vec4 haze;
	vec4 shade;
	vec4 field;
	vec4 misc;
	vec4 pale;           // a = mblur_k
	vec4 sun_view;
	mat4 curr_to_prev;
	vec4 prev_lens;      // prev 1/P00, prev 1/P11, max_blur_px, vig_in_pass1
	vec4 gi_dim;
} u;
float dist(ivec2 p) {
	float d = texelFetch(depth_tex, clamp(p, ivec2(0), ivec2(u.size.xy) - 1), 0).r;
	return u.lens.z * u.lens.w / (u.lens.z + d * (u.lens.w - u.lens.z));
}
vec3 view(vec2 px, float z) {
	vec2 n = (px + 0.5) * u.size.zw * 2.0 - 1.0;
	return vec3(n.x * u.lens.x * z, -n.y * u.lens.y * z, -z);
}
void main() {
	ivec2 at = ivec2(gl_GlobalInvocationID.xy);
	if (any(greaterThanEqual(at, ivec2(u.size.xy)))) return;
	vec2 uv = (vec2(at) + 0.5) * u.size.zw;
	vec4 col = texelFetch(src_tex, at, 0);
	vec3 c = col.rgb;
	vec2 q = uv - 0.5;
	q.x *= u.size.x * u.size.w;
	float vig = 1.0 - u.field.w * smoothstep(0.12, 1.1, dot(q, q));
	float raw = texelFetch(depth_tex, at, 0).r;
	if (raw > 0.0) {
		float z = dist(at);
		// Protect player car (z < 7.5 m) so it stays 100% razor-sharp while asphalt & neon smear at speed.
		float car_mask = smoothstep(7.2, 9.4, z);
		if (car_mask > 0.01) {
			vec3 p = view(vec2(at), z);
			vec3 pp = (u.curr_to_prev * vec4(p, 1.0)).xyz;
			float pz = -pp.z;
			if (pz > u.lens.z) {
				vec2 prev_n = vec2(pp.x / (u.prev_lens.x * pz), -pp.y / (u.prev_lens.y * pz));
				vec2 prev_px = (prev_n * 0.5 + 0.5) * u.size.xy - 0.5;
				vec2 vel_px = (vec2(at) - prev_px) * u.pale.a * car_mask;
				float vlen = length(vel_px);
				if (vlen > 0.75) {
					float max_px = u.prev_lens.z;
					if (vlen > max_px) vel_px *= max_px / vlen;
					vec2 step_uv = vel_px * u.size.zw;
					float jit = fract(52.9829189 * fract(dot(vec2(at) + u.misc.x * vec2(3.17, 5.41), vec2(0.06711056, 0.00583715)))) - 0.5;
					vec3 sum = c;
					float wsum = 1.0;
					const float offs[4] = float[4](-0.42, -0.15, 0.15, 0.42);
					for (int i = 0; i < 4; i++) {
						vec2 suv = clamp(uv + step_uv * (offs[i] + jit * 0.22), u.size.zw * 0.5, 1.0 - u.size.zw * 0.5);
						ivec2 spx = clamp(ivec2(suv * u.size.xy), ivec2(0), ivec2(u.size.xy) - 1);
						float sraw = texelFetch(depth_tex, spx, 0).r;
						float sz = sraw > 0.0 ? dist(spx) : 1e5;
						float w = smoothstep(7.0, 8.8, sz) * (1.0 - smoothstep(1.5, 4.0, z - sz));
						sum += textureLod(src_tex, suv, 0.0).rgb * w;
						wsum += w;
					}
					c = sum / wsum;
				}
			}
		}
	}
	imageStore(dst_img, at, vec4(c * vig, col.a));
}"""

const FIELD_SRC := """#version 450
layout(local_size_x = 8, local_size_y = 8) in;
struct Lamp { vec4 at; vec4 color; };
layout(set = 0, binding = 0, rgba16f) writeonly uniform image2D dst;
layout(set = 0, binding = 1, std430) readonly buffer L { Lamp lamps[]; };
layout(push_constant, std430) uniform P { vec2 origin; float texel; float count; } p;
void main() {
	ivec2 at = ivec2(gl_GlobalInvocationID.xy);
	vec2 w = p.origin + (vec2(at) + 0.5) * p.texel;
	vec3 sum = vec3(0.0);
	float y = 0.0, total = 1e-5;
	for (int i = 0; i < int(p.count); i++) {
		vec2 d = w - lamps[i].at.xz;
		float r2 = dot(d, d);
		if (r2 > 1600.0) continue;
		// Light of a lamp 8 m up on flat ground, plus a faint skirt, gone at 40 m.
		float e = 512.0 / pow(r2 + 64.0, 1.5) + 0.10 * exp(-r2 / 300.0);
		e *= 1.0 - r2 / 1600.0;
		sum += lamps[i].color.rgb * e;
		y += lamps[i].at.y * e;
		total += e;
	}
	sum /= 1.0 + 0.35 * max(sum.r, max(sum.g, sum.b));   // crowded lots stay calm
	imageStore(dst, at, vec4(sum, y / total));
}"""

## The print stock of film mode (film.gdshader, "Stock") in a lighter dose, as a table.
const GRADE_SRC := """#version 450
layout(local_size_x = 4, local_size_y = 4, local_size_z = 4) in;
layout(set = 0, binding = 0, rgba16f) writeonly uniform image3D dst;
layout(push_constant, std430) uniform P { vec4 shadow; vec4 light; vec4 lift; vec4 a; vec4 b; } p;
// shadow.a exposure, light.a contrast, lift.a saturation, a: sodium, dark, amount, size
const vec3 LUMA = vec3(0.2126, 0.7152, 0.0722);
void main() {
	ivec3 at = ivec3(gl_GlobalInvocationID);
	float size = p.a.w;
	if (any(greaterThanEqual(at, ivec3(size)))) return;
	vec3 src = (vec3(at) + 0.5) / size;
	src = clamp(src + (src - 0.5) / size * smoothstep(vec3(0.40), vec3(0.5), abs(src - 0.5)), 0.0, 1.0); // reach pure black and white
	vec3 g = src * p.shadow.a;
	float l = dot(g, LUMA);
	float sat = max(g.r, max(g.g, g.b)) - min(g.r, min(g.g, g.b));
	float lamp = smoothstep(0.25, 0.8, l) * (1.0 - smoothstep(0.1, 0.45, sat)) * p.a.x * p.a.y;
	g *= mix(vec3(1.0), vec3(1.16, 0.86, 0.56), lamp);
	float red = max(g.r - max(g.g, g.b), 0.0);
	float green = max(g.g - max(g.r, g.b), 0.0);
	g *= 1.0 - red * vec3(0.04, 0.12, 0.08);
	g += green * vec3(0.22, -0.03, -0.05);
	l = dot(g, LUMA);
	g = max(l + (g - l) * p.lift.a * (1.0 - 0.3 * smoothstep(0.7, 1.1, l)), vec3(0.0));
	vec3 g1 = min(g, vec3(1.0));
	g += (g1 * g1 * (3.0 - 2.0 * g1) - g1) * p.light.a;
	// Keep warm amber/sodium light pools from being pulled greenish by the cool night shadow tint.
	float warm_hue = smoothstep(0.03, 0.25, g.r - g.b);
	float tint_k = clamp(smoothstep(0.08, 0.72, l) + warm_hue * 0.55 * p.a.y, 0.0, 1.0);
	g *= mix(p.shadow.rgb, p.light.rgb, tint_k);
	g = p.lift.rgb + g * (1.0 - p.lift.rgb);
	vec3 over = max(g - 0.78, 0.0);
	g = min(g, vec3(0.78)) + 0.235 * (1.0 - exp(-over / 0.235));
	imageStore(dst, at, vec4(clamp(mix(src, g, p.a.z), 0.0, 1.0), 1.0));
}"""

var grade := Texture3DRD.new()   ## For Environment.adjustment_color_correction.
var grade_params := PackedFloat32Array()   ## 20 floats, see GRADE_SRC. Set through set_grade().
var ambient := Vector3.ONE
var lamp_k := 0.0                ## 0 by day.
var lamp_near := 0.52            ## Share of lamp light within 30 m, where worlds place real lights.
var haze := Vector3.ZERO         ## The engine fog's real colour.
var pale := Vector3.ZERO
var haze_density := 0.0
var shade_color := Vector3.ONE   ## What full contact shade tends to.
var shade_k := 1.0
var shade_radius := 1.5
var gi_k := 0.68                 ## 1-bounce screen-space indirect color bleeding strength.
var sun_dir := Vector3.UP        ## World-space direction toward the sun.
var sun_shadow_k := 0.0          ## Screen-space ray-marched contact shadow strength (0 at night / tunnels).
var mblur_k := 0.42              ## Subtle camera velocity motion blur shutter factor (0 in menu/slow/performance).
var vignette := 0.0
var field_origin := Vector2.ZERO
var _lamps := PackedFloat32Array()
var _lamp_count := 0
var _field_dirty := true
var _grade_dirty := true
var _frame := 0
var _has_prev_cam := false
var _prev_cam := Transform3D.IDENTITY
var _prev_lens := Vector2(1.0, 1.0)
var _gi_size := Vector2i.ZERO
var _tmp_size := Vector2i.ZERO
var _rd: RenderingDevice
var _gi_down: Array = [RID(), RID()]
var _look: Array = [RID(), RID()]     ## shader, pipeline
var _copy: Array = [RID(), RID()]
var _mblur: Array = [RID(), RID()]
var _field: Array = [RID(), RID()]
var _grade: Array = [RID(), RID()]
var _linear: RID
var _nearest: RID
var _gi_tex: RID
var _tmp_tex: RID
var _field_tex: RID
var _grade_tex: RID
var _ubo: RID
var _lamp_buf: RID

func _init() -> void:
	effect_callback_type = EFFECT_CALLBACK_TYPE_POST_SKY
	RenderingServer.call_on_render_thread(_setup)

## points: scene position; colors: rgb light, already scaled. Called when lamps or the origin change.
func set_lamps(origin: Vector2, points: PackedVector3Array, colors: PackedColorArray) -> void:
	var n := mini(points.size(), MAX_LAMPS)
	var out := PackedFloat32Array()
	out.resize(MAX_LAMPS * 8)
	for i in n:
		var p := points[i]
		var c := colors[i]
		var o := i * 8
		out[o] = p.x
		out[o + 1] = p.y
		out[o + 2] = p.z
		out[o + 4] = c.r
		out[o + 5] = c.g
		out[o + 6] = c.b
	field_origin = origin
	_lamps = out
	_lamp_count = n
	_field_dirty = true

func set_grade(p: PackedFloat32Array) -> void:
	if p != grade_params:
		grade_params = p
		_grade_dirty = true

func _compile(src: String) -> Array:
	var s := RDShaderSource.new()
	s.source_compute = src
	var spirv := _rd.shader_compile_spirv_from_source(s)
	if spirv.compile_error_compute != "":
		push_error(spirv.compile_error_compute)
		return [RID(), RID()]
	var shader := _rd.shader_create_from_spirv(spirv)
	return [shader, _rd.compute_pipeline_create(shader)]

func _setup() -> void:
	_rd = RenderingServer.get_rendering_device()
	if _rd == null:
		return
	_gi_down = _compile(GI_DOWN_SRC)
	_look = _compile(LOOK_SRC)
	_copy = _compile(COPY_SRC)
	_mblur = _compile(MBLUR_SRC)
	_field = _compile(FIELD_SRC)
	_grade = _compile(GRADE_SRC)
	var st := RDSamplerState.new()
	_nearest = _rd.sampler_create(st)
	st = RDSamplerState.new()
	st.min_filter = RenderingDevice.SAMPLER_FILTER_LINEAR
	st.mag_filter = RenderingDevice.SAMPLER_FILTER_LINEAR
	_linear = _rd.sampler_create(st)
	var f := RDTextureFormat.new()
	f.width = FIELD
	f.height = FIELD
	f.format = RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT
	f.usage_bits = RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT | RenderingDevice.TEXTURE_USAGE_STORAGE_BIT
	_field_tex = _rd.texture_create(f, RDTextureView.new())
	f.texture_type = RenderingDevice.TEXTURE_TYPE_3D
	f.width = GRADE
	f.height = GRADE
	f.depth = GRADE
	_grade_tex = _rd.texture_create(f, RDTextureView.new())
	_ubo = _rd.uniform_buffer_create(304)
	_lamp_buf = _rd.storage_buffer_create(MAX_LAMPS * 32)
	if grade_params.size() == 20:
		_run_grade()
	grade.texture_rd_rid = _grade_tex

func _ensure_gi(size: Vector2i) -> Vector2i:
	var gs := Vector2i(maxi(size.x / 6, 1), maxi(size.y / 6, 1))
	if gs == _gi_size and _gi_tex.is_valid():
		return gs
	if _gi_tex.is_valid():
		_rd.free_rid(_gi_tex)
	var f := RDTextureFormat.new()
	f.width = gs.x
	f.height = gs.y
	f.format = RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT
	f.usage_bits = RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT | RenderingDevice.TEXTURE_USAGE_STORAGE_BIT
	_gi_tex = _rd.texture_create(f, RDTextureView.new())
	_gi_size = gs
	return gs

func _ensure_tmp(size: Vector2i) -> void:
	if size == _tmp_size and _tmp_tex.is_valid():
		return
	if _tmp_tex.is_valid():
		_rd.free_rid(_tmp_tex)
	var f := RDTextureFormat.new()
	f.width = size.x
	f.height = size.y
	f.format = RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT
	f.usage_bits = RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT | RenderingDevice.TEXTURE_USAGE_STORAGE_BIT
	_tmp_tex = _rd.texture_create(f, RDTextureView.new())
	_tmp_size = size

func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _rd:
		grade.texture_rd_rid = RID()
		for r: RID in [_gi_tex, _tmp_tex, _field_tex, _grade_tex, _ubo, _lamp_buf, _linear, _nearest, _gi_down[0], _look[0], _copy[0], _mblur[0], _field[0], _grade[0]]:
			if r.is_valid():
				_rd.free_rid(r)

func _u(type: int, binding: int, ids: Array) -> RDUniform:
	var u := RDUniform.new()
	u.uniform_type = type as RenderingDevice.UniformType
	u.binding = binding
	for id: RID in ids:
		u.add_id(id)
	return u

func _dispatch(pass_: Array, uniforms: Array, push: PackedByteArray, x: int, y: int, z := 1) -> void:
	var list := _rd.compute_list_begin()
	_rd.compute_list_bind_compute_pipeline(list, pass_[1])
	_rd.compute_list_bind_uniform_set(list, UniformSetCacheRD.get_cache(pass_[0], 0, uniforms), 0)
	if not push.is_empty():
		_rd.compute_list_set_push_constant(list, push, push.size())
	_rd.compute_list_dispatch(list, x, y, z)
	_rd.compute_list_end()

func _run_grade() -> void:
	_grade_dirty = false
	if _grade[1].is_valid():
		var n := ceili(GRADE / 4.0)
		_dispatch(_grade, [_u(RenderingDevice.UNIFORM_TYPE_IMAGE, 0, [_grade_tex])], grade_params.to_byte_array(), n, n, n)

func _run_field() -> void:
	_field_dirty = false
	if not _field[1].is_valid() or _lamps.is_empty():
		return
	var bytes := _lamps.to_byte_array()
	_rd.buffer_update(_lamp_buf, 0, bytes.size(), bytes)
	var push := PackedFloat32Array([field_origin.x, field_origin.y, FIELD_M / FIELD, _lamp_count]).to_byte_array()
	_dispatch(_field, [_u(RenderingDevice.UNIFORM_TYPE_IMAGE, 0, [_field_tex]), _u(RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER, 1, [_lamp_buf])], push, FIELD / 8, FIELD / 8)

func _render_callback(_type: int, data: RenderData) -> void:
	var buffers := data.get_render_scene_buffers() as RenderSceneBuffersRD
	if buffers == null or not _look[1].is_valid() or not _gi_down[1].is_valid() or not _mblur[1].is_valid():
		return
	var size := buffers.get_internal_size()
	if size.y == 0:
		return
	var gs := _ensure_gi(size)
	if _grade_dirty and grade_params.size() == 20:
		_run_grade()
	if _field_dirty:
		_run_field()
	_frame = (_frame + 1) % 64
	var scene := data.get_render_scene_data()
	var pr := scene.get_cam_projection()
	var x := scene.get_cam_transform()
	var b := x.basis
	var o := x.origin
	var cur_lens := Vector2(1.0 / pr.x.x, 1.0 / absf(pr.y.y))

	# Relative current-view -> previous-view transform for velocity motion blur; idle when stationary, slow, menu or on cuts.
	var rel := Transform3D.IDENTITY
	var blur_active := 0.0
	if _has_prev_cam and mblur_k > 0.001 and not Game.menu_open:
		var move_d := o.distance_to(_prev_cam.origin)
		var rot_dot := clampf(b.z.dot(_prev_cam.basis.z), -1.0, 1.0)
		if move_d < 10.0 and rot_dot > 0.95:
			var speed_gate := smoothstep(0.035, 0.14, move_d)
			var turn_gate := smoothstep(0.0025, 0.012, acos(rot_dot))
			var gate := maxf(speed_gate, turn_gate * 0.65)
			if gate > 0.01:
				rel = _prev_cam.affine_inverse() * x
				blur_active = mblur_k * gate
	var prev_l := _prev_lens if _has_prev_cam else cur_lens
	_prev_cam = x
	_prev_lens = cur_lens
	_has_prev_cam = true

	var run_mblur := blur_active > 0.001
	var sv := (b.transposed() * sun_dir).normalized()
	var rb := rel.basis
	var ro := rel.origin
	var max_blur_px := 12.0 * (float(size.y) / 1380.0)
	var bytes := PackedFloat32Array([
		b.x.x, b.x.y, b.x.z, 0, b.y.x, b.y.y, b.y.z, 0, b.z.x, b.z.y, b.z.z, 0, o.x, o.y, o.z, 1,
		cur_lens.x, cur_lens.y, pr.get_z_near(), pr.get_z_far(),
		size.x, size.y, 1.0 / size.x, 1.0 / size.y,
		ambient.x, ambient.y, ambient.z, lamp_k if _lamp_count > 0 else 0.0,
		haze.x, haze.y, haze.z, haze_density,
		shade_color.x, shade_color.y, shade_color.z, shade_k,
		field_origin.x, field_origin.y, 1.0 / FIELD_M, vignette,
		_frame, lamp_near, shade_radius, gi_k,
		pale.x, pale.y, pale.z, blur_active,
		sv.x, sv.y, sv.z, sun_shadow_k,
		rb.x.x, rb.x.y, rb.x.z, 0, rb.y.x, rb.y.y, rb.y.z, 0, rb.z.x, rb.z.y, rb.z.z, 0, ro.x, ro.y, ro.z, 1,
		prev_l.x, prev_l.y, max_blur_px, 0.0 if run_mblur else vignette,
		gs.x, gs.y, 1.0 / gs.x, 1.0 / gs.y,
	]).to_byte_array()
	_rd.buffer_update(_ubo, 0, bytes.size(), bytes)

	var color_tex := buffers.get_color_layer(0)
	var depth_tex := buffers.get_depth_layer(0)
	# Pass 0: Downsample color + depth to 1/4-res L2-cache-resident radiance buffer for 1-bounce SSGI (~0.04 ms).
	if gi_k > 0.01:
		_dispatch(_gi_down, [
			_u(RenderingDevice.UNIFORM_TYPE_IMAGE, 0, [_gi_tex]),
			_u(RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE, 1, [_linear, color_tex]),
			_u(RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE, 2, [_nearest, depth_tex]),
			_u(RenderingDevice.UNIFORM_TYPE_UNIFORM_BUFFER, 3, [_ubo]),
		], PackedByteArray(), (gs.x + 7) / 8, (gs.y + 7) / 8)

	var gx := (size.x + 7) / 8
	var gy := (size.y + 7) / 8
	# Pass 1: In-place Contact AO + 1-bounce SSGI + ray-marched sun contact shadows + street lamps + haze.
	_dispatch(_look, [
		_u(RenderingDevice.UNIFORM_TYPE_IMAGE, 0, [color_tex]),
		_u(RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE, 1, [_nearest, depth_tex]),
		_u(RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE, 2, [_linear, _field_tex]),
		_u(RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE, 3, [_nearest, _gi_tex]),
		_u(RenderingDevice.UNIFORM_TYPE_UNIFORM_BUFFER, 4, [_ubo]),
	], PackedByteArray(), gx, gy)

	# Pass 2: On-demand depth-aware velocity motion blur + vignette when moving fast (zero cost when slow/stationary/menu).
	if run_mblur and _copy[1].is_valid():
		_ensure_tmp(size)
		_dispatch(_copy, [
			_u(RenderingDevice.UNIFORM_TYPE_IMAGE, 0, [_tmp_tex]),
			_u(RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE, 1, [_nearest, color_tex]),
		], PackedByteArray(), gx, gy)
		_dispatch(_mblur, [
			_u(RenderingDevice.UNIFORM_TYPE_IMAGE, 0, [color_tex]),
			_u(RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE, 1, [_linear, _tmp_tex]),
			_u(RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE, 2, [_nearest, depth_tex]),
			_u(RenderingDevice.UNIFORM_TYPE_UNIFORM_BUFFER, 3, [_ubo]),
		], PackedByteArray(), gx, gy)
