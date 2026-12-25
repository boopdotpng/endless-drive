extends "res://src/worlds/real_city/real_city.gd"
## Hong Kong: Central neon canyons, Bank of China Tower, Two IFC, HSBC, Lippo Centre, Central Plaza, The Center,
## Victoria Peak switchbacks & Peak Tower overlook, Wan Chai & Causeway Bay overhanging Cantonese neon signs,
## Victoria Harbour crossing, and Tsim Sha Tsui skyline views. Misty rainy midnight by default. Traffic keeps left.
## Places for --place=: central victoria_peak wan_chai causeway_bay waterfront tst

const LK := preload("res://src/landmarks/landmark_kit.gd")

var _haze_clock := 0.0

func _init() -> void:
	data_dir = "res://data/hong_kong"
	ground_radius = 1200.0
	detail_radius = 440.0
	lod_radius = 2500.0
	LK.apply_defaults(22.0, 0.85)

func _extras() -> void:
	Plants.prepare()
	# Lush subtropical Hong Kong hillside & boulevard foliage (species verified in src/foliage/plants.gd)
	kit.trees = LK.validate_species(["ficus", "live_oak", "royal_palm", "sabal"])
	kit.tree_height = 10.5
	_add_landmarks()
	_add_horizon()

func _process(dt: float) -> void:
	super(dt)
	_haze_clock -= dt
	if _haze_clock <= 0.0:
		_haze_clock = 0.5
		var p_mat: ShaderMaterial = HkLandmarks.materials().get("points")
		if p_mat:
			p_mat.set_shader_parameter("haze", Vector2(lerpf(0.00035, 0.00065, Game.night_amount()), 1e5))

func _add_landmarks() -> void:
	var lon0 := float(meta.origin[0])
	var lat0 := float(meta.origin[1])
	var lm_mats := HkLandmarks.materials()
	for e: Dictionary in HkLandmarks.ENTRIES:
		var id: String = e.id
		var p := HkLandmarks.to_map(e.lat, e.lon, lat0, lon0)
		var gy := ground_y(p.x, p.y)
		var t := HkLandmarks.xform(e, gy, lat0, lon0)
		var foot: Vector2 = e.get("foot", Vector2.ZERO)
		var opts := {"drop": LK.slope_drop(t, ground_y, gy, foot, 1.5, 2.5)}
		add_model(id, t, func(lod: int) -> Dictionary: return HkLandmarks.build(id, lod, opts), lm_mats, HkLandmarks.lod_near(e), HkLandmarks.lod_mid(e))

## Kowloon / New Territories / East & West Hong Kong Island distant neon skyline carpets past the baked map edge.
## Every DistantCity carpet's 0.75 * size floor stays strictly outside Hong Kong map bounds
## (x in [-3072, +3072], z in [-2304, +2304]) so no dark horizon slab intrudes over Victoria Harbour or streets.
func _add_horizon() -> void:
	add_child(DistantCity.many([
		# Kowloon & New Territories dense glowing urban carpet north of Tsim Sha Tsui: floor z in [-14550, -2550]
		["carpet",    600, -8550, {"size": Vector2(14000, 8000), "count": 12000, "grid": 0.35, "y": 10.0}],
		["downtown", -2200, -3400, {"height": 290.0, "scale": 0.72, "seed": 11, "y": 6.0}],   # West Kowloon / ICC cluster
		["downtown",  1200, -4800, {"height": 180.0, "scale": 0.78, "seed": 17, "y": 10.0}],  # Mong Kok / Yau Ma Tei
		["downtown",  5400, -3200, {"height": 165.0, "scale": 0.68, "seed": 23, "y": 8.0}],   # Kai Tak / Kowloon Bay
		# Hong Kong Island East (North Point / Quarry Bay) & West (Kennedy Town) continuations
		["downtown",  5200,  1100, {"height": 210.0, "scale": 0.70, "seed": 31, "y": 8.0}],   # North Point / Taikoo
		["town",     -5000,   600, {"seed": 41, "y": 12.0}],                                  # Kennedy Town / West Island
		# East Kowloon / Quarry Bay outer carpet: floor x in [+3350, +13850]
		["carpet",    8600, -1800, {"size": Vector2(7000, 9000), "count": 6500, "grid": 0.2, "y": 12.0}],
	], {"dome": 0.92}))
