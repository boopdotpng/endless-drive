extends RefCounted
## Brings the next world in and takes the last one out without stopping the game.
##
## In: the heavy part of a world's _ready runs on a thread while the world is outside the tree. Once added, the world
## lives in its own process group between two bookends, which show it a parked stand-in car at its arrival point.
## So it streams there while the real car is still far away in the passage.
## Out: hidden, stopped, then taken apart a little every frame; its data is let go on a worker.

const HEAVY := 1000             ## Microseconds per frame for taking a world apart.
static var _clean_tasks: Array[int] = []

## Route worlds ask the viewport for its camera in _ready, so theirs has to run in the tree. Only their files are read early.
class Route extends RouteData:
	var opened := false
	func open(folder: String) -> bool:
		if opened:
			return true
		opened = super(folder)
		return opened

## First and last to run inside the world's process group.
class Bookend extends Node:
	var stage: RefCounted
	var first := false
	func _process(_dt: float) -> void: stage.swap(first)
	func _physics_process(_dt: float) -> void: stage.swap(first)

var mode := ""
var world: DriveWorld
var ghost: Car                  ## The stand-in.
var failed := false
var stats := {}
var _thread: Thread
var _made: Node
var _real: Array = []
var _ends: Array[Node] = []

func start(m: String, path: String) -> void:
	mode = m
	# Procedural worlds (city, highway, lot) expect origin (0, 0); RealCity and RouteWorld overwrite with their spawn.
	Game.origin_x = 0.0
	Game.origin_z = 0.0
	_thread = Thread.new()
	_thread.start(_prepare.bind(path), Thread.PRIORITY_LOW)

func _prepare(path: String) -> void:
	var t0 := Time.get_ticks_usec()
	var script: GDScript = load(path)
	if script == null or not script.can_instantiate():
		return
	var t1 := Time.get_ticks_usec()
	# A thin subclass, so that the _ready done here is not done again in the tree.
	var thin := GDScript.new()
	thin.source_code = "extends \"%s\"\nvar prepared := false\nfunc _ready() -> void:\n\tif not prepared:\n\t\tprepared = true\n\t\tsuper()\n" % path
	if thin.reload() != OK:
		return
	var w: Node = thin.new()
	if w is RouteWorld:
		var d := Route.new()
		d.open(w.folder)
		w.data = d
		RouteTerrain.prepare()
		stats.keep = RouteMaterials.make(d.meta)   # Holds the textures in the cache.
	elif mode == "charlotte":
		# Charlotte's _extras() reads child CharlotteExtras.meta populated in _ready(), which requires the scene tree.
		pass
	else:
		w._ready()
		w.add_signs(mode)
	stats.load_ms = (t1 - t0) / 1000.0
	stats.make_ms = (Time.get_ticks_usec() - t1) / 1000.0
	_made = w

func busy() -> bool:
	return _thread != null and _thread.is_alive()

## Put the prepared world into the tree. Main thread, once, when no longer busy.
func enter(main: Node) -> bool:
	_thread.wait_to_finish()
	_thread = null
	if _made == null:
		failed = true
		return false
	var t0 := Time.get_ticks_usec()
	world = _made
	_made = null
	world.visible = false
	world.process_thread_group = Node.PROCESS_THREAD_GROUP_MAIN_THREAD
	world.process_thread_group_order = -10
	ghost = Car.new()
	ghost.process_mode = Node.PROCESS_MODE_DISABLED
	ghost.freeze = true
	ghost.collision_layer = 0
	ghost.collision_mask = 0
	ghost.visible = false
	main.add_child(ghost)
	for f: bool in [true, false]:
		var b := Bookend.new()
		b.stage = self
		b.first = f
		b.process_priority = -100000 if f else 100000
		b.process_physics_priority = b.process_priority
		world.add_child(b, false, Node.INTERNAL_MODE_BACK)
		_ends.append(b)
	swap(true)
	main.add_child(world)
	world.add_signs(mode)
	ghost.place(world.get_spawn())
	# Prepared outside the tree, a world cannot have found the weather to hold on to it.
	if "_air" in world and world._air == null and main.has_node("atmosphere"):
		world._air = main.get_node("atmosphere")
		if "_air_locked" in world and world._air:
			world._air_locked = world._air.weather_locked
			world._air.weather_locked = true
	swap(false)
	stats.enter_ms = (Time.get_ticks_usec() - t0) / 1000.0
	return true

## Show the world its stand-in, or give everyone the real car back.
func swap(on: bool) -> void:
	if on and _real.is_empty() and is_instance_valid(ghost):
		_real = [Game.car, Game.world]
		Game.car = ghost
		Game.world = world
	elif not on and not _real.is_empty():
		Game.car = _real[0]
		Game.world = _real[1]
		_real.clear()

func park(t: Transform3D, v: Vector3) -> void:
	ghost.global_transform = t
	ghost.linear_velocity = v

func ready() -> bool:
	swap(true)
	var ok := world.is_ready_to_drive()
	swap(false)
	return ok

## From landing on the world follows the real car; Game.world is still the passage for everyone else.
func follow(car: Car) -> void:
	if is_instance_valid(ghost):
		ghost.queue_free()
	ghost = car

## Nothing left to load where the stand-in is, as far as the world can tell.
func settled() -> bool:
	if world.has_method("is_loaded"):
		return world.is_loaded()
	if world.has_method("settled"):
		return world.settled()
	return true

## The car has arrived: the world may see it from now on.
func release() -> void:
	swap(false)
	for b in _ends:
		if is_instance_valid(b):
			b.process_mode = Node.PROCESS_MODE_DISABLED
			b.queue_free()
	_ends.clear()
	if is_instance_valid(world):
		world.process_thread_group = Node.PROCESS_THREAD_GROUP_INHERIT
		world.process_thread_group_order = 0
	if is_instance_valid(ghost) and ghost != Game.car:
		ghost.queue_free()
	ghost = null
	stats.erase("keep")

## Give up on this world (the menu chose another).
func cancel() -> void:
	if _thread:
		_thread.wait_to_finish()
		_thread = null
	swap(false)
	if _made:
		if "_quitting" in _made:
			_made._quitting = true
		_made.free()
		_made = null
	if is_instance_valid(world):
		if "_quitting" in world:
			world._quitting = true
		release()
		world.queue_free()
	world = null

# --- taking a world apart ---

static func _reap_cleanups() -> void:
	for i in range(_clean_tasks.size() - 1, -1, -1):
		if WorkerThreadPool.is_task_completed(_clean_tasks[i]):
			WorkerThreadPool.wait_for_task_completion(_clean_tasks[i])
			_clean_tasks.remove_at(i)

## Wait for any background teardown tasks before shutdown so nothing leaks on exit.
static func flush_cleanup() -> void:
	for id in _clean_tasks:
		WorkerThreadPool.wait_for_task_completion(id)
	_clean_tasks.clear()

## Non-blocking check for active worker tasks on an old world before freeing its children.
static func _workers_busy(w: Node) -> bool:
	for prop: String in ["_tasks", "_busy", "_solid_busy"]:
		if prop in w:
			var d: Variant = w.get(prop)
			if d is Dictionary:
				for id: Variant in d.values():
					if id is int and not WorkerThreadPool.is_task_completed(id):
						return true
				for k: Variant in d.keys():
					if k is int and not WorkerThreadPool.is_task_completed(k):
						return true
	if "_models" in w:
		var ms: Variant = w.get("_models")
		if ms is Array:
			for m: Variant in ms:
				if m is Dictionary and m.get("busy", false) and m.has("task") and not WorkerThreadPool.is_task_completed(m.task):
					return true
	if "_hero_tasks" in w:
		var ht: Variant = w.get("_hero_tasks")
		if ht is Array:
			for id: Variant in ht:
				if id is int and not WorkerThreadPool.is_task_completed(id):
					return true
	return false

## Call every frame until it returns true. state: {world, wait}
static func dismantle(state: Dictionary, dt: float) -> bool:
	_reap_cleanups()
	var w: Node = state.world
	if not is_instance_valid(w):
		return true
	if "_quitting" in w:
		w._quitting = true
	state.wait = maxf(state.wait - dt, 0.0)
	var elapsed: float = state.get("elapsed", 0.0) + dt
	state.elapsed = elapsed
	# Wait for workers to finish naturally so _exit_tree() never blocks and deferred callbacks never hit freed nodes.
	if state.wait > 0.0 or (_workers_busy(w) and elapsed < 6.0):
		return false
	var t0 := Time.get_ticks_usec()
	var rest: Array = state.get_or_add("rest", [w])
	while not rest.is_empty():
		if Time.get_ticks_usec() - t0 > HEAVY:
			return false
		var n: Node = rest[-1]
		if not is_instance_valid(n):
			rest.pop_back()
			continue
		var count := n.get_child_count()
		var i: int = state.get_or_add(n.get_instance_id(), count - 1)
		if i >= count:
			i = count - 1
		if i < 0:
			rest.pop_back()
			if n != w and n.get_script() == null and not n.is_queued_for_deletion():
				n.free()
			continue
		var c := n.get_child(i)
		state[n.get_instance_id()] = i - 1
		if not is_instance_valid(c) or c.is_queued_for_deletion():
			continue
		if c.get_child_count() == 0 and c.get_script() == null:
			c.free()
		else:
			rest.append(c)
	# Never let an old RouteWorld's _exit_tree() clobber a new RouteWorld's camera far clip.
	if "_old_far" in w and Game.world is RouteWorld:
		w._old_far = 0.0
	# Keep large RefCounted/Array/Dictionary buffers alive briefly so freeing them happens off the main thread.
	var bag := []
	for p in w.get_property_list():
		if p.usage & PROPERTY_USAGE_SCRIPT_VARIABLE and p.type in [TYPE_ARRAY, TYPE_DICTIONARY, TYPE_OBJECT, TYPE_NIL]:
			var v: Variant = w.get(p.name)
			if typeof(v) == TYPE_OBJECT:
				if not is_instance_valid(v) or v is Node:
					continue
			if v is Array or v is Dictionary or v is RefCounted:
				bag.append(v)
	w.free()
	if not bag.is_empty():
		_clean_tasks.append(WorkerThreadPool.add_task(func() -> void: bag.clear(), false, "old world"))
	return true
