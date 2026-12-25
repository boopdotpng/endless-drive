extends Node
## A signalised junction with real traffic: counts who crosses a stop line and on what colour.
## tools/run.sh cpu res://tests/roadsigns_traffic.tscn -- --city=miami --junction=0 --secs=150
var controls: RoadControls

func _ready() -> void:
	var args := {"city": "miami", "junction": "0", "secs": "150"}
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	Game.car = Car.new()
	Game.car.apply_spec(CarSpec.find("wedge"))
	Game.car.control_enabled = false
	add_child(Game.car)
	Game.car.freeze = true
	Game.day_length_min = 0.0
	Game.time_of_day = 15.0
	Game.traffic_density = 1.0
	var traffic := Traffic.new()
	add_child(traffic)
	# The whole integration, on a world that may not know about it yet.
	var endless: bool = args.city == "city"
	var script := GDScript.new()
	script.source_code = "extends \"res://src/worlds/%s.gd\"\nvar controls_t := RoadControls.new()\nfunc _ready() -> void:\n\tsuper()\n\tadd_child(controls_t)\n\tcontrols_t.load(\"%s\")\nfunc get_controls(near: Vector3, radius: float) -> Array[RoadControl]:\n\treturn controls_t.get_controls(near, radius)\n" % ["city/endless_city" if endless else "%s/%s" % [args.city, args.city], args.city]
	script.reload()
	Game.mode = args.city
	Game.world = script.new()
	add_child(Game.world)
	controls = Game.world.controls_t
	Game.mode_changed.emit(args.city)
	if endless:
		Game.car.global_position = Game.world.get_spawn().origin - Vector3(0, 40, 0) # Below the road, out of the way.
	else:
		var p: Array = controls.header.places[int(args.junction)]
		Game.car.global_position = Vector3(p[0] - Game.origin_x, p[1] - 40.0, p[2] - Game.origin_z)
	traffic.manual_clock = true
	var was := {}
	var on := {"green": 0, "amber": 0, "red": 0, "stop sign": 0}
	var slowest := 0.0
	var n := int(float(args.secs) * 120)
	var clock := 0.0
	var worst_us := 0
	var queued := 0
	for i in n + 2400:
		if Time.get_ticks_msec() > 62000: # Leave time to report before the runner stops us.
			break
		await get_tree().physics_frame
		if i < 1200:
			OS.delay_msec(2)
		clock += 1.0 / 120.0
		traffic.now = clock
		traffic.clock = clock
		if i % 60 == 0:
			var t := Time.get_ticks_usec()
			controls.get_controls(Game.car.global_position, 500.0)
			worst_us = maxi(worst_us, Time.get_ticks_usec() - t)
		if i < 2000:
			continue
		for v: TrafficVehicle in traffic.vehicles:
			var tr: TrafficTrack = v.track
			var old: TrafficTrack = was.get(v)
			if v.v < 0.3 and tr and tr.control and tr.control.kind == RoadControl.Kind.SIGNAL and tr.length - v.s < 12.0:
				queued += 1
			if old and tr != old and old.control and old.lane.next.has(tr.id):
				if old.control.kind != RoadControl.Kind.SIGNAL:
					on["stop sign"] += 1
				else:
					on[["green", "amber", "red"][old.control.state(traffic.clock)]] += 1
			was[v] = tr
	print("ROADSIGNS TRAFFIC %s: simulated %.0f s, vehicles %d, controls near %d, crossings %s, waiting vehicle-seconds %.0f, get_controls worst %d us, %s" % [args.city, clock, traffic.vehicles.size(), controls.get_controls(Game.car.global_position, 300.0).size(), on, queued / 120.0, worst_us, controls.stats])
	get_tree().quit()
