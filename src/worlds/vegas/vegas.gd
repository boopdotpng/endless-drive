extends "res://src/worlds/real_city/real_city.gd"
## Las Vegas today, reached by night across the Mojave: the freeway from Jean over the pass, the Strip, the old motels and
## chapels, and Fremont Street open to the sky and to cars. One continuous map, y = metres above 500 m.
## Streets, ground and ordinary buildings stream through real_city.gd. Hand-made resorts, signs and downtown fronts come from
## src/landmarks/vegas; motels and diners from src/roadside; far.gd draws everything beyond a few kilometres.
## Places for --place=: see data/vegas/meta.json (desert, summit, jean, dry_lake, old_road, welcome, strip, fremont ...).
const Far := preload("res://src/worlds/vegas/far.gd")
const Dress := preload("res://src/worlds/vegas/dress.gd")
const Stops := preload("res://src/worlds/vegas/stops.gd")
static var goto := ""            ## Tests: start here instead of --place or the default.
var stops: Stops
var _lot: ShaderMaterial

func _init() -> void:
	data_dir = "res://data/vegas"
	start_place = goto
	var args := " ".join(OS.get_cmdline_user_args())
	if not args.contains("--time="):
		Game.time_of_day = 21.0
	if not args.contains("--wet="):
		Game.wetness = 0.12

func _extras() -> void:
	_water.visible = false
	kit.mats["terrain"] = _material("desert")
	_lot = _material("lot")
	kit.mats["lot"] = _lot
	var home := Vector3(-Game.origin_x, 0, -Game.origin_z)
	for script: GDScript in [Far, Dress, Stops]:
		var n: Node3D = script.new()
		n.position = home
		add_child(n)
		if script == Stops:
			stops = n
	_lattice()
	if ResourceLoader.exists("res://src/landmarks/vegas/vegas_landmarks.gd"):
		_resorts()

func _resorts() -> void:
	var mats := {}
	for id: String in ["wall", "solid", "bulbs", "screen", "orb", "glow", "beam", "spill", "fountain", "water"]:
		mats[id] = VegasLandmarks.material(id)
	for e: Dictionary in VegasLandmarks.list():
		var x: float = (e.lon - float(meta.origin[0])) * KX
		var z: float = -(e.lat - float(meta.origin[1])) * KZ
		var at := VegasLandmarks.lod_distances(e.id)
		add_model(e.id, Transform3D(VegasLandmarks.basis(e.heading), Vector3(x, ground_y(x, z) + 0.14, z)), func(lod: int) -> Dictionary: return VegasLandmarks.build(e.id, lod), mats, at[0], at[1])

const KX := 90033.0294         ## Metres per degree at the origin, as in tools/mapdata/vegas/common.py.
const KZ := 110962.0801

func _material(n: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://src/worlds/vegas/%s.gdshader" % n)
	for t: String in ["noise", "asphalt"]:
		m.set_shader_parameter(t + "_tex", load("res://src/atmosphere/textures/%s.res" % t))
	return m

## The engine knows four kinds of ground; parking lots are a fifth. Runs on a worker, like the original.
func _build(key: String) -> void:
	if key[0] != "g":
		super(key)
		return
	var out := {}
	if not _quitting:
		var data := pack.read(key)
		out.meshes = [[Pack.mesh(data, GROUND + ["lot"], kit.mats), true]]
		for n: String in data:
			if n.begins_with("mm_"):
				out[n] = data[n].to_float32_array()
		_plant(out)
	_lock.lock()
	_done.append([key, out])
	_lock.unlock()

func _lattice() -> void:
	_lot.set_shader_parameter("origin", Vector2(fposmod(Game.origin_x, 18.5), fposmod(Game.origin_z, 2.75)))

func shift_origin(offset: Vector3) -> void:
	super(offset)
	_lattice()
