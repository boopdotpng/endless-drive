extends DriveWorld
## Streams chunks around the car. Subclasses provide the wanted keys and a thread-safe build().
## Chunk positions are kept as doubles in map space, so the world can go on forever.

const Kit := preload("res://src/worlds/shared_gen/mesh_kit.gd")
const Mats := preload("res://src/worlds/shared_gen/gen_materials.gd")
const MAX_TASKS := 5
const ATTACH_BUDGET_US := 1500
const LAMP_LIGHTS := 12

class Chunk:
	var key: Variant
	var ox := 0.0              ## Map position of the chunk origin.
	var oy := 0.0
	var oz := 0.0
	var radius := 200.0
	var meshes: Array = []     ## [Mesh, visible-to metres (0 always), casts shadow, visible-from, Transform3D]; last two optional
	var shapes: Array = []     ## PackedVector3Array, one per collision shape.
	var collide := true
	var lanes: Array[Lane] = []
	var lamps := PackedVector3Array()
	var lamp_colors := PackedColorArray()
	var node: Node3D
	var next_mesh := 0
	var bodies: Array = []
	var next_shape := 0

static var force := {}         ## Test hook: overrides command-line args for the next world.
var map_seed := 2077
var mats := {}
var args := {}
var chunks := {}               ## key -> attached Chunk
var lanes := {}                ## id -> Lane, for every attached chunk
var _tasks := {}               ## key -> task id
var _done: Array[Chunk] = []
var _attaching: Array[Chunk] = []
var _mutex := Mutex.new()
var _wanted: Array = []
var _wanted_set := {}
var _last := Vector2(INF, INF)
var _lights: Array[OmniLight3D] = []
var _lamp_clock := 0.0
var max_collide := 200.0       ## Metres from the chunk edge at which collision appears.
var stat_attach_us := 0        ## Worst main-thread streaming cost in a frame.

# --- For subclasses ---------------------------------------------------------
## Keys to keep loaded, most urgent first. Main thread.
func wanted_keys(_x: float, _z: float) -> Array: return []
## Build one chunk. Worker thread: touch nothing shared.
func build(_key: Variant) -> Chunk: return null
## Keys that must have collision before the car is released.
func spawn_keys() -> Array: return []

func setup() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	args.merge(force, true)
	map_seed = int(args.get("seed", str(map_seed)))
	mats = Mats.warm()
	RoadsideKit.materials() # Workers build motels and diners; their materials must exist first.
	for i in LAMP_LIGHTS:
		var l := OmniLight3D.new()
		l.omni_range = 24.0
		l.omni_attenuation = 1.3
		l.light_energy = 0.0
		l.shadow_enabled = false
		l.light_specular = 0.6
		l.light_volumetric_fog_energy = 0.5
		l.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		l.visible = false
		add_child(l)
		_lights.append(l)

func car_map() -> Vector3:
	var p: Vector3 = Game.car.global_position if Game.car else Vector3.ZERO
	return p

func _process(dt: float) -> void:
	var t0 := Time.get_ticks_usec()
	var p := car_map()
	var mx := Game.origin_x + p.x
	var mz := Game.origin_z + p.z
	_stream(mx, mz, t0)
	stat_attach_us = maxi(stat_attach_us, Time.get_ticks_usec() - t0)
	_update_lamps(p, dt)

func _stream(mx: float, mz: float, t0: int) -> void:
	if Vector2(mx, mz).distance_to(_last) > 25.0:
		_last = Vector2(mx, mz)
		_wanted = wanted_keys(mx, mz)
		_wanted_set.clear()
		for k in _wanted:
			_wanted_set[k] = true
		var drop := []
		for k in chunks:
			if not _wanted_set.has(k):
				drop.append(k)
		for k in drop:
			_free_chunk(chunks[k])
	_mutex.lock()
	var ready := _done
	_done = []
	_mutex.unlock()
	for c in ready:
		WorkerThreadPool.wait_for_task_completion(_tasks[c.key])
		_tasks.erase(c.key)
		if _wanted_set.has(c.key):
			_attaching.append(c)
	var i := 0
	while _tasks.size() < MAX_TASKS and i < _wanted.size():
		var k: Variant = _wanted[i]
		i += 1
		if chunks.has(k) or _tasks.has(k) or _is_attaching(k):
			continue
		_tasks[k] = WorkerThreadPool.add_task(_run.bind(k), false, "world chunk")
	while not _attaching.is_empty() and Time.get_ticks_usec() - t0 < ATTACH_BUDGET_US:
		if _attach_step(_attaching[0]):
			_attaching.pop_front()
	_step_collision(mx, mz)

func _is_attaching(k: Variant) -> bool:
	for c in _attaching:
		if c.key == k:
			return true
	return false

func _run(k: Variant) -> void:
	var c := build(k)
	c.key = k
	_mutex.lock()
	_done.append(c)
	_mutex.unlock()

func _attach_step(c: Chunk) -> bool:
	if c.node == null:
		c.node = Node3D.new()
		c.node.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		c.node.position = Vector3(c.ox - Game.origin_x, c.oy, c.oz - Game.origin_z)
		add_child(c.node)
		chunks[c.key] = c
		for l in c.lanes:
			var pts := l.points
			for j in pts.size():
				pts[j] += c.node.position
			l.points = pts
			lanes[l.id] = l
	if c.next_mesh < c.meshes.size():
		var e: Array = c.meshes[c.next_mesh]
		c.next_mesh += 1
		if e[0] != null:
			var mi := MeshInstance3D.new()
			mi.mesh = e[0]
			mi.visibility_range_end = e[1]
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if e[2] else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if e.size() > 3:
				mi.visibility_range_begin = e[3]
				mi.transform = e[4]
			c.node.add_child(mi)
	return c.next_mesh >= c.meshes.size()

## At most one collision shape per frame, nearest chunk first.
func _step_collision(mx: float, mz: float) -> void:
	var best: Chunk = null
	var bd := INF
	for k in chunks:
		var c: Chunk = chunks[k]
		if not c.collide or c.shapes.is_empty():
			continue
		var d := Vector2(c.ox - mx, c.oz - mz).length() - c.radius
		if d < max_collide and c.next_shape < c.shapes.size():
			if d < bd:
				bd = d
				best = c
		elif d > max_collide + 80.0 and not c.bodies.is_empty():
			for b in c.bodies:
				b.queue_free()
			c.bodies.clear()
			c.next_shape = 0
	if best:
		var body := StaticBody3D.new()
		body.collision_layer = 1
		body.collision_mask = 0
		var pm := PhysicsMaterial.new()
		pm.friction = 0.1
		body.physics_material_override = pm
		var cs := CollisionShape3D.new()
		var sh := ConcavePolygonShape3D.new()
		sh.backface_collision = true
		sh.set_faces(best.shapes[best.next_shape])
		cs.shape = sh
		body.add_child(cs)
		best.node.add_child(body)
		best.bodies.append(body)
		best.next_shape += 1

func _free_chunk(c: Chunk) -> void:
	for l in c.lanes:
		lanes.erase(l.id)
	_attaching.erase(c)
	c.node.queue_free()
	chunks.erase(c.key)

func _exit_tree() -> void:
	for k in _tasks:
		WorkerThreadPool.wait_for_task_completion(_tasks[k])
	_tasks.clear()

# --- Lamps ------------------------------------------------------------------
## The nearest lamps get one of a few real lights; brightness fades to zero before a light is reassigned.
func _update_lamps(p: Vector3, dt: float) -> void:
	_lamp_clock -= dt
	var night := Game.night_amount()
	var vel: Vector3 = Game.car.linear_velocity if Game.car else Vector3.ZERO
	var focus := p + vel.limit_length(60.0) * 0.35
	if _lamp_clock <= 0.0:
		_lamp_clock = 0.12
		var near := []
		for k in chunks:
			var c: Chunk = chunks[k]
			if c.lamps.is_empty() or c.node.position.distance_to(focus) > c.radius + 90.0:
				continue
			for i in c.lamps.size():
				var w := c.lamps[i] + c.node.position
				var d := w.distance_to(focus)
				if d < 80.0:
					near.append([d, w, c.lamp_colors[i]])
		near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
		near.resize(mini(near.size(), LAMP_LIGHTS))
		var free: Array[OmniLight3D] = []
		for l in _lights:
			var kept := false
			for e in near:
				if l.visible and l.position.distance_squared_to(e[1]) < 0.3:
					near.erase(e)
					kept = true
					break
			if not kept:
				free.append(l)
		for l in free:
			if near.is_empty():
				l.visible = false
				continue
			var e: Array = near.pop_front()
			l.position = e[1]
			l.light_color = Color(e[2], 1.0)
			l.set_meta(&"always", 1.0 if e[2].a < 0.75 else 0.0) # Alpha 0.5 marks lamps that burn by day.
			l.light_energy = 0.0
			l.visible = true
	for l in _lights:
		if l.visible:
			var keep := 1.0 - smoothstep(45.0, 78.0, l.position.distance_to(focus))
			var want: float = 5.0 * keep * maxf(l.get_meta(&"always", 0.0), night)
			l.light_energy = lerpf(l.light_energy, want, 1.0 - exp(-dt * 7.0))

# --- DriveWorld -------------------------------------------------------------
func is_ready_to_drive() -> bool:
	for k in spawn_keys():
		if not chunks.has(k):
			return false
		var c: Chunk = chunks[k]
		if c.next_shape < c.shapes.size():
			return false
	return true

func shift_origin(offset: Vector3) -> void:
	# Points are edited in place, so agents holding a Lane stay valid.
	for id in lanes:
		var l: Lane = lanes[id]
		var pts := l.points
		for j in pts.size():
			pts[j] += offset
		l.points = pts

func get_lanes(near: Vector3, radius: float) -> Array[Lane]:
	var out: Array[Lane] = []
	var r2 := radius * radius
	for k in chunks:
		var c: Chunk = chunks[k]
		if c.lanes.is_empty() or c.node.position.distance_to(near) > radius + c.radius:
			continue
		for l in c.lanes:
			for q in l.points:
				if q.distance_squared_to(near) < r2:
					out.append(l)
					break
	return out

func get_reset(near: Vector3) -> Transform3D:
	var best := INF
	var out := get_spawn()
	for l in get_lanes(near, 250.0):
		for i in l.points.size() - 1:
			var q := l.points[i]
			var d := q.distance_squared_to(near)
			if d < best:
				best = d
				out = pose(q, l.points[i + 1] - q)
	return out

static func pose(at: Vector3, dir: Vector3) -> Transform3D:
	return Transform3D(Basis.looking_at(dir.normalized(), Vector3.UP), at + Vector3.UP * 0.05)

## Integer hash to 0..1. Stable across platforms and runs.
static func h01(a: int, b: int, c: int, salt: int) -> float:
	return float(hi(a, b, c, salt) & 0xffffff) / 16777216.0

static func hi(a: int, b: int, c: int, salt: int) -> int:
	var x := (a * 73856093) ^ (b * 19349663) ^ (c * 83492791) ^ (salt * 2654435761)
	x = ((x >> 16) ^ x) * 0x45d9f3b & 0xffffffff
	x = ((x >> 16) ^ x) * 0x45d9f3b & 0xffffffff
	return ((x >> 16) ^ x) & 0x7fffffff
