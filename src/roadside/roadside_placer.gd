class_name RoadsidePlacer extends Node3D
## Scatters rare stops (RoadsideKit) along a world's lanes: a find every few kilometres, never a strip.
##
## For world authors:
##
##   var stops := RoadsidePlacer.new()
##   stops.region = "keys"                       # see RoadsideKit.REGIONS
##   stops.ground = func(x, z): return my_height # scene space, metres; may return NAN where nothing is loaded
##   add_child(stops)                            # a direct child of the world, so main.gd shifts it with the rest
##
## Optional: region_at(p: Vector3) -> String for worlds that change along the way; clear(rect: Transform3D, size:
## Vector2) -> bool to refuse a site (houses, water, your own set pieces); kinds to narrow the mix; every_km;
## connect "claimed" to clear trees from the lot (origin on the road edge, +Z towards the road, lot behind it).
##
## Where: the map is cut into 48 m cells. A hash of the cell alone decides whether a road crossing it may have a stop,
## on which side, which kind and which building, so the same bend always has the same motel, whichever way you come
## and whatever is loaded. A candidate must then be on a calm, fairly straight, flat bit of road, clear of every other
## lane, and MIN_GAP from any other stop. When two candidates are too close the lower hash wins; in the rare case that
## the loser is already standing, it stays for that visit.
##
## Cost: a rolling lane scan of BUDGET_US a frame; meshes are built on workers and attached one a frame.

signal claimed(at: Transform3D, size: Vector2)

const CELL := 48.0
const MIN_GAP := 1300.0
const LOOK := 1500.0           ## Lanes are searched this far out.
const DROP := 1900.0
const SOLID_AT := 160.0        ## Collision exists inside this.
const BUDGET_US := 350
const POOL_LIGHTS := 2         ## Reusable real lights throwing warm pools onto the highway asphalt.

var region := "desert"
var kinds: Array[String] = []   ## Empty: RoadsideKit.ODDS for the region.
var every_km := 3.2
var ground: Callable
var region_at: Callable
var clear: Callable
var world_seed := 80
var min_gap := MIN_GAP         ## Minimum distance in metres between placed stops.
var max_slope := 1.7           ## Metres of height difference tolerated under a lot.
var max_grade := 0.045         ## Maximum road slope (rise/run) tolerated at a stop.
var min_straight := 0.955      ## Minimum heading dot product across the frontage.
var min_ground := -INF         ## Minimum acceptable ground height (keeps lots clear of water/surf).
var light_pool := true         ## Throw warm amber/neon light onto the highway shoulder at night.
var stops := {}                ## cell -> {node, at: Transform3D (local), size, kind, solids, body, hash, glow}

var _refused := {}             ## Cells that failed for good this session.
var _tasks := {}               ## task id -> cell
var _made := {}
var _mutex := Mutex.new()
var _scan := 0.3
var _near_t := 0.0
var _lights: Array[OmniLight3D] = []
var _queue: Array = []
var _todo: Array[Lane] = []    ## Lanes still to look at in this scan.
var _point := 0
var _seen := {}
var _verdict := {}             ## cell -> may have a stop, by hash alone

func _ready() -> void:
	RoadsideKit.materials()    # Shaders and the word texture belong to the main thread.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	if light_pool:
		for i in POOL_LIGHTS:
			var l := OmniLight3D.new()
			l.omni_range = 30.0
			l.omni_attenuation = 1.15
			l.light_energy = 0.0
			l.light_specular = 0.75
			l.shadow_enabled = false
			l.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
			l.visible = false
			add_child(l)
			_lights.append(l)

func _exit_tree() -> void:
	for id: int in _tasks:
		WorkerThreadPool.wait_for_task_completion(id)
	_tasks.clear()

func _process(dt: float) -> void:
	if Game.car == null or Game.world == null:
		return
	_scan -= dt
	if not _todo.is_empty():
		_find()
	elif _scan < 0.0 and _queue.is_empty():
		_scan = 1.0
		_todo = Game.world.get_lanes(Game.car.global_position, LOOK)
		_point = 1
		_seen.clear()
	elif not _queue.is_empty():
		_consider(_queue.pop_back())
	for id: int in _tasks.keys():
		if WorkerThreadPool.is_task_completed(id):
			WorkerThreadPool.wait_for_task_completion(id)
			var cell: Vector2i = _tasks[id]
			_tasks.erase(id)
			_attach(cell)
			break
	_near_t -= dt
	if _near_t <= 0.0:
		_near_t = 0.15
		_near()
	_step_lights(dt)

# ---------------------------------------------------------------- choosing

func _hash(cell: Vector2i) -> int:
	return hash([cell.x, cell.y, world_seed]) & 0x7fffffff

## A road crosses about 1.3 cells per CELL metres; later checks refuse roughly half of the candidates.
func _wanted(h: int) -> bool:
	return (h % 100003) / 100003.0 < CELL * 1.6 / (every_km * 1000.0)

func _find() -> void:
	var t0 := Time.get_ticks_usec()
	var ox := Game.origin_x
	var oz := Game.origin_z
	while not _todo.is_empty():
		var l: Lane = _todo[_todo.size() - 1]
		var pts := l.points
		while _point < pts.size() - 1:
			var p := pts[_point]
			_point += 1
			var cell := Vector2i(floori((p.x + ox) / CELL), floori((p.z + oz) / CELL))
			if not _verdict.has(cell):
				_verdict[cell] = _wanted(_hash(cell))
			if _verdict[cell] and not stops.has(cell) and not _refused.has(cell):
				# The lane point nearest the cell's own random spot, over every lane that crosses it.
				var h := _hash(cell)
				var mx := (cell.x + 0.2 + 0.6 * ((h >> 3) % 97) / 97.0) * CELL - ox
				var mz := (cell.y + 0.2 + 0.6 * ((h >> 9) % 89) / 89.0) * CELL - oz
				var d := Vector2(p.x - mx, p.z - mz).length()
				if not _seen.has(cell) or d < _seen[cell].d:
					_seen[cell] = {"cell": cell, "d": d, "lane": l, "i": _point - 1, "h": h}
			if _point % 32 == 0 and Time.get_ticks_usec() - t0 > BUDGET_US:
				return
		_todo.pop_back()
		_point = 1
	_queue = _seen.values()
	_queue.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.h > b.h)   ## pop_back takes the lowest hash first.
	if _verdict.size() > 20000:
		_verdict.clear()
	var car := Game.car.global_position
	for cell: Vector2i in stops.keys():
		if (to_global(stops[cell].at.origin) - car).length() > DROP and not _tasks.values().has(cell):
			if is_instance_valid(stops[cell].node):
				stops[cell].node.queue_free()
			stops.erase(cell)

func _consider(c: Dictionary) -> void:
	var l: Lane = c.lane
	var i: int = c.i
	if i >= l.points.size() - 1:
		return
	var p := l.points[i]
	var h: int = c.h
	for s: Dictionary in stops.values():
		if to_global(s.at.origin).distance_to(p) < min_gap:
			return
	var place := region
	if region_at.is_valid():
		place = region_at.call(p)
	var kind := RoadsideKit.pick(place, h)
	if not kinds.is_empty():
		kind = kinds[h % kinds.size()]
	var size := RoadsideKit.size_of(kind)
	var dir := _heading(l, i)
	if l.speed > 29.0 or absf(dir.y) > max_grade:
		_refused[c.cell] = true
		return
	dir = Vector3(dir.x, 0, dir.z).normalized()
	# Straight enough over the frontage.
	for k: int in [-1, 1]:
		var j := i
		var run := 0.0
		while j > 0 and j < l.points.size() - 1 and run < size.x * 0.6:
			run += l.points[j].distance_to(l.points[j + k])
			j += k
		var other := _heading(l, clampi(j, 1, l.points.size() - 2))
		if Vector3(other.x, 0, other.z).normalized().dot(dir) < min_straight:
			_refused[c.cell] = true
			return
	var right := dir.cross(Vector3.UP)
	# Lane pieces around the site as [from, to, width].
	var reach := maxf(size.x, size.y) + 34.0
	var near := []
	for o in Game.world.get_lanes(p, reach):
		var pts := o.points
		for k in pts.size() - 1:
			if absf(pts[k].x - p.x) < reach and absf(pts[k].z - p.z) < reach:
				near.append([pts[k], pts[k + 1], o.width])
	# Try the right-hand side of travel first, then across the road.
	var edge := Vector2(-l.width * 0.5, l.width * 0.5)
	for o: Array in near:
		var q := Geometry3D.get_closest_point_to_segment(p, o[0], o[1]) - p
		var side := q.dot(right)
		if absf(q.dot(dir)) < 4.0 and absf(side) < 24.0 and absf(q.y) < 3.0:
			edge.x = minf(edge.x, side - o[2] * 0.5)
			edge.y = maxf(edge.y, side + o[2] * 0.5)
	for side: float in ([1.0, -1.0] if h % 2 == 0 else [-1.0, 1.0]):
		var off := (edge.y if side > 0.0 else -edge.x) + 4.5
		var back := right * side
		var at := Transform3D(Basis(Vector3.UP.cross(-back).normalized(), Vector3.UP, -back), p + back * off)
		var fit := _fits(at, size, near, p.y)
		if is_nan(fit):
			return                      # Ground not loaded yet: ask again later.
		if fit < -9000.0:
			continue
		at.origin.y = fit
		_claim(c.cell, h, kind, place, at, size, p.y)
		return
	_refused[c.cell] = true

func _heading(l: Lane, i: int) -> Vector3:
	return (l.points[i + 1] - l.points[i - 1]).normalized()

## Height for the slab, -INF when the site is no good, NAN when the ground is unknown.
func _fits(at: Transform3D, size: Vector2, near: Array, road_y: float) -> float:
	var inv := at.affine_inverse()
	for o: Array in near:
		var a: Vector3 = inv * (o[0] as Vector3)
		var b: Vector3 = inv * (o[1] as Vector3)
		for k in 4:
			var q := a.lerp(b, k / 4.0)
			if absf(q.x) < size.x * 0.5 + 4.0 and q.z < 1.5 and q.z > -size.y - 5.0:
				return -INF
	if clear.is_valid() and not clear.call(at, size):
		return -INF
	if not ground.is_valid():
		return road_y
	var lo := INF
	var hi := -INF
	for ix in 4:
		for iz in 4:
			var q := at * Vector3((ix / 3.0 - 0.5) * size.x * 1.04, 0, -iz / 3.0 * size.y * 1.04)
			var y: float = ground.call(q.x, q.z)
			if is_nan(y):
				return NAN
			lo = minf(lo, y)
			hi = maxf(hi, y)
	if lo < min_ground or hi - lo > max_slope or absf(hi - road_y) > 1.8 or (hi + 0.06) - lo > 4.2:
		return -INF
	return hi + 0.06

# ---------------------------------------------------------------- building

func _claim(cell: Vector2i, h: int, kind: String, place: String, at: Transform3D, size: Vector2, road_y: float) -> void:
	var look: Dictionary = RoadsideKit.LOOKS.get(place, RoadsideKit.LOOKS.desert)
	var neon_c := Color(look.neon[h % 3])
	var glow := Color("ffba68").lerp(neon_c, 0.35)
	stops[cell] = {"node": null, "at": Transform3D(at.basis, to_local(at.origin)), "size": size, "kind": kind, "solids": [], "car_solids": [], "body": null, "hash": h, "drop": road_y - at.origin.y, "glow": glow}
	claimed.emit(at, size)
	var drop: float = road_y - at.origin.y
	var id := WorkerThreadPool.add_task(func() -> void:
		var meshes: Array[ArrayMesh] = []
		var solids := []
		var car_solids := []
		for lod in 3:
			var d := RoadsideKit.build(kind, place, h, lod)
			if lod == 0:
				solids = d.solids
				car_solids = d.car_solids
			meshes.append(RoadsideKit.to_mesh(d))
		var way := _driveway(size, drop, glow)
		_mutex.lock()
		_made[cell] = [meshes, solids, way, car_solids]
		_mutex.unlock(), false, "roadside stop")
	_tasks[id] = cell

## Two aprons from the lot down (or up) to the road edge, 4.5 m out, catching warm roadside spill at night.
static func _driveway(size: Vector2, drop: float, glow := Color("ffc478")) -> ArrayMesh:
	var m := RoadsideMesh.new(1)
	for x: float in [-size.x * 0.5 + 9.5, size.x * 0.5 - 9.5]:
		var a := Vector3(x - 4.6, drop + 0.015, 4.7)
		var b := Vector3(x + 4.6, drop + 0.015, 4.7)
		var c := Vector3(x + 3.2, 0.005, -0.2)
		var d := Vector3(x - 3.2, 0.005, -0.2)
		m.quad(a, b, c, d, RoadsideMesh.ASPHALT, Color("4a4a4c"))
		m.quad(a + Vector3.DOWN * 2.0, a, d, d + Vector3.DOWN * 2.0, RoadsideMesh.GRAVEL, Color("6b655a"))
		m.quad(b, b + Vector3.DOWN * 2.0, c + Vector3.DOWN * 2.0, c, RoadsideMesh.GRAVEL, Color("6b655a"))
		m.light(Vector3(x, maxf(drop, 0.0) + 3.2, 1.8), glow, 1.25, 4.5)
	return RoadsideKit.to_mesh({"surfaces": m.arrays()})

func _attach(cell: Vector2i) -> void:
	_mutex.lock()
	var got: Array = _made.get(cell, [])
	_made.erase(cell)
	_mutex.unlock()
	if got.is_empty() or not stops.has(cell):
		return
	var s: Dictionary = stops[cell]
	var node := RoadsideKit.assemble(got[0])
	var way := MeshInstance3D.new()
	way.mesh = got[2]
	way.visibility_range_end = 420.0
	way.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(way)
	node.transform = s.at
	s.node = node
	s.solids = got[1]
	s.car_solids = got[3]
	add_child(node)

## Collision comes and goes with the car, at most one stop built per tick to keep frames under 2 ms.
func _near() -> void:
	var car := Game.car.global_position
	var built := false
	for s: Dictionary in stops.values():
		if s.node == null:
			continue
		var close: bool = (s.node.global_position - car).length_squared() < SOLID_AT * SOLID_AT
		if close and s.body == null and not built:
			built = true
			var body := StaticBody3D.new()
			var slab := BoxShape3D.new()
			slab.size = Vector3(s.size.x, 1.0, s.size.y)
			_shape(body, slab, Vector3(0, -0.5, -s.size.y * 0.5), Basis.IDENTITY)
			var run := 4.9
			var drop: float = s.drop
			var pitch := -atan2(drop, run)
			var ramp_len := sqrt(run * run + drop * drop)
			var ramp_basis := Basis(Vector3.RIGHT, pitch)
			for x: float in [-s.size.x * 0.5 + 9.5, s.size.x * 0.5 - 9.5]:   ## Fast tilted box ramps from the road.
				var ramp := BoxShape3D.new()
				ramp.size = Vector3(7.6, 0.6, ramp_len)
				_shape(body, ramp, Vector3(x, drop * 0.5 - 0.3, 2.25), ramp_basis)
			for b: AABB in s.solids:
				var box := BoxShape3D.new()
				box.size = b.size
				_shape(body, box, b.get_center(), Basis.IDENTITY)
			if not s.car_solids.is_empty():
				ParkedCars.append_colliders(body, s.car_solids)
			s.node.add_child(body)
			s.body = body
		elif not close and s.body:
			s.body.queue_free()
			s.body = null

## Nearest roadside stops throw a warm amber/neon pool onto the highway asphalt and car at night.
func _step_lights(dt: float) -> void:
	if _lights.is_empty():
		return
	var night := Game.night_amount()
	var car := Game.car.global_position
	var near: Array = []
	if night > 0.03:
		for s: Dictionary in stops.values():
			if s.node == null:
				continue
			var pos: Vector3 = s.at * Vector3(0.0, 4.6, 3.2)
			var d := to_global(pos).distance_to(car)
			if d < 125.0:
				near.append([d, pos, s.glow])
		near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for i in _lights.size():
		var l := _lights[i]
		if i < near.size():
			var e: Array = near[i]
			l.visible = true
			l.position = e[1]
			l.light_color = e[2]
			var want := 5.5 * night * (1.0 - smoothstep(75.0, 125.0, e[0]))
			l.light_energy = lerpf(l.light_energy, want, 1.0 - exp(-dt * 6.0))
		else:
			l.light_energy = lerpf(l.light_energy, 0.0, 1.0 - exp(-dt * 8.0))
			if l.light_energy < 0.02:
				l.visible = false

func _shape(body: StaticBody3D, shape: Shape3D, at: Vector3, b: Basis) -> void:
	var c := CollisionShape3D.new()
	c.shape = shape
	c.transform = Transform3D(b, at)
	body.add_child(c)
