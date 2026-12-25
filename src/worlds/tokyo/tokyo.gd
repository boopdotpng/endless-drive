extends "res://src/worlds/real_city/real_city.gd"
## Central Tokyo on the real map: the Shuto Expressway loops, their tunnels and junctions, the Rainbow Bridge, and the streets of
## Shibuya, Shinjuku, Roppongi, Ginza and Akihabara below. Half past ten at night after rain. Traffic keeps left.
## The shared engine streams the tiles; tools/mapdata/tokyo/ bakes them, with extra surfaces that this script adds.
## Places for --place=: tokyo_tower rainbow_bridge shibuya scramble kabukicho shinjuku roppongi ginza akihabara
##   ginza_expressway nihonbashi chiyoda_tunnel bay marunouchi
const Trains := preload("res://src/worlds/tokyo/trains.gd")
const TokyoKit := preload("res://src/worlds/tokyo/tokyo_kit.gd")
const SOLID_SURFACES := ["xconc", "xsteel", "xarch", "xpanel"]
const FLAT_SURFACES := ["xroad", "xrail", "xtile", "xpaint", "xlight", "xsign", "steel_grey"]
const NEAR_SURFACES := ["tsign", "tlight", "tcable", "tprop"]
const EXPRESSWAY := ["tokyo_tower", "rainbow_bridge", "ginza_expressway", "nihonbashi", "chiyoda_tunnel", "bay", "bridge_loop", "shibakoen", "junction"]
const TUNNEL_LIGHTS := 10
static var goto := ""            ## Tests: start here instead of --place or the default.

var own: TokyoKit
var _sea: MeshInstance3D
var _tunnel := {}                 ## Vector2i tile -> PackedVector3Array, map space
var _tunnel_lights: Array[OmniLight3D] = []
var _tunnel_clock := 0.0
var _age := 0
var _own_signals := true
var _first_x := 0              ## Lanes from this id on belong to the expressway.
var _info := {}                ## extra.json

func _init() -> void:
	data_dir = "res://data/tokyo"
	start_place = goto
	ground_radius = 850.0
	detail_radius = 340.0
	lod_radius = 1300.0
	_info = JSON.parse_string(FileAccess.get_file_as_string(data_dir + "/extra.json"))
	_first_x = int(_info.first_x_lane)
	var args := " ".join(OS.get_cmdline_user_args())
	if not args.contains("--time="):
		Game.time_of_day = 22.5
	if not args.contains("--wet="):
		Game.wetness = 0.9

func _extras() -> void:
	own = TokyoKit.new(kit, data_dir)
	kit.mats.merge(own.mats, true)
	_own_signals = _controls == null or not FileAccess.file_exists(MapStore.resolve("res://data/controls/tokyo.bin"))
	# Water lies at its own level in every basin, so tunnels may run below the sea.
	_water.visible = false
	var home := Vector3(-Game.origin_x, 0, -Game.origin_z)
	_sea = MeshInstance3D.new()
	_sea.mesh = Pack.mesh(Pack.new(data_dir + "/water").read("water"), ["water"], {"water": CityMaterials.water()})
	_sea.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sea.position = home
	add_child(_sea)
	for k: String in _info.tunnel_lamps:
		var c := k.split(",")
		var a: Array = _info.tunnel_lamps[k]
		var p := PackedVector3Array()
		for i in range(0, a.size(), 3):
			p.append(Vector3(a[i], a[i + 1], a[i + 2]))
		_tunnel[Vector2i(int(c[0]), int(c[1]))] = p
	for i in TUNNEL_LIGHTS:
		var l := OmniLight3D.new()
		l.omni_range = 13.0
		l.omni_attenuation = 1.2
		l.light_color = Color(1.0, 0.52, 0.18)
		l.light_energy = 3.0
		l.visible = false
		add_child(l)
		_tunnel_lights.append(l)
	var t := Trains.new()
	t.position = home
	add_child(t)
	_landmarks()
	_horizon()

func _landmarks() -> void:
	if not ResourceLoader.exists("res://src/landmarks/tokyo/tokyo_landmarks.gd"):
		return
	var lat: float = meta.origin[1]
	var lon: float = meta.origin[0]
	var mats: Dictionary = TokyoLandmarks.materials()
	for e: Dictionary in TokyoLandmarks.ENTRIES:
		if e.id == "rainbow_loop":        # our own ramps stand there
			continue
		if e.id == "fuji":
			var n := MeshInstance3D.new()
			n.mesh = TokyoLandmarks.mesh("fuji", 0)
			add_child(n)
			continue
		var p: Vector2 = TokyoLandmarks.to_map(e.lat, e.lon, lat, lon)
		var y := 0.0 if e.id == "rainbow_bridge" else ground_y(p.x, p.y) + 0.14
		add_model(e.id, TokyoLandmarks.xform(e, y, lat, lon), func(lod: int) -> Dictionary: return TokyoLandmarks.build(e.id, lod), mats, TokyoLandmarks.lod_near(e), TokyoLandmarks.lod_mid(e))

## The city goes on past the map in every direction but the bay.
## Every DistantCity carpet's 0.75 * size floor stays strictly outside Tokyo map bounds
## (x in [-5632, +7424], z in [-9472, +7168]) so no dark horizon slab intrudes over expressways or streets.
func _horizon() -> void:
	add_child(DistantCity.many([
		["carpet",      0, -18750, {"size": Vector2(20000, 12000), "count": 15000, "grid": 0.2, "y": 12.0}], # North Tokyo: floor z in [-27750, -9750]
		["carpet", -14950,      0, {"size": Vector2(12000, 13000), "count": 11000, "grid": 0.4, "y": 32.0}], # West Tokyo:  floor x in [-23950, -5950]
		["carpet",  -6000,  14950, {"size": Vector2(15000, 10000), "count": 9000,  "grid": 0.1, "y": 8.0}],  # South Tokyo: floor z in [+7450, +22450]
		["carpet",  16750,  -4000, {"size": Vector2(12000, 13000), "count": 9000,  "grid": 0.0, "y": 2.0}],  # East Tokyo:  floor x in [+7750, +25750]
		["downtown", -2600, -8600, {"height": 200.0, "scale": 0.7, "seed": 5, "y": 20.0}],
		["downtown", 1500, 7800, {"height": 170.0, "scale": 0.7, "seed": 9, "y": 4.0}],
		["town", 6500, -7000, {"seed": 3, "y": 3.0}],
	], {"dome": 0.8}))

## Places on the expressway look among its own lanes only, so the street below never wins.
func place_lane(place: String) -> Dictionary:
	if not EXPRESSWAY.has(place):
		return super(place)
	var p: Array = meta.places[place]
	var h := deg_to_rad(float(p[2]))
	var want := Vector2(sin(h), -cos(h))
	var out := {}
	var best := INF
	for id: int in lanes.ids_near(p[0], p[1], 400.0):
		if id < _first_x or lanes.chain[id] < 0:
			continue
		for i in range(lanes.start[id], lanes.start[id + 1] - 1):
			var q := lanes.points[i]
			var dir := (lanes.points[i + 1] - q).normalized()
			var d := Vector2(q.x - p[0], q.z - p[1]).length()
			if d < best and Vector2(dir.x, dir.z).dot(want) > 0.5:
				best = d
				out = {"id": id, "i": i, "pos": q, "dir": dir, "dist": d}
	return super(place) if out.is_empty() else out

## Worker thread: the shared tiles plus this city's own surfaces.
func _build(key: String) -> void:
	if key[0] != "g" and key[0] != "d":
		super(key)
		return
	var out := {}
	if not _quitting:
		var data := pack.read(key)
		if key[0] == "g":
			out.meshes = [[Pack.mesh(data, GROUND + SOLID_SURFACES, kit.mats), true], [Pack.mesh(data, FLAT_SURFACES, kit.mats), false]]
		else:
			out.meshes = [[Pack.mesh(data, ["facade"], kit.mats), true], [Pack.mesh(data, DETAIL.slice(1) + NEAR_SURFACES, kit.mats), false]]
		for n: String in data:
			if n.begins_with("mm_"):
				out[n] = data[n].to_float32_array()
		_plant(out)
	_lock.lock()
	_done.append([key, out])
	_lock.unlock()

func _multi(node: Node3D, data: Dictionary) -> void:
	super(node, data)
	for kind: String in own.meshes:
		if data.has("mm_" + kind) and (kind != "jsignal" or _own_signals):
			_instances(node, own.meshes[kind], data["mm_" + kind], true, 0.0, own.ranges[kind])

func _attach(key: String, data: Dictionary) -> void:
	super(key, data)
	if data.has("mm_pole"):               # side streets are lit by small mercury lamps on the utility poles
		var c := key.substr(1).split(",")
		var buf: PackedFloat32Array = data.mm_pole
		var l := PackedVector4Array()
		for i in range(0, buf.size(), 16):
			l.append(Vector4(buf[i + 3] - buf[i + 2] + int(c[0]) * 256.0, buf[i + 7] + 5.3, buf[i + 11] - buf[i + 10] + int(c[1]) * 256.0, 1.0))
		_lamps["p" + key.substr(1)] = l

func _scan(x: float, z: float) -> void:
	super(x, z)
	for key: String in _lamps.keys():
		if key[0] == "p" and not _live.has("d" + key.substr(1)):
			_lamps.erase(key)

func _process(dt: float) -> void:
	_age += 1
	if _age < 4:                          # workers must not touch the new materials before the renderer has them
		return
	var lost := _wet_time
	_wet_time = 0.0                       # the shared check takes everything below sea level for drowned
	super(dt)
	_wet_time = lost
	var p := Game.car.global_position if Game.car else _spawn.origin
	_tunnel_step(dt, p)
	if p.y < -1.2 and Game.car:
		_wet_time += dt
		if _wet_time > 0.9:
			_wet_time = 0.0
			var at := lanes.nearest(p.x + Game.origin_x, p.y, p.z + Game.origin_z, Vector2.ZERO, true)
			if (at.is_empty() or at.dist > 14.0) and get_parent().has_method("reset_car"):
				get_parent().reset_car()
	else:
		_wet_time = 0.0

func _tunnel_step(dt: float, p: Vector3) -> void:
	_tunnel_clock -= dt
	if _tunnel_clock > 0.0:
		return
	_tunnel_clock = 0.1
	var v := Game.car.linear_velocity if Game.car else Vector3.ZERO
	var f := Vector3(p.x + Game.origin_x, p.y, p.z + Game.origin_z) + v * 0.5
	var best: Array = []
	for tx in range(floori((f.x - 60.0) / 256.0), floori((f.x + 60.0) / 256.0) + 1):
		for tz in range(floori((f.z - 60.0) / 256.0), floori((f.z + 60.0) / 256.0) + 1):
			for q: Vector3 in _tunnel.get(Vector2i(tx, tz), PackedVector3Array()):
				var d := Vector2(q.x - f.x, q.z - f.z).length() + absf(q.y - 4.0 - f.y) * 4.0
				if d < 60.0:
					best.append([d, q])
	best.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for i in TUNNEL_LIGHTS:
		var l := _tunnel_lights[i]
		l.visible = i < best.size()
		if l.visible:
			var q: Vector3 = best[i][1]
			l.position = Vector3(q.x - Game.origin_x, q.y, q.z - Game.origin_z)
			l.light_energy = 3.0 * clampf((60.0 - float(best[i][0])) / 15.0, 0.0, 1.0)
