// Shared by every surface shader. world_origin.xy is Game.origin_x/z wrapped to 4096 m,
// so every world-space pattern must have a period that divides 4096.
global uniform float wetness;
global uniform float night;
global uniform float rain_amount;
global uniform vec4 world_origin;
global uniform float neon_era; // 0 = 1986 realism, 1 = cyberpunk
global uniform vec4 sky_zenith_g;  // rgb sky zenith (linear), a sun_dir.y
global uniform vec4 sky_horizon_g; // rgb sky horizon + glow (linear), a overcast
global uniform vec4 sun_dir_g;     // xyz sun direction, w sun_k
global uniform vec4 moon_dir_g;    // xyz moon direction, w moon_k

uniform sampler2D noise_tex : filter_linear_mipmap_anisotropic, repeat_enable;   // R soft fbm, G blotches, B cracks, A grain
uniform sampler2D asphalt_tex : filter_linear_mipmap_anisotropic, repeat_enable; // RG normal, B stones, A blotches

float hash11(float p) { p = fract(p * 0.1031); p *= p + 33.33; p *= p + p; return fract(p); }
float hash12(vec2 p) { vec3 q = fract(vec3(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
vec3 hash32(vec2 p) { vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973)); q += dot(q, q.yxz + 33.33); return fract((q.xxy + q.yzz) * q.zyx); }

// Exact box-filtered coverage. f is the pixel footprint in the same unit as x.
float line_aa(float d, float half_w, float f) {
	f = max(f, 1e-4);
	return (clamp(d + 0.5 * f, -half_w, half_w) - clamp(d - 0.5 * f, -half_w, half_w)) / f;
}
float pulse_int(float x, float p, float w) { float k = floor(x / p); return k * w + min(x - k * p, w); }
// Repeating [0, w) every p.
float pulse_aa(float x, float p, float w, float f) {
	f = max(f, 1e-4);
	x -= floor(x / p) * p;
	return clamp((pulse_int(x + 0.5 * f, p, w) - pulse_int(x - 0.5 * f, p, w)) / f, 0.0, 1.0);
}

// Coloured spill from signs that are not real lights. Only for materials found in cities.
vec3 street_glow(vec2 xz) {
	vec4 n = textureLod(noise_tex, xz / 256.0, 4.5);
	vec3 c = mix(vec3(1.0, 0.10, 0.42), vec3(0.04, 0.50, 1.0), smoothstep(0.38, 0.62, n.g));
	c = mix(c, vec3(1.0, 0.46, 0.14), smoothstep(0.45, 0.85, n.r) * 0.7);
	// 1986: mostly sodium, a little mercury, and dark gaps.
	vec3 old = mix(vec3(1.0, 0.40, 0.09), vec3(0.22, 0.60, 0.48), smoothstep(0.60, 0.75, n.g)) * mix(0.12, 0.85, smoothstep(0.35, 0.60, n.g + 0.25 * (n.r - 0.5)));
	return mix(old, c, neon_era);
}

// Expanding rings from drops, as a slope.
vec2 rain_rings(vec2 p, float t) {
	vec2 s = vec2(0.0);
	for (int i = 0; i < 2; i++) {
		vec2 q = p * (i == 0 ? 4.0 : 8.0) + float(i) * 17.3;
		vec2 c = floor(q);
		vec3 h = hash32(mod(c, 512.0));
		float ph = fract(t * (1.1 + 0.5 * h.z) + h.z * 7.0);
		vec2 d = q - c - 0.5 - (h.xy - 0.5) * 0.4;
		float r = length(d) + 1e-4;
		float w = r - ph * 0.32;
		s += d / r * sin(w * 60.0) * smoothstep(0.09, 0.0, abs(w)) * (1.0 - ph) * step(h.x, 0.75);
	}
	return s;
}
