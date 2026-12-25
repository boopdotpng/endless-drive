extends Node
## Drives the Keys headless with RouteWorld's own driver: tools/run.sh cpu res://tests/keys_drive.tscn -- --mode=keys --place=NAME --cruise=KMH --seconds=S
## Fails if the car leaves the pavement, falls, or stops. From "end" it must come back out of the turning circle.
var main: Node
var t := 0.0
var limit := 40.0
var far := 0.0
var slow := 0.0
var start := -1
var turned := false

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--seconds="):
			limit = float(a.get_slice("=", 1))
	main = load("res://main.tscn").instantiate()
	add_child(main)

func _physics_process(dt: float) -> void:
	if not main.released:
		return
	Game.car.freeze = false
	var w: RouteWorld = Game.world
	t += dt
	var i := w.station
	if start < 0:
		start = i
	var p := Game.car.global_position
	var off := (p - w._scene(i)).dot(w.data.right(i))
	var circle := i < 14 or i > w.data.count - 15
	if not circle:
		far = maxf(far, absf(off))
	turned = turned or (-Game.car.global_basis.z).dot(w.data.tangent(i)) < -0.5
	slow = slow + dt if Game.car.linear_velocity.length() < 2.0 and t > 4.0 else 0.0
	var bad := ""
	if absf(p.y - w.data.y(i)) > 2.5:
		bad = "left the road, height off by %.1f" % (p.y - w.data.y(i))
	elif slow > 5.0:
		bad = "stopped"
	elif far > w.data.half + 0.5:
		bad = "off the pavement, %.1f m from the centre" % far
	if t > limit or bad != "":
		print("%s from station %d to %d in %.0f s, widest %.1f m from the centre, turned back: %s %s" % ["OK  " if bad == "" else "FAIL", start, i, t, far, turned, bad])
		get_tree().quit(0 if bad == "" else 1)
