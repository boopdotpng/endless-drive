extends "res://src/worlds/real_city/real_city.gd"
## San Francisco: real streets on real hills, landmarks, Painted Ladies, and running cable cars.
## Baked by tools/mapdata/sf/build.py.
## Tile keys: g ground and roads, l house walls (to 1500 m), d small parts (near), c collision, s skyline houses and f far land
## (1024 m, always loaded), k bridges. Places for --place= are in data/sf/meta.json.
const SHADERS := "res://src/worlds/sf/shaders/"
const FAR := 1024.0
const Parts := preload("res://src/worlds/sf/sf_parts.gd")
const Gate := preload("res://src/landmarks/sf/golden_gate.gd")
const Bay := preload("res://src/landmarks/sf/bay_bridge.gd")
const Transit := preload("res://src/landmarks/sf/sf_transit.gd")
const LK := preload("res://src/landmarks/landmark_kit.gd")
## Baked instance kind -> how far it shows.
const REACH := {"lamp": 520.0, "tree": 1000.0, "pine": 1000.0, "palm": 1000.0, "bay": 420.0, "box": 420.0, "round": 420.0, "cornice": 420.0, "gable": 420.0,
	"hood": 420.0, "hut": 420.0, "stoop": 200.0, "sedan": 260.0, "hatch": 260.0, "van": 260.0}
const PARKED_CARS := ["sedan", "hatch", "van"]
const PARKED_SOLID_RADIUS := 320.0
var parts := {}
var _haze_clock := 0.0

func _init() -> void:
	data_dir = "res://data/sf"

func _extras() -> void:
	Plants.prepare()
	HouseKit.prepare()
	_materials()
	_add_landmarks()
	_add_ladies()
	_add_transit()
	if not " ".join(OS.get_cmdline_user_args()).contains("--wet="):
		Game.wetness = 0.0

func _process(dt: float) -> void:
	super(dt)
	_haze_clock -= dt
	if _haze_clock <= 0.0:
		_haze_clock = 0.5
		SfLandmarks.set_haze(lerpf(0.00050, 0.00080, Game.night_amount()), 1e5)

## Baked surface name -> material. Falls back to the shared ones until a shader of our own exists.
func _materials() -> void:
	kit.mats.house = _own("house", kit.mats.facade)
	kit.mats.ground = _own("ground", kit.mats.terrain)
	kit.mats.rail = kit._std(Color(0.30, 0.29, 0.28), 0.35)
	kit.mats.slot = kit._std(Color(0.02, 0.02, 0.02), 0.6)
	kit.mats.setts = kit._std(Color(0.10, 0.095, 0.09), 0.85)
	kit.mats.tile = kit._std(Color(0.55, 0.52, 0.44), 0.35)
	kit.mats.tube = kit._glow(Color(1.0, 0.80, 0.52), 3.0, 0.0)
	kit.mats.tube.set_shader_parameter("always", 1.0)
	kit.mats.wire = _own("wire", null)
	parts = Parts.make(_own("part", kit.mats.concrete), _own("car", kit.mats.concrete))
	parts.lamp = kit.lamp

func _own(file: String, fallback: Material) -> Material:
	var path := SHADERS + file + ".gdshader"
	if not ResourceLoader.exists(path):
		return fallback
	var m := ShaderMaterial.new()
	m.shader = load(path)
	m.set_shader_parameter("noise_tex", load(CityMaterials.TEXTURES + "noise.res"))
	m.set_shader_parameter("asphalt_tex", load(CityMaterials.TEXTURES + "asphalt.res"))
	return m

# ------------------------------------------------------------------ landmarks, Painted Ladies & cable cars
func _add_landmarks() -> void:
	var lon0 := float(meta.origin[0])
	var lat0 := float(meta.origin[1])
	var lm_mats := SfLandmarks.materials()
	var decks: Dictionary = meta.get("decks", {})
	for e: Dictionary in SfLandmarks.ENTRIES:
		var id: String = e.id
		var n_sec := SfLandmarks.sections(id)
		if n_sec > 0:
			var t := SfLandmarks.xform(e, 0.0, lat0, lon0)
			var dk_key := "golden_gate" if id == "golden_gate" else "bay_west"
			var deck_opt := {}
			if decks.has(dk_key):
				var dk: Dictionary = decks[dk_key]
				var c := Vector2(float(dk.c[0]), float(dk.c[1]))
				var u := Vector2(float(dk.u[0]), float(dk.u[1])).normalized()
				var p2 := Vector2(t.origin.x, t.origin.z)
				var ds := (p2 - c).dot(u)
				# Snap bridge centre laterally onto the exact baked roadway centre line so rails & towers align cleanly.
				var aligned := c + u * ds
				t.origin.x = aligned.x
				t.origin.z = aligned.y
				var tt := PackedFloat32Array()
				var yy := PackedFloat32Array()
				for v in dk.t:
					tt.append(float(v))
				for v in dk.y:
					yy.append(float(v))
				deck_opt = {"t": tt, "y": yy, "ds": ds}
			var s_lo: float = Gate.S_END if id == "golden_gate" else Bay.S_END
			var s_hi: float = Gate.N_END if id == "golden_gate" else Bay.N_END
			var span := (s_hi - s_lo) / n_sec
			for i in n_sec:
				var opts := {"section": i}
				if not deck_opt.is_empty():
					opts.deck = deck_opt
				add_model("%s_%d" % [id, i], t, func(lod: int) -> Dictionary: return SfLandmarks.build(id, lod, opts), lm_mats, SfLandmarks.lod_near(e), SfLandmarks.lod_mid(e))
				var s_mid := s_lo + span * (i + 0.5)
				_models[-1].map = t * Vector3(0.0, 65.0, -s_mid)
			continue
		var p := SfLandmarks.to_map(e.lat, e.lon, lat0, lon0)
		var gy := 0.0 if e.get("sea", false) else ground_y(p.x, p.y)
		var t := SfLandmarks.xform(e, gy, lat0, lon0)
		var drop := 1.0 if e.get("sea", false) else LK.slope_drop(t, ground_y, gy, e.foot, 1.0, 1.5)
		var opts := {"drop": drop}
		if id == "lombard":
			opts.ground_at = func(lx: float, lz: float) -> float:
				var w := t * Vector3(lx, 0.0, lz)
				return ground_y(w.x, w.z) - gy
		add_model(id, t, func(lod: int) -> Dictionary: return SfLandmarks.build(id, lod, opts), lm_mats, SfLandmarks.lod_near(e), SfLandmarks.lod_mid(e))

func _add_ladies() -> void:
	var lon0 := float(meta.origin[0])
	var lat0 := float(meta.origin[1])
	var plans := SfHouses.ladies(ground_y, lat0, lon0)
	var holder := Node3D.new()
	holder.name = "painted_ladies"
	holder.position = Vector3(-Game.origin_x, 0.0, -Game.origin_z)
	for spec: Array in [[0, 0.0, 420.0], [1, 420.0, 1400.0]]:
		var batch := HouseBatch.new()
		for p: Dictionary in plans:
			SfHouses.emit(p, spec[0], batch)
		holder.add_child(batch.make_nodes(spec[1], spec[2]))
	add_child(holder)

func _add_transit() -> void:
	var transit: Node = Transit.new()
	transit.name = "sf_transit"
	add_child(transit)
	transit.load_rails(data_dir + "/rails.json")

# ------------------------------------------------------------------ streaming & worker
func _scan(x: float, z: float) -> void:
	super(x, z)
	for key: String in pack.index:
		if key[0] == "f" and key != "far" and not _live.has(key) and not _busy.has(key):
			_queue.append([300.0, key])
	for key: String in _live:
		if key[0] == "d" and _live[key].has_meta("car_bodies"):
			var c := key.substr(1).split(",")
			var layer := 1 if _rect_dist(x, z, int(c[0]), int(c[1]), 256.0) <= PARKED_SOLID_RADIUS else 0
			for b: StaticBody3D in _live[key].get_meta("car_bodies"):
				b.collision_layer = layer

## Worker thread: every baked surface by name, whatever the tile holds.
func _build(key: String) -> void:
	var out := {}
	if not _quitting:
		var data := pack.read(key)
		var names := []
		for n: String in data:
			if n.ends_with(".v") and kit.mats.has(n.trim_suffix(".v")):
				names.append(n.trim_suffix(".v"))
			elif n.begins_with("mm_"):
				out[n] = data[n].to_float32_array()
		if key[0] == "g" and out.has("mm_lamp"):
			out.mm_lamp = _filter_bridge_lamps(key, out.mm_lamp)
		out.meshes = [[Pack.mesh(data, names, kit.mats), key[0] in ["g", "l", "k"]]]
		if data.has("wire") and kit.mats.wire:
			out.meshes.append([_wires(data.wire.to_float32_array()), false])
		_plant_sf(out)
	_lock.lock()
	_done.append([key, out])
	_lock.unlock()

## Drop generic baked street lamps on the Golden Gate & Bay Bridge decks (the hand-made bridges carry their own).
static func _filter_bridge_lamps(key: String, buf: PackedFloat32Array) -> PackedFloat32Array:
	var c := key.substr(1).split(",")
	var ox := int(c[0]) * 256.0
	var oz := int(c[1]) * 256.0
	var near_gg := ox > -4400.0 and ox < -3300.0 and oz > -7100.0 and oz < -4000.0
	var near_bay := ox > 3500.0 and ox < 6700.0 and oz > -4600.0 and oz < -1400.0
	if not near_gg and not near_bay:
		return buf
	var keep := PackedFloat32Array()
	for i in range(0, buf.size(), 16):
		var wx := ox + buf[i + 3]
		var wy := buf[i + 7]
		var wz := oz + buf[i + 11]
		var on_gg := near_gg and wx > -4150.0 and wx < -3550.0 and wz > -6900.0 and wz < -4200.0 and wy > 38.0
		var on_bay := near_bay and wx > 3700.0 and wx < 6500.0 and wz > -4500.0 and wz < -1600.0 and wy > 22.0
		if not on_gg and not on_bay:
			keep.append_array(buf.slice(i, i + 16))
	return keep

## Worker thread: convert baked tree, pine/cypress, and palm buffers into painted Plants tiles.
func _plant_sf(out: Dictionary) -> void:
	var planted: Array[Node3D] = []
	for spec: Array in [
		["mm_tree", ["plane", "ficus", "live_oak"], 10.0, REACH.tree],
		["mm_pine", ["monterey_cypress", "eucalyptus", "white_pine"], 14.5, REACH.pine],
		["mm_palm", ["date_palm", "fan_palm"], 11.5, REACH.palm],
	]:
		if out.has(spec[0]):
			planted.append_array(Plants.place_mixed(spec[1], out[spec[0]], spec[2], {"view": spec[3]}))
			out.erase(spec[0])
	if not planted.is_empty():
		out.plants = planted

## Rows of a, b, sag: four straight pieces each. The shader keeps them a pixel wide.
func _wires(a: PackedFloat32Array) -> ArrayMesh:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var u := PackedVector2Array()
	var ix := PackedInt32Array()
	for k in range(0, a.size(), 7):
		var p := Vector3(a[k], a[k + 1], a[k + 2])
		var q := Vector3(a[k + 3], a[k + 4], a[k + 5])
		for s in 5:
			var t := s / 4.0
			var o := v.size()
			for e: float in [-1.0, 1.0]:
				v.append(p.lerp(q, t) - Vector3(0, a[k + 6] * 4.0 * t * (1.0 - t), 0))
				n.append((q - p).normalized())
				u.append(Vector2(e, t))
			if s < 4:
				ix.append_array([o, o + 1, o + 2, o + 1, o + 3, o + 2])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_TEX_UV] = u
	arr[Mesh.ARRAY_INDEX] = ix
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	m.surface_set_material(0, kit.mats.wire)
	return m

func _multi(node: Node3D, data: Dictionary) -> void:
	var car_bodies: Array[StaticBody3D] = []
	for n: String in data:
		if not n.begins_with("mm_"):
			continue
		var kind := n.trim_prefix("mm_")
		if not REACH.has(kind):
			continue
		if parts.has(kind):
			_instances(node, parts[kind], data[n], true, 0.0, REACH[kind])
			if kind in PARKED_CARS:
				var body := ParkedCars.add_colliders_from_buffer(node, data[n], kind)
				if body:
					body.collision_layer = 0
					car_bodies.append(body)
	if not car_bodies.is_empty():
		node.set_meta("car_bodies", car_bodies)

func _attach(key: String, data: Dictionary) -> void:
	if key[0] != "f" or key == "far":
		super(key, data)
		if key[0] == "d" and _live.has(key) and _live[key].has_meta("car_bodies"):
			var c := key.substr(1).split(",")
			var layer := 1 if _rect_dist(_scan_at.x, _scan_at.y, int(c[0]), int(c[1]), 256.0) <= PARKED_SOLID_RADIUS else 0
			for b: StaticBody3D in _live[key].get_meta("car_bodies"):
				b.collision_layer = layer
		return
	var node := _node(data)
	var c := key.substr(1).split(",")
	node.position = Vector3(int(c[0]) * FAR - Game.origin_x, 0, int(c[1]) * FAR - Game.origin_z)
	add_child(node)
	_live[key] = node

## House walls and skyline blocks take turns; d tiles only add to the walls and never hide them.
func _refresh_lods() -> void:
	for key: String in _live:
		if key[0] != "s":
			continue
		var c := key.substr(1).split(",")
		var full := true
		var tiles := []
		for i in 16:
			var t := "l%d,%d" % [int(c[0]) * 4 + i % 4, int(c[1]) * 4 + i / 4]
			if not pack.has(t):
				continue
			tiles.append(t)
			full = full and _live.has(t)
		full = full and not tiles.is_empty()
		_live[key].visible = not full
		for t: String in tiles:
			if _live.has(t):
				_live[t].visible = full
