shader_type spatial;
render_mode cull_back;
// INSTANCE_CUSTOM: r wheel phase, g brake, b lamps 0..1 (+1.5 high-beam flash), a indicator (-1 left, 1 right).
// COLOR: paint sRGB, a = grown-in scale.
global uniform float night;
global uniform float wetness;
varying flat int part;
varying flat vec4 st;
varying flat vec4 paint;
varying flat float seed;
varying flat float aux;
varying vec3 op;
varying vec3 wpos;

float hash3(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float h1(float n) {
	return fract(sin(n * 12.9898) * 43758.5453);
}

void vertex() {
	part = int(UV2.x + 0.5);
	aux = UV2.y;
	st = INSTANCE_CUSTOM;
	// Fleet colours are written as seen; lighting wants them linear.
	paint = vec4(max(pow(COLOR.rgb, vec3(1.9)), vec3(0.008)), COLOR.a);
	seed = fract(float(INSTANCE_ID) * 0.61803 + COLOR.r * 7.0);
	if (part == 7 || part == 8) {
		float a = -st.r * 6.28318;
		vec2 q = VERTEX.yz - CUSTOM0.xy;
		float c = cos(a), s = sin(a);
		mat2 m = mat2(vec2(c, s), vec2(-s, c));
		VERTEX.yz = m * q + CUSTOM0.xy;
		NORMAL.yz = m * NORMAL.yz;
	}
	op = VERTEX;
	VERTEX *= paint.a;
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

vec3 accent(float s) {
	return s < 0.38 ? vec3(0.02, 0.78, 0.96) : (s < 0.72 ? vec3(0.95, 0.14, 0.48) : vec3(0.95, 0.62, 0.10));
}

void fragment() {
	vec3 alb = paint.rgb;
	float rough = 0.24, metal = 0.42, coat = 1.0, coat_rough = 0.035;
	vec3 em = vec3(0.0);
	float lamp = min(st.b, 1.0);
	float hb = max(st.b - 1.0, 0.0);
	float blink = step(0.5, fract(TIME * 1.45 + seed));
	float ndv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float fr = pow(1.0 - ndv, 3.2);
	vec3 wn = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 r = (INV_VIEW_MATRIX * vec4(reflect(-VIEW, NORMAL), 0.0)).xyz;

	// Grounded under-body ambient occlusion gradient (darker toward the asphalt).
	float g_ao = smoothstep(0.08, 0.62, op.y);
	float ao = mix(0.46, 1.0, g_ao);

	if (part == 0 || part == 10) {
		// Subtle metallic flake sparkle that fades cleanly before aliasing.
		float px = length(fwidth(op)) * 750.0;
		float sp = hash3(floor(op * 750.0)) * 0.42 * (1.0 - smoothstep(0.4, 1.4, px));
		alb = paint.rgb * mix(0.76, 1.12, ndv) * (1.0 + sp * 0.45);
		rough = 0.24 - sp * 0.06;
		metal = 0.44;
		coat = 1.0;
		coat_rough = 0.035;
		// Door, hood and trunk panel gaps on side flanks, anti-aliased.
		if (aux < 0.5) {
			float w = fwidth(UV.x);
			float g = min(abs(UV.x - 1.68), min(abs(UV.x - 2.74), abs(UV.x - 3.68)));
			float seam = (1.0 - smoothstep(0.005, 0.011 + w, g)) * clamp(0.012 / max(w, 0.0001), 0.0, 1.0) * step(UV.y, 1.25);
			alb *= mix(1.0, 0.22, seam);
		}
		if (part == 10 && op.y > 0.55 && op.y < 0.71) {
			// Razor-straight classic NYC taxi black-and-ivory checker stripe with crisp pinstripe edges.
			float edge = step(op.y, 0.562) + step(0.698, op.y);
			vec2 c = floor(vec2(UV.x, op.y - 0.56) / 0.070);
			vec3 chk = mod(c.x + c.y, 2.0) < 0.5 ? vec3(0.015, 0.015, 0.018) : vec3(0.84, 0.80, 0.70);
			alb = edge > 0.5 ? vec3(0.015, 0.015, 0.018) : chk;
			metal = 0.14;
			rough = 0.26;
		}
		alb *= mix(0.76, 1.0, smoothstep(0.14, 0.50, op.y));
	} else if (part == 1) {
		// Curved automotive glass with subtle dark cabin interior silhouette depth.
		float interior = smoothstep(0.15, 0.75, fract(UV.x * 1.15)) * (1.0 - smoothstep(0.25, 0.85, fract(UV.y * 1.3)));
		alb = mix(vec3(0.010, 0.014, 0.020), vec3(0.022, 0.025, 0.030), interior * (1.0 - fr) * 0.65);
		rough = 0.035;
		metal = 0.12;
		coat = 1.0;
		coat_rough = 0.02;
	} else if (part == 2) {
		// Satin automotive rubber/plastic trim, weatherstripping, bumpers & wheel wells.
		alb = vec3(0.024, 0.025, 0.028) * mix(0.65, 1.0, g_ao);
		rough = 0.58;
		metal = 0.04;
		coat = 0.0;
	} else if (part == 3) {
		// Multi-element headlight housing: warm 1986 halogen vs crisp modern white.
		vec3 hcol = mix(vec3(1.0, 0.90, 0.74), vec3(0.86, 0.94, 1.0), step(0.45, seed));
		vec2 cell = abs(fract(UV * vec2(2.0, 1.0)) - 0.5);
		float bowl = smoothstep(0.48, 0.14, length(cell * vec2(1.15, 1.35)));
		float rib = 0.92 + 0.08 * sin(UV.x * 42.0);
		alb = mix(vec3(0.32, 0.34, 0.36), vec3(0.88, 0.90, 0.92), bowl);
		rough = 0.08;
		metal = 0.35;
		coat = 1.0;
		coat_rough = 0.02;
		em = hcol * (0.28 + (8.5 * lamp + 16.5 * hb) * (0.55 + 0.65 * bowl) * rib);
	} else if (part == 4 || part == 16) {
		// Multi-element ruby taillight & CHMSL brake optics.
		float fw = fwidth(UV.y);
		float ribs = mix(1.0, 0.84 + 0.16 * sin(UV.y * 34.0), 1.0 - smoothstep(0.04, 0.18, fw));
		float core = smoothstep(0.52, 0.12, abs(UV.y - 0.5));
		alb = vec3(0.38, 0.008, 0.012) * ribs;
		rough = 0.10;
		metal = 0.15;
		coat = 1.0;
		coat_rough = 0.03;
		float base_glow = part == 16 ? (0.04 + 8.0 * st.g) : (0.06 + 1.8 * lamp + 7.5 * st.g);
		em = vec3(1.0, 0.022, 0.028) * base_glow * (0.72 + 0.45 * core) * ribs;
	} else if (part == 5 || part == 6) {
		float hazard = step(1.5, st.a);
		float on = max(hazard, part == 5 ? step(st.a, -0.5) : step(0.5, st.a));
		alb = vec3(0.55, 0.22, 0.015);
		rough = 0.14;
		metal = 0.1;
		coat = 0.9;
		em = vec3(1.0, 0.38, 0.02) * on * blink * 8.5;
	} else if (part == 7) {
		// Rounded 3D rubber tire with subtle sidewall curve shading.
		float side = abs(wn.y);
		alb = mix(vec3(0.024, 0.024, 0.026), vec3(0.015, 0.015, 0.017), side);
		rough = 0.80;
		metal = 0.0;
		coat = 0.0;
	} else if (part == 8) {
		// Deep-dished metallic alloy / classic multi-spoke wheel rim + dark brake rotor behind spokes.
		float rad = length(UV);
		float ang = atan(UV.y, UV.x);
		float n_spokes = seed < 0.5 ? 5.0 : 7.0;
		float sp = abs(sin(ang * n_spokes * 0.5));
		float lip = smoothstep(0.84, 0.90, rad);
		float hub = 1.0 - smoothstep(0.20, 0.27, rad);
		float spoke = smoothstep(0.56, 0.72, sp) * (1.0 - smoothstep(0.86, 0.92, rad));
		float solid = max(lip, max(hub, spoke));
		// Recessed brake rotor disc & dark cavity behind spokes.
		float rotor = smoothstep(0.32, 0.38, rad) * (1.0 - smoothstep(0.72, 0.78, rad));
		vec3 cavity = mix(vec3(0.008), vec3(0.075, 0.078, 0.082), rotor);
		vec3 alloy = mix(vec3(0.50, 0.52, 0.56), vec3(0.70, 0.72, 0.75), lip * 0.65 + hub * 0.35);
		alb = mix(cavity, alloy, solid);
		rough = mix(0.65, 0.22, solid);
		metal = mix(0.25, 0.92, solid);
		coat = solid * 0.5;
		coat_rough = 0.08;
	} else if (part == 9) {
		// Transit bus tinted passenger saloon glass: warm interior strip, seat backs & subtle silhouettes.
		alb = vec3(0.012, 0.016, 0.020);
		rough = 0.04;
		metal = 0.1;
		coat = 1.0;
		coat_rough = 0.02;
		float h = UV.y;
		float seat = step(h, 1.62 + 0.1 * step(0.35, fract(UV.x / 0.8)));
		float head = step(length(vec2(fract(UV.x / 0.8) - 0.6, (h - 1.86) / 0.8)), 0.17) * step(0.5, fract(sin(floor(UV.x / 0.8) * 41.3 + seed * 90.0) * 437.5));
		vec3 inside = mix(vec3(0.62, 0.82, 0.88), vec3(1.0, 0.84, 0.58), step(0.35, seed)) * (0.38 + 1.25 * smoothstep(2.35, 2.75, h));
		em = inside * (1.0 - 0.78 * max(seat, head)) * lamp * (aux > 0.5 ? 0.28 : 0.85);
	} else if (part == 11) {
		alb = vec3(0.03);
		rough = 0.2;
		em = accent(seed) * (0.28 + 3.8 * lamp);
	} else if (part == 12) {
		// Commercial cargo box: brushed aluminum corrugation & clean retro livery stripe.
		alb = vec3(0.66, 0.67, 0.69);
		rough = 0.42;
		metal = 0.22;
		coat = 0.25;
		coat_rough = 0.14;
		if (aux < 0.5) {
			float d = UV.x * 0.48 + (UV.y - 1.0);
			vec3 a = accent(fract(seed * 3.7)) * 0.58;
			alb = mix(alb, paint.rgb, step(3.5, d));
			alb = mix(alb, a, step(3.2, d) * step(d, 3.5));
			float fw = fwidth(UV.x);
			float panel = mix(1.0, 0.90 + 0.10 * smoothstep(0.02, 0.06, abs(fract(UV.x / 1.15) - 0.5)), 1.0 - smoothstep(0.05, 0.22, fw));
			float rib = mix(1.0, 0.95 + 0.05 * sin(UV.x * 26.0), 1.0 - smoothstep(0.02, 0.09, fw));
			alb *= panel * rib;
		}
		alb *= mix(0.78, 1.0, smoothstep(0.8, 1.6, op.y));
	} else if (part == 13) {
		// Backlit taxi medallion (aux > 0.5) or bus amber destination header (aux <= 0.5). No gibberish.
		if (aux > 0.5) {
			float frame = smoothstep(0.06, 0.12, UV.x) * smoothstep(0.06, 0.12, 1.0 - UV.x)
				* smoothstep(0.10, 0.18, UV.y) * smoothstep(0.10, 0.18, 1.0 - UV.y);
			float stripe = 1.0 - 0.35 * step(abs(UV.y - 0.5), 0.10) * step(abs(UV.x - 0.5), 0.32);
			alb = mix(vec3(0.04), vec3(0.95, 0.72, 0.20) * stripe, frame);
			rough = 0.18;
			metal = 0.0;
			coat = 0.8;
			em = vec3(1.0, 0.68, 0.16) * frame * stripe * (0.45 + 3.6 * lamp);
		} else {
			// Calm horizontal illuminated bars for bus route display.
			float border = smoothstep(0.05, 0.10, UV.x) * smoothstep(0.05, 0.10, 1.0 - UV.x)
				* smoothstep(0.14, 0.22, UV.y) * smoothstep(0.14, 0.22, 1.0 - UV.y);
			float bar1 = step(0.12, UV.x) * step(UV.x, 0.28) * step(0.32, UV.y) * step(UV.y, 0.68);
			float bar2 = step(0.36, UV.x) * step(UV.x, 0.86) * step(0.42, UV.y) * step(UV.y, 0.58);
			float dots = 0.78 + 0.22 * step(0.35, fract(UV.x * 26.0)) * step(0.35, fract(UV.y * 8.0));
			float lit = border * max(bar1, bar2) * dots;
			alb = vec3(0.02);
			rough = 0.15;
			metal = 0.0;
			coat = 0.7;
			em = vec3(1.0, 0.56, 0.08) * lit * (0.85 + 3.6 * lamp);
		}
	} else if (part == 14) {
		// Polished automotive chrome: bumpers, grille trim, exhaust tips, fuel tanks.
		alb = vec3(0.74, 0.76, 0.79);
		rough = 0.12;
		metal = 0.96;
		coat = 0.85;
		coat_rough = 0.03;
	} else if (part == 15) {
		// Amber roof clearance & side marker lights.
		alb = vec3(0.48, 0.18, 0.01);
		rough = 0.16;
		metal = 0.1;
		coat = 0.8;
		em = vec3(1.0, 0.44, 0.04) * (0.14 + 5.2 * lamp);
	} else if (part == 17) {
		// Recessed front radiator grille with crisp anti-aliased horizontal slats.
		float fw = fwidth(UV.y);
		float slats = smoothstep(0.30, 0.50, fract(UV.y * 8.5));
		float aa = 1.0 - smoothstep(0.04, 0.18, fw);
		float s_val = mix(0.35, slats, aa);
		alb = mix(vec3(0.008, 0.009, 0.011), vec3(0.14, 0.15, 0.17), s_val);
		rough = mix(0.85, 0.34, s_val);
		metal = mix(0.05, 0.65, s_val);
		coat = 0.0;
	} else if (part == 18) {
		// Styled 1986 license plate (calm abstract stripe, no gibberish) + subtle plate lamp at night.
		float border = smoothstep(0.05, 0.10, UV.x) * smoothstep(0.05, 0.10, 1.0 - UV.x)
			* smoothstep(0.08, 0.16, UV.y) * smoothstep(0.08, 0.16, 1.0 - UV.y);
		vec3 base = seed < 0.35 ? vec3(0.86, 0.84, 0.76) : (seed < 0.7 ? vec3(0.78, 0.84, 0.90) : vec3(0.90, 0.76, 0.32));
		float top_band = step(0.72, UV.y);
		float mid_stripe = step(0.34, UV.y) * step(UV.y, 0.56) * step(0.16, UV.x) * step(UV.x, 0.84);
		vec3 plate_c = mix(base, vec3(0.12, 0.18, 0.34), max(top_band * 0.45, mid_stripe * 0.72));
		alb = mix(vec3(0.03), plate_c, border);
		rough = 0.32;
		metal = 0.15;
		coat = 0.4;
		em = plate_c * border * lamp * 0.32;
	} else if (part == 19) {
		// Crystal white-silver reverse light lens inside taillight clusters.
		alb = vec3(0.62, 0.66, 0.70);
		rough = 0.10;
		metal = 0.2;
		coat = 1.0;
		coat_rough = 0.02;
		em = vec3(0.85, 0.90, 0.95) * (0.04 + 0.12 * lamp);
	}

	// Crisp clearcoat Fresnel sky/horizon reflections (day subtle glass/chrome sheen + vivid night clearcoat).
	if (coat > 0.1) {
		float up = smoothstep(-0.10, 0.55, r.y);
		float horizon = exp(-abs(r.y - 0.14) * 5.0);
		if (part == 1 || part == 9 || part == 14) {
			// Daytime glass & chrome sky Fresnel catch so windshields and bumpers never read as flat dark slabs.
			float day = 1.0 - night;
			vec3 day_sky = vec3(0.28, 0.36, 0.50) * up * 0.42 + vec3(0.52, 0.48, 0.44) * horizon * 0.48;
			float glass_boost = (part == 14) ? 0.22 : 0.34;
			em += day_sky * (0.10 + 0.90 * fr) * glass_boost * day;
		}
		if (night > 0.001) {
			vec3 sky_col = vec3(0.075, 0.095, 0.24);
			vec3 hor_col = vec3(0.26, 0.16, 0.12);
			float sheen = (part == 1 || part == 9 || part == 14) ? 1.15 : 0.92;
			vec3 ncoat = (sky_col * up * 0.50 + hor_col * horizon * 0.56) * (0.14 + 0.86 * fr) * coat * sheen;
			// Soft ambient lift so traffic body curves and paint hues read clearly after dark.
			vec3 body_lift = alb * vec3(0.058, 0.056, 0.090) * (0.30 + 0.70 * max(wn.y, 0.0));
			// Subtle moving city street/neon reflections sliding across vehicle flanks at night.
			float along = (wpos.x + wpos.z) * 0.14 + (r.x + r.z) * 1.4;
			float cell = floor(along);
			float f = fract(along);
			float bar = smoothstep(0.0, 0.14, f) * (1.0 - smoothstep(0.28, 0.50, f));
			float band = smoothstep(0.02, 0.18, r.y) * (1.0 - smoothstep(0.45, 0.82, r.y));
			float k = h1(cell + seed * 19.0);
			vec3 street_col = mix(vec3(1.0, 0.52, 0.16), accent(h1(cell * 2.7)), step(0.62, k)) * step(0.32, k);
			float flank = smoothstep(0.20, 0.65, 1.0 - abs(wn.y));
			vec3 streak = street_col * bar * band * flank * (0.14 + 0.86 * fr) * 0.26 * coat;
			em += (ncoat + body_lift + streak) * night;
		}
	}

	ALBEDO = alb;
	AO = ao;
	ROUGHNESS = mix(rough, rough * 0.58, wetness * 0.6);
	METALLIC = metal;
	SPECULAR = 0.52;
	CLEARCOAT = coat;
	CLEARCOAT_ROUGHNESS = coat_rough;
	EMISSION = em;
}
