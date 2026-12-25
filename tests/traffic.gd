extends Node3D
## Headless: tools/run.sh cpu res://tests/traffic.tscn [-- --only=highway|grid|bump|player]
## The simulation is ticked by hand, so five minutes of traffic take a few seconds.
const DT := 1.0 / 60.0
const W := preload("res://tests/traffic_world.gd")
var traffic: Traffic
var world: Node3D
var fails := 0
var prev := {}
var only := ""

func _ready() -> void:
	seed(7)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--seed="): seed(int(a.trim_prefix("--seed=")))
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="): only = a.trim_prefix("--only=")
	Game.day_length_min = 0.0
	Game.traffic_density = 0.5
	Game.car = Car.new()
	Game.car.control_enabled = false
	Game.car.freeze = true
	add_child(Game.car)
	traffic = Traffic.new()
	add_child(traffic)
	traffic.manual_clock = true
	traffic.set_physics_process(false)
	traffic.set_process(false)
	_run.call_deferred()

func check(label: String, value: float, lo: float, hi: float) -> void:
	var good := value >= lo and value <= hi
	fails += 0 if good else 1
	print("%s %-38s %9.3f  [%.2f..%.2f]" % ["PASS" if good else "FAIL", label, value, lo, hi])

func use(kind: String, mirror := false) -> void:
	if world:
		remove_child(world)
		world.free()
	world = W.new()
	world.kind = kind
	world.mirror = mirror
	Game.world = world
	Game.origin_x = 0.0
	Game.origin_z = 0.0
	add_child(world)
	prev.clear()
	Game.car.global_transform = world.get_spawn()
	Game.car.linear_velocity = Vector3.ZERO
	Game.mode_changed.emit("test")

func parts(v: TrafficVehicle) -> Array:
	if v.slot2 < 0: return [[v.global_position, v.dir, v.length * 0.5 - 0.05, v.half_w - 0.05]]
	return [[v.front - v.dir * 1.5, v.dir, 2.85, v.half_w - 0.05], [v.tail + v.tdir * 3.25, v.tdir, 6.2, v.half_w - 0.05]]

func hits(a: Array, b: Array) -> bool:
	if absf(a[0].y - b[0].y) > 3.0: return false
	var g := Vector2(b[0].x - a[0].x, b[0].z - a[0].z)
	var af := Vector2(a[1].x, a[1].z).normalized()
	var bf := Vector2(b[1].x, b[1].z).normalized()
	var ar := af.orthogonal()
	var br := bf.orthogonal()
	for ax: Vector2 in [af, ar, bf, br]:
		if absf(g.dot(ax)) > absf(ax.dot(af)) * a[2] + absf(ax.dot(ar)) * a[3] + absf(ax.dot(bf)) * b[2] + absf(ax.dot(br)) * b[3]: return false
	return true

func overlaps(report := false) -> int:
	var n := 0
	var vs := traffic.vehicles
	for i in vs.size():
		var a := vs[i]
		for j in range(i + 1, vs.size()):
			var b := vs[j]
			var r := a.length + b.length
			if a.front.distance_squared_to(b.front) > r * r: continue
			for pa: Array in parts(a):
				for pb: Array in parts(b):
					if hits(pa, pb):
						n += 1
						if report: print("  overlap t=%.1f %s/%s tracks %d/%d s %.1f/%.1f v %.1f/%.1f off %.2f/%.2f ghost %s/%s holds %d/%d at %s" % [traffic.now, a.kind, b.kind, a.track.id, b.track.id, a.s, b.s, a.v, b.v, a.off, b.off, a.ghost != null, b.ghost != null, a.holds.size(), b.holds.size(), a.front])
	return n

## Checks motion tick by tick in bursts of a quarter second, to keep the run short.
func sample(i: int) -> float:
	if i % 45 >= 16:
		if not prev.is_empty(): prev.clear()
		return 0.0
	for v in traffic.vehicles: v.pose(traffic.now)
	return jump()

## Largest unexplained movement of any vehicle this tick.
func jump() -> float:
	var worst := 0.0
	var seen := {}
	for v in traffic.vehicles:
		seen[v] = v.front
		if prev.has(v):
			var e: float = v.front.distance_to(prev[v]) - v.v * DT
			if e > 0.15 and shown < 9:
				shown += 1
				print("  jump %.2f t=%.2f %s id %d s %.1f/%.1f v %.1f a %.1f off %.2f offv %.2f ghost %s push %.2f pd %.0f route %d" % [e, traffic.now, v.kind, v.track.id, v.s, v.track.length, v.v, v.a, v.off, v.offv, v.ghost != null, v.push, v.pd, v.route.size()])
				print("     was ", old.get(v))
			worst = maxf(worst, e)
		if only == "grid": old[v] = [traffic.now, v.track.id, v.s, v.t, v.v, v.off, v.offv, v.ghost.id if v.ghost else -1, v.lc_t]
	prev = seen
	return worst

## Lanes near the player as 3 m cells. Returns (no lane is open at some cross-section, no weaving path exists).
func blocked() -> Vector2i:
	const CELL := 3.0
	const CELLS := 100
	var used: Array[PackedByteArray] = []
	for k in 4:
		var row := PackedByteArray()
		row.resize(CELLS)
		used.append(row)
	var p := along(Game.car.global_position).x
	for v in traffic.vehicles:
		if v.track.id % 16 < 4 and v.pd < 150.0: nearby[v.track.id % 16] += 1
	for v in traffic.vehicles:
		var k: int = v.track.id % 16
		if k > 3: continue
		var x := wrapf(place(v) - p + 150.0, 0.0, world.centre.size() * world.step_len)
		var ks := [k]
		if v.ghost: ks.append(v.ghost.id % 16)
		for q: int in ks:
			for c in range(maxi(0, floori((x - v.back - 2.0) / CELL)), mini(CELLS, ceili((x + v.overhang + 2.0) / CELL))): used[q][c] = 1
	var open := [true, true, true, true]
	var wall := 0
	for c in CELLS:
		if used[0][c] and used[1][c] and used[2][c] and used[3][c]: wall = 1
		for k in 4: open[k] = open[k] and not used[k][c]
		# Moving over needs both lanes clear for 9 m, plus the 2 m of margin already in the cells.
		for pass_n in 2:
			for k in 4:
				if open[k]: continue
				for o: int in [k - 1, k + 1]:
					if o < 0 or o > 3 or not open[o]: continue
					var free := true
					for q in range(maxi(0, c - 2), c + 1): free = free and not used[k][q] and not used[o][q]
					if free: open[k] = true
		if not open.has(true): return Vector2i(wall, 1)
	return Vector2i(wall, 0)

func place(v: TrafficVehicle) -> float:
	return (v.track.id / 16 + (v.s + v.v * (traffic.now - v.t)) / v.track.length) * W.CHUNK * world.step_len

var hint := 0
var old := {}
var nearby := [0, 0, 0, 0]
var shown := 0
func along(p: Vector3) -> Vector2:
	var n: int = world.centre.size()
	var best := hint
	var bd := INF
	for q in range(-12, 13):
		var i := posmod(hint + q, n)
		var d: float = p.distance_squared_to(world.centre[i])
		if d < bd: bd = d; best = i
	hint = best
	return Vector2(best * world.step_len, (p - world.centre[best]).dot(world.right[best]))

func at_highway(s: float, lat: float) -> Transform3D:
	var n: int = world.centre.size()
	var q := fposmod(s / world.step_len, n)
	var i := int(q)
	var c: Vector3 = world.centre[i].lerp(world.centre[(i + 1) % n], q - i)
	var r: Vector3 = world.right[i].lerp(world.right[(i + 1) % n], q - i).normalized()
	return Transform3D(Basis.looking_at(Vector3(r.z, 0, -r.x)), c + r * lat)

func recentre() -> void:
	var p := Game.car.global_position
	var o := Vector3(-roundf(p.x), 0, -roundf(p.z))
	Game.origin_x -= o.x
	Game.origin_z -= o.z
	Game.car.global_position += o
	world.shift_origin(o)
	Game.origin_shifted.emit(o)
	for v: TrafficVehicle in prev: prev[v] += o

## Simulated time outruns the worker thread, so wait for it as real time would.
func step() -> void:
	traffic.tick(DT)
	# Stands in for drawing, which is what keeps poses fresh in the game.
	stepped += 1
	if stepped % 6 == 0:
		for v in traffic.vehicles: v.pose(traffic.now)
	while traffic._task >= 0 and not WorkerThreadPool.is_task_completed(traffic._task):
		OS.delay_usec(50)
		waited += 50

var waited := 0
var stepped := 0
func lanes_arrive() -> void:
	for i in 200:
		step()

func _run() -> void:
	if only in ["", "highway"]: _soak_highway()
	if only in ["", "grid"]: _soak_grid()
	if only in ["", "player"]: _threading()
	if only in ["", "builder"]: _builder()
	if only in ["", "manners"]: _manners()
	if only in ["", "density"]: _density()
	if only in ["", "bump"]: await _bump()
	print("TRAFFIC ", "OK" if fails == 0 else "%d FAILED" % fails)
	traffic.clear()
	get_tree().quit(fails)

func _soak_highway() -> void:
	use("highway")
	var car := Game.car
	var s := 80.0
	hint = 20
	lanes_arrive()
	var over := 0
	var worst := 0.0
	var walls := 0
	var tight := 0
	var checks := 0
	var run := 0
	var longest := 0
	var sum := 0.0
	var most := 0
	var changes := 0
	var was := {}
	traffic.stats.step_us = 0.0
	traffic.stats.ticks = 0
	for i in 300 * 60:
		# The player ambles along on the shoulder at varying speed so that the traffic keeps recycling.
		var pv := 20.0 + 18.0 * sin(i / 60.0 * 0.05)
		s += pv * DT
		car.global_transform = at_highway(s, 18.4)
		car.linear_velocity = -car.global_basis.z * pv
		step()
		if i % 4500 == 2000: recentre()
		worst = maxf(worst, sample(i))
		if i % 45 == 0 or i % 45 == 15:
			var o := overlaps(over < 6)
			over += o
			sum += traffic.vehicles.size()
			most = maxi(most, traffic.vehicles.size())
			checks += 1
			var bl := blocked()
			walls += bl.x
			tight += bl.y
			run = run + 1 if bl.x else 0
			longest = maxi(longest, run)
			for v in traffic.vehicles:
				if v.ghost and not was.has(v): changes += 1; was[v] = true
				elif v.ghost == null: was.erase(v)
	check("highway overlaps", over, 0, 0)
	check("highway largest jump m", worst, -1, 0.12)
	check("highway vehicles", sum / checks, 60, 150)
	check("side-by-side wall within 150 m, share", float(walls) / checks, 0.0, 0.02)
	check("longest such wall s", longest * 0.375, 0.0, 4.0)
	print("  no 15 m wide weave within 150 m, share of time %.2f" % (float(tight) / checks))
	check("highway lane changes", changes, 40, 4000)
	print("  per km by lane ", nearby.map(func(q: int) -> float: return snappedf(q / 0.3 / checks, 0.1)))
	print("  tick %.0f us, peak %d vehicles" % [traffic.stats.step_us / traffic.stats.ticks, most])

func _soak_grid() -> void:
	use("grid")
	var car := Game.car
	Game.traffic_density = 0.7
	traffic.debug = OS.get_cmdline_user_args().has("--debug")
	car.global_position = Vector3(50, 0, 50)
	lanes_arrive()
	print("  lane build waits %d us" % waited)
	print("  tracks %d of %d, target %d, cars %d" % [traffic.tracks.size(), world.lanes.size(), traffic.target, traffic.vehicles.size()])
	var over := 0
	var worst := 0.0
	var stuck := 0.0
	var sum := 0.0
	var speed := 0.0
	var checks := 0
	traffic.stats.step_us = 0.0
	traffic.stats.ticks = 0
	var where := {}
	var ran := 0
	var greens := 0
	var rolled := 0
	var slowest := {}
	for i in 300 * 60:
		car.rotation.y = i * 0.0005
		step()
		for v in traffic.vehicles:
			var c := v.track.control
			var was: RoadControl = where.get(v)
			if was and was != c and (v.track.length < 45.0 or c == null):
				if was.kind == RoadControl.Kind.SIGNAL:
					# Red for under a second and a half is somebody clearing late amber.
					if was.state(traffic.now) == RoadControl.RED and was.state(traffic.now - 1.5) == RoadControl.RED:
						ran += 1
						if ran < 5: print("  ran red: %s v %.1f a %.1f track %d s %.1f" % [v.kind, v.v, v.a, v.track.id, v.s])
					greens += 1
				elif was.kind == RoadControl.Kind.STOP and slowest.get(v, 9.0) > 0.5: rolled += 1
			if was != c: slowest[v] = 99.0
			slowest[v] = minf(slowest.get(v, 99.0), v.v)
			where[v] = c
		worst = maxf(worst, sample(i))
		if i % 45 == 0 or i % 45 == 15:
			over += overlaps(over < 8)
			for v in traffic.vehicles:
				stuck = maxf(stuck, v.stuck)
				if v.stuck > 25.0 and int(v.stuck * 2) % 20 == 0 and shown < 30:
					shown += 1
					var z: String = ""
					for q in v.track.zones: z += " %.0f-%.0f>%d:%d" % [q.z0, q.z1, q.other.track.id, q.other.holds]
					var why := ""
					if not v.route.is_empty():
						for q in v.route[0].zones:
							var o := q.other
							why += " %d:h%d%s%s" % [o.track.id, o.holds, "A%.0f" % (traffic.now - o.since) if traffic.now - o.asked < 0.4 else "", "c%d" % o.track.cars.size() if o.track.cars.size() else ""]
					z += " kind %s state %d halted %s why %s" % [v.track.control.kind if v.track.control else -1, v.track.control.state(traffic.now) if v.track.control else -1, v.halted != null, why]
					print("  stuck %.0f %s id %d s %.1f/%.1f lead %s gap %.1f refused %.1f holds %d pd %.0f route %s z%s" % [v.stuck, v.kind, v.track.id, v.s, v.track.length, "%d@%d s%.1f st%.0f" % [v.lead.track.id, v.lead.type, v.lead.s, v.lead.stuck] if v.lead else "-", v.lead_gap, traffic.now - v.refused, v.holds.size(), v.pd, v.route.map(func(r: TrafficTrack) -> int: return r.id), z])
				speed += v.v / maxi(traffic.vehicles.size(), 1)
			sum += traffic.vehicles.size()
			checks += 1
	check("grid overlaps", over, 0, 0)
	check("grid largest jump m", worst, -1, 0.12)
	check("grid vehicles", sum / checks, 50, 150)
	check("lights obeyed, crossings", greens, 100, 9999)
	check("ran a red", ran, 0, 0)
	check("rolled a stop sign", rolled, 0, 0)
	check("grid longest standstill s", stuck, 0, 45)
	check("grid mean speed m/s", speed / checks, 3.0, 14.0)
	print("  tick %.0f us" % (traffic.stats.step_us / traffic.stats.ticks))
	# Parked across a street: things must keep moving elsewhere and nobody drives into us.
	car.rotation.y = 0.0
	car.global_position = Vector3(3.5, 0, 50)
	car.linear_velocity = Vector3.ZERO
	var touched := 0
	var me := func() -> Array: return [car.global_position, -car.global_basis.z, 2.1, 0.86]
	for i in 60 * 60:
		step()
		for v in traffic.vehicles: v.pose(traffic.now)
		if i > 600 and i % 10 == 0:
			for v in traffic.vehicles:
				if v.front.distance_squared_to(car.global_position) < 500.0:
					for p: Array in parts(v): touched += 1 if hits(p, me.call()) else 0
	check("parked player gets hit", touched, 0, 0)
	Game.traffic_density = 0.5

## A simple driver at 200 km/h: aims for the lane with the longest run, brakes only when boxed in.
func _threading() -> void:
	use("highway")
	hint = 20
	var car := Game.car
	var s := 80.0
	var lat := 5.5
	var latv := 0.0
	var v := 40.0
	var aim := 1
	lanes_arrive()
	var bumps := 0
	var loop: float = world.centre.size() * world.step_len
	var passes := 0
	var held := 0.0
	var worst_held := 0.0
	var signals := [0]
	var on_pass := func(_a: TrafficVehicle, _b: float, _c: float) -> void: signals[0] += 1
	traffic.near_pass.connect(on_pass)
	var start := s
	var last := {}
	var ticks := 180 * 60
	for i in ticks:
		if i % 6 == 0:
			var free := [160.0, 160.0, 160.0, 160.0]
			var side := [true, true, true, true]
			var ahead := 200.0
			var av := 99.0
			for o in traffic.vehicles:
				var k: int = o.track.id % 16
				if k > 3 or o.pd > 260.0: continue
				var x := wrapf(place(o) - s, -loop * 0.5, loop * 0.5)
				var ol := W.MEDIAN + W.LW * (k + 0.5) + o.off
				for q in 4:
					var ql := W.MEDIAN + W.LW * (q + 0.5)
					# Anyone could see an indicator, so count the lane they are heading for too.
					if absf(ol - ql) > o.half_w + 1.3 and q != k and not (o.lc_go > 0.0 and q == k + o.lc_dir): continue
					if x - o.back > 2.0: free[q] = minf(free[q], x - o.back)
					if x + o.overhang > -4.0 and x - o.back < 4.0 + maxf(v - o.v, 0.0) * 0.9: side[q] = false
				if x > 0.0 and absf(ol - lat) < o.half_w + 1.15 and x - o.back - 2.2 < ahead:
					ahead = x - o.back - 2.2
					av = o.v
			var cur := clampi(roundi((lat - W.MEDIAN) / W.LW - 0.5), 0, 3)
			var best := -INF
			for q in 4:
				var open := true
				for m in range(mini(q, cur), maxi(q, cur) + 1): open = open and (m == cur or side[m])
				var score: float = free[q] - 9.0 * absi(q - cur) - (0.0 if q == aim else 6.0)
				if open and score > best: best = score; aim = q
			var closing := maxf(v - av, 0.0)
			if ahead < closing * closing / 14.0 + 7.0: v = maxf(v - 0.9, minf(av, v))
			else: v = minf(v + 0.55, 55.6)
			if ahead < 3.0: v = maxf(v - 0.9, 15.0)
		var goal := W.MEDIAN + W.LW * (aim + 0.5)
		latv = move_toward(latv, clampf((goal - lat) * 2.6, -6.5, 6.5), 16.0 * DT)
		lat += latv * DT
		s += v * DT
		held = held + DT if v < 33.0 else 0.0
		if i > 600: worst_held = maxf(worst_held, held)
		car.global_transform = at_highway(s, lat)
		car.linear_velocity = -car.global_basis.z * v + car.global_basis.x * latv
		step()
		traffic.draw(traffic.now)
		traffic._frame += 1
		if i % 5000 == 2500: recentre()
		var me := [car.global_position, -car.global_basis.z, 2.1, 0.86]
		for o in traffic.vehicles:
			if o.pd > 30.0: continue
			o.pose(traffic.now)
			for p: Array in parts(o):
				if hits(p, me) and not (last.has(o) and traffic.now - last[o] < 1.0):
					bumps += 1
					last[o] = traffic.now
					print("  touched %s at %.0f s, us %.0f lat %.1f aim %d, them %.0f off %.2f k %d lc %s" % [o.kind, i * DT, v, lat, aim, o.v, o.off, o.track.id % 16, o.ghost != null])
	traffic.near_pass.disconnect(on_pass)
	check("200 km/h mean speed km/h", (s - start) / (ticks * DT) * 3.6, 145, 201)
	check("longest held under 120 km/h, s", worst_held, 0, 12)
	check("200 km/h touches in 3 min", bumps, 0, 1)
	check("near passes heard", signals[0], 30, 2000)

## Lanes that come, go, repeat, change length under the same id and point at lanes nobody has loaded.
func _builder() -> void:
	var b: RefCounted = load("res://src/traffic/track_builder.gd").new()
	var live := {}
	var off := Vector3.ZERO
	var stale := 0
	for turn in 60:
		var gone: Array[TrafficTrack] = []
		for id: int in live.keys():
			if randf() < 0.4:
				gone.append(live[id])
				live.erase(id)
		var fresh: Array[Lane] = []
		var pts: Array[PackedVector3Array] = []
		var nexts: Array[Array] = []
		for n in 24:
			var l := Lane.new()
			l.id = randi() % 12
			var along := randi() % 2 == 0
			var p := Vector3(randf_range(-90, 90), 0, randf_range(-90, 90)) + off
			l.points = PackedVector3Array([p, p + (Vector3.RIGHT if along else Vector3.BACK) * randf_range(3, 700)])
			l.next = [900 + n, randi() % 12]
			l.left = 5000 + n
			l.right = randi() % 12
			fresh.append(l)
			pts.append(l.points)
			nexts.append(l.next)
		b.run(fresh, pts, nexts, gone, -off.x, -off.z)
		for t: TrafficTrack in b.made: live[t.id] = t
		var filed := 0
		for c: Vector2i in b.grid: filed += b.grid[c].size() / 2
		var want := 0
		for id: int in live: want += live[id].last + 1
		stale += absi(filed - want)
		var move := Vector3(randf_range(-3000, 3000), 0, randf_range(-3000, 3000))
		off += move
		for id: int in live: live[id].shift(move)
	check("builder stale or missing segments", stale, 0, 0)

## Parked in a live lane; running a red across a busy junction; driving on the left.
func _manners() -> void:
	use("highway")
	hint = 20
	var car := Game.car
	car.global_transform = at_highway(200.0, 9.0)
	lanes_arrive()
	var touched := 0
	var went_by := {}
	var stopped := 0.0
	var me := [car.global_position, -car.global_basis.z, 2.1, 0.86]
	for i in 90 * 60:
		step()
		if i % 6 or i < 600: continue
		for v in traffic.vehicles:
			if v.pd > 60.0 or v.track.id % 16 > 3: continue
			v.pose(traffic.now)
			for p: Array in parts(v): touched += 1 if hits(p, me) else 0
			var x := (v.front - car.global_position).dot(-car.global_basis.z)
			if x > 15.0: went_by[v] = true
			stopped = maxf(stopped, v.stuck)
			if v.stuck > 30.0 and int(v.stuck * 10) % 100 == 0: print("   waiting %s k%d x %.1f off %.2f bias %.2f gst %s lc %d go %.1f lead %s gap %.1f v %.2f a %.2f can %s %s" % [v.kind, v.track.id % 16, x, v.off, v.bias, v.ghost != null, v.lc_dir, v.lc_go, ("P%.1f" % v.lead.off if v.lead.is_player else "c") if v.lead else "-", v.lead_gap, v.v, v.a, v._can_change(-1, traffic.now), v._can_change(1, traffic.now)])
	check("parked on the highway, touched", touched, 0, 0)
	check("parked on the highway, passed by", went_by.size(), 15, 999)
	check("parked, longest anyone waits s", stopped, 0, 45)
	use("grid")
	Game.traffic_density = 0.8
	car.global_transform = Transform3D(Basis.IDENTITY, Vector3(1.75, 0, 80))
	lanes_arrive()
	touched = 0
	var runs := 0
	# Straight up the middle street at 60 km/h, ignoring everything, again and again.
	for lap in 8:
		for i in 11 * 60:
			var z := 290.0 - i * DT * 17.0
			if i == 0:
				for v in traffic.vehicles.duplicate():
					if v.front.distance_to(Vector3(1.75, 0, z)) < 60.0: traffic._remove(v)
			car.global_position = Vector3(1.75, 0, z)
			car.linear_velocity = Vector3(0, 0, -17.0)
			step()
			me[0] = car.global_position
			me[1] = Vector3.FORWARD
			if i % 6: continue
			for v in traffic.vehicles:
				if v.pd > 25.0 or absf(v.dir.x) < 0.7: continue
				v.pose(traffic.now)
				# Only those who hit us broadside count; we are the ones who rear-end queues.
				for p: Array in parts(v): touched += 1 if hits(p, me) and v.v > 3.0 else 0
		runs += 1
	check("ran every light 8 times, struck", touched, 0, 4)
	Game.traffic_density = 0.5
	use("highway", true)
	car.global_transform = at_highway(80.0, 5.5)
	car.global_position.x *= -1.0
	car.linear_velocity = Vector3.ZERO
	for i in 1200: step()
	check("left-hand traffic recognised", traffic.slow_side, -1, -1)
	use("highway")
	for i in 1200: step()
	check("right-hand traffic recognised", traffic.slow_side, 1, 1)

func _density() -> void:
	use("highway")
	lanes_arrive()
	for i in 600: step()
	var mid := traffic.vehicles.size()
	Game.traffic_density = 1.0
	for i in 60 * 60: step()
	check("density 1 vs 0.5", float(traffic.vehicles.size()) / mid, 1.2, 3.0)
	Game.traffic_density = 0.0
	for i in 300: step()
	check("density 0", traffic.vehicles.size(), 0, 0)
	Game.traffic_density = 0.5
	use("none")
	for i in 100: step()
	check("no lanes", traffic.vehicles.size(), 0, 0)

## Real physics: rear-end a car, then sideswipe one. Both must keep rolling.
func _bump() -> void:
	use("highway")
	hint = 20
	lanes_arrive()
	traffic.set_physics_process(true)
	traffic.set_process(true)
	for i in 60: await get_tree().physics_frame
	var car := Game.car
	car.freeze = false
	for mode in 2:
		var o: TrafficVehicle = null
		for i in 1200:
			await get_tree().physics_frame
			for v in traffic.vehicles:
				var room: bool = v.length < 5.0 and v.track.id % 16 == (1 if mode == 0 else 2) and v.ghost == null and v.lead_gap > 60.0
				if room:
					traffic.scan(v.track, v.s, v, traffic.now)
					room = traffic.behind_gap > 30.0
				if room and mode == 1: room = traffic.occupied_lanes(v.track, v.s, 14.0, v) == 0
				if room: o = v; break
			if o: break
		if o == null:
			check("found somebody to bump", 0, 1, 1)
			return
		var r := Vector3(-o.dir.z, 0, o.dir.x)
		car.place(Transform3D(Basis.looking_at(o.dir), o.global_position - (o.dir * 14.0 if mode == 0 else r * 3.2)))
		car.linear_velocity = o.dir * (o.v + (18.0 if mode == 0 else 0.5)) + (Vector3.ZERO if mode == 0 else r * 6.0)
		var before := car.linear_velocity.length()
		var theirs := o.v
		var most := 0.0
		var spin := 0.0
		var hop := 0.0
		for i in 240:
			await get_tree().physics_frame
			if only == "bump" and i % 4 == 0 and i > 60 and i < 120: print("   %d car %s v %.1f y %.2f  them v %.1f gap %.1f side %.1f near %s hit %.2f push %.2f" % [i, car.global_position, car.linear_velocity.length(), car.global_position.y - o.global_position.y, o.v, (o.global_position - car.global_position).dot(o.dir), (o.global_position - car.global_position).dot(r), o.nearby, traffic.now - o.hit_t, o.push])
			most = maxf(most, o.v)
			spin = maxf(spin, absf(car.angular_velocity.y))
			hop = maxf(hop, absf(car.angular_velocity.x) + absf(car.angular_velocity.z))
		var label := "rear-end" if mode == 0 else "sideswipe"
		check(label + " made contact", traffic.now - o.hit_t, 0, 2.1)
		check(label + " player keeps speed", car.linear_velocity.length() / before, 0.55, 1.1)
		check(label + " they keep speed", o.v / theirs, 0.6, 1.6)
		check(label + " yaw rate", spin, 0, 1.2)
		check(label + " tumble", hop, 0, 1.0)
		for i in 600: await get_tree().physics_frame
		check(label + " back in lane m", absf(o.push) + (absf(o.off) if o.ghost == null else 0.0), 0, 0.7)
