extends "res://src/worlds/real_city/real_city.gd"
## Rio de Janeiro (Copacabana -> Ipanema -> Avenida Niemeyer -> Lagoa -> Botafogo -> Urca -> Sugarloaf & Corcovado).
## Real AWS Terrarium z14 elevation with Rio's steep granite peaks (Corcovado 705 m, Sugarloaf 396 m,
## Morro da Urca 220 m, Morro Dois Irmãos 533 m), carved Lagoa Rodrigo de Freitas lagoon, golden sandy beaches,
## iconic black-and-white Copacabana wave mosaic promenade, Christ the Redeemer, Sugarloaf Bondinho cable cars,
## Copacabana Palace, tropical palms & emerald Tijuca rainforest slopes!
## Places for --place=: copacabana, ipanema, botafogo, niemeyer, lagoa, urca.

const LK := preload("res://src/landmarks/landmark_kit.gd")
const RIO_SOLID := ["road", "sidewalk", "terrain", "concrete", "stone", "calcada"]
const RIO_FLAT := ["flood"]

var _haze_clock := 0.0

func _init() -> void:
	data_dir = "res://data/rio"
	ground_radius = 1200.0
	detail_radius = 450.0
	lod_radius = 2200.0
	# Default atmosphere: lush coral-rose tropical sunset transitioning into warm humid violet-indigo Rio night!
	LK.apply_defaults(18.2, 0.25)

func _extras() -> void:
	Plants.prepare()
	# Tropical Carioca street & coastal foliage (all verified keys in src/foliage/plants.gd!)
	kit.trees = LK.validate_species(["royal_palm", "coconut", "ficus", "live_oak"])
	kit.tree_height = 11.0
	# Warm tropical granite/travertine for Niemeyer parapets & mountain tunnels + custom Calçadão wave mosaic shader!
	kit.mats.stone = kit._std(Color(0.56, 0.50, 0.44), 0.86)
	kit.mats.concrete = kit._std(Color(0.46, 0.42, 0.37), 0.85)
	kit.mats.flood = kit._glow(Color(1.0, 0.74, 0.36), 3.8, 0.0)
	kit.mats.flood.set_shader_parameter("always", 0.55)
	var calc := ShaderMaterial.new()
	calc.shader = load("res://src/landmarks/rio/shaders/calcada.gdshader")
	calc.set_shader_parameter("noise_tex", load(CityMaterials.TEXTURES + "noise.res"))
	calc.set_shader_parameter("asphalt_tex", load(CityMaterials.TEXTURES + "asphalt.res"))
	kit.mats.calcada = calc
	_add_landmarks()
	_add_horizon()

func _process(dt: float) -> void:
	super(dt)
	_haze_clock -= dt
	if _haze_clock <= 0.0:
		_haze_clock = 0.5
		RioLandmarks.set_haze(lerpf(0.00032, 0.00058, Game.night_amount()), 1e5)

func _add_landmarks() -> void:
	var lon0 := float(meta.origin[0])
	var lat0 := float(meta.origin[1])
	var lm_mats := RioLandmarks.materials()
	for e: Dictionary in RioLandmarks.ENTRIES:
		var id: String = e.id
		var p := RioLandmarks.to_map(e.lat, e.lon, lat0, lon0)
		var gy := 0.0 if e.sea else ground_y(p.x, p.y)
		var t := RioLandmarks.xform(e, gy, lat0, lon0)
		var drop := 3.5 if e.sea else LK.slope_drop(t, ground_y, gy, e.foot, 3.5, 5.0)
		var opts := {"drop": drop}
		if id == "sugarloaf_cableway":
			var p_urca := RioLandmarks.to_map(-22.95163, -43.16420, lat0, lon0)
			var p_sugar := RioLandmarks.to_map(-22.94915, -43.15560, lat0, lon0)
			opts.urca_rel = Vector3(p_urca.x - p.x, ground_y(p_urca.x, p_urca.y) - gy, p_urca.y - p.y)
			opts.sugar_rel = Vector3(p_sugar.x - p.x, ground_y(p_sugar.x, p_sugar.y) - gy, p_sugar.y - p.y)
		elif id == "copacabana_beach_life":
			opts.spots = _beach_spots(p, gy, lat0, lon0, true)
		elif id == "ipanema_beach_life":
			opts.spots = _beach_spots(p, gy, lat0, lon0, false)
		add_model(id, t, func(lod: int) -> Dictionary: return RioLandmarks.build(id, lod, opts), lm_mats, RioLandmarks.lod_near(e), RioLandmarks.lod_mid(e))

func _beach_spots(anchor: Vector2, anchor_y: float, lat0: float, lon0: float, is_copa: bool) -> Array:
	var raw: Array = [
		# Copacabana: sweeping along the wide golden sand from Posto 2 (Leme) past Copacabana Palace to Posto 5!
		[-22.9642, -43.1705, -0.55, "posto"],
		[-22.9658, -43.1745, -0.58, "kiosk"],
		[-22.9676, -43.1778, -0.62, "volley"],
		[-22.9690, -43.1795, -0.64, "kiosk"],
		[-22.9712, -43.1818, -0.68, "volley"],
		[-22.9735, -43.1842, -0.78, "posto"],
		[-22.9760, -43.1862, -0.92, "kiosk"],
		[-22.9788, -43.1876, -1.15, "volley"],
		[-22.9818, -43.1882, -1.35, "kiosk"],
	] if is_copa else [
		# Ipanema & Leblon: Posto 9 & Posto 10 floodlit beach volleyball courts & tropical kiosks!
		[-22.9877, -43.1985, 0.04, "kiosk"],
		[-22.9874, -43.2022, 0.04, "volley"],
		[-22.9872, -43.2055, 0.04, "posto"],
		[-22.9870, -43.2092, 0.05, "kiosk"],
		[-22.9868, -43.2130, 0.05, "volley"],
		[-22.9874, -43.2190, 0.06, "kiosk"],
		[-22.9879, -43.2232, 0.06, "volley"],
	]
	var out := []
	for r: Array in raw:
		var q := RioLandmarks.to_map(float(r[0]), float(r[1]), lat0, lon0)
		var qy := ground_y(q.x, q.y)
		out.append({"pos": Vector3(q.x - anchor.x, qy - anchor_y, q.y - anchor.y), "yaw": float(r[2]), "kind": str(r[3])})
	return out

## Distant lights across Guanabara Bay (Niterói shoreline to the NE) and Rio Centro / Flamengo skyline to the North!
## Every DistantCity carpet's 0.75 * size floor stays strictly outside Rio map bounds
## (x in [-6400, +4608], z in [-4352, +3840]) so no dark horizon slab intrudes over beaches or avenues.
func _add_horizon() -> void:
	add_child(DistantCity.many([
		# Niterói glowing bayfront across Guanabara Bay (East-Northeast of Botafogo & Sugarloaf!): floor x in [+4875, +17625]
		["carpet",  11250, -5200, {"size": Vector2(8500, 9000), "count": 6500, "grid": 0.25, "y": 14.0}],
		["downtown", 8200, -4800, {"height": 110.0, "scale": 0.65, "seed": 19, "y": 8.0}],
		# Rio Centro & Flamengo high-rise skyline north of Botafogo: floor z in [-12925, -4675]
		["downtown", 1400, -7800, {"height": 175.0, "scale": 0.72, "seed": 29, "y": 8.0}],
		["carpet",   -800, -8800, {"size": Vector2(12000, 5500), "count": 7500, "grid": 0.30, "y": 16.0}],
		# São Conrado & Barra da Tijuca glowing coastal lights west of Avenida Niemeyer: floor x in [-16425, -6675]
		["town",    -7600,  3400, {"seed": 37, "y": 10.0}],
		["carpet", -11550,  3600, {"size": Vector2(6500, 4000), "count": 3200, "grid": 0.20, "y": 12.0}],
	], {"water_y": 0.0, "dome": 0.72}))

## Worker thread: include Calçadão wave mosaic, stone tunnels & Niemeyer parapets + amber tunnel lights,
## and convert Rio coconut/royal palms & Tijuca rainforest buffers into painted Plants tiles!
func _build(key: String) -> void:
	if key[0] != "g":
		super(key)
		return
	var out := {}
	if not _quitting:
		var data := pack.read(key)
		out.meshes = [
			[Pack.mesh(data, RIO_SOLID, kit.mats), true],
			[Pack.mesh(data, RIO_FLAT, kit.mats), false],
		]
		for n: String in data:
			if n.begins_with("mm_"):
				out[n] = data[n].to_float32_array()
		_plant_rio(out)
	_lock.lock()
	_done.append([key, out])
	_lock.unlock()

func _plant_rio(out: Dictionary) -> void:
	var planted: Array[Node3D] = []
	for spec: Array in [
		["mm_palm", ["coconut", "royal_palm", "coconut"], 12.0, 1500.0],
		["mm_tree", ["ficus", "live_oak", "jacaranda", "ficus"], 10.5, 1600.0],
	]:
		if out.has(spec[0]):
			planted.append_array(Plants.place_mixed(spec[1], out[spec[0]], spec[2], {"view": spec[3]}))
			out.erase(spec[0])
	if not planted.is_empty():
		out.plants = planted
