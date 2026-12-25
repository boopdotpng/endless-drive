extends Node3D
## What moves and glows: metro trains, the Downtown fountain, yachts at their berths, aircraft beacons. Data: extras.json.
const DKit := preload("res://src/worlds/dubai/kit.gd")
const TRAINS := 5
const CARS := 5
const CAR_LENGTH := 17.4
const CRUISE := 23.0

var extras := {}
var _path := PackedVector3Array()          ## Map space, deck height.
var _at := PackedFloat32Array()            ## Distance along the path.
var _stops := PackedFloat32Array()
var _trains: Array = []                    ## {s, dir, mm: MultiMeshInstance3D, wait}
var _jets: MultiMeshInstance3D

func _ready() -> void:
	position = Vector3(-Game.origin_x, 0, -Game.origin_z)
	for p: Array in extras.metro:
		_path.append(Vector3(p[0], p[1], p[2]))
	var s := 0.0
	for i in _path.size():
		s += _path[i].distance_to(_path[maxi(i - 1, 0)])
		_at.append(s)
	for q: Array in extras.stations:
		var best := INF
		var where := 0.0
		for i in _path.size():
			var d := Vector2(_path[i].x - q[0], _path[i].z - q[2]).length()
			if d < best:
				best = d
				where = _at[i]
		_stops.append(where)
	var car := DKit.train_car()
	for i in TRAINS * 2:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = car
		mm.instance_count = CARS
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		add_child(mi)
		_trains.append({"s": _at[-1] * fposmod((i + 0.35) / TRAINS, 1.0), "dir": 1 if i < TRAINS else -1, "mm": mi, "wait": 0.0, "last": -1})
	_beacons()
	_yachts()
	_fountain()

func _process(dt: float) -> void:
	var cam := get_viewport().get_camera_3d()
	for t: Dictionary in _trains:
		_drive(t, dt, cam)

func _where(s: float) -> int:
	return clampi(_at.bsearch(s) - 1, 0, _path.size() - 2)

func _point(s: float) -> Vector3:
	var i := _where(s)
	return _path[i].lerp(_path[i + 1], clampf((s - _at[i]) / maxf(_at[i + 1] - _at[i], 0.01), 0.0, 1.0))

func _drive(t: Dictionary, dt: float, cam: Camera3D) -> void:
	if t.wait > 0.0:
		t.wait -= dt
		return
	var near := INF
	var stop := -1
	for i in _stops.size():
		var d := absf(_stops[i] - t.s)
		if d < near:
			near = d
			stop = i
	var ahead: bool = (_stops[stop] - t.s) * t.dir > 0.0 if stop >= 0 else false
	if ahead and near < 1.0 and t.last != stop:
		t.last = stop
		t.wait = 14.0
	t.s += t.dir * dt * clampf(sqrt(2.0 * 0.9 * near) + 0.8, 0.8, CRUISE)
	var half := CARS * CAR_LENGTH * 0.5
	if t.s > _at[-1] - half - 5.0 or t.s < half + 5.0:      # out of the city at one end, in again at the other
		t.s = half + 6.0 if t.dir > 0 else _at[-1] - half - 6.0
		t.last = -1
	var mi: MultiMeshInstance3D = t.mm
	if cam and _point(t.s).distance_to(cam.global_position - position) > 4500.0:
		mi.visible = false
		return
	mi.visible = true
	for c in CARS:
		var s: float = t.s + (c - (CARS - 1) * 0.5) * CAR_LENGTH
		var a := _point(s - 6.0)
		var b := _point(s + 6.0)
		var d := (b - a).normalized()
		var r := d.cross(Vector3.UP).normalized()
		mi.multimesh.set_instance_transform(c, Transform3D(Basis.looking_at(d, Vector3.UP), (a + b) * 0.5 + r * 2.0 * t.dir + Vector3.UP * 0.02))

func _beacons() -> void:
	var list: Array = extras.beacons
	var q := QuadMesh.new()
	q.size = Vector2(2, 2)
	q.material = DKit.shader("beacon")
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = q
	mm.instance_count = list.size()
	for i in list.size():
		mm.set_instance_transform(i, Transform3D(Basis(), Vector3(list[i][0], list[i][1], list[i][2])))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)

func _yachts() -> void:
	var tiles := {}
	for y: Array in extras.yachts:
		var k := Vector2i(floori(y[0] / 400.0), floori(y[1] / 400.0))
		if not tiles.has(k):
			tiles[k] = []
		tiles[k].append(y)
	var mesh := DKit.yacht()
	for k: Vector2i in tiles:
		var o := Vector3((k.x + 0.5) * 400.0, 0, (k.y + 0.5) * 400.0)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = tiles[k].size()
		for i in tiles[k].size():
			var y: Array = tiles[k][i]
			mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, -y[2]).scaled_local(Vector3.ONE * y[3]), Vector3(y[0], 0, y[1]) - o))
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.position = o
		mi.visibility_range_end = 1500.0
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)

func _fountain() -> void:
	var list: Array = extras.jets
	if list.is_empty():
		return
	var c := Vector3(list[0][0], 0, list[0][1])
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = DKit.jet()
	mm.instance_count = list.size()
	for i in list.size():
		mm.set_instance_transform(i, Transform3D(Basis(), Vector3(list[i][0], 0.05, list[i][1]) - c))
		mm.set_instance_custom_data(i, Color(float(i) / list.size(), list[i][2], fposmod(i * 0.618, 1.0), 0))
	_jets = MultiMeshInstance3D.new()
	_jets.multimesh = mm
	_jets.position = c
	_jets.custom_aabb = AABB(Vector3(-320, 0, -320), Vector3(640, 90, 640))
	_jets.visibility_range_end = 1900.0
	_jets.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_jets)
