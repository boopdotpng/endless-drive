extends "res://src/worlds/real_city/real_city.gd"
## French Riviera (Nice -> Villefranche-sur-Mer -> Eze -> Cap-d'Ail -> Monaco) along the Corniche.
## Real z14 Terrarium limestone cliffs, Mediterranean pastel architecture, carved cliffside tunnels,
## Provencal stone parapets, Monte Carlo Casino, Port Hercule superyachts, and Prince's Palace.
## Places for --place=: corniche, monaco_harbor, casino_square, fairmont_hairpin, nice, villefranche, eze.

const LK := preload("res://src/landmarks/landmark_kit.gd")
const RIVIERA_SOLID := ["road", "sidewalk", "terrain", "concrete", "stone"]
const RIVIERA_FLAT := ["flood"]

var _haze_clock := 0.0
var _age := 0

func _init() -> void:
	data_dir = "res://data/riviera"
	ground_radius = 1200.0
	detail_radius = 450.0
	lod_radius = 1900.0
	# Default atmosphere: cinematic Mediterranean golden-hour twilight!
	LK.apply_defaults(18.4, 0.15)

func _extras() -> void:
	Plants.prepare()
	# Mediterranean street & coastal trees (overriding default urban species)
	kit.trees = LK.validate_species(["italian_cypress", "date_palm", "live_oak", "fan_palm"])
	kit.tree_height = 9.5
	# Warm sunlit Provencal limestone & terracotta tones (mutate existing ShaderMaterials in-place so Metal never races!)
	(kit.mats.stone as ShaderMaterial).set_shader_parameter("base_col", Color(0.74, 0.65, 0.54))
	(kit.mats.stone as ShaderMaterial).set_shader_parameter("rough", 0.85)
	(kit.mats.concrete as ShaderMaterial).set_shader_parameter("base_col", Color(0.58, 0.51, 0.44))
	(kit.mats.concrete as ShaderMaterial).set_shader_parameter("rough", 0.85)
	kit.mats.flood.set_shader_parameter("tint", Color(1.0, 0.72, 0.34))
	kit.mats.flood.set_shader_parameter("energy", 3.4)
	kit.mats.flood.set_shader_parameter("always", 0.55)
	_add_landmarks()
	_add_horizon()

func _process(dt: float) -> void:
	if _age < 4:
		_age += 1
		return
	super(dt)
	_haze_clock -= dt
	if _haze_clock <= 0.0:
		_haze_clock = 0.5
		RivieraLandmarks.set_haze(lerpf(0.00038, 0.00068, Game.night_amount()), 1e5)

func _add_landmarks() -> void:
	var lon0 := float(meta.origin[0])
	var lat0 := float(meta.origin[1])
	var lm_mats := RivieraLandmarks.materials()
	for e: Dictionary in RivieraLandmarks.ENTRIES:
		var p := RivieraLandmarks.to_map(e.lat, e.lon, lat0, lon0)
		var lift := float(e.get("lift", 0.0))
		var gy := 0.0 if e.sea else ground_y(p.x, p.y) + lift
		var t := RivieraLandmarks.xform(e, gy, lat0, lon0)
		var drop := 3.0 + lift if e.sea else LK.slope_drop(t, ground_y, gy, e.foot, 3.0 + lift, 5.0)
		var opts := {"drop": drop}
		add_model(e.id, t, func(lod: int) -> Dictionary: return RivieraLandmarks.build(e.id, lod, opts), lm_mats, RivieraLandmarks.lod_near(e), RivieraLandmarks.lod_mid(e))

## Distant Mediterranean lights across Baie des Anges (west toward Antibes) and Italian Riviera (east toward Menton).
## Every DistantCity carpet's 0.75 * size floor stays strictly outside Riviera map bounds
## (x in [-7168, +7168], z in [-3584, +3584]) so no dark horizon slab intrudes over Nice or Monaco.
func _add_horizon() -> void:
	add_child(DistantCity.many([
		["carpet", -15600,  3800, {"size": Vector2(10800, 5000), "count": 4500, "grid": 0.15, "y": 18.0}], # West / Antibes: floor x in [-23700, -7500]
		["town",   -10500,  3200, {"seed": 7, "y": 8.0}],
		["carpet",  14200, -3200, {"size": Vector2(9000, 4500),  "count": 3200, "grid": 0.1,  "y": 35.0}], # East / Menton:  floor x in [+7450, +20950]
		["town",    10800, -3600, {"seed": 11, "y": 14.0}],
	], {"water_y": 0.0, "dome": 0.55}))

## Worker thread: include stone parapets / carved cliffside tunnels + amber tunnel ceiling lights,
## and convert Riviera tree, cypress, and palm buffers into painted Plants tiles!
func _build(key: String) -> void:
	if key[0] != "g":
		super(key)
		return
	var out := {}
	if not _quitting:
		var data := pack.read(key)
		out.meshes = [
			[Pack.mesh(data, RIVIERA_SOLID, kit.mats), true],
			[Pack.mesh(data, RIVIERA_FLAT, kit.mats), false],
		]
		for n: String in data:
			if n.begins_with("mm_"):
				out[n] = data[n].to_float32_array()
		_plant_riviera(out)
	_lock.lock()
	_done.append([key, out])
	_lock.unlock()

func _plant_riviera(out: Dictionary) -> void:
	var planted: Array[Node3D] = []
	for spec: Array in [
		["mm_tree", ["live_oak", "ficus", "live_oak"], 8.5, 1300.0],
		["mm_cypress", ["italian_cypress", "monterey_cypress", "italian_cypress"], 11.5, 1450.0],
		["mm_palm", ["date_palm", "fan_palm"], 10.5, 1350.0],
	]:
		if out.has(spec[0]):
			planted.append_array(Plants.place_mixed(spec[1], out[spec[0]], spec[2], {"view": spec[3]}))
			out.erase(spec[0])
	if not planted.is_empty():
		out.plants = planted
