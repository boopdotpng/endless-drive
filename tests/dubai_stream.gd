extends Node
## Does streaming keep up while the car is carried along the lanes at 250 km/h? Counts missing ground and pending tiles; no timing.
## tools/run.sh gpu res://tests/dubai_stream.tscn -- --mode=dubai --place=szr --time=21 --secs=24
const SPEED := 69.4
var main: Node
var lane := -1
var at := 0
var along := 0.0
var draws := 0
var tris := 0
var waited := 0.0
var total := 0.0
var missing := 0
var secs := 24.0

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--secs="): secs = float(a.trim_prefix("--secs="))
	main = load("res://main.tscn").instantiate()
	main.name = "Main"
	get_tree().root.add_child.call_deferred(main)

func _process(dt: float) -> void:
	var w: Node = Game.world
	if w == null or not main.released:
		return
	var L: RefCounted = w.lanes
	var car := Game.car
	if lane < 0:
		var f := -car.global_basis.z
		var n: Dictionary = L.nearest(car.position.x + Game.origin_x, car.position.y, car.position.z + Game.origin_z, Vector2(f.x, f.z))
		lane = n.id
		at = n.i
		car.freeze = true
	along += SPEED * dt
	while true:
		var a: Vector3 = L.points[at]
		if at + 1 >= L.start[lane + 1]:
			if L.next_start[lane] == L.next_start[lane + 1]:
				return
			lane = L.next[L.next_start[lane]]
			at = L.start[lane]
			continue
		var b: Vector3 = L.points[at + 1]
		var d := a.distance_to(b)
		if along <= d:
			var p := a.lerp(b, along / maxf(d, 0.01))
			car.global_transform = Transform3D(Basis.looking_at((b - a).normalized() if d > 0.01 else Vector3.FORWARD), p - Vector3(Game.origin_x, -0.4, Game.origin_z))
			car.linear_velocity = (b - a).normalized() * SPEED
			break
		along -= d
		at += 1
	var r := RenderingServer
	draws = maxi(draws, r.get_rendering_info(r.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
	tris = maxi(tris, r.get_rendering_info(r.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
	waited += dt
	total += dt
	if not w._live.has("c%d,%d" % [floori((car.position.x + Game.origin_x) / 128.0), floori((car.position.z + Game.origin_z) / 128.0)]):
		missing += 1
	if total > secs:
		set_process(false)
		await _probe(w)
		print("STREAM %s: %d frames without ground under the car" % ["OK" if missing == 0 else "FAILED", missing])
		get_tree().quit(mini(missing, 1))
	if waited > 3.0:
		waited = 0.0
		print("map %.0f, %.0f  draws max %d  tris max %.2fM  queue %d  busy %d  mem %.0f MB" % [car.position.x + Game.origin_x, car.position.z + Game.origin_z, draws, tris / 1e6, w._queue.size(), w._busy.size(), OS.get_static_memory_usage() / 1e6])

## What each group adds to the frame: draws and triangles saved by hiding it.
func _probe(w: Node) -> void:
	var g := {"traffic": [main.get_node("traffic")], "life": [], "heroes": [], "palms": [], "lamps": []}
	for h: Dictionary in w._heroes: g.heroes.append(h.node)
	for c in w.get_children():
		if c.get_script() == load("res://src/worlds/dubai/life.gd"): g.life.append(c)
	for k: String in w._live:
		var n := "tiles " + k[0]
		if not g.has(n): g[n] = []
		g[n].append(w._live[k])
		for c in w._live[k].get_children():
			if c is MultiMeshInstance3D:
				(g.palms if c.multimesh.mesh in [w.kit.tree, w.kit.tree_far] else g.lamps).append(c)
	var base := await _count()
	print("all: draws %d tris %.2fM" % [base.x, base.y / 1e6])
	for n: String in g:
		var was := []
		for c: Node in g[n]:
			if c is Node3D:
				was.append([c, c.visible])
				c.visible = false
		var a := await _count()
		print("  %-9s draws %4d  tris %.2fM" % [n, base.x - a.x, (base.y - a.y) / 1e6])
		for e: Array in was: e[0].visible = e[1]

func _count() -> Vector2:
	for i in 4: await get_tree().process_frame
	return Vector2(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
