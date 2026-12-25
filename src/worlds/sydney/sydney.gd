extends "res://src/worlds/real_city/real_city.gd"
## Sydney on the real map: Sydney Harbour Bridge -> Cahill Expressway -> Sydney Opera House ->
## The Rocks, CBD skyline, Royal Botanic Garden / Mrs Macquarie's Point, and Bondi Beach!
## Australian left-hand driving. Golden Pacific sunset / harbour dusk by default (18.4 h, wetness 0.20).
## Places for --place=: harbour_bridge cahill opera_house the_rocks cbd mrs_macquarie bondi
const LM := preload("res://src/landmarks/sydney/sydney_landmarks.gd")
const LK := preload("res://src/landmarks/landmark_kit.gd")
const WHEEL_SPEED := 0.11         ## Calm carnival rotation of Luna Park's Harbour Ferris Wheel, rad/s.

var _ferris_wheel: MeshInstance3D

func _init() -> void:
	data_dir = "res://data/sydney"
	ground_radius = 1000.0
	detail_radius = 400.0
	lod_radius = 1650.0
	LK.apply_defaults(18.4, 0.20)

func _extras() -> void:
	Plants.prepare()
	# Authentic Australian coastal & harbour foliage (verified Plants.SPECIES keys!)
	kit.trees = LK.validate_species(["eucalyptus", "ficus", "jacaranda", "fan_palm"])
	kit.tree_height = 11.0
	_add_landmarks()
	_add_horizon()

## Snap elevated bridge & Cahill Expressway places accurately to their real roadway decks.
func place_lane(place: String) -> Dictionary:
	var p: Array = meta.places[place]
	var h := deg_to_rad(float(p[2]))
	var y := ground_y(p[0], p[1])
	if place == "harbour_bridge":
		y = 52.0
	elif place == "cahill":
		y = 16.5
	return lanes.nearest(p[0], y, p[1], Vector2(sin(h), -cos(h)))

func _add_landmarks() -> void:
	var lat: float = meta.origin[1]
	var lon: float = meta.origin[0]
	var mats := LM.materials()
	for e: Dictionary in LM.ENTRIES:
		var p := LM.to_map(e.lat, e.lon, lat, lon)
		var opts := {}
		var xf: Transform3D
		if e.id == "harbour_bridge" and meta.has("decks") and meta.decks.has("harbour_bridge"):
			var dk: Dictionary = meta.decks["harbour_bridge"]
			var c := Vector2(float(dk.c[0]), float(dk.c[1]))
			var u := Vector2(float(dk.u[0]), float(dk.u[1])).normalized()
			var hdg := rad_to_deg(atan2(u.x, -u.y))
			opts.deck = LK.bridge_deck(dk, c, deg_to_rad(hdg))
			opts.half = float(dk.get("half", 23.7))
			# Align bridge centre & axis to the exact solved roadway deck!
			xf = Transform3D(LM.basis(hdg), Vector3(c.x, 0.0, c.y))
		else:
			var y := 0.0 if e.sea else ground_y(p.x, p.y)
			xf = LM.xform(e, y, lat, lon)

		add_model(e.id, xf,
			func(lod: int) -> Dictionary: return LM.build(e.id, lod, opts),
			mats, LM.lod_near(e), LM.lod_mid(e))

		# Slowly rotating illuminated Luna Park Ferris Wheel pivoted at its hub above Milsons Point!
		if e.id == "luna_park":
			_ferris_wheel = MeshInstance3D.new()
			_ferris_wheel.name = "LunaParkFerrisWheel"
			_ferris_wheel.mesh = LM.mesh("luna_park_wheel", 0)
			var hub_world := xf * Vector3(-22.0, 23.5, 8.0)
			_ferris_wheel.basis = xf.basis
			_ferris_wheel.position = Vector3(hub_world.x - Game.origin_x, hub_world.y, hub_world.z - Game.origin_z)
			_ferris_wheel.visibility_range_end = 3600.0
			add_child(_ferris_wheel)

## Distant Greater Sydney metro surround (North Shore, Inner West, Southern Suburbs, Chatswood & Airport).
## Leaves the eastern Tasman Sea & outer harbour ocean horizon completely open!
## Every DistantCity carpet's 0.75 * size floor stays strictly outside Sydney map bounds
## (x in [-2560, +6656], z in [-2560, +4608]) so no dark horizon slab intrudes over the harbour or streets.
func _add_horizon() -> void:
	add_child(DistantCity.many([
		["carpet",  -1500, -11100, {"size": Vector2(18000, 11000), "count": 11000, "grid": 0.15, "y": 42.0}], # Lower North Shore:  floor z in [-19350, -2850]
		["carpet", -11850,    500, {"size": Vector2(12000, 16000), "count": 12000, "grid": 0.25, "y": 24.0}], # Inner West:         floor x in [-20850, -2850]
		["carpet",   -500,  12400, {"size": Vector2(16000, 10000), "count": 11000, "grid": 0.20, "y": 16.0}], # Eastern Suburbs:    floor z in [+4900, +19900]
		["downtown", -1200, -7800, {"height": 185.0, "scale": 0.65, "seed": 17, "y": 55.0}],                  # Chatswood / St Leonards North Shore skyline!
		["downtown", -9200, -2400, {"height": 165.0, "scale": 0.60, "seed": 23, "y": 22.0}],                  # Parramatta / Rhodes distant cluster
		["town",     -4800,  7200, {"seed": 11, "y": 14.0}],                                                  # Green Square / Zetland
		["airport",  -2400, 11500, {"heading": 0.08}],                                                        # Sydney Kingsford Smith Airport runway approach lights!
	], {"water_y": 0.0, "dome": 0.80}))

func _process(dt: float) -> void:
	super(dt)
	if is_instance_valid(_ferris_wheel):
		_ferris_wheel.rotate_object_local(Vector3.BACK, dt * WHEEL_SPEED)
