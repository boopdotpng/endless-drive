class_name Autopilot extends Node
## Drives Game.car along the world's lanes, unhurried, and slides the corners that invite it.
## Any driving input hands the car straight back.

signal changed(on: bool)

const STEP := 3.0           ## Path point spacing, metres.
const AHEAD := 360.0        ## Path kept ahead of the car.
const EASE := 1.62          ## Ambitious cruise speed relative to the lane's own (~1.33x faster).
const STRAIGHT_BOOST := 1.12 ## Extra open-straight/highway swagger multiplier.
const LAT := 6.0            ## Bold cornering acceleration, m/s2.
const DECEL := 5.8          ## Confident late braking into hairpins with clean apex control.

enum {GRIP, ENTRY, SLIDE, EXIT}

var active := false
var state := GRIP
var lead_time := 0.2        ## Seconds before the bend to flick in.
var line_gain := 0.22      ## Steering per metre off line while sliding.
var drifts := 0
var path := PackedVector3Array()
var at := 0                 ## Path index nearest the car.
var cross_track := 0.0

var _lanes := {}
var _lane_id := -1          ## Last lane appended to the path.
var _marks: Array[Vector2i] = [] ## (path index where the lane starts, lane id).
var _poll := 0.0
var _t := 0.0
var _side := 1.0
var _shift := 0.0           ## Sideways offset still to blend out after a lane change.
var _shift_from := 0.0
var _shift_t := 1.0
var _cool := 0.0
var _stuck := 0.0
var _controls: Array[RoadControl] = []
var _limit := 99.0          ## Speed allowed by whatever is ahead.
var _rng := RandomNumberGenerator.new()
var _traffic_node: Node
var _car_vis: CarVisual
var _boost_t := 0.0         ## Brief throttle burst while overtaking / weaving past traffic.
var _flash_cool := 0.0      ## Cooldown between cheeky high-beam flashes at slow cars.
var _sig_hold := 0.0        ## Minimum hold time for lane-change / turn indicator.
var _sig_dir := 0           ## Current autopilot-commanded signal (-1 left, 0 off, +1 right).
var _weave_off := 0.0       ## Temporary lateral overtake offset on single-lane/wide roads.
var _weave_target := 0.0
var _weave_timer := 0.0

func _ready() -> void:
	Game.origin_shifted.connect(_on_shift)
	Game.mode_changed.connect(func(_m: String) -> void: _forget())
	Game.car_reset.connect(_forget)

func set_active(on: bool) -> void:
	if on == active:
		return
	active = on
	state = GRIP
	_forget()
	if not on:
		_set_signal(0, 0.0)
	var car := Game.car
	car.control_enabled = not on
	car.throttle = 0.0
	car.brake = 0.0
	car.handbrake = 0.0
	changed.emit(on)

func _on_shift(o: Vector3) -> void:
	for i in path.size():
		path[i] += o
	_lanes.clear()
	_poll = 0.0

func _forget() -> void:
	path.clear()
	_marks.clear()
	_lanes.clear()
	_lane_id = -1
	at = 0
	_poll = 0.0
	_stuck = 0.0
	_shift = 0.0
	_weave_off = 0.0
	_weave_target = 0.0
	_weave_timer = 0.0
	_boost_t = 0.0
	if _sig_dir != 0:
		_set_signal(0, 0.0)

func _get_visual() -> CarVisual:
	var car := Game.car
	if not is_instance_valid(car):
		_car_vis = null
		return null
	if not is_instance_valid(_car_vis) or _car_vis.get_parent() != car:
		_car_vis = null
		for c in car.get_children():
			if c is CarVisual:
				_car_vis = c
				break
	return _car_vis

func _get_traffic() -> Node:
	if not is_instance_valid(_traffic_node) and get_parent() != null:
		_traffic_node = get_parent().get_node_or_null("traffic")
	return _traffic_node

func _set_signal(dir: int, hold := 1.6) -> void:
	_sig_dir = clampi(dir, -1, 1)
	_sig_hold = hold if _sig_dir != 0 else 0.0
	var vis := _get_visual()
	if vis != null:
		vis.set_signal(_sig_dir)

func _process(_dt: float) -> void:
	if (not Game.menu_open and Input.is_action_just_pressed("auto")):
		set_active(not active)
	elif active and not Game.car.freeze:
		for a: StringName in [&"throttle", &"brake", &"steer_left", &"steer_right", &"handbrake"]:
			if Input.get_action_strength(a) > 0.35:
				set_active(false)
				return

func _physics_process(dt: float) -> void:
	var car := Game.car
	if not active or car == null or car.freeze or Game.world == null:
		return
	_poll -= dt
	if _poll <= 0.0:
		_poll = 0.4
		_lanes.clear()
		for l in Game.world.get_lanes(car.global_position, AHEAD + 60.0):
			_lanes[l.id] = l
		_controls = Game.world.get_controls(car.global_position, 160.0)
	if path.size() < 4 and not _join():
		car.throttle = 0.0
		car.brake = 0.4
		_check_stuck(dt)
		return
	_extend()
	_locate()
	if path.size() > 3:
		_traffic(dt)
	if path.size() > 3:       ## Either step may have dropped the path; rejoin next tick.
		_drive(dt)
	_check_stuck(dt)

# --- path ---

func _join() -> bool:
	var car := Game.car
	var p := car.global_position
	var fwd := -car.global_basis.z
	var best := 1e9
	var lane: Lane
	var from := 0
	for l: Lane in _lanes.values():
		for i in l.points.size() - 1:
			var d := p.distance_to(l.points[i]) + 14.0 * (1.0 - fwd.dot((l.points[i + 1] - l.points[i]).normalized()))
			if d < best:
				best = d
				lane = l
				from = i
	if lane == null or best > 60.0:
		return false
	path.clear()
	_marks.clear()
	at = 0
	_append(lane, from)
	_extend()                 ## Joining near a lane end needs the next lane too.
	return path.size() > 3

func _append(l: Lane, from := 0) -> void:
	var start := path.size()
	_marks.append(Vector2i(start, l.id))
	_lane_id = l.id
	var last := path[start - 1] if start > 0 else l.points[from]
	if start == 0:
		path.append(last)
	for i in range(from, l.points.size()):
		var q := l.points[i]
		while last.distance_to(q) >= STEP:
			last = last.move_toward(q, STEP)
			path.append(last)
	# Round off the joint so junction corners become drivable arcs.
	if start > 0:
		for pass_i in 10:
			for i in range(maxi(start - 5, at + 6), mini(start + 5, path.size() - 1)):
				path[i] = path[i].lerp((path[i - 1] + path[i + 1]) * 0.5, 0.6)

func _extend() -> void:
	var guard := 0
	while (path.size() - at) * STEP < AHEAD and guard < 12:
		guard += 1
		var l: Lane = _lanes.get(_lane_id)
		if l == null or l.next.is_empty():
			return
		var pick: Array[Lane] = []
		for id in l.next:
			if _lanes.has(id):
				pick.append(_lanes[id])
		if pick.is_empty():
			return
		_append(pick[_rng.randi() % pick.size()])
	if at > 200:
		var cut := at - 40
		path = path.slice(cut)
		at -= cut
		for i in range(_marks.size() - 1, -1, -1):
			_marks[i].x -= cut
			if i + 1 < _marks.size() and _marks[i + 1].x <= 0:
				_marks.remove_at(i)

func _locate() -> void:
	var p := Game.car.global_position
	var best := 1e9
	var from := at
	for i in range(maxi(from - 3, 0), mini(from + 14, path.size())):
		var d := path[i].distance_squared_to(p)
		if d < best:
			best = d
			at = i
	var i := clampi(at, 0, path.size() - 2)
	var dir := (path[i + 1] - path[i]).normalized()
	cross_track = (p - path[i]).dot(dir.cross(Vector3.UP).normalized()) - (_shift + _weave_off)
	if absf(cross_track) > 14.0:
		_forget()

func _dir(i: int) -> Vector3:
	if path.size() < 3:
		return Vector3.FORWARD
	i = clampi(i, 1, path.size() - 2)
	return (path[i + 1] - path[i - 1]).normalized()

## Signed curvature over a few points, + is a right turn.
func _bend(i: int) -> float:
	var a := _dir(i - 2)
	var b := _dir(i + 2)
	return -atan2(a.cross(b).y, a.dot(b)) / (4.0 * STEP)

func _lane_here() -> Lane:
	var id := -1
	for m in _marks:
		if m.x <= at + 3:
			id = m.y
	return _lanes.get(id)

# --- traffic ---

func _blocked(centre: Vector3, dir: Vector3, length: float) -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2.3, 1.2, length)
	q.shape = box
	q.transform = Transform3D(Basis.looking_at(dir), centre + Vector3.UP * 0.9)
	q.collision_mask = 4
	return not Game.car.get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()

func _traffic(dt: float) -> void:
	_cool = maxf(_cool - dt, 0.0)
	_boost_t = maxf(_boost_t - dt, 0.0)
	_flash_cool = maxf(_flash_cool - dt, 0.0)
	if _shift_t < 1.0:
		_shift_t = minf(_shift_t + dt / 1.45, 1.0)
		_shift = _shift_from * (1.0 - smoothstep(0.0, 1.0, _shift_t))
	if _weave_timer > 0.0:
		_weave_timer = maxf(_weave_timer - dt, 0.0)
		if _weave_timer <= 0.0:
			_weave_target = 0.0
	_weave_off = move_toward(_weave_off, _weave_target, dt * 3.2)
	_update_turn_signals(dt)
	if Engine.get_physics_frames() % 6 != 0:
		return
	var car := Game.car
	var v := maxf(car.speed, 0.0)
	var gap := 1e3
	var ahead_speed := 99.0
	var lat_now := _shift + _weave_off
	# Proactive scan of Traffic.vehicles within 55 m along our path for early overtaking & flashing.
	var tr := _get_traffic()
	if tr != null and "vehicles" in tr:
		var fwd := _dir(at)
		var rgt := _right(at)
		var p := car.global_position
		for tv in tr.vehicles:
			if tv.is_player:
				continue
			var rel: Vector3 = tv.global_position - p
			if absf(rel.y) > 4.0:
				continue
			var along := rel.dot(fwd)
			if along < 3.0 or along > 58.0:
				continue
			var idx := mini(at + int(along / STEP), path.size() - 1)
			var path_pt := path[idx] + _right(idx) * lat_now
			var side_d: float = (tv.global_position - path_pt).dot(_right(idx))
			if absf(side_d) < 1.85:
				var d_bumper := maxf(along - tv.length * 0.5 - car.spec.length * 0.5, 1.0)
				if d_bumper < gap:
					gap = d_bumper
					ahead_speed = tv.velocity.dot(_dir(idx))
	# Physics collider fallback for exact close-range safety.
	var reach := clampf(v * 2.2, 12.0, 75.0)
	var d := 5.5
	while d < reach:
		var i := at + int(d / STEP)
		if i >= path.size() - 1:
			break
		if _blocked(path[i] + _right(i) * lat_now, _dir(i), 5.5):
			gap = minf(gap, d)
			break
		d += 5.5
	if gap > 900.0:
		_limit = move_toward(_limit, 99.0, 5.0)
		return
	# Cheeky high-beam flash when closing fast on a slower car ahead.
	if _flash_cool <= 0.0 and gap < 44.0 and (v - ahead_speed > 5.0 or (ahead_speed > 90.0 and v > 18.0 and gap < 28.0)):
		var vis := _get_visual()
		if vis != null:
			vis.flash_highbeam(0.32)
			_flash_cool = _rng.randf_range(4.5, 7.5)
	if _cool <= 0.0 and state == GRIP and _change_lane(v):
		return
	# Tighter, more assertive following headway when boxed in, ready to pounce into the first gap.
	var safe_v := maxf(ahead_speed, 0.0) if ahead_speed < 90.0 else 0.0
	_limit = clampf(safe_v * 0.65 + (gap - 6.0) / 1.15, 0.0, 99.0)

func _update_turn_signals(dt: float) -> void:
	if _sig_hold > 0.0:
		_sig_hold = maxf(_sig_hold - dt, 0.0)
		if _sig_hold <= 0.0 and _shift_t >= 0.85 and absf(_weave_off) < 0.35:
			_set_signal(0, 0.0)
		return
	if path.size() < 14:
		return
	# Scan ahead 18..48 m for a sharp left/right turn or junction bend and signal into it.
	var turn_sum := 0.0
	var peak_k := 0.0
	var peak_dir := 0
	var start_i := mini(at + 5, path.size() - 4)
	var end_i := mini(at + 16, path.size() - 4)
	for i in range(start_i, end_i):
		var k := _bend(i)
		turn_sum += k * STEP
		if absf(k) > peak_k:
			peak_k = absf(k)
			peak_dir = 1 if k > 0.0 else -1
	var near_k := absf(_bend(mini(at + 3, path.size() - 4)))
	if absf(turn_sum) > 0.52 or peak_k > 0.028:
		var want_dir := 1 if turn_sum > 0.0 else -1
		if peak_dir != 0 and absf(turn_sum) < 0.25:
			want_dir = peak_dir
		if want_dir != _sig_dir:
			_set_signal(want_dir, 1.2)
	elif _sig_dir != 0 and near_k < 0.012 and _shift_t >= 0.9:
		_set_signal(0, 0.0)

func _right(i: int) -> Vector3:
	return _dir(i).cross(Vector3.UP).normalized()

func _lane_clear_for_weave(pt: Vector3, dir: Vector3, v: float) -> bool:
	if _blocked(pt + dir * v * 0.38, dir, 11.5 + v * 0.90):
		return false
	var tr := _get_traffic()
	if tr != null and "vehicles" in tr:
		var rgt := dir.cross(Vector3.UP).normalized()
		for tv in tr.vehicles:
			if tv.is_player:
				continue
			var rel: Vector3 = tv.global_position - pt
			if absf(rel.y) > 3.5:
				continue
			var along := rel.dot(dir)
			var side := absf(rel.dot(rgt))
			if side < 2.2 and along > -9.0 and along < 16.0 + v * 0.85:
				return false
	return true

func _change_lane(v: float) -> bool:
	var here := _lane_here()
	if here == null:
		return false
	var p := Game.car.global_position
	var candidates: Array[Array] = [[here.left, -1], [here.right, 1]]
	# Prefer overtaking on the fast side first, but gladly weave either way into an open gap.
	if _rng.randf() < 0.30:
		candidates.reverse()
	for pair: Array in candidates:
		var id: int = pair[0]
		var sig_dir: int = pair[1]
		var l: Lane = _lanes.get(id)
		if l == null or l.points.size() < 2:
			continue
		var from := 0
		for i in l.points.size():
			if l.points[i].distance_squared_to(p) < l.points[from].distance_squared_to(p):
				from = i
		var dir := (l.points[mini(from + 1, l.points.size() - 1)] - l.points[maxi(from - 1, 0)]).normalized()
		if not _lane_clear_for_weave(l.points[from], dir, v):
			continue
		path.clear()
		_marks.clear()
		at = 0
		_append(l, from)
		if path.size() < 4:
			_extend()
		if path.size() < 4:
			_forget()
			return false
		_shift = 0.0
		_weave_off = 0.0
		_weave_target = 0.0
		_weave_timer = 0.0
		_locate()
		_shift = cross_track
		_shift_from = _shift
		_shift_t = 0.0
		_cool = 1.6
		_boost_t = 1.8
		_set_signal(sig_dir, 1.8)
		return true
	# If boxed in on a wide lane with no adjacent lane link, check if a brief lateral weave around a slow obstacle is safe.
	if here.width >= 4.2 and absf(_weave_target) < 0.1:
		var idx := mini(at + 2, path.size() - 1)
		var dir := _dir(idx)
		var rgt := _right(idx)
		var step_w := clampf(here.width * 0.42, 1.7, 2.6)
		for side: int in [-1, 1]:
			var probe := path[idx] + rgt * (float(side) * step_w)
			if _lane_clear_for_weave(probe, dir, v):
				_weave_target = float(side) * step_w
				_weave_timer = 2.1
				_cool = 1.8
				_boost_t = 1.4
				_set_signal(side, 1.6)
				return true
	return false

# --- driving ---

func _speed_for(car: Car) -> float:
	var lane := _lane_here()
	var base_v := (lane.speed if lane else 16.0) * EASE
	# Open straights & highways invite extra swagger; overtaking gets a confident burst of throttle.
	var max_k := 0.0
	var straight_end := mini(at + 26, path.size() - 4)
	for i in range(at + 1, straight_end):
		max_k = maxf(max_k, absf(_bend(i)))
	var straight_k := 1.0 - smoothstep(0.004, 0.015, max_k)
	var v := base_v * lerpf(1.0, STRAIGHT_BOOST, straight_k) * (1.12 if _boost_t > 0.0 else 1.0)
	var wet_k := lerpf(1.0, 0.86, clampf(Game.wetness, 0.0, 1.0))
	var lat := LAT * wet_k * minf(car.spec.grip.x / 1.18, 1.04)
	var decel := DECEL * lerpf(1.0, 0.85, clampf(Game.wetness, 0.0, 1.0))
	var n := mini(at + int((car.speed * car.speed / (2.0 * decel) + 34.0) / STEP), path.size() - 4)
	for i in range(at + 1, n):
		var k := absf(_bend(i))
		if k < 0.002:
			continue
		var corner := sqrt(lat * (1.20 if k > 0.017 else 1.0) / k)
		v = minf(v, sqrt(corner * corner + 2.0 * decel * maxf((i - at) * STEP - 6.0, 0.0)))
	var left := (path.size() - at) * STEP
	if left < 60.0:
		v = minf(v, sqrt(2.0 * decel * maxf(left - 8.0, 0.0)))
	return minf(minf(v, _limit), _signal_speed(car.speed))

## Slow for red lights and roll through stop signs, on lanes the path is about to leave.
func _signal_speed(v: float) -> float:
	var best := 99.0
	for c in _controls:
		for m in _marks.size() - 1:
			if _marks[m].y != c.lane:
				continue
			var gap := (_marks[m + 1].x - at) * STEP - 4.0
			if gap < -1.0:
				continue
			if c.kind == RoadControl.Kind.SIGNAL:
				var s := c.state(RoadControl.now())
				# Carry on through amber when stopping would be abrupt.
				if s == RoadControl.GREEN or (s == RoadControl.AMBER and v * v / (2.0 * DECEL) > gap):
					continue
				best = minf(best, sqrt(2.0 * 3.2 * maxf(gap - 1.0, 0.0)))
			else:
				best = minf(best, sqrt(9.0 + 2.0 * 3.2 * maxf(gap, 0.0)))
	return best

func _drive(dt: float) -> void:
	var car := Game.car
	var v := maxf(car.speed, 0.0)
	var planar := car.linear_velocity.length()
	var want := _speed_for(car)
	var sliding := state == SLIDE or state == ENTRY
	# Aim down the path from the direction of travel, not the nose, so slides still track.
	var look := clampf(planar * (0.42 if sliding else 0.58) + 4.0, 6.0, 52.0)
	var i := mini(at + maxi(int(look / STEP), 1), path.size() - 1)
	var target := path[i] + _right(i) * (_shift + _weave_off)
	var to := car.global_basis.inverse() * (target - car.global_position)
	var alpha := atan2(to.x, -to.z)
	var travel := alpha - car.drift_angle if planar > 4.0 else alpha
	var angle := atan(2.0 * car.spec.wheelbase * sin(travel if sliding else alpha) / maxf(Vector2(to.x, to.z).length(), 3.0))
	var steer := angle * (1.0 + planar * planar * 0.0011) / maxf(car.steer_limit, 0.05)
	# Scale target drift angle with corner tightness and power-to-weight so gentle sweepers stay clean and tight hairpins slide wide.
	var k_here := maxf(absf(_bend(at + 2)), absf(_bend(at + 5)))
	var hold := lerpf(0.24, 0.37, smoothstep(0.016, 0.036, k_here)) * clampf(car.spec.torque / car.spec.mass / 0.33, 0.5, 1.0)
	var inside := cross_track * _side   ## Metres towards the apex side.
	_t += dt
	match state:
		GRIP:
			if _invites(v):
				state = ENTRY
				_t = 0.0
		ENTRY:
			steer = _side * 0.85 * minf(1.35 / car.spec.grip.x, 1.0)
			if absf(car.drift_angle) > hold * 0.56 or _t > 0.70 or inside > 1.35:
				state = SLIDE
				_t = 0.0
		SLIDE:
			var a := absf(car.drift_angle)
			var lg := line_gain * maxf(car.spec.grip.x / 1.28, 1.0)
			# Steering holds the angle, throttle holds the line: more gas runs wider.
			steer = _side * clampf(0.36 * hold / 0.35 + (hold - a) * 2.2 - inside * lg, -0.75, 1.0)
			var bend_left := maxf(absf(_bend(at + 3)), absf(_bend(at + int(v * 0.35 / STEP) + 2)))
			var max_in := 1.35 if car.spec.grip.x > 1.45 else 1.80
			if (bend_left < 0.013 and _t > 0.4) or a < 0.07 or _t > 6.0 or inside > max_in or inside < -2.4:
				state = EXIT
				_t = 0.0
		EXIT:
			# Unwind gently while sideways, then open steering once straight so high-grip cars recover cleanly.
			var lim := lerpf(0.62, 0.32, clampf(absf(car.drift_angle) / 0.18, 0.0, 1.0))
			steer = clampf(steer, -lim, lim)
			if (absf(car.drift_angle) < 0.08 and absf(car.angular_velocity.y) < 0.35 + planar * 0.02) or _t > 2.0:
				state = GRIP
				_cool = maxf(_cool, 1.3)   ## Never two flicks in one corner.
				drifts += 1
	car.steer = move_toward(car.steer, clampf(steer, -1.0, 1.0), dt * (7.5 if state != GRIP else 4.0))
	car.handbrake = 1.0 if state == ENTRY else 0.0
	var gas := 0.0
	var stop := 0.0
	if state == SLIDE:
		gas = clampf(0.66 + inside * 0.14 + (want * 1.05 - planar) * 0.10, 0.12, 1.0)
	elif state == GRIP or state == EXIT:
		var e := want - v
		gas = clampf(e * 0.32 + 0.16, 0.0, (1.0 if state == GRIP else 0.48) * (1.0 - 0.72 * clampf((absf(car.drift_angle) - 0.1) * 5.0, 0.0, 1.0)))
		stop = clampf(-e * 0.24 - 0.05, 0.0, 1.0)
	car.throttle = move_toward(car.throttle, gas, dt * 4.8)
	car.brake = move_toward(car.brake, stop if v > 0.5 else (0.3 if want < 0.3 else 0.0), dt * 5.5)

## A corner worth sliding: sweeping or tight, long enough, at a spirited speed, with the road clear.
func _invites(v: float) -> bool:
	if v < 8.5 or v > 32.0 or _signal_speed(v) < 30.0 or _cool > 0.0 or _limit < 36.0 or not is_zero_approx(_shift) or absf(_weave_off) > 0.2:
		return false
	var lead := at + int((v * lead_time + 1.0) / STEP)
	if lead + 16 >= path.size() or absf(_bend(lead)) < 0.019 or absf(_bend(lead)) > 0.085:
		return false
	var side := signf(_bend(lead))
	var turn := 0.0
	for i in range(lead, mini(lead + 30, path.size() - 4)):
		var k := _bend(i)
		if k * side < 0.008:
			break
		turn += absf(k) * STEP
	if turn < 0.68:
		return false
	_side = side
	return true

func _check_stuck(dt: float) -> void:
	var waiting := _signal_speed(0.0) < 2.0
	_stuck = _stuck + dt if Game.car.linear_velocity.length() < 0.8 and not waiting else 0.0
	# Queues at lights clear by themselves; give those far longer than a dead end.
	if _stuck > (50.0 if _limit < 3.0 else 7.0):
		_stuck = 0.0
		var main := get_parent()
		if main.has_method("reset_car"):
			main.reset_car()
