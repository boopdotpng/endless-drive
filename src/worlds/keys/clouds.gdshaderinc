// The distant cloud fleet, painted once by tools/mapdata/keys/make_textures.py and lit here from the live sky colours.
// Used by the sky ring and, for reflections, by the water.
uniform sampler2D clouds_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 c_lit = vec3(1.2);
uniform vec3 c_dark = vec3(0.4);
uniform vec3 c_glow = vec3(0.0);
uniform vec3 c_horizon = vec3(0.6);
uniform vec3 c_zenith = vec3(0.1, 0.2, 0.5);
uniform vec3 sun_dir = vec3(0.0, 1.0, 0.0);
uniform vec3 moon_dir = vec3(0.0, 1.0, 0.0);
uniform float night_k = 0.0;
uniform float overcast = 0.0;
uniform vec4 bolts = vec4(0.0);      // Brightness of the lightning inside each storm.
const vec4 BOLT_AZ = vec4(222.0, 301.0, 96.0, 150.0);
const float TALL = 0.39269908;       // 22.5 degrees.

// Straight colour and coverage in direction d. lod < 0 picks the mip level automatically.
vec4 far_clouds(vec3 d, float lod) {
	float el = asin(clamp(d.y, -1.0, 1.0));
	if (el < 0.0 || el > TALL) return vec4(0.0);
	float az = atan(d.x, -d.z);
	vec2 uv = vec2(az / 6.2831853, 1.0 - el / TALL);
	// Shear a little with height, slowly alive.
	uv.x += TIME * 0.0000035;
	vec4 t = textureLod(clouds_tex, uv, max(lod, 0.0));
	if (t.a < 0.004) return vec4(0.0);
	vec2 n2 = t.rg * 2.0 - 1.0;
	float nz = sqrt(max(1.0 - dot(n2, n2), 0.02));
	vec2 h = normalize(d.xz);
	// Cloud frame: right along the horizon, up, towards the viewer.
	bool day = sun_dir.y > -0.10;
	vec3 L = day ? sun_dir : moon_dir;
	vec3 l = vec3(dot(L.xz, vec2(-h.y, h.x)), L.y, -dot(L.xz, h));
	float nl = dot(vec3(n2, nz), l);
	float wrap = clamp(nl * 0.62 + 0.42, 0.0, 1.0);
	// Low sun only reaches the tops of the towers once it is down.
	float reach = day ? smoothstep(-0.02, 0.10, el * 0.55 + sun_dir.y) : 0.5;
	vec3 lit = day ? c_lit : c_lit * 0.8 + vec3(0.05, 0.06, 0.10) * smoothstep(0.0, 0.3, moon_dir.y);
	vec3 col = mix(c_dark * 0.80, lit * 1.06, wrap * wrap * reach) * mix(0.5, 1.0, t.b);
	col += c_zenith * 0.22 * (0.5 + 0.5 * n2.y) * t.b;
	// Light leaking round the edges when the sun is behind.
	float mu = max(dot(d, sun_dir), 0.0);
	float thin = 1.0 - smoothstep(0.35, 1.0, t.a);
	col += c_glow * (pow(mu, 6.0) * (0.25 + 0.55 * thin) + pow(mu, 60.0) * 0.8 * thin);
	col += c_glow * 0.34 * reach * wrap * t.b;
	// Storm light.
	vec4 off = abs(mod(vec4(degrees(az)) - BOLT_AZ + 180.0, 360.0) - 180.0);
	vec4 s = bolts * exp(-off * off * 0.045) * (0.4 + t.b);
	col += vec3(0.42, 0.45, 0.72) * dot(s, vec4(1.0)) * exp(-el * 7.0);
	// Air between here and there.
	float haze = 0.05 + 0.72 * exp(-el * 15.0);
	vec3 air = c_horizon * 0.95 + c_glow * 0.5 * pow(mu * 0.5 + 0.5, 3.0);
	col = mix(col, air, haze);
	float a = t.a * smoothstep(0.0, 0.016, el) * (1.0 - 0.75 * overcast);
	return vec4(col, a);
}
