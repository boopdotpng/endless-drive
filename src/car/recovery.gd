extends Node
## Remembers where the car was last happily on the road, so a reset puts it back there,
## rolling the way it was going, and not somewhere across the map.
signal hint(text: String)
const KEEP := 160            ## Samples, four a second.
const HINT_COOLDOWN := 45.0
const TRAFFIC_CLEAR_DIST := 10.0
const TRAFFIC_BUBBLE_DIST := 8.5
const ROLLING_RESET_SPEED := 11.0 ## ~40 km/h smooth forward roll on active-gameplay reset.
const SLIDE_OFFSETS: Array[float] = [0.0, -12.0, 12.0, -24.0, 24.0]

var _trail: Array[Transform3D] = []
var _t := 0.0
var _tipped := 0.0
var _righting := 0.0
var _right_tried := false
var _turtled := 0.0
var _wedged := 0.0
var _wedge_origin := Vector3.ZERO
var _hint_cd := 0.0
var _roll_pending := false

func _ready() -> void:
	Game.origin_shifted.connect(func(o: Vector3) -> void:
		for i in _trail.size():
			_trail[i].origin += o
		_wedge_origin += o)
	Game.mode_changed.connect(func(_m: String) -> void:
		_trail.clear()
		_roll_pending = false
		_reset_state())
	Game.car_reset.connect(_on_car_reset)

func _on_car_reset() -> void:
	_reset_state()
	if not _roll_pending:
		return
	_roll_pending = false
	var car := Game.car
	if car == null or car.freeze or Game.menu_open:
		return
	var fwd := -car.global_basis.z
	var flat_fwd := Vector3(fwd.x, 0.0, fwd.z)
	if flat_fwd.length_squared() < 0.01:
		return
	var ahead_dir := fwd.normalized()
	var traffic := _traffic_node()
	if not _traffic_clear(traffic, car.global_position + ahead_dir * 14.0, 9.5):
		return
	var space := car.get_world_3d().direct_space_state
	var probe_from := car.global_position + Vector3.UP * 0.65
	var q := PhysicsRayQueryParameters3D.create(probe_from, probe_from + ahead_dir * 16.0, 1)
	q.exclude = [car.get_rid()]
	var hit := space.intersect_ray(q)
	var roll_v := ROLLING_RESET_SPEED
	if not hit.is_empty():
		var dist := probe_from.distance_to(hit.position)
		if dist < 8.0:
			return
		roll_v *= clampf((dist - 7.0) / 9.0, 0.35, 1.0)
	car.linear_velocity = ahead_dir * roll_v
	car.angular_velocity = Vector3.ZERO
	car.speed = roll_v
	car.gear = 2 if car.spec and car.spec.gears.size() >= 2 else 1
	car.rpm = clampf(car.redline * 0.36, Car.IDLE, car.redline)

func _reset_state() -> void:
	_tipped = 0.0
	_righting = 0.0
	_right_tried = false
	_turtled = 0.0
	_wedged = 0.0

func _physics_process(dt: float) -> void:
	_hint_cd = maxf(_hint_cd - dt, 0.0)
	var car := Game.car
	if car == null or car.freeze:
		_turtled = 0.0
		_wedged = 0.0
		return
	var up := car.global_basis.y.y
	var speed_mag := car.linear_velocity.length()
	_t += dt
	if _t > 0.25:
		_t = 0.0
		if up > 0.8 and not car.wheel_contact.has(false) and absf(car.speed) > 2.0:
			_trail.append(car.global_transform)
			if _trail.size() > KEEP:
				_trail.pop_front()
	# On its side or roof and at rest: roll it back onto its wheels where it lies.
	_tipped = _tipped + dt if up < 0.45 and speed_mag < 5.0 else 0.0
	if _tipped > 0.9:
		_righting = 2.0
		_right_tried = true
	if _righting > 0.0:
		_righting -= dt
		var axis := car.global_basis.y.cross(Vector3.UP)
		if axis.length() < 0.05:
			axis = car.global_basis.z          ## Flat on the roof: either way round will do.
		var angle := acos(clampf(up, -1.0, 1.0))
		car.angular_velocity = axis.normalized() * minf(angle * 5.0 + 0.4, 4.5)
		car.linear_velocity.y = maxf(car.linear_velocity.y, 1.6 if _righting > 1.5 else 0.0)
		if up > 0.93:
			_righting = 0.0
			_right_tried = false
			_turtled = 0.0
			car.angular_velocity = Vector3.ZERO
	# Only show the reset hint when genuinely trapped (failed self-right or wedged/pinned).
	if Game.menu_open or not car.control_enabled:
		_turtled = 0.0
		_wedged = 0.0
		return
	if up > 0.7:
		_right_tried = false
		_turtled = 0.0
	elif _right_tried and up < 0.35 and speed_mag < 2.0:
		_turtled += dt
	else:
		_turtled = maxf(_turtled - dt * 2.0, 0.0)
	if _righting <= 0.0 and car.throttle > 0.65 and car.brake < 0.2 and car.handbrake < 0.2:
		if speed_mag < 0.8:
			if _wedged == 0.0:
				_wedge_origin = car.global_position
			_wedged += dt
		elif speed_mag < 2.0 and _wedged > 0.0 and car.global_position.distance_to(_wedge_origin) < 1.0:
			# Ignore brief physics-solver bounce jitter against an obstacle.
			_wedged = maxf(_wedged - dt * 0.5, 0.0)
		else:
			_wedged = 0.0
	else:
		_wedged = 0.0
	if _hint_cd > 0.0:
		return
	var turtled_stuck := _turtled > 3.5
	var wedged_stuck := false
	if _wedged > 4.5:
		wedged_stuck = up < 0.75 or car.global_position.distance_to(_wedge_origin) < 1.0 or _dist_to_lane(car.global_position) > 12.0
	if turtled_stuck or wedged_stuck:
		_hint_cd = HINT_COOLDOWN
		_turtled = 0.0
		_wedged = 0.0
		hint.emit("reset")

func _dist_to_lane(pos: Vector3) -> float:
	if Game.world == null:
		return INF
	var best := INF
	for l in Game.world.get_lanes(pos, 24.0):
		for j in l.points.size() - 1:
			var p := Geometry3D.get_closest_point_to_segment(pos, l.points[j], l.points[j + 1])
			best = minf(best, p.distance_to(pos))
	return best

func _traffic_node() -> Node:
	return get_parent().get_node_or_null("traffic") if get_parent() else null

func _vehicle_near(v: Variant, pos: Vector3, radius: float) -> bool:
	var c: Vector3 = v.global_position
	if absf(c.y - pos.y) > 3.5:
		return false
	if pos.distance_to(c) < maxf(radius, v.length * 0.5 + 3.5):
		return true
	if v.slot2 >= 0:
		var tc: Vector3 = v.tail + v.tdir * 3.25
		if absf(tc.y - pos.y) <= 3.5 and pos.distance_to(tc) < radius + 4.0:
			return true
	return false

func _traffic_clear(traffic: Node, pos: Vector3, radius: float) -> bool:
	if traffic == null:
		return true
	for v in traffic.vehicles:
		if _vehicle_near(v, pos, radius):
			return false
	return true

func _clear_traffic_bubble(traffic: Node, pos: Vector3, radius: float) -> void:
	if traffic == null or not traffic.has_method("_remove"):
		return
	for v in traffic.vehicles.duplicate():
		if _vehicle_near(v, pos, radius) and v in traffic.vehicles:
			traffic._remove(v)

func _pose_along_lane(lane: Lane, seg: int, pt: Vector3, offset: float, fallback_dir: Vector3) -> Transform3D:
	var pts := lane.points
	var n := pts.size()
	if n < 2:
		return Transform3D(Basis.looking_at(fallback_dir, Vector3.UP), pt)
	if is_zero_approx(offset):
		var d := pts[seg + 1] - pts[seg]
		var way := d.normalized() if d.length_squared() > 0.0001 else fallback_dir
		return Transform3D(Basis.looking_at(way, Vector3.UP), pt)
	var cur := pt
	var idx := seg
	if offset > 0.0:
		var rem := offset
		while rem > 0.0 and idx < n - 1:
			var nxt := pts[idx + 1]
			var seg_v := nxt - cur
			var seg_len := seg_v.length()
			if seg_len >= rem:
				var pos := cur + seg_v * (rem / maxf(seg_len, 0.0001))
				var way := seg_v.normalized() if seg_len > 0.001 else fallback_dir
				return Transform3D(Basis.looking_at(way, Vector3.UP), pos)
			rem -= seg_len
			cur = nxt
			idx += 1
		var end_v := pts[n - 1] - pts[n - 2]
		var end_way := end_v.normalized() if end_v.length_squared() > 0.0001 else fallback_dir
		return Transform3D(Basis.looking_at(end_way, Vector3.UP), pts[n - 1])
	var rem := -offset
	while rem > 0.0 and idx >= 0:
		var prev := pts[idx]
		var seg_v := prev - cur
		var seg_len := seg_v.length()
		if seg_len >= rem:
			var pos := cur + seg_v * (rem / maxf(seg_len, 0.0001))
			var fwd := pts[idx + 1] - pts[idx]
			var way := fwd.normalized() if fwd.length_squared() > 0.0001 else fallback_dir
			return Transform3D(Basis.looking_at(way, Vector3.UP), pos)
		rem -= seg_len
		cur = prev
		idx -= 1
	var start_v := pts[1] - pts[0]
	var start_way := start_v.normalized() if start_v.length_squared() > 0.0001 else fallback_dir
	return Transform3D(Basis.looking_at(start_way, Vector3.UP), pts[0])

func _match_lane(pos: Vector3, lanes: Array[Lane], max_dist: float) -> Dictionary:
	var best := max_dist
	var best_lane: Lane = null
	var best_seg := 0
	var best_pt := pos
	for l in lanes:
		for j in l.points.size() - 1:
			var a := l.points[j]
			var b := l.points[j + 1]
			if a.distance_squared_to(b) <= 0.01:
				continue
			var p := Geometry3D.get_closest_point_to_segment(pos, a, b)
			if absf(p.y - pos.y) > 2.5:
				continue
			var d := p.distance_to(pos)
			if d < best:
				best = d
				best_lane = l
				best_seg = j
				best_pt = p
	if best_lane == null:
		return {}
	return {"lane": best_lane, "seg": best_seg, "pt": best_pt}

## The last spot on a road before things went wrong.
func pose() -> Transform3D:
	_roll_pending = true
	var here := Game.car.global_position
	var lanes := Game.world.get_lanes(here, 220.0)
	var traffic := _traffic_node()
	var fallback := Transform3D.IDENTITY
	var has_fallback := false
	var fallback_idx := -1
	var back_tries := 0
	for i in range(_trail.size() - 1, -1, -1):
		var t := _trail[i]
		if here.distance_to(t.origin) > 200.0:
			break
		if has_fallback and (back_tries >= 16 or t.origin.distance_to(fallback.origin) > 36.0):
			break
		var hit := _match_lane(t.origin, lanes, 3.4)
		if hit.is_empty():
			continue
		var going := -t.basis.z
		var lane: Lane = hit.lane
		var seg: int = hit.seg
		var pt: Vector3 = hit.pt
		var base_pose := _pose_along_lane(lane, seg, pt, 0.0, going)
		if not has_fallback:
			fallback = base_pose
			has_fallback = true
			fallback_idx = i
		back_tries += 1
		for off in SLIDE_OFFSETS:
			var cand := base_pose if is_zero_approx(off) else _pose_along_lane(lane, seg, pt, off, going)
			if _traffic_clear(traffic, cand.origin, TRAFFIC_CLEAR_DIST):
				# Drop the samples after it: a second press goes further back.
				_trail.resize(maxi(i - 6, 0))
				return cand
	if has_fallback:
		_trail.resize(maxi(fallback_idx - 6, 0))
		_clear_traffic_bubble(traffic, fallback.origin, TRAFFIC_BUBBLE_DIST)
		return fallback
	var reset_pose := Game.world.get_reset(here)
	if _traffic_clear(traffic, reset_pose.origin, TRAFFIC_CLEAR_DIST):
		return reset_pose
	var reset_lanes := Game.world.get_lanes(reset_pose.origin, 60.0)
	var reset_hit := _match_lane(reset_pose.origin, reset_lanes, 4.0)
	if not reset_hit.is_empty():
		var lane: Lane = reset_hit.lane
		var seg: int = reset_hit.seg
		var pt: Vector3 = reset_hit.pt
		for off in SLIDE_OFFSETS:
			if is_zero_approx(off):
				continue
			var cand := _pose_along_lane(lane, seg, pt, off, -reset_pose.basis.z)
			if _traffic_clear(traffic, cand.origin, TRAFFIC_CLEAR_DIST):
				return cand
	_clear_traffic_bubble(traffic, reset_pose.origin, TRAFFIC_BUBBLE_DIST)
	return reset_pose
