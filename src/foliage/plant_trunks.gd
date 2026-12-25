class_name PlantTrunks extends Node
## Solid trunks near the car, for every world. Tiles made by Plants.place() sign themselves in and out, so nothing else
## needs calling. A pool of upright capsules on layer 1 follows the car, looking ahead by its speed. A trunk that stands
## in a lane is never made solid. Work is cut into small steps; time_us and worst_us hold what it costs.

const AROUND := 40.0
const AHEAD := 0.45                  ## Seconds of travel the circle is pushed forward.
const STEP := 4.0                    ## Metres driven between looks.
const LANES_EVERY := 45.0
const LANES_REACH := 130.0
const GRID := 8.0
const TALL := 5.0
const LIMIT := 320

static var tiles := {}               ## every live tile: node -> true
static var node: PlantTrunks

var solid := {}                      ## tile -> { cell key * 4096 + index -> body RID }
var count := 0
var skipped := 0                     ## Trunks left soft because they stand in a lane.
var time_us := 0
var worst_us := 0
var _pool: Array[RID] = []
var _shapes := {}                    ## radius in 4 cm steps -> capsule RID
var _space := RID()
var _at := Vector3(INF, INF, INF)
var _near: Array = []                ## Tiles worth looking at.
var _near_at := Vector3(INF, INF, INF)
var _dirty := true
var _lane_at := Vector3(INF, INF, INF)
var _todo: Array[Lane] = []
var _grid := {}                      ## Vector2i -> PackedFloat32Array of ax, az, bx, bz, half width, y
var _asked := false

static func join(t: Node3D) -> void:
	tiles[t] = true
	if node == null or not is_instance_valid(node):
		node = PlantTrunks.new()
		node.name = "plant_trunks"
		t.get_tree().root.add_child.call_deferred(node)
	node._dirty = true

static func leave(t: Node3D) -> void:
	tiles.erase(t)
	if node and is_instance_valid(node):
		node._dirty = true
		node._near.erase(t)
		node._drop(t)

func _ready() -> void:
	process_physics_priority = -10
	Game.origin_shifted.connect(_shifted)
	Game.mode_changed.connect(func(_m: String) -> void: _forget())

func _exit_tree() -> void:
	for t: Node3D in solid.keys():
		_drop(t)
	for b in _pool:
		PhysicsServer3D.free_rid(b)
	for s: RID in _shapes.values():
		PhysicsServer3D.free_rid(s)
	_pool.clear()
	_shapes.clear()
	if node == self:
		node = null

func _forget() -> void:
	for t: Node3D in solid.keys():
		_drop(t)
	_grid.clear()
	_todo.clear()
	_lane_at = Vector3(INF, INF, INF)
	_at = _lane_at
	_near_at = _lane_at

## main.gd has already moved the tiles; bring the bodies along in the same step.
func _shifted(offset: Vector3) -> void:
	for t: Node3D in solid:
		for id: int in solid[t]:
			var b: RID = solid[t][id]
			var x: Transform3D = PhysicsServer3D.body_get_state(b, PhysicsServer3D.BODY_STATE_TRANSFORM)
			x.origin += offset
			PhysicsServer3D.body_set_state(b, PhysicsServer3D.BODY_STATE_TRANSFORM, x)
	_forget()

func _physics_process(_dt: float) -> void:
	if not is_instance_valid(Game.car) or not is_instance_valid(Game.world) or not Game.car.is_inside_tree():
		return
	var t0 := Time.get_ticks_usec()
	_space = Game.car.get_world_3d().space
	var p := Game.car.global_position
	var c := p + (Game.car.linear_velocity * AHEAD).limit_length(45.0)
	# One small job per step.
	if not _todo.is_empty():
		_file_lanes()
	elif p.distance_squared_to(_lane_at) > LANES_EVERY * LANES_EVERY:
		_lane_at = p
		_grid.clear()
		_todo = Game.world.get_lanes(p + (c - p) * 1.3, LANES_REACH)
		_asked = true
	elif _dirty or c.distance_squared_to(_near_at) > 900.0:
		_find_tiles(c)
	elif c.distance_squared_to(_at) > STEP * STEP:
		_look(c)
	time_us = Time.get_ticks_usec() - t0
	worst_us = maxi(worst_us, time_us)

func _find_tiles(c: Vector3) -> void:
	_dirty = false
	_near_at = c
	_at = Vector3(INF, INF, INF)
	_near.clear()
	for t: Node3D in tiles:
		var o := t.global_position
		var d := AROUND + 34.0 + float(t.reach)
		if absf(o.x - c.x) < d and absf(o.z - c.z) < d:
			_near.append(t)

func _look(c: Vector3) -> void:
	_at = c
	var cell := 16.0
	for t: Node3D in solid.keys():
		if not t in _near:
			_drop(t)
	for t: Node3D in _near:
		var o := t.global_position
		var lx := c.x - o.x
		var lz := c.z - o.z
		var have: Dictionary = solid.get(t, {})
		var keep := {}
		for i in range(floori((lx - AROUND) / cell), floori((lx + AROUND) / cell) + 1):
			for j in range(floori((lz - AROUND) / cell), floori((lz + AROUND) / cell) + 1):
				var k := Vector2i(i, j)
				if not t.trunks.has(k):
					continue
				var a: PackedFloat32Array = t.trunks[k]
				var st: PackedByteArray = t.state[k]
				for q in st.size():
					if st[q] == 2:
						continue
					var x := a[q * 4]
					var z := a[q * 4 + 2]
					if (x - lx) * (x - lx) + (z - lz) * (z - lz) > AROUND * AROUND:
						continue
					var at := Vector3(o.x + x, o.y + a[q * 4 + 1], o.z + z)
					if st[q] == 0:
						if _in_lane(at, a[q * 4 + 3]):
							t.state[k][q] = 2
							skipped += 1
							continue
						t.state[k][q] = 1
					var id := ((i + 512) * 1024 + j + 512) * 4096 + q
					if have.has(id):
						keep[id] = have[id]
						have.erase(id)
					elif count < LIMIT:
						keep[id] = _body(at, a[q * 4 + 3])
		for id: int in have:
			_free(have[id])
		if keep.is_empty():
			solid.erase(t)
		else:
			solid[t] = keep

func _body(at: Vector3, r: float) -> RID:
	var step := clampi(roundi(r / 0.04), 2, 60)
	if not _shapes.has(step):
		var s := PhysicsServer3D.capsule_shape_create()
		PhysicsServer3D.shape_set_data(s, {"radius": step * 0.04, "height": maxf(TALL, step * 0.09)})
		_shapes[step] = s
	var b: RID
	if _pool.is_empty():
		b = PhysicsServer3D.body_create()
		PhysicsServer3D.body_set_mode(b, PhysicsServer3D.BODY_MODE_STATIC)
		PhysicsServer3D.body_set_collision_layer(b, 1)
		PhysicsServer3D.body_set_collision_mask(b, 0)
		PhysicsServer3D.body_set_param(b, PhysicsServer3D.BODY_PARAM_FRICTION, 0.6)
	else:
		b = _pool.pop_back()
		PhysicsServer3D.body_clear_shapes(b)
	PhysicsServer3D.body_add_shape(b, _shapes[step])
	PhysicsServer3D.body_set_state(b, PhysicsServer3D.BODY_STATE_TRANSFORM, Transform3D(Basis.IDENTITY, at + Vector3(0, TALL * 0.5 - 0.7, 0)))
	PhysicsServer3D.body_set_space(b, _space)
	count += 1
	return b

func _free(b: RID) -> void:
	PhysicsServer3D.body_set_space(b, RID())
	_pool.append(b)
	count -= 1

func _drop(t: Node3D) -> void:
	for b: RID in solid.get(t, {}).values():
		_free(b)
	solid.erase(t)

# ---------------------------------------------------------------- lanes

func _file_lanes() -> void:
	var left := 60
	while left > 0 and not _todo.is_empty():
		var l: Lane = _todo.pop_back()
		var pts := l.points
		for i in pts.size() - 1:
			var a := pts[i]
			var b := pts[i + 1]
			left -= 1
			var row := PackedFloat32Array([a.x, a.z, b.x, b.z, l.width * 0.5, a.y])
			var n := maxi(1, ceili(Vector2(b.x - a.x, b.z - a.z).length() / GRID))
			var last := Vector2i(1 << 30, 0)
			for s in n + 1:
				var q := a.lerp(b, float(s) / n)
				var k := Vector2i(floori(q.x / GRID), floori(q.z / GRID))
				if k != last:
					last = k
					if not _grid.has(k):
						_grid[k] = PackedFloat32Array()
					_grid[k].append_array(row)

func _in_lane(p: Vector3, r: float) -> bool:
	var c := Vector2i(floori(p.x / GRID), floori(p.z / GRID))
	for i in range(-1, 2):
		for j in range(-1, 2):
			var g: PackedFloat32Array = _grid.get(c + Vector2i(i, j), PackedFloat32Array())
			for k in range(0, g.size(), 6):
				if absf(g[k + 5] - p.y) > 7.0:
					continue             # a road well above or below
				var a := Vector2(g[k], g[k + 1])
				var d := Vector2(g[k + 2], g[k + 3]) - a
				var q := Vector2(p.x, p.z) - a
				var t := clampf(q.dot(d) / maxf(d.length_squared(), 0.001), 0.0, 1.0)
				if (q - d * t).length() < g[k + 4] + r:
					return true
	return false
