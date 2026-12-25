class_name SfTransit
extends Node
## Animated San Francisco Cable Cars (maroon/cream Powell-Hyde & California lines) and historic F-Market/Embarcadero
## streetcars running smoothly along baked rail tracks from data/sf/rails.json.
## Origin-shift safe: extends Node (not shifted by main.gd), stores true map coordinates and subtracts Game.origin_x / Game.origin_z.
const M := preload("res://src/landmarks/sf/sf_mesh.gd")
const CABLE_SPEED := 4.2        ## ~15 km/h (true SF cable speed is 9.5 mph = 4.25 m/s!)
const TRAM_SPEED := 7.2         ## ~26 km/h along Embarcadero & Market

var _tracks: Array[Dictionary] = []
var _cars: Array[Dictionary] = []
var _cable_mesh: ArrayMesh
var _tram_meshes: Array[ArrayMesh] = []

func _ready() -> void:
	_cable_mesh = _build_cable_car()
	for scheme: Array in [
		[Color(0.84, 0.42, 0.18), Color(0.95, 0.92, 0.84)],  # Classic Muni orange & cream
		[Color(0.22, 0.46, 0.34), Color(0.94, 0.91, 0.82)],  # Historic green & cream
		[Color(0.76, 0.22, 0.20), Color(0.92, 0.86, 0.68)],  # Vintage red & buttercream
		[Color(0.26, 0.42, 0.62), Color(0.95, 0.94, 0.90)],  # Blue & cream PCC
	]:
		_tram_meshes.append(_build_streetcar(scheme[0], scheme[1]))

func load_rails(path: String) -> void:
	if not FileAccess.file_exists(path):
		return
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (raw is Array):
		return
	for item: Dictionary in raw:
		var pts_raw: Array = item.get("pts", [])
		if pts_raw.size() < 4:
			continue
		var pts := PackedVector3Array()
		var dist := PackedFloat32Array()
		var total := 0.0
		for i in pts_raw.size():
			var p := Vector3(float(pts_raw[i][0]), float(pts_raw[i][1]), float(pts_raw[i][2]))
			if i > 0:
				total += pts[i - 1].distance_to(p)
			pts.append(p)
			dist.append(total)
		if total < 120.0:
			continue
		var idx := _tracks.size()
		var is_cable: bool = bool(item.get("cable", false))
		_tracks.append({"cable": is_cable, "pts": pts, "dist": dist, "length": total})
		var count := clampi(int(total / (380.0 if is_cable else 650.0)), 1, 5 if is_cable else 3)
		for k in count:
			var mi := MeshInstance3D.new()
			mi.mesh = _cable_mesh if is_cable else _tram_meshes[(idx + k) % _tram_meshes.size()]
			mi.visibility_range_end = 900.0
			add_child(mi)
			_cars.append({
				"node": mi,
				"track": idx,
				"s": total * (float(k) + 0.35) / count,
				"dir": 1.0 if (k % 2 == 0) else -1.0,
				"speed": CABLE_SPEED if is_cable else TRAM_SPEED,
				"pause": 0.0,
			})

func _process(dt: float) -> void:
	if _cars.is_empty():
		return
	var ox := Game.origin_x
	var oz := Game.origin_z
	for c: Dictionary in _cars:
		var tr: Dictionary = _tracks[c.track]
		var L: float = tr.length
		if c.pause > 0.0:
			c.pause -= dt
		else:
			c.s += c.dir * c.speed * dt
			if c.s >= L - 6.0:
				c.s = L - 6.0
				c.dir = -1.0
				c.pause = 2.0
			elif c.s <= 6.0:
				c.s = 6.0
				c.dir = 1.0
				c.pause = 2.0
		var a := _sample(tr, clampf(c.s - 2.2 * c.dir, 0.0, L))
		var b := _sample(tr, clampf(c.s + 2.2 * c.dir, 0.0, L))
		var p := (a + b) * 0.5
		var fwd := (b - a).normalized()
		if fwd.length_squared() < 1e-4:
			continue
		var right := fwd.cross(Vector3.UP).normalized()
		if right.length_squared() < 1e-4:
			right = Vector3.RIGHT
		var up := right.cross(fwd).normalized()
		var node: MeshInstance3D = c.node
		node.position = Vector3(p.x - ox, p.y + 0.04, p.z - oz)
		node.basis = Basis(right, up, -fwd)

static func _sample(tr: Dictionary, s: float) -> Vector3:
	var dist: PackedFloat32Array = tr.dist
	var pts: PackedVector3Array = tr.pts
	var lo := 0
	var hi := dist.size() - 1
	while hi - lo > 1:
		var mid := (lo + hi) >> 1
		if dist[mid] <= s:
			lo = mid
		else:
			hi = mid
	var span := maxf(dist[hi] - dist[lo], 1e-4)
	return pts[lo].lerp(pts[hi], clampf((s - dist[lo]) / span, 0.0, 1.0))

## Classic San Francisco Cable Car (8.6 m long, 2.45 m wide, 3.1 m tall): maroon & cream timber body, open front/rear decks,
## brass handrails, clerestory roof, glowing warm interior windows & headlamp. Front is -Z.
static func _build_cable_car() -> ArrayMesh:
	var m := M.new()
	m.lod = 0
	m.seed = 0.31
	var maroon := Color(0.46, 0.11, 0.11)
	var cream := Color(0.93, 0.89, 0.78)
	var dark := Color(0.14, 0.13, 0.13)
	var roof_c := Color(0.30, 0.28, 0.25)
	var brass := Color(0.88, 0.72, 0.30)
	var warm := Color(1.0, 0.78, 0.42)
	# Underframe & wheel trucks.
	m.tint = dark
	m.box(Vector3(0, 0.42, 0), Vector3(2.15, 0.32, 8.2), "metal", true)
	for sz: float in [-2.3, 2.3]:
		for sx: float in [-0.62, 0.62]:
			m.box(Vector3(sx, 0.26, sz), Vector3(0.18, 0.52, 0.95), "metal")
	# Running boards along both sides.
	m.tint = Color(0.42, 0.30, 0.20)
	for sx: float in [-1.0, 1.0]:
		m.box(Vector3(sx * 1.18, 0.36, 0), Vector3(0.24, 0.08, 7.6), "boards")
	# Lower maroon dash & waist panels (open end decks + enclosed center cabin).
	m.tint = maroon
	m.flood = Vector2(0.4, 0.3)
	m.box(Vector3(0, 0.92, 0), Vector3(2.26, 0.74, 4.4), "paint")
	for sz: float in [-1.0, 1.0]:
		m.box(Vector3(0, 0.92, sz * 4.08), Vector3(2.16, 0.74, 0.18), "paint")
		# Open side benches facing out on the front/rear grip decks.
		m.tint = Color(0.55, 0.36, 0.20)
		m.box(Vector3(0, 0.88, sz * 3.1), Vector3(1.55, 0.44, 1.65), "boards")
		m.tint = maroon
	# Cream window belt on the enclosed center saloon + warm lit interior windows!
	m.tint = cream
	m.flood = Vector2(0.5, 0.4)
	m.box(Vector3(0, 1.88, 0), Vector3(2.22, 1.16, 4.25), "paint")
	for sx: float in [-1.0, 1.0]:
		m.gq(Vector3(sx * 1.13, 1.38, -1.9), Vector3(sx * 1.13, 1.38, 1.9), Vector3(sx * 1.13, 2.32, 1.9), Vector3(sx * 1.13, 2.32, -1.9), Vector3(sx, 0, 0), warm, 1.2)
		for sz: float in [-3.9, -2.2, 2.2, 3.9]:
			m.tint = brass
			m.bar(Vector3(sx * 1.04, 1.25, sz), Vector3(sx * 1.04, 2.52, sz), 0.07, "gold")
	# Cream letterboard & arched clerestory roof.
	m.tint = cream
	m.box(Vector3(0, 2.58, 0), Vector3(2.40, 0.24, 8.5), "paint")
	m.tint = roof_c
	m.box(Vector3(0, 2.78, 0), Vector3(2.46, 0.18, 8.6), "roof")
	m.tint = maroon
	m.box(Vector3(0, 2.98, 0), Vector3(1.42, 0.24, 6.2), "paint")
	m.tint = roof_c
	m.box(Vector3(0, 3.14, 0), Vector3(1.52, 0.12, 6.4), "roof")
	# Warm glowing round headlamps & roof marker lights at both ends.
	for sz: float in [-1.0, 1.0]:
		m.pt(Vector3(0, 1.08, sz * 4.22), 0.34, Color(1.0, 0.90, 0.65), 14.0)
		m.pt(Vector3(0, 2.84, sz * 4.30), 0.22, Color(1.0, 0.68, 0.28), 8.0)
	return _to_mesh(m)

## Historic streamlined 1950s PCC Streetcar (14.2 m long, 2.6 m wide, 3.2 m tall) with trolley pole up to the overhead wire.
static func _build_streetcar(body_c: Color, stripe_c: Color) -> ArrayMesh:
	var m := M.new()
	m.lod = 0
	m.seed = 0.57
	var dark := Color(0.14, 0.15, 0.16)
	var warm := Color(1.0, 0.84, 0.56)
	m.tint = dark
	m.box(Vector3(0, 0.44, 0), Vector3(2.35, 0.44, 13.4), "metal", true)
	# Lower painted hull.
	m.tint = body_c
	m.flood = Vector2(0.35, 0.25)
	m.box(Vector3(0, 1.06, 0), Vector3(2.58, 0.92, 13.8), "paint")
	# Cream window band + warm glowing passenger windows along both flanks.
	m.tint = stripe_c
	m.box(Vector3(0, 2.02, 0), Vector3(2.54, 1.02, 13.6), "paint")
	for sx: float in [-1.0, 1.0]:
		m.gq(Vector3(sx * 1.29, 1.58, -5.8), Vector3(sx * 1.29, 1.58, 5.8), Vector3(sx * 1.29, 2.42, 5.8), Vector3(sx * 1.29, 2.42, -5.8), Vector3(sx, 0, 0), warm, 1.1)
	# Front & rear windshields + rounded streamlined roof.
	for sz: float in [-1.0, 1.0]:
		m.gq(Vector3(-1.05, 1.58, sz * 6.84), Vector3(1.05, 1.58, sz * 6.84), Vector3(1.05, 2.40, sz * 6.84), Vector3(-1.05, 2.40, sz * 6.84), Vector3(0, 0, sz), warm, 0.9)
		m.pt(Vector3(0, 1.02, sz * 6.96), 0.36, Color(1.0, 0.92, 0.72), 14.0)
	m.tint = body_c
	m.box(Vector3(0, 2.66, 0), Vector3(2.44, 0.30, 13.2), "paint")
	m.tint = stripe_c
	m.box(Vector3(0, 2.94, 0), Vector3(2.00, 0.26, 12.0), "roof")
	# Trolley pole reaching up to the 5.9 m overhead contact wire!
	m.tint = dark
	m.bar(Vector3(0, 3.06, 1.6), Vector3(0, 5.86, 4.8), 0.08, "metal")
	return _to_mesh(m)

static func _to_mesh(m: M) -> ArrayMesh:
	var a := m.arrays()
	var mats := SfLandmarks.materials()
	var am := ArrayMesh.new()
	for k: String in a:
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a[k])
		am.surface_set_material(am.get_surface_count() - 1, mats[k])
	return am
