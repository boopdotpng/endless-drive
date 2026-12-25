shader_type spatial;
render_mode cull_back;

// Stylized PS2 / Dreamcast / Art-of-Rally GPU-animated citizen & rain umbrella shader.
// INSTANCE_CUSTOM.rgb = regional coat/jacket tint (or umbrella canopy tint)
// INSTANCE_CUSTOM.a   = mode (floor: 0=seated, 1=stroll, 2=walk, 3=brisk/rain, 4=sidestep) + seed (fract 0..1)
// UV2.x = limb mask (0.10=L_leg, 0.90=R_leg, 0.25=L_arm, 0.75=R_arm, 0.30=seated_head, 0.50=torso)
// UV2.y = limb joint weight 0..1
// COLOR.rgb = base shading * baked contact AO, COLOR.a = clothing/part zone ID

global uniform float night;
global uniform float rain_amount;
global uniform float wetness;

uniform bool is_umbrella = false;

varying flat vec3 v_tint;
varying flat float v_seed;
varying flat float v_mode;
varying float v_local_y;

void vertex() {
	v_tint = INSTANCE_CUSTOM.rgb;
	v_mode = floor(INSTANCE_CUSTOM.a + 0.001);
	v_seed = fract(INSTANCE_CUSTOM.a);

	float limb = UV2.x;
	float w = clamp(UV2.y, 0.0, 1.0);
	float is_walking = step(0.5, v_mode);
	float is_sidestep = step(3.5, v_mode);

	float freq = mix(5.0, 6.2, step(1.5, v_mode));
	freq = mix(freq, 7.6, step(2.5, v_mode));
	freq = mix(freq, 10.6, is_sidestep);

	float amp = mix(0.28, 0.40, step(1.5, v_mode));
	amp = mix(amp, 0.48, step(2.5, v_mode));
	amp = mix(amp, 0.56, is_sidestep);

	float phase = TIME * freq + v_seed * 41.3;
	float bounce = abs(sin(phase)) * (0.038 + 0.028 * is_sidestep) * is_walking;
	float sway = sin(phase) * 0.016 * is_walking;

	if (is_umbrella) {
		// Umbrella bobs cleanly in lockstep with walker stride + gentle rain-wind sway.
		float wind = sin(TIME * 2.1 + v_seed * 19.0) * 0.045 * (0.4 + 0.6 * rain_amount) * w;
		VERTEX.y += bounce;
		VERTEX.x += sway + wind;
		VERTEX.z += cos(TIME * 1.7 + v_seed * 13.0) * 0.025 * w;
		v_local_y = VERTEX.y;
	} else {
		if (v_mode < 0.5) {
			// Seated / relaxed idle: calm breathing & occasional gentle head glance.
			float breath = sin(TIME * 1.45 + v_seed * 23.0) * 0.008 * w;
			VERTEX.y += breath;
			if (limb > 0.22 && limb < 0.38) {
				float glance = sin(TIME * 0.55 + v_seed * 31.0) * 0.24;
				vec2 p = vec2(VERTEX.x, VERTEX.z - 0.065);
				float c = cos(glance);
				float s = sin(glance);
				VERTEX.x = p.x * c - p.y * s;
				VERTEX.z = p.x * s + p.y * c + 0.065;
			}
		} else {
			float swing = sin(phase) * amp;
			// Left leg (UV2.x ~ 0.10) & Right leg (UV2.x ~ 0.90) around hip pivot Y = 0.86
			if (limb < 0.18 || limb > 0.82) {
				float sgn = (limb < 0.5) ? 1.0 : -1.0;
				float ang = swing * sgn * w;
				float c = cos(ang);
				float s = sin(ang);
				float dy = VERTEX.y - 0.86;
				float dz = VERTEX.z;
				VERTEX.y = 0.86 + dy * c - dz * s + max(0.0, cos(phase) * sgn) * 0.032 * w;
				VERTEX.z = dy * s + dz * c;
			}
			// Left arm (UV2.x ~ 0.25): natural counter-swing around shoulder Y = 1.38
			else if (limb > 0.18 && limb < 0.36) {
				float ang = -swing * 0.68 * w;
				float c = cos(ang);
				float s = sin(ang);
				float dy = VERTEX.y - 1.38;
				float dz = VERTEX.z;
				VERTEX.y = 1.38 + dy * c - dz * s;
				VERTEX.z = dy * s + dz * c;
			}
			// Right arm (UV2.x ~ 0.75): smoothly raises to hold rain umbrella when raining!
			else if (limb > 0.64 && limb < 0.82) {
				float holds_umb = smoothstep(0.14, 0.22, rain_amount) * step(v_seed, 0.86);
				float walk_ang = swing * 0.68 * w;
				float hold_ang = -1.18 * w; // Raises forearm forward to meet umbrella handle
				float ang = mix(walk_ang, hold_ang, holds_umb);
				float c = cos(ang);
				float s = sin(ang);
				float dy = VERTEX.y - 1.38;
				float dz = VERTEX.z;
				VERTEX.y = 1.38 + dy * c - dz * s;
				VERTEX.z = dy * s + dz * c;
				VERTEX.x -= 0.025 * holds_umb * w;
			}

			// Stride vertical bounce & brisk cozy sidestep lean
			VERTEX.y += bounce + is_sidestep * 0.05 * abs(sin(phase * 0.5));
			VERTEX.x += sway;
		}
		v_local_y = VERTEX.y;
	}
}

void fragment() {
	float zone = UV.x;
	float ao = clamp(UV.y, 0.52, 1.0);
	float wet_k = clamp(rain_amount + wetness * 0.35, 0.0, 1.0);

	if (is_umbrella) {
		if (zone > 0.50) {
			// Sleek domed rain umbrella canopy: vinyl/nylon with wet rain sheen + neon night glow!
			float is_clear = step(2.42, v_tint.r + v_tint.g + v_tint.b);
			vec3 base_col = mix(v_tint, vec3(0.76, 0.84, 0.90), is_clear);
			float fres = pow(1.0 - clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0), 2.1);

			// Neon / sodium streetlight reflection catching wet vinyl dome in rainy night cities
			vec3 neon_a = vec3(1.00, 0.36, 0.58);
			vec3 neon_b = vec3(0.24, 0.86, 1.00);
			vec3 sodium = vec3(1.00, 0.68, 0.32);
			vec3 city_glow = mix(sodium, mix(neon_a, neon_b, fract(v_seed * 7.3)), step(0.45, fract(v_seed * 3.1)));

			ALBEDO = base_col * mix(0.86, 1.04, fres) * ao;
			ROUGHNESS = mix(0.24, 0.11, wet_k);
			SPECULAR = 0.82;
			METALLIC = is_clear * 0.12;
			// Soft backlit translucent feel + wet rim catching neon at night
			float glow_str = (0.14 + 0.52 * fres + 0.18 * is_clear) * night * (0.45 + 0.55 * rain_amount);
			EMISSION = mix(base_col, city_glow, 0.55 + 0.25 * is_clear) * glow_str;
		} else {
			// Umbrella shaft & J-hook handle
			ALBEDO = COLOR.rgb;
			ROUGHNESS = 0.44;
			METALLIC = 0.35;
			EMISSION = vec3(0.0);
		}
	} else {
		// Stylized fashion color-blocking (Art of Rally / PS2 aesthetic, zero uncanny faces)
		vec3 albedo = COLOR.rgb;
		float rough = 0.82;

		if (zone > 0.84) {
			// Jacket / coat / parka torso & sleeves
			albedo = v_tint * ao;
			rough = mix(0.82, 0.56, wet_k * 0.55);
		} else if (zone > 0.60) {
			// Trousers / lower wardrobe: crisp complementary navy, slate, charcoal, or khaki
			float p = fract(v_seed * 5.71);
			vec3 pants = (p < 0.35) ? vec3(0.14, 0.17, 0.25) :
			             (p < 0.68) ? vec3(0.20, 0.20, 0.22) :
			             (p < 0.86) ? vec3(0.38, 0.34, 0.28) : vec3(0.18, 0.24, 0.34);
			albedo = pants * ao;
			rough = 0.86;
		} else if (zone > 0.36) {
			// Warm stylized skin tone palette (smoothly varied by seed)
			float s = fract(v_seed * 11.37);
			vec3 skin = (s < 0.25) ? vec3(0.88, 0.72, 0.60) :
			            (s < 0.52) ? vec3(0.82, 0.64, 0.50) :
			            (s < 0.78) ? vec3(0.68, 0.48, 0.35) : vec3(0.42, 0.28, 0.20);
			albedo = skin * ao;
			rough = 0.72;
		} else if (zone > 0.14) {
			// Hair cap & shoes
			float h = fract(v_seed * 9.13);
			vec3 hair = (h < 0.38) ? vec3(0.13, 0.11, 0.12) :
			            (h < 0.68) ? vec3(0.28, 0.18, 0.13) :
			            (h < 0.86) ? vec3(0.46, 0.32, 0.20) : vec3(0.56, 0.55, 0.56);
			albedo = mix(vec3(0.16, 0.15, 0.17), hair, step(0.8, v_local_y)) * ao;
			rough = 0.76;
		} else {
			// Scarf / collar accent pop
			float sc = fract(v_seed * 13.7);
			vec3 scarf = (sc < 0.33) ? vec3(0.88, 0.83, 0.74) :
			             (sc < 0.66) ? vec3(0.76, 0.24, 0.22) : vec3(0.86, 0.64, 0.24);
			albedo = scarf * ao;
			rough = 0.84;
		}

		// Soft grounded contact shadow at feet (STYLE.md Rule 1)
		float foot_ao = mix(0.66, 1.0, smoothstep(0.0, 0.34, v_local_y));
		albedo *= foot_ao;

		// Subtle warm sodium streetlight bounce at night so citizens never crush into dead black
		float night_lift = night * (0.09 + 0.05 * clamp(NORMAL.y * 0.5 + 0.5, 0.0, 1.0));
		vec3 warm_pool = vec3(1.00, 0.76, 0.48);

		ALBEDO = albedo;
		ROUGHNESS = rough;
		METALLIC = 0.0;
		EMISSION = albedo * warm_pool * night_lift;
	}
}
