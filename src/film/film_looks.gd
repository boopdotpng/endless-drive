extends RefCounted
## The four prints. Every key is a uniform of film.gdshader or an input of film_world.gd, so looks can cross-fade.

static func all() -> Array[Dictionary]:
	return [
		{ # Warm print film, the default.
			"exposure": 1.24, "contrast": 0.30, "saturation": 1.04, "lift": Color(0.075, 0.066, 0.082),
			"shadow_tint": Vector3(0.90, 1.03, 1.07), "light_tint": Vector3(1.08, 0.965, 0.86), "sodium": 0.55,
			"mist": 0.17, "halation": 0.95, "grain": 0.060, "fringe": 0.6, "vignette": 0.24, "soft": 0.60, "tape": 0.0,
			"haze": 2.0, "haze_color": Vector3(1.10, 0.96, 0.92), "sun_warm": 0.55, "sun_drop": 0.70, "rose": 0.75, "beams": 0.8,
		},
		{ # Cool neon noir, skin and lamps stay warm.
			"exposure": 1.14, "contrast": 0.46, "saturation": 1.08, "lift": Color(0.045, 0.060, 0.092),
			"shadow_tint": Vector3(0.82, 1.00, 1.16), "light_tint": Vector3(1.05, 0.975, 0.93), "sodium": 0.35,
			"mist": 0.22, "halation": 1.25, "grain": 0.052, "fringe": 0.8, "vignette": 0.32, "soft": 0.55, "tape": 0.0,
			"haze": 2.3, "haze_color": Vector3(0.86, 1.00, 1.16), "sun_warm": 0.25, "sun_drop": 0.70, "rose": 0.60, "beams": 1.0,
		},
		{ # Tape from the bottom of a drawer.
			"exposure": 1.22, "contrast": 0.12, "saturation": 0.94, "lift": Color(0.095, 0.090, 0.108),
			"shadow_tint": Vector3(0.96, 1.01, 1.07), "light_tint": Vector3(1.06, 0.98, 0.90), "sodium": 0.45,
			"mist": 0.13, "halation": 0.35, "grain": 0.040, "fringe": 0.3, "vignette": 0.14, "soft": 0.95, "tape": 1.0,
			"haze": 1.7, "haze_color": Vector3(1.05, 0.98, 0.98), "sun_warm": 0.35, "sun_drop": 0.80, "rose": 0.50, "beams": 0.7,
		},
		{ # Sun-drenched.
			"exposure": 1.32, "contrast": 0.22, "saturation": 1.06, "lift": Color(0.098, 0.072, 0.066),
			"shadow_tint": Vector3(0.97, 1.01, 0.99), "light_tint": Vector3(1.13, 0.94, 0.79), "sodium": 0.75,
			"mist": 0.27, "halation": 1.0, "grain": 0.054, "fringe": 0.7, "vignette": 0.18, "soft": 0.70, "tape": 0.0,
			"haze": 2.6, "haze_color": Vector3(1.22, 0.98, 0.80), "sun_warm": 0.90, "sun_drop": 0.48, "rose": 1.0, "beams": 0.8,
		},
	]
