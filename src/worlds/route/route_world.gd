class_name RouteWorld extends DriveWorld
## Streams a real road made by tools/mapdata/build_route.py. A mode is a subclass that sets "folder".
## CLI: --place=NAME (from the route file) or --place=KM, --cruise=KMH drives itself, --north faces back.

const MapStore := preload("res://src/core/map_store.gd")
const TILE_VIEW := 19000.0
const ROAD_NEAR := 900.0          ## Detailed road mesh inside this, light mesh beyond.
const ROAD_VIEW := 6800.0
const TREE_NEAR := 320.0
const TREE_VIEW := 2900.0
const SOLID := 52.0               ## Terrain collision radius around the car.
const GRASS := 70.0
const GRASS_COUNT := 1300         ## Clumps tried per 32 m piece.
const JOBS := 9
const BUDGET_US := 1300           ## Main-thread attach time per frame.

var folder := ""
var data := RouteData.new()
var mats := {}
var root := Node3D.new()          ## Everything streamed hangs here at whole-metre map positions.
var station := 0                  ## Nearest station to the car.
var stats := {}

var _tiles := {}                  ## key -> RouteTerrain.Tile
var _roots: Array[int] = []
var _shown := {}
var _chunks := {}                 ## id -> RouteRoad.Chunk, or null while loading
var _pieces := {}                 ## collision pieces: Vector4i -> StaticBody3D or null
var _grass := {}                  ## grass pieces: Vector3i -> MultiMeshInstance3D or null
var _plants := {}                 ## Vector2i(ix, iz) -> Node3D or null
var plant_species := {
	"conifer": "redwood", "cypress": "monterey_cypress", "broadleaf": "live_oak", "shrub": "scrub",
	"palm": "coconut", "pine": "aus_pine", "mangrove": "mangrove",
}
var _done: Array[Callable] = []
var _mutex := Mutex.new()
var _tasks := {}
var _busy := 0
var _tick := 0
var _ready_to_drive := false
var _lanes := {}
var _sea: MeshInstance3D
var _lights: Array[OmniLight3D] = []
var _spots: Array[SpotLight3D] = []
var _lamp_t := 0.0
var _spawn := Transform3D.IDENTITY
var _cruise := 0.0
var _old_far := 0.0
var _swim := 0.0
var _settled := false
var _terrain_ok := false
var _solid_ok := false
var _boot_at := Vector2.ZERO      ## Map position being loaded while the car waits.
var _held := false
var _walked := Vector2.INF

func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	folder = MapStore.resolve_dir(folder)
	if not data.open(folder):
		return
	mats = RouteMaterials.make(data.meta)
	RouteTerrain.prepare()
	Plants.prepare()
	RouteFlora.prepare(mats)
	for k: int in data.tiles:
		if k >> 40 == data.meta.quant.size() - 1 and data.tiles[k][1] > 0:
			_roots.append(k)
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	_cruise = float(args.get("cruise", "0")) / 3.6
	var place: String = args.get("place", data.meta.spawn)
	var at := 0
	if data.meta.places.has(place):
		at = int(data.meta.places[place])
	elif place.is_valid_float():
		at = int(float(place) * 1000.0 / data.step)
	else:
		at = int(data.meta.places[data.meta.spawn])
	station = clampi(at, 4, data.count - 5)
	# Start the map origin at the spawn, so the car begins near zero wherever that is.
	Game.origin_x = roundf(data.x(station))
	Game.origin_z = roundf(data.z(station))
	root.position = Vector3(-Game.origin_x, 0, -Game.origin_z)
	add_child(root)
	_spawn = pose(station, 1 if not args.has("north") else -1)
	_boot_at = Vector2(Game.origin_x, Game.origin_z)
	if data.meta.sea:
		_make_sea()
	for i in 8:
		var l := SpotLight3D.new()
		l.spot_range = 17.0
		l.spot_angle = 62.0
		l.spot_attenuation = 0.9
		l.shadow_enabled = false
		l.rotation.x = -PI / 2
		l.visible = false
		root.add_child(l)
		_spots.append(l)
	var cam := get_viewport().get_camera_3d()
	if cam:
		_old_far = cam.far
		cam.far = 32000.0
	_stream(true)

func _exit_tree() -> void:
	for id: int in _tasks:
		WorkerThreadPool.wait_for_task_completion(id)
	_tasks.clear()
	_done.clear()
	var cam := get_viewport().get_camera_3d()
	if cam and _old_far > 0.0:
		cam.far = _old_far

# ---------------------------------------------------------------- DriveWorld

func get_spawn() -> Transform3D:
	return _spawn

func is_ready_to_drive() -> bool:
	return _ready_to_drive

func is_scene_ready() -> bool:
	return _ready_to_drive and _settled

## True when nothing is left to load for where the car is.
func settled() -> bool:
	return _settled and _busy == 0

## Jump anywhere along the route. The car is held still until there is ground under it.
func teleport(i: int, dir := 1) -> void:
	station = clampi(i, 0, data.count - 1)
	_boot_at = Vector2(data.x(station), data.z(station))
	_ready_to_drive = false
	_held = true
	Game.car.freeze = true
	Game.car.place(pose(station, dir))

## Pose in the right-hand lane. dir 1 runs from the route's start to its end.
func pose(i: int, dir: int) -> Transform3D:
	i = clampi(i, 0, data.count - 1)
	var r := data.right(i)
	var t := data.tangent(i)
	var p := _scene(i) + r * data.lane_x * dir
	return Transform3D(Basis(r * dir, RouteRoad.up_of(t, r), -t * dir).orthonormalized(), p)

func get_reset(near: Vector3) -> Transform3D:
	var i := data.nearest(near.x + Game.origin_x, near.z + Game.origin_z)
	var dir := 1
	if Game.car:
		var f := -Game.car.global_basis.z
		var t := data.tangent(i)
		if f.y > -0.95 and f.dot(t) < 0.0:
			dir = -1
	return pose(clampi(i, 6, data.count - 7), dir)

## Two lanes per road chunk, plus one around each turning circle.
## Ids: chunk * 2 along the route, chunk * 2 + 1 against it, then two for the circles.
func get_lanes(near: Vector3, radius: float) -> Array[Lane]:
	var out: Array[Lane] = []
	var i := data.nearest(near.x + Game.origin_x, near.z + Game.origin_z, station)
	var span := int(radius / data.step) + 8
	var last := RouteRoad.chunk_count(data) - 1
	for c in range(maxi((i - span) / RouteRoad.LEN, 0), mini((i + span) / RouteRoad.LEN, last) + 1):
		for dir in 2:
			_try_lane(out, c * 2 + dir, near, radius)
		if c == 0:
			_try_lane(out, last * 2 + 2, near, radius)
		if c == last:
			_try_lane(out, last * 2 + 3, near, radius)
	return out

func _try_lane(out: Array[Lane], id: int, near: Vector3, radius: float) -> void:
	if not _lanes.has(id):
		_lanes[id] = _make_lane(id)
	var l: Lane = _lanes[id]
	for p in l.points:
		if p.distance_squared_to(near) < radius * radius:
			out.append(l)
			return

func _make_lane(id: int) -> Lane:
	var l := Lane.new()
	l.id = id
	l.width = data.meta.lane
	var last := RouteRoad.chunk_count(data) - 1
	if id > last * 2 + 1:
		# Counter-clockwise round the island at the start (0) or the end (1).
		var e := id - last * 2 - 2
		var pad: Dictionary = data.meta.pads[e]
		var c := Vector3(pad.x - Game.origin_x, pad.y, pad.z - Game.origin_z)
		var i := 0 if e == 0 else data.count - 1
		var f := data.tangent(i) * (-1.0 if e == 0 else 1.0)
		var r := f.cross(Vector3.UP).normalized()
		var p0 := _scene(i) + r * data.lane_x
		var p1 := _scene(i) - r * data.lane_x
		l.points.append(p0)
		for k in 17:
			var a := lerpf(0.5, TAU - 0.5, k / 16.0)
			l.points.append(c + (-f * cos(a) + r * sin(a)) * 15.0)
		l.points.append(p1)
		l.speed = 7.0
		l.next.append(0 if e == 0 else last * 2 + 1)
		return l
	var a := (id >> 1) * RouteRoad.LEN
	var b := mini(a + RouteRoad.LEN, data.count - 1)
	var back := id & 1 == 1
	var side := -1.0 if back else 1.0
	var bend := 0.0
	for i in range(a, b + 1, 2):
		l.points.append(_scene(i) + data.right(i) * data.lane_x * side)
		bend = maxf(bend, absf(data.curve[i]) * 1e-6)
	if (b - a) % 2 == 1:
		l.points.append(_scene(b) + data.right(b) * data.lane_x * side)
	if back:
		l.points.reverse()
	l.speed = clampf(sqrt(3.2 / maxf(bend, 0.0001)), 9.0, 25.0)
	var c := id >> 1
	if back:
		l.next.append((c - 1) * 2 + 1 if c > 0 else last * 2 + 2)
	else:
		l.next.append((c + 1) * 2 if c < last else last * 2 + 3)
	return l

func shift_origin(_offset: Vector3) -> void:
	_lanes.clear()                 # rebuilt in the new scene space on demand; ids stay the same

func _scene(i: int) -> Vector3:
	return Vector3(data.x(i) - Game.origin_x, data.y(i), data.z(i) - Game.origin_z)

# ---------------------------------------------------------------- streaming

func _process(dt: float) -> void:
	if data.count == 0 or Game.car == null:
		return
	var p := Game.car.global_position
	var mx := p.x + Game.origin_x
	var mz := p.z + Game.origin_z
	station = data.nearest(mx, mz, station)
	if absf(data.x(station) - mx) + absf(data.z(station) - mz) > 400.0:
		station = data.nearest(mx, mz)
	var focus := Vector2(p.x, p.z)
	mats.terrain.set_shader_parameter("focus", focus)
	mats.grass.set_shader_parameter("focus", focus)
	if _sea:
		_sea.position = Vector3(roundf(mx / 64.0) * 64.0, 0, roundf(mz / 64.0) * 64.0)
	_drain()
	_tick += 1
	if _tick % 2 == 0 or not _ready_to_drive:
		_stream(not _ready_to_drive)
	_lamp_t -= dt
	if _lamp_t < 0.0:
		_lamp_t = 0.25
		_update_lamps(mx, mz)
	if _ready_to_drive and _tick % 8 == 0:
		_catch(mx, mz)
	# Driving into the sea just puts you back on the road right at the waterline.
	_swim = _swim + minf(dt, 0.05) if data.meta.sea and p.y < -0.55 and _ready_to_drive else 0.0
	if _swim > 0.25:
		_swim = 0.0
		if get_parent().has_method("reset_car"):
			get_parent().reset_car()

## If the ground arrived late and the car sank through it, set it back on top.
func _catch(mx: float, mz: float) -> void:
	var t := _finest(mx, mz)
	if t == null or t.empty:
		return
	var i := clampi(int((mx - t.ix * t.size) / t.cell), 0, RouteTerrain.N - 1)
	var j := clampi(int((mz - t.iz * t.size) / t.cell), 0, RouteTerrain.N - 1)
	var k := (j + 1) * RouteTerrain.W + i + 1
	var low := minf(minf(t.h[k], t.h[k + 1]), minf(t.h[k + RouteTerrain.W], t.h[k + RouteTerrain.W + 1]))
	if Game.car.global_position.y < low - 2.0:
		var on_road := absf(data.x(station) - mx) + absf(data.z(station) - mz) < 9.0
		Game.car.global_position.y = (data.y(station) if on_road else maxf(maxf(t.h[k], t.h[k + 1]), maxf(t.h[k + RouteTerrain.W], t.h[k + RouteTerrain.W + 1]))) + 0.5
		Game.car.linear_velocity.y = 0.0
		Game.car.reset_physics_interpolation()

func _physics_process(_dt: float) -> void:
	if _cruise > 0.0 and _ready_to_drive and not Game.car.freeze:
		drive(Game.car, _cruise)

func _job(work: Callable, finish: Callable, urgent := false) -> void:
	_busy += 1
	var id := WorkerThreadPool.add_task(func() -> void:
		var r: Variant = work.call()
		_mutex.lock()
		_done.append(finish.bind(r))
		_mutex.unlock(), urgent, "route")
	_tasks[id] = true

func _drain() -> void:
	var t0 := Time.get_ticks_usec()
	for id: int in _tasks.keys():
		if WorkerThreadPool.is_task_completed(id):
			WorkerThreadPool.wait_for_task_completion(id)
			_tasks.erase(id)
	while true:
		_mutex.lock()
		var f: Variant = _done.pop_front() if not _done.is_empty() else null
		_mutex.unlock()
		if f == null:
			break
		_busy -= 1
		(f as Callable).call()
		if _ready_to_drive and Time.get_ticks_usec() - t0 > BUDGET_US:
			break
	_note("attach", t0)

## Worst and total main-thread time per part, in microseconds, for tests.
func _note(part: String, t0: int) -> int:
	var now := Time.get_ticks_usec()
	if _ready_to_drive:
		var e: Array = stats.get_or_add(part, [0, 0, 0])
		e[0] = maxi(e[0], now - t0)
		e[1] += now - t0
		e[2] += 1
	return now

func _stream(boot: bool) -> void:
	var mx: float = _boot_at.x
	var mz: float = _boot_at.y
	var v := Vector2.ZERO
	if not boot:
		mx = Game.origin_x + Game.car.global_position.x
		mz = Game.origin_z + Game.car.global_position.z
		v = Vector2(Game.car.linear_velocity.x, Game.car.linear_velocity.z)
	var cap := 28 if boot else JOBS
	# When driving, each pass does one part, so no frame pays for all of them.
	var part := -1 if boot else (_tick / 2) % 5
	var t := Time.get_ticks_usec()
	if part <= 0:
		_stream_road(mx, mz, cap)
		t = _note("road", t)
	if boot or part == 1 and (not _terrain_ok or absf(mx - _walked.x) + absf(mz - _walked.y) > 5.0):
		_walked = Vector2(mx, mz)
		_terrain_ok = _stream_terrain(mx, mz, cap)
		t = _note("terrain", t)
	if boot or part == 2:
		_solid_ok = _stream_solid(mx, mz, v)
		t = _note("solid", t)
	if boot or part == 3:
		_stream_plants(mx, mz, cap)
		t = _note("plants", t)
	if boot or part == 4:
		_stream_grass(mx + v.x * 0.5, mz + v.y * 0.5, cap)
		t = _note("grass", t)
	_settled = _terrain_ok and _solid_ok
	if boot and _settled and _chunks.get(station / RouteRoad.LEN) != null:
		_ready_to_drive = true
		if _held:
			_held = false
			Game.car.freeze = false

# ---- terrain quadtree

func _get_tile(k: int) -> RouteTerrain.Tile:
	var t: RouteTerrain.Tile = _tiles.get(k)
	if t == null:
		t = RouteTerrain.Tile.new()
		t.key = k
		t.level = k >> 40
		t.ix = ((k >> 20) & 0xfffff) - RouteData.TILE_BIAS
		t.iz = (k & 0xfffff) - RouteData.TILE_BIAS
		t.cell = float(data.meta.cell) * (1 << t.level)
		t.size = t.cell * RouteTerrain.N
		var e: Array = data.tiles[k]
		t.empty = e[1] == 0
		t.ready = t.empty
		t.lo = e[3]
		t.hi = e[4]
		_tiles[k] = t
	return t

static func _gap(t: RouteTerrain.Tile, mx: float, mz: float) -> float:
	var x0 := t.ix * t.size
	var z0 := t.iz * t.size
	var dx := maxf(maxf(x0 - mx, mx - x0 - t.size), 0.0)
	var dz := maxf(maxf(z0 - mz, mz - z0 - t.size), 0.0)
	return sqrt(dx * dx + dz * dz)

func _stream_terrain(mx: float, mz: float, cap: int) -> bool:
	var show := {}
	var want: Array = []
	for k in _roots:
		var t := _get_tile(k)
		if _gap(t, mx, mz) > TILE_VIEW:
			continue
		if not t.ready:
			want.append([0.0, t, null])
			continue
		_visit(t, mx, mz, show, want)
	want.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for w: Array in want:
		if _busy >= cap:
			break
		var t: RouteTerrain.Tile = w[1]
		if t.loading:
			continue
		t.loading = true
		var parent: RouteTerrain.Tile = w[2]
		_job(func() -> int: RouteTerrain.build(data, t, parent, mats); return 0, _tile_done.bind(t).unbind(1), true)
	for k: int in _shown:
		if not show.has(k):
			_shown[k].node.visible = false
	for k: int in show:
		var t: RouteTerrain.Tile = show[k]
		if not _shown.has(k) and t.node:
			t.node.visible = true
	_shown = show
	if _tick % 200 < 4 and _tiles.size() > 420:
		for k: int in _tiles.keys():
			var t: RouteTerrain.Tile = _tiles[k]
			if t.used < _tick - 600 and not t.loading:
				if t.node:
					t.node.queue_free()
				_tiles.erase(k)
				var up: RouteTerrain.Tile = _tiles.get(RouteData.key(t.level + 1, t.ix >> 1, t.iz >> 1))
				if up:
					up.kids = []
	return want.is_empty()

func _visit(t: RouteTerrain.Tile, mx: float, mz: float, show: Dictionary, want: Array) -> void:
	t.used = _tick
	if t.empty:
		return
	# Split a little early: until the morph range the children look exactly like the parent.
	if t.level > 0 and not t.leaf and _gap(t, mx, mz) < t.size * RouteTerrain.REACH * 1.12:
		if t.kids.is_empty():
			if not data.tiles.has(RouteData.key(t.level - 1, t.ix * 2, t.iz * 2)):
				t.leaf = true
			else:
				for q in 4:
					t.kids.append(_get_tile(RouteData.key(t.level - 1, t.ix * 2 + (q & 1), t.iz * 2 + (q >> 1))))
		if not t.leaf:
			var all := true
			for c: RouteTerrain.Tile in t.kids:
				c.used = _tick
				if not c.ready:
					all = false
					want.append([_gap(c, mx, mz) / c.size, c, t])
			if all:
				for c: RouteTerrain.Tile in t.kids:
					_visit(c, mx, mz, show, want)
				return
	show[t.key] = t

func _tile_done(t: RouteTerrain.Tile) -> void:
	t.loading = false
	t.ready = true
	var mi := MeshInstance3D.new()
	mi.mesh = t.mesh
	mi.position = Vector3(t.ix * t.size, 0, t.iz * t.size)
	mi.visible = false
	mi.extra_cull_margin = t.cell * 2.0
	if t.level > 1:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	t.node = mi
	root.add_child(mi)

## Finest loaded tile that has data here, or null if a finer one is still on its way.
func _finest(mx: float, mz: float) -> RouteTerrain.Tile:
	for l: int in data.meta.quant.size():
		var size: float = float(data.meta.cell) * (1 << l) * RouteTerrain.N
		var k := RouteData.key(l, floori(mx / size), floori(mz / size))
		if data.tiles.has(k):
			var t: RouteTerrain.Tile = _tiles.get(k)
			return t if t and t.ready else null
	return null

func _stream_solid(mx: float, mz: float, v: Vector2) -> bool:
	var ok := true
	var keep := {}
	var made := 0
	for lead: float in [0.0, 0.5, 1.0]:
		var cx := mx + v.x * lead
		var cz := mz + v.y * lead
		for j in range(-2, 3):
			for i in range(-2, 3):
				if i * i + j * j > 6:
					continue
				var x := cx + i * 28.0
				var z := cz + j * 28.0
				var t := _finest(x, z)
				if t == null:
					ok = false
					continue
				if t.empty:
					continue
				var span := t.cell * RouteTerrain.PIECE
				var px := floori(x / span)
				var pz := floori(z / span)
				var id := Vector3i(px, pz, t.level)
				if keep.has(id):
					continue
				keep[id] = true
				if _pieces.has(id):
					ok = ok and _pieces[id] != null
					continue
				if made > 3 and _ready_to_drive:
					continue
				made += 1
				_pieces[id] = null
				ok = false
				var per := RouteTerrain.N / RouteTerrain.PIECE
				_job(RouteTerrain.faces.bind(t, posmod(px, per), posmod(pz, per)), _solid_done.bind(id, Vector3(t.ix * t.size, 0, t.iz * t.size)), true)
	for id: Vector3i in _pieces.keys():
		if not keep.has(id) and _pieces[id] != null:
			var span := float(data.meta.cell) * (1 << id.z) * RouteTerrain.PIECE
			if absf((id.x + 0.5) * span - mx) + absf((id.y + 0.5) * span - mz) > 170.0 + span:
				_pieces[id].queue_free()
				_pieces.erase(id)
	return ok

func _solid_done(faces: PackedVector3Array, id: Vector3i, at: Vector3) -> void:
	_pieces[id] = make_body(faces, at)

func make_body(faces: PackedVector3Array, at: Vector3) -> StaticBody3D:
	var s := ConcavePolygonShape3D.new()
	s.backface_collision = true
	s.set_faces(faces)
	var cs := CollisionShape3D.new()
	cs.shape = s
	var b := StaticBody3D.new()
	b.collision_mask = 0
	b.add_child(cs)
	b.position = at
	root.add_child(b)
	return b

# ---- road

func _stream_road(mx: float, mz: float, cap: int) -> void:
	var here := station / RouteRoad.LEN
	var total := RouteRoad.chunk_count(data)
	var reach := int(ROAD_VIEW * 1.6 / (RouteRoad.LEN * data.step))
	for q in reach * 2 + 1:
		var c := here + ((q + 1) / 2) * (1 if q % 2 == 1 else -1)
		if c < 0 or c >= total or _chunks.has(c):
			continue
		if _busy >= cap:
			break
		var m := mini(c * RouteRoad.LEN + RouteRoad.LEN / 2, data.count - 1)
		if absf(data.x(m) - mx) > ROAD_VIEW or absf(data.z(m) - mz) > ROAD_VIEW:
			continue
		_chunks[c] = null
		_job(RouteRoad.build.bind(data, c, mats), _road_done, absi(c - here) < 3)
	for c: int in _chunks.keys():
		var k: RouteRoad.Chunk = _chunks[c]
		if k == null:
			continue
		var gap := absi(c - here)
		if gap > reach + 2:
			k.node.queue_free()
			if k.body:
				k.body.queue_free()
			_chunks.erase(c)
		elif gap <= 1 and k.body == null:
			k.body = make_body(k.faces, Vector3(k.ox, 0, k.oz))
			return                     # one per pass keeps the cost out of a single frame
		elif gap > 2 and k.body:
			k.body.queue_free()
			k.body = null

func _road_done(k: RouteRoad.Chunk) -> void:
	k.node = Node3D.new()
	k.node.position = Vector3(k.ox, 0, k.oz)
	for q in 2:
		var mi := MeshInstance3D.new()
		mi.mesh = k.near if q == 0 else k.far
		if q == 0:
			mi.visibility_range_end = ROAD_NEAR
		else:
			mi.visibility_range_begin = ROAD_NEAR
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		k.node.add_child(mi)
	for s: Array in k.signs:
		k.node.add_child(_sign(s[0], s[1]))
	root.add_child(k.node)
	_chunks[k.id] = k
	if not _ready_to_drive and absi(k.id - station / RouteRoad.LEN) <= 1:
		k.body = make_body(k.faces, Vector3(k.ox, 0, k.oz))

## A lit board on two legs, readable from both directions.
func _sign(at: Transform3D, s: Dictionary) -> Node3D:
	var n := Node3D.new()
	# at: x points to the road, z along it. Turn the board to face oncoming drivers a little.
	n.transform = at
	var col := Color(s.color)
	var text: String = s.text
	var sub: String = s.get("sub", "")
	var w := maxf(maxf(text.length() * 0.62, sub.length() * 0.31), 3.2) + 0.9
	var body := RouteMesh.new()
	var m := ArrayMesh.new()
	var tubes := ArrayMesh.new()
	var x0 := -w - 0.6
	var dark := Color(0.035, 0.035, 0.05, 0.5)
	for x: float in [x0 + 0.5, -1.1]:
		body.post(Vector3(x, -1.5, 0), 5.2, Vector3(0.09, 0, 0), Vector3(0, 0, -0.09), dark)
	body.post(Vector3(x0 + w * 0.5, 2.6, 0), 2.5, Vector3(w * 0.5, 0, 0), Vector3(0, 0, -0.14), dark)
	body.add_to(m, mats.concrete)
	var tube := RouteMesh.new()
	for z: float in [-0.19, 0.19]:
		var c := [Vector3(x0 + 0.12, 2.72, z), Vector3(x0 + w - 0.12, 2.72, z), Vector3(x0 + w - 0.12, 4.98, z), Vector3(x0 + 0.12, 4.98, z)]
		for i in 4:
			var p: Vector3 = c[i]
			var q: Vector3 = c[(i + 1) % 4]
			var side := Vector3(0, 0.035, 0) if i % 2 == 0 else Vector3(0.035, 0, 0)
			tube.beam(p, q, Vector3(0, 0, 0.035), side, Color.WHITE)
	tube.add_to(tubes, CityMaterials.neon(col, 3.0))
	for mesh: ArrayMesh in [m, tubes]:
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.visibility_range_end = 900.0
		n.add_child(mi)
	for face in 2:
		for line in 2:
			var l := Label3D.new()
			l.text = text if line == 0 else sub
			l.font_size = 160 if line == 0 else 80
			l.pixel_size = 0.0062
			l.outline_size = 0
			l.modulate = Color(col.r * 3.0, col.g * 3.0, col.b * 3.0) if line == 0 else Color(2.2, 2.1, 1.9)
			l.position = Vector3(x0 + w * 0.5, 4.2 if line == 0 else 3.2, 0.16 if face == 0 else -0.16)
			l.rotation.y = 0.0 if face == 0 else PI
			l.double_sided = false
			l.visibility_range_end = 700.0
			n.add_child(l)
	return n

func _update_lamps(mx: float, mz: float) -> void:
	var night := Game.night_amount()
	var found: Array = []
	if night > 0.02:
		var here := station / RouteRoad.LEN
		for c in range(here - 1, here + 2):
			var k: RouteRoad.Chunk = _chunks.get(c)
			if k:
				for i in k.lamps.size():
					var p := k.lamps[i].origin + Vector3(k.ox, 0, k.oz)
					found.append([Vector2(p.x - mx, p.z - mz).length(), p, k.lamp_colors[i]])
		found.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for i in _spots.size():
		var l := _spots[i]
		l.visible = i < found.size() and found[i][0] < 230.0
		if l.visible:
			l.position = found[i][1]
			l.light_color = found[i][2]
			l.light_energy = 9.0 * night * smoothstep(230.0, 170.0, found[i][0])

# ---- plants

func _stream_plants(mx: float, mz: float, cap: int) -> void:
	var size: float = data.meta.tree_tile
	var reach := TREE_VIEW
	var n := int(reach / size) + 1
	var cx := floori(mx / size)
	var cz := floori(mz / size)
	for ring in range(0, n + 1):
		for j in range(-ring, ring + 1):
			for i in range(-ring, ring + 1):
				if maxi(absi(i), absi(j)) != ring:
					continue
				var id := Vector2i(cx + i, cz + j)
				if _plants.has(id) or not data.trees.has(id):
					continue
				if Vector2((id.x + 0.5) * size - mx, (id.y + 0.5) * size - mz).length() > reach + size * 0.71:
					continue
				if _busy >= cap:
					return
				_plants[id] = null
				_job(_plant_work.bind(id), _plants_done.bind(id))
	for id: Vector2i in _plants.keys():
		if _plants[id] != null and Vector2((id.x + 0.5) * size - mx, (id.y + 0.5) * size - mz).length() > reach + size * 1.4:
			_plants[id].queue_free()
			_plants.erase(id)

func _plant_work(id: Vector2i) -> Node3D:
	var e: Array = data.trees[id]
	var raw := data.read("trees.bin", e[0], e[1] * 10)
	var size: float = data.meta.tree_tile
	var names: Array = data.meta.species
	var bufs: Array[PackedFloat32Array] = []
	for n in names:
		bufs.append(PackedFloat32Array())
	var u := size / 65535.0
	for q in e[1]:
		var o: int = q * 10
		var k := raw[o + 6]
		var name: String = names[k]
		var s := raw[o + 7] / 255.0
		var a := raw[o + 8] / 255.0 * TAU
		var g := 0.45 + 0.75 * s
		var up := 1.0
		match name:
			"conifer": g = 0.4 + 0.85 * s * s + 0.2 * s; up = 0.9 + 0.25 * raw[o + 9] / 255.0
			"shrub": g = 0.55 + 1.3 * s * s
			"rock": g = 0.35 + 2.4 * s * s * s; up = 0.7 + 0.6 * s
		var c := cos(a) * g
		var n := sin(a) * g
		bufs[k].append_array([c, 0.0, n, raw.decode_u16(o) * u, 0.0, g * up, 0.0, raw.decode_u16(o + 4) * 0.05 - 20.0, -n, 0.0, c, raw.decode_u16(o + 2) * u,
			fposmod(s * 7.3, 1.0), fposmod(a * 3.1, 1.0), 0.0, 0.0])
	var tile := Node3D.new()
	tile.position = Vector3(id.x * size, 0, id.y * size)
	for k in names.size():
		if bufs[k].is_empty():
			continue
		var name: String = names[k]
		if name == "rock":
			for lod in 2:
				var mi := MultiMeshInstance3D.new()
				mi.multimesh = _multimesh(bufs[k], RouteFlora.near.rock if lod == 0 else RouteFlora.far.rock)
				if lod == 0:
					mi.visibility_range_end = TREE_NEAR
					mi.visibility_range_end_margin = 30.0
				else:
					mi.visibility_range_begin = TREE_NEAR
					mi.visibility_range_begin_margin = 30.0
					mi.visibility_range_end = 900.0
					mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
				tile.add_child(mi)
		else:
			var sp: String = plant_species.get(name, name)
			var view := 750.0 if name == "shrub" else TREE_VIEW
			tile.add_child(Plants.place(sp, bufs[k], {"view": view}))
	return tile

static func _multimesh(buf: PackedFloat32Array, mesh: Mesh) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = buf.size() / 16
	mm.buffer = buf
	return mm

func _plants_done(n: Node3D, id: Vector2i) -> void:
	if not _plants.has(id):
		n.free()
		return
	root.add_child(n)
	_plants[id] = n

func _stream_grass(mx: float, mz: float, cap: int) -> void:
	var span := float(data.meta.cell) * RouteTerrain.PIECE
	var per := RouteTerrain.N / RouteTerrain.PIECE
	var n := int(GRASS / span) + 1
	var cx := floori(mx / span)
	var cz := floori(mz / span)
	for j in range(-n, n + 1):
		for i in range(-n, n + 1):
			var id := Vector3i(cx + i, cz + j, 0)
			if _grass.has(id) or _busy >= cap or Vector2((id.x + 0.5) * span - mx, (id.y + 0.5) * span - mz).length() > GRASS + 22.0:
				continue
			var k := RouteData.key(0, floori(id.x / float(per)), floori(id.y / float(per)))
			var t: RouteTerrain.Tile = _tiles.get(k)
			if t == null or not t.ready or t.empty:
				continue
			_grass[id] = null
			var tile := t
			var px := posmod(id.x, per)
			var pz := posmod(id.y, per)
			_job(func() -> MultiMesh:
				var b := RouteTerrain.grass(tile, px, pz, GRASS_COUNT, data.meta.sea)
				return _multimesh(b, RouteFlora.grass) if not b.is_empty() else null, _grass_done.bind(id, Vector3(t.ix * t.size, 0, t.iz * t.size)))
	for id: Vector3i in _grass.keys():
		if _grass[id] != null and Vector2((id.x + 0.5) * span - mx, (id.y + 0.5) * span - mz).length() > GRASS + 60.0:
			_grass[id].queue_free()
			_grass.erase(id)

func _grass_done(mm: MultiMesh, id: Vector3i, at: Vector3) -> void:
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mats.grass
	mi.position = at
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	_grass[id] = mi

# ---- sea

## Flat rings that get coarser outwards, following the car.
func _make_sea() -> void:
	var m := RouteMesh.new()
	var r := 256.0
	m.quad(Vector3(-r, 0, -r), Vector3(r, 0, -r), Vector3(r, 0, r), Vector3(-r, 0, r), Color.WHITE)
	while r < 32000.0:
		var q := r * 2.0
		for i in 4:
			var a := [Vector3(-1, 0, -1), Vector3(1, 0, -1), Vector3(1, 0, 1), Vector3(-1, 0, 1)]
			var c0: Vector3 = a[i]
			var c1: Vector3 = a[(i + 1) % 4]
			m.quad(c0 * q, c1 * q, c1 * r, c0 * r, Color.WHITE)
		r = q
	var mesh := ArrayMesh.new()
	m.add_to(mesh, mats.water)
	_sea = MeshInstance3D.new()
	_sea.mesh = mesh
	_sea.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(_sea)

# ---------------------------------------------------------------- self-driving, for tests and benchmarks

## Steer a car along the right-hand lane at up to v m/s. Turns round at either end.
func drive(car: Car, v: float) -> void:
	var p := car.global_position
	var i := data.nearest(p.x + Game.origin_x, p.z + Game.origin_z, station)
	var f := -car.global_basis.z
	var dir := 1 if f.dot(data.tangent(i)) >= 0.0 else -1
	var ahead := 7.0 + maxf(car.speed, 0.0) * 0.55
	var j := clampi(i + dir * int(ahead / data.step), 0, data.count - 1)
	var goal := pose(j, dir).origin
	var limit := v
	for q in range(0, 40, 2):
		var c := clampi(i + dir * q, 0, data.count - 1)
		var bend := absf(data.curve[c]) * 1e-6
		var safe := sqrt(5.0 / maxf(bend, 1e-5))
		limit = minf(limit, sqrt(safe * safe + 2.0 * 4.0 * q * data.step))
		if c == 0 or c == data.count - 1:
			limit = minf(limit, sqrt(49.0 + 8.0 * q * data.step))
	var pad: Dictionary = data.meta.pads[0 if i < data.count / 2 else 1]
	var c := Vector3(pad.x - Game.origin_x, p.y, pad.z - Game.origin_z)
	if p.distance_to(c) < pad.r + 2.0:
		var a := p - c
		goal = c + a.normalized().rotated(Vector3.UP, 0.6) * 15.0
		var out := pose(6, 1).origin if i < data.count / 2 else pose(data.count - 7, -1).origin
		if (out - p).normalized().dot(f) > 0.8 and (out - c).normalized().dot(a.normalized()) > 0.3:
			goal = out
		limit = 7.0
	var to := car.global_basis.inverse() * (goal - p)
	car.control_enabled = false
	car.steer = clampf(atan2(to.x, -to.z) * 2.2, -1.0, 1.0)
	var err := limit - car.speed
	car.throttle = clampf(err * 0.35, 0.0, 1.0)
	car.brake = clampf(-err * 0.18 - 0.05, 0.0, 1.0)
	car.handbrake = 0.0
