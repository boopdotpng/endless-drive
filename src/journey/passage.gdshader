shader_type spatial;
render_mode cull_back, diffuse_lambert;
// Everything in a passage: tube, road, parapets, trees. Lamps inside the tube are worked out here, so they cost no lights.
// UV = metres across and up from the middle of the road, UV2 = (metres along, kind), CUSTOM0 = (half width, 1 in a tube, metres to daylight, seed).
// Kinds: 0 road, 1 wall, 2 ceiling, 3 lamp, 4 outside, 5 parapet/curb, 6 light, 7 ground, 8 plants and poles, 9 reflector.
global uniform float night;
global uniform float wetness;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform vec3 lamp_color = vec3(1.0, 0.55, 0.22);
uniform vec3 stripe = vec3(0.75, 0.16, 0.30);
uniform vec3 tile = vec3(0.64, 0.59, 0.50);
uniform vec3 daylight = vec3(0.4);
uniform vec3 ground_a = vec3(0.05, 0.06, 0.04);
uniform vec3 ground_b = vec3(0.03, 0.05, 0.045);
uniform vec3 home = vec3(0.0);          // Position of the passage, so patterns stay put when it is moved.
uniform float open_lamps = 1.0;
const float GAP = 12.0;                 // Between tube lamps.
const float POST = 48.0;                // Between lamp posts.
varying flat float kind;
varying vec4 c0;
varying vec3 wp;
varying vec3 along;
varying vec3 face;

void vertex() {
	kind = UV2.y;
	c0 = CUSTOM0;
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	face = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	along = normalize((MODEL_MATRIX * vec4(TANGENT, 0.0)).xyz);
}

float tube_light(vec2 q, float s, vec2 n, float w) {
	float sum = 0.0;
	float mid = (floor(s / GAP) + 0.5) * GAP;
	for (int k = -1; k <= 1; k++) {
		float z = mid + float(k) * GAP - s;
		for (float side = -1.0; side < 2.0; side += 2.0) {
			vec3 d = vec3(side * (w - 1.25) - q.x, 5.0 - q.y, z);
			float l2 = dot(d, d) + 0.55;
			sum += (max(dot(n, d.xy), 0.0) + 0.28) / (l2 * sqrt(l2));
		}
	}
	return sum;
}

float post_light(vec2 q, float s, float w) {
	float z = s - round(s / POST) * POST;
	float a = q.x - (w - 1.2);
	float b = q.x + (w - 1.2);
	float h = 8.2 - q.y;
	float da = a * a + z * z + h * h;
	float db = b * b + z * z + h * h;
	return h * (1.0 / (da * sqrt(da)) + 1.0 / (db * sqrt(db)));
}

void fragment() {
	int k = int(kind + 0.5);
	vec2 q = UV;
	float s = UV2.x;
	float w = c0.x;
	float tube = c0.y;
	vec3 base = COLOR.rgb;
	vec3 glow = vec3(0.0);
	vec3 p = wp - home;
	float blot = texture(noise_tex, vec2(p.x + p.y * 0.7, p.z - p.y * 0.4) * 0.021).r - 0.5;
	float puddle = 0.0;
	vec2 n = vec2(0.0, 1.0);
	if (k == 0) {
		float wear = texture(noise_tex, vec2(q.x * 0.11, s * 0.013)).r - 0.5;
		float p_broad = texture(noise_tex, vec2(q.x * 0.065 + 0.3, s * 0.017)).r;
		float p_med = texture(noise_tex, vec2(q.x * 0.19, s * 0.045 + 0.2)).r;
		float wet_eff = max(wetness, tube * 0.42);
		float track = exp(-pow(abs(abs(q.x) - w * 0.42) * 1.4, 2.0)) * 0.22;
		puddle = smoothstep(0.56 - wet_eff * 0.34, 0.78 - wet_eff * 0.26, p_broad * 0.72 + p_med * 0.28 + track);
		// Warm-cool painterly asphalt with subtle edge contact shadow.
		float curb_ao = smoothstep(0.0, 0.75, max(w - abs(q.x), 0.0)) * 0.35 + 0.65;
		base = vec3(0.058, 0.056, 0.066) * (1.0 + wear * 0.55) * mix(1.0, 0.68, puddle * wet_eff) * curb_ao;
		float aa = max(fwidth(q.x), 0.015);
		float edge = 1.0 - smoothstep(0.075, 0.075 + aa, abs(abs(q.x) - (w - 0.62)));
		float dash = (1.0 - smoothstep(0.065, 0.065 + aa, abs(q.x))) * step(fract(s / 12.0), 0.34) * step(3.2, w);
		vec3 paint = mix(vec3(0.76, 0.70, 0.58), vec3(0.88, 0.84, 0.78), dash);
		base = mix(base, paint, max(edge, dash) * (0.78 + wear * 0.35));
	} else if (k == 1) {
		n = vec2(-sign(q.x), 0.0);
		float s_fade = 1.0 - smoothstep(0.02, 0.22, fwidth(s));
		float y_fade = 1.0 - smoothstep(0.015, 0.16, fwidth(q.y));
		float panel = smoothstep(0.03, 0.0, abs(fract(s / 2.0 + 0.5) - 0.5) * 2.0) * 0.11 * s_fade;
		float course = smoothstep(0.05, 0.0, abs(fract(q.y / 0.45 + 0.5) - 0.5) * 2.0) * 0.055 * y_fade;
		vec3 low = tile * (0.94 + blot * 0.32 - panel - course);
		// Road grime & curb contact shadow at the bottom, subtle corner darkening at the top.
		low *= smoothstep(-0.05, 1.05, q.y) * 0.48 + 0.52;
		vec3 high = vec3(0.18, 0.165, 0.19) * (1.0 + blot * 0.55);
		high *= 1.0 - smoothstep(3.5, 4.25, q.y) * 0.32;
		base = mix(low, high, smoothstep(2.92, 2.98, q.y));
		// Luminous destination dado band with gentle wall bounce.
		float band = smoothstep(2.54, 2.58, q.y) * (1.0 - smoothstep(2.84, 2.88, q.y));
		float halo = exp(-abs(q.y - 2.71) * 3.8) * 0.32;
		base = mix(base, stripe * 1.15, band);
		glow += stripe * (band * 0.95 + halo * 0.28);
	} else if (k == 2) {
		n = vec2(0.0, -1.0);
		// Subtle structural rib shadowing aligned with the 12 m lamp bays.
		float bay = abs(fract(s / GAP + 0.5) - 0.5);
		float rib_ao = smoothstep(0.04, 0.12, bay) * 0.22 + 0.78;
		base = vec3(0.11, 0.105, 0.125) * (1.0 + blot * 0.55) * rib_ao;
	} else if (k == 4 || k == 5) {
		n = vec2(-sign(q.x), 0.3);
		float foot_ao = smoothstep(-0.1, 0.7, q.y) * 0.32 + 0.68;
		base *= (0.86 + blot * 0.6) * foot_ao;
	} else if (k == 7) {
		float broad = texture(noise_tex, p.xz * 0.0045).r;
		float fine = texture(noise_tex, p.xz * 0.06).r - 0.5;
		base = mix(ground_a, ground_b, smoothstep(0.35, 0.65, broad)) * (1.0 + fine * 0.45);
	}
	ALBEDO = base;
	ROUGHNESS = k == 1 ? 0.52 : 0.86;
	SPECULAR = k == 0 ? 0.45 : (k == 1 ? 0.32 : 0.14);
	if (k == 3) {
		glow = lamp_color * 5.6;
		ALBEDO = vec3(0.0);
	} else if (k == 6) {
		glow = base * COLOR.a * 6.5;
		ALBEDO = vec3(0.0);
	} else if (k == 9) {
		glow = base * (0.75 + 3.2 * exp(-length(VERTEX) * 0.018)) * mix(night, 1.0, tube);
	} else if (tube > 0.5 && k != 4) {
		float tl = tube_light(q, s, n, w);
		glow += base * lamp_color * tl * 11.5;
		glow += base * daylight * exp(-c0.z * 0.115) * 1.45;
		// Subtle cool-navy bounce so shadow pockets between lamps stay painted, never dead black.
		glow += base * vec3(0.035, 0.04, 0.065);
		if (k == 0) {
			float wet_eff = max(wetness, 0.38);
			ROUGHNESS = mix(0.84, 0.16, puddle * wet_eff);
			// Ceiling lamps and glowing wall dado mirrored in organic wet puddles.
			vec3 eye = normalize(wp - CAMERA_POSITION_WORLD);
			vec3 r = reflect(eye, vec3(0.0, 1.0, 0.0));
			float t = 5.0 / max(r.y, 0.025);
			vec3 side = normalize(cross(along, vec3(0.0, 1.0, 0.0)));
			float x = q.x + dot(r, side) * t;
			float z = s + dot(r, along) * t;
			float soft = 0.24 + 0.036 * t;
			float dz = abs(z - (floor(z / GAP) + 0.5) * GAP);
			float dx = abs(abs(x) - (w - 1.25));
			float spot = exp(-dx * dx / (soft * soft)) * (1.0 - smoothstep(1.25, 1.25 + soft * 5.0, dz));
			float fres = 0.05 + 0.78 * pow(1.0 - max(-eye.y, 0.0), 4.5);
			float sheen = mix(0.28, 1.0, puddle) * mix(0.75, 1.85, wet_eff);
			glow += lamp_color * spot * fres * sheen * exp(-t * 0.0055);
			// Coloured wall stripe reflected near the wet road edges.
			float tw = 2.7 / max(r.y, 0.03);
			float xw = q.x + dot(r, side) * tw;
			float dwall = abs(abs(xw) - w);
			float wglow = exp(-dwall * dwall / (0.65 + 0.06 * tw));
			glow += stripe * wglow * fres * sheen * 0.42 * exp(-tw * 0.012);
		}
	} else if (k != 4 && k != 7) {
		float lit = post_light(k == 8 ? vec2(clamp(q.x, -w - 6.0, w + 6.0), 0.0) : q, s, w) * open_lamps * night;
		vec3 sodium = vec3(1.0, 0.58, 0.24);
		float mult = k == 0 ? 95.0 : (k == 5 ? 36.0 : 14.0);
		glow += base * sodium * lit * mult;
		if (k == 0) {
			ROUGHNESS = mix(0.86, 0.14, puddle * wetness);
			if (open_lamps > 0.5 && night > 0.05) {
				vec3 eye = normalize(wp - CAMERA_POSITION_WORLD);
				vec3 r = reflect(eye, vec3(0.0, 1.0, 0.0));
				float t = 8.2 / max(r.y, 0.025);
				vec3 side = normalize(cross(along, vec3(0.0, 1.0, 0.0)));
				float x = q.x + dot(r, side) * t;
				float z = s + dot(r, along) * t;
				float soft = 0.35 + 0.04 * t;
				float dz = abs(z - round(z / POST) * POST);
				float dx = abs(abs(x) - (w - 1.2));
				float spot = exp(-(dx * dx + dz * dz * 0.35) / (soft * soft));
				float fres = 0.05 + 0.78 * pow(1.0 - max(-eye.y, 0.0), 4.5);
				glow += sodium * spot * fres * mix(0.15, 1.35, puddle * wetness) * night * exp(-t * 0.004);
			}
		}
	}
	if (k == 8) {
		// Painterly canopy shading: cooler indigo-emerald base, soft sky bounce toward upper crowns.
		float crown = smoothstep(-0.5, 11.0, p.y);
		ALBEDO = mix(base * vec3(0.58, 0.66, 0.82), base * (1.05 + blot * 0.35), crown);
		glow += ALBEDO * daylight * mix(0.06, 0.20, crown);
	}
	EMISSION = glow;
	AO = (tube > 0.5 && k != 4) ? 0.0 : 1.0;
}

void light() {
	// The sun's shadow ends before the tube does.
	if (LIGHT_IS_DIRECTIONAL && c0.y > 0.5 && kind < 3.5) {
		DIFFUSE_LIGHT += vec3(0.0);
	} else {
		DIFFUSE_LIGHT += clamp(dot(NORMAL, LIGHT), 0.0, 1.0) * ATTENUATION * LIGHT_COLOR / PI;
	}
}
