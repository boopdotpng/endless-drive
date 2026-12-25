shader_type spatial;
render_mode cull_back;

// Stylized PS2 / Dreamcast GPU-animated wildlife shader:
//   wildlife_kind == 0 : Sidewalk dogs (diagonal trot + happy tail wag)
//   wildlife_kind == 1 : Coastal seagulls & plaza pigeons (soaring glide, wing flaps & ground pecking)
//   wildlife_kind == 2 : Twilight forest deer/stags (alert head turn, ear twitch, stag/doe antlers & eye glint)
//
// INSTANCE_CUSTOM.rgb = species/coat/plumage tint
// INSTANCE_CUSTOM.a   = state_mode (floor) + seed (fract 0..1)

global uniform float night;
global uniform float rain_amount;

uniform int wildlife_kind = 0;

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

	if (wildlife_kind == 0) {
		// -------------------- SIDEWALK DOG --------------------
		// mode 0 = idle happy wag, mode 1 = trotting, mode 2 = brisk sidestep trot
		float is_moving = step(0.5, v_mode);
		float is_brisk = step(1.5, v_mode);
		float trot_freq = mix(9.2, 13.5, is_brisk);
		float phase = TIME * trot_freq + v_seed * 37.0;

		// Diagonal leg trot around hip/shoulder Y = 0.33
		if (limb < 0.18 || limb > 0.82) {
			float sgn = (limb < 0.5) ? 1.0 : -1.0;
			float ang = sin(phase) * (0.48 + 0.14 * is_brisk) * sgn * w * is_moving;
			float c = cos(ang);
			float s = sin(ang);
			float dy = VERTEX.y - 0.33;
			float dz = VERTEX.z;
			VERTEX.y = 0.33 + dy * c - dz * s;
			VERTEX.z = dy * s + dz * c;
		}
		// Cheerful wagging tail around base (0, 0.43, +0.25)
		else if (limb > 0.22 && limb < 0.38) {
			float wag_freq = mix(9.5, 14.5, is_moving);
			float wag = sin(TIME * wag_freq + v_seed * 29.0) * 0.58 * w;
			float c = cos(wag);
			float s = sin(wag);
			float dx = VERTEX.x;
			float dz = VERTEX.z - 0.25;
			VERTEX.x = dx * c - dz * s;
			VERTEX.z = dx * s + dz * c + 0.25;
		}
		// Subtle happy head bob
		else if (limb > 0.62 && limb < 0.78) {
			VERTEX.y += sin(phase * 2.0) * 0.018 * w * is_moving;
		}
		VERTEX.y += abs(sin(phase)) * (0.024 + 0.018 * is_brisk) * is_moving;

	} else if (wildlife_kind == 1) {
		// -------------------- SEAGULL & PLAZA PIGEON --------------------
		// mode 0 = soaring gull (gentle periodic glide + flap)
		// mode 1 = flapping gull / scattering pigeon
		// mode 2 = perched/pecking plaza pigeon (folded wings + head peck)
		if (v_mode > 1.5) {
			// Folded wings tucked neatly against pigeon flanks
			if (limb < 0.20 || limb > 0.80) {
				float side = (limb < 0.5) ? -1.0 : 1.0;
				VERTEX.x = side * mix(abs(VERTEX.x), 0.082, 0.84 * w);
				VERTEX.y -= 0.030 * w;
				VERTEX.z += 0.115 * w;
			}
			// Cute rhythmic plaza pecking dip
			float peck = pow(max(0.0, sin(TIME * 3.4 + v_seed * 41.0)), 6.0);
			float dip = peck * 0.42;
			float c = cos(dip);
			float s = sin(dip);
			float dy = VERTEX.y - 0.06;
			float dz = VERTEX.z;
			VERTEX.y = 0.06 + dy * c - dz * s;
			VERTEX.z = dy * s + dz * c;
		} else {
			float is_flap = step(0.5, v_mode);
			// Soaring gulls alternate 68% serene glide and 32% gentle 2-beat wingbeats
			float soar_cycle = smoothstep(0.58, 0.76, sin(TIME * 0.85 + v_seed * 31.0));
			float flap_k = mix(soar_cycle * 0.85, 1.0, is_flap);
			float flap_freq = mix(6.8, 13.5, is_flap);
			float flap_phase = TIME * flap_freq + v_seed * 27.0;

			if (limb < 0.20 || limb > 0.80) {
				float side = (limb < 0.5) ? -1.0 : 1.0;
				// Graceful gull dihedral arch + sweeping vertical wingbeat with tip lag
				float dihedral = sin(w * 2.3) * 0.075;
				float beat = sin(flap_phase - w * 0.65) * (0.28 + 0.12 * is_flap) * flap_k * w;
				VERTEX.y += dihedral + beat;
				VERTEX.x -= side * abs(beat) * 0.18 * w;
			} else {
				// Subtle aerodynamic body counter-bob
				VERTEX.y -= sin(flap_phase) * 0.025 * flap_k;
			}
		}

	} else {
		// -------------------- TWILIGHT DEER / STAG --------------------
		// mode 0 = calm treeline stance, mode 1 = alert watching passing headlights
		float is_alert = step(0.5, v_mode);
		// ~52% stags keep antlers, ~48% does smoothly collapse antlers to crown
		if (limb > 0.78) {
			float has_antlers = step(0.48, v_seed);
			vec3 crown = vec3(0.0, 1.50, -0.60);
			VERTEX = mix(crown, VERTEX, has_antlers);
		}
		// Subtle ear twitch on UV2.x ~ 0.15
		if (limb > 0.10 && limb < 0.22) {
			float twitch = pow(max(0.0, sin(TIME * 2.3 + v_seed * 43.0)), 14.0) * 0.16;
			VERTEX.y += twitch * 0.06;
			VERTEX.x *= (1.0 + twitch * 0.15);
		}
		// Alert neck & head turn around neck base (0.0, 0.96, -0.38)
		if (limb < 0.42 || limb > 0.78) {
			float base_scan = sin(TIME * 0.65 + v_seed * 19.0) * 0.14;
			float turn_dir = (v_seed < 0.5) ? 1.0 : -1.0;
			float yaw = (base_scan + is_alert * 0.34 * turn_dir) * w;
			float c = cos(yaw);
			float s = sin(yaw);
			float dx = VERTEX.x;
			float dz = VERTEX.z + 0.38;
			VERTEX.x = dx * c - dz * s;
			VERTEX.z = dx * s + dz * c - 0.38;
			VERTEX.y += is_alert * 0.03 * w;
		}
		// Gentle breathing
		VERTEX.y += sin(TIME * 1.3 + v_seed * 17.0) * 0.008 * smoothstep(0.6, 1.2, VERTEX.y);
	}

	v_local_y = VERTEX.y;
}

void fragment() {
	float zone = UV.x;
	float ao = clamp(UV.y, 0.52, 1.0);
	vec3 albedo = COLOR.rgb;
	float rough = 0.80;
	vec3 emission = vec3(0.0);

	if (wildlife_kind == 0) {
		// Dog: coat tint, cream muzzle/belly, bright collar (0.15) or dark button nose (0.05)
		if (zone > 0.70) {
			albedo = v_tint * ao;
		} else if (zone > 0.30) {
			albedo = mix(v_tint, vec3(0.95, 0.91, 0.82), 0.65) * ao;
		} else if (zone > 0.10) {
			vec3 col_choice = (fract(v_seed * 5.3) < 0.5) ? vec3(0.86, 0.20, 0.18) : vec3(0.16, 0.64, 0.72);
			albedo = col_choice * ao;
			rough = 0.55;
		} else {
			albedo = vec3(0.11, 0.10, 0.12) * ao;
			rough = 0.32;
		}
		float foot_ao = mix(0.68, 1.0, smoothstep(0.0, 0.22, v_local_y));
		albedo *= foot_ao;
		emission = albedo * vec3(1.0, 0.78, 0.50) * night * 0.10;

	} else if (wildlife_kind == 1) {
		// Bird: gull pearl-white vs pigeon slate-blue-grey
		if (zone > 0.70) {
			albedo = v_tint * ao;
		} else if (zone > 0.30) {
			// Dark slate wingtips / iridescent pigeon neck band
			albedo = mix(vec3(0.24, 0.28, 0.34), v_tint * 0.52, step(1.5, v_mode)) * ao;
		} else {
			// Warm amber gull beak / muted coral pigeon beak
			albedo = mix(vec3(0.95, 0.68, 0.18), vec3(0.55, 0.42, 0.38), step(1.5, v_mode)) * ao;
		}
		rough = 0.74;
		// Subtle sky-bounce readability so high gulls catch dawn/dusk/moonlight gracefully
		emission = albedo * mix(vec3(0.95, 0.92, 0.88), vec3(0.45, 0.55, 0.78), night) * (0.06 + 0.06 * night);

	} else {
		// Deer: twilight russet-fawn coat, cream belly/tail, bone antlers, and headlight eye glint!
		if (zone > 0.75) {
			albedo = v_tint * ao;
		} else if (zone > 0.42) {
			albedo = vec3(0.92, 0.87, 0.78) * ao;
		} else if (zone > 0.16) {
			albedo = mix(vec3(0.20, 0.17, 0.16), vec3(0.84, 0.78, 0.68), step(1.42, v_local_y)) * ao;
		} else {
			// Subtle warm amber-gold eye glint catching headlights in twilight & night!
			float glint = smoothstep(0.12, 0.60, night) * (0.55 + 0.45 * step(0.5, v_mode));
			albedo = vec3(0.12, 0.10, 0.09);
			rough = 0.10;
			emission = vec3(1.0, 0.84, 0.44) * 2.6 * glint;
		}
		float foot_ao = mix(0.62, 1.0, smoothstep(0.0, 0.35, v_local_y));
		albedo *= foot_ao;
		// Subtle cool twilight silhouette rim so deer sit naturally in the misty tree-line
		float rim = pow(1.0 - clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0), 3.0);
		emission += albedo * vec3(0.55, 0.64, 0.82) * (0.02 + 0.07 * rim) * night;
	}

	ALBEDO = albedo;
	ROUGHNESS = rough;
	METALLIC = 0.0;
	EMISSION = emission;
}
