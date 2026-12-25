extends Node
## Drives the real car through the real streaming world, headless. Reports falls, stops, height above the road and attach times.
## tools/run.sh cpu res://tests/blue_ridge_drive.tscn -- --mode=blue_ridge --mile=398.6 --kmh=75 --seconds=40
var main: Node
var t := 0.0
var bad := 0
var moved := 0.0
var last := Vector3.ZERO
var stuck := 0.0
var start := 0

func _ready() -> void:
	main = load("res://main.tscn").instantiate()
	add_child(main)
	for n in ["menu", "traffic", "autopilot"]:
		if main.has_node(n) and not (n == "autopilot" and main.args.has("watch")):
			main.get_node(n).queue_free()
	Game.wetness = 0.2
	Game.origin_shifted.connect(func(o: Vector3) -> void: last += o)

var frames := 0
var cost := [0.0, 0.0]
func _process(_dt: float) -> void:
	if t > 0.0:
		frames += 1
		cost[0] += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
		cost[1] += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0

func _physics_process(dt: float) -> void:
	if not main.released:
		return
	var w: Node = Game.world
	if t == 0.0:
		Game.car.freeze = false
		start = w.station
		last = Game.car.global_position
	t += dt
	if not main.args.has("watch"):     # --watch tests the game's own autopilot
		w.drive(Game.car, float(main.args.get("kmh", "70")) / 3.6)
	var p := Game.car.global_position
	moved += p.distance_to(last)
	last = p
	var i: int = w.data.nearest(p.x + Game.origin_x, p.z + Game.origin_z, w.station)
	var road: Vector3 = w._scene(i)
	var side := (p - road).dot(w.data.right(i))
	if p.y < road.y - 0.5 or p.y > road.y + 3.0 or absf(side) > 6.0:
		bad += 1
		if bad < 6:
			print("  off the road at mile %.2f: height %+.1f, side %+.1f" % [w.milepost(i), p.y - road.y, side])
	stuck = stuck + dt if Game.car.speed < 2.0 and t > 5.0 else 0.0
	if t > float(main.args.get("seconds", "40")) or stuck > 4.0:
		print("mile %.1f to %.1f: %.2f km in %.0f s, bad frames %d, %s, process %.2f ms, physics %.2f ms per frame" % [w.milepost(start), w.milepost(i), moved / 1000.0, t, bad, "STUCK" if stuck > 4.0 else "ok", cost[0] / maxi(frames, 1), cost[1] / maxi(frames, 1)])
		for c: String in w.stats:
			var q: Variant = w.stats[c]
			if q is Array:
				print("  %-8s avg %.3f ms, worst %.2f ms, %d calls" % [c, q[1] / 1000.0 / maxi(q[2], 1), q[0] / 1000.0, q[2]])
		get_tree().quit(1 if bad or stuck > 4.0 else 0)
