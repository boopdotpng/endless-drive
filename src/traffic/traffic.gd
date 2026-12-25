class_name Traffic extends Node3D
## Ambient traffic. Follows whatever lanes Game.world offers; see vehicle.gd for behaviour.
## No scoring here: near_pass exists so something can go whoosh.

## vehicle has global_position, velocity, kind, length. speed_diff is m/s. side is metres, > 0 on the player's right.
signal near_pass(vehicle: TrafficVehicle, speed_diff: float, side: float)
signal vehicle_shunted(vehicle: TrafficVehicle, intensity: float, pos: Vector3, normal: Vector3)

@export var max_vehicles := 150
@export var highway_per_km := 18.0   ## Vehicles per lane-km at density 1.
@export var city_per_km := 26.0
@export var highway_range := 700.0   ## How far out traffic lives.
@export var city_range := 420.0
@export var think_rate := 10.0       ## Decisions per vehicle per second.
@export var softness := 0.35         ## Share of a contact resolved per tick. Higher is firmer.

const POLL := 0.5
const COLLIDER_RANGE := 36.0         ## All round the player...
const COLLIDER_AHEAD := 95.0         ## ...and down the road ahead, where the autopilot probes for them.
const WHEEL_TURN := 2.2

var tracks := {}                     ## id -> TrafficTrack
var vehicles: Array[TrafficVehicle] = []
var player_pos := Vector3.ZERO
var player_vel := Vector3.ZERO
var player_fwd := Vector3.FORWARD
var dark := 1.0
var now := 0.0
var player_half := Vector2(0.92, 2.18)
var target := 0
var debug := false
var slow_side := 1        ## +1 where people drive on the right, -1 on the left. Worked out from the lanes.
var any_controls := false
var clock := 0.0          ## Time base of the traffic lights.
var manual_clock := false ## Tests run lights on simulated time.
var stats := {"step_us": 0.0, "draw_us": 0.0, "poll_us": 0.0, "ticks": 0, "frames": 0} ## For benchmarks.

# Results of scan() and occupied_lanes(), kept here to avoid allocating.
var ahead: TrafficVehicle
var ahead_gap := INF
var behind: TrafficVehicle
var behind_gap := INF
var occ_ahead := 0
var occ_behind := 0

var _builder: RefCounted = preload("res://src/traffic/track_builder.gd").new()
var _task := -1
var _queue: Array[Lane] = []
var _incoming: Array[Lane] = []      ## Poll results still to be merged.
var _contacts: Array[Array] = []     ## Worker results still to be wired up.
var _merged := 0                     ## Last poll fully merged.
var _audit_ids := PackedInt64Array()
var _audit_i := 0
var _close_next: Array[TrafficTrack] = []
var _tracks_next: Array[TrafficTrack] = []
var _cum_next := PackedFloat32Array()
var _sum := 0.0
var _sum_fast := 0.0
var _gone: Array[TrafficTrack] = []
var _poll_at := 0.0
var _poll_n := 0
var _side_votes := 0
var _controlled := PackedInt64Array()
var _cursor := 0
var _carry := 0.0
var _spawn_tracks: Array[TrafficTrack] = []
var _spawn_cum := PackedFloat32Array()
var _range := 700.0
var _spacing := 90.0
var _fill_until := 0.0
var _city := false
var _near: Array[TrafficVehicle] = []
var _entries: Array[TrafficVehicle] = []
var _close: Array[TrafficTrack] = []
var _tick := 0
var _frame := 0
var _cam_pos := Vector3.ZERO
var _cam_fwd := Vector3.FORWARD
var _pool: Array[AnimatableBody3D] = []
var _mm: Array[MultiMesh] = []
var _rid: Array[RID] = []
var _nodes: Array[MultiMeshInstance3D] = []
var _slots: Array[Array] = []
var _car_vis: CarVisual
var _hb_was := false
var _hb_next := 0.0

func _ready() -> void:
	Game.origin_shifted.connect(_on_shift)
	Game.mode_changed.connect(func(_m: String) -> void: clear())
	for i in TrafficTypes.LIST.size() + 1:
		var m := MultiMesh.new()
		m.transform_format = MultiMesh.TRANSFORM_3D
		m.use_colors = true
		m.use_custom_data = true
		m.mesh = TrafficMeshes.build(i)
		m.instance_count = max_vehicles
		m.visible_instance_count = 0
		var n := MultiMeshInstance3D.new()
		n.multimesh = m
		# We place instances at the interpolated render time ourselves.
		n.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		n.custom_aabb = AABB(Vector3(-4500, -1500, -4500), Vector3(9000, 3000, 9000))
		n.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		n.visible = false
		add_child(n)
		_mm.append(m)
		_rid.append(m.get_rid())
		_nodes.append(n)
		_slots.append([])
	for i in 6:
		var e := TrafficVehicle.new()
		e.is_player = true
		e.half_w = player_half.x
		e.overhang = player_half.y
		e.back = player_half.y
		_entries.append(e)

func _exit_tree() -> void:
	clear()
	for b in _pool: b.free()
	_pool.clear()

func clear() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
	for v in vehicles.duplicate(): _remove(v)
	for e in _entries: _detach_entry(e)
	for id: int in tracks: tracks[id].unlink()
	tracks.clear()
	for t: TrafficTrack in _builder.made: t.unlink()
	_builder = preload("res://src/traffic/track_builder.gd").new()
	_queue.clear()
	_incoming.clear()
	_contacts.clear()
	_gone.clear()
	_close.clear()
	_restart_audit()
	_spawn_tracks.clear()
	_spawn_cum.clear()
	_near.clear()
	_side_votes = 0
	any_controls = false
	_poll_at = now
	_fill_until = now + 6.0

func _on_shift(offset: Vector3) -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_integrate()
	for id: int in tracks: tracks[id].shift(offset)
	for v in vehicles:
		v.shift(offset)
		_draw_one(v)
	for v in _near:
		for b in v.bodies: b.position += offset
	player_pos += offset
	_cam_pos += offset
	# Queued lanes are re-read from the world, which has moved its own copies by now.
	_queue.clear()
	_incoming.clear()
	_poll_at = now

func _physics_process(dt: float) -> void:
	tick(dt)

## Public so tests can run the simulation faster than real time.
func tick(dt: float) -> void:
	var t0 := Time.get_ticks_usec()
	now += dt
	_tick += 1
	clock = now if manual_clock else RoadControl.now()
	var car := Game.car
	if car:
		player_pos = car.global_position
		player_vel = car.linear_velocity
		player_fwd = -car.global_basis.z
	_stream()
	_audit(40)
	if tracks.is_empty() and vehicles.is_empty():
		return
	if _tick % 4 == 0:
		_place_player()
		for i in 3: _try_spawn()
	if _tick % 12 == 0: _warn_ahead_of_player()
	var n := vehicles.size()
	if n > 0:
		_carry += n * dt * think_rate
		var k := mini(int(_carry), n)
		_carry -= int(_carry)
		for i in k:
			if vehicles.is_empty(): break
			_cursor = (_cursor + 1) % vehicles.size()
			var v := vehicles[_cursor]
			v.step(now)
			_after_step(v)
	if not _near.is_empty():
		_touch(dt)
		_check_highbeam_flash()
	stats.step_us += Time.get_ticks_usec() - t0
	stats.ticks += 1

# ---------------------------------------------------------------- lanes

func _stream() -> void:
	if _task >= 0:
		if not WorkerThreadPool.is_task_completed(_task): return
		WorkerThreadPool.wait_for_task_completion(_task)
		_integrate()
		return
	if not _contacts.is_empty():
		_wire(70)
		return
	if not _incoming.is_empty():
		_merge(90)
		return
	if now >= _poll_at:
		_poll_at = now + (POLL if not _city else POLL * 2.0)
		_poll()
		return
	if _queue.is_empty() and _gone.is_empty(): return
	var fresh: Array[Lane] = _queue
	var pts: Array[PackedVector3Array] = []
	var nexts: Array[Array] = []
	for l in fresh:
		pts.append(l.points)
		nexts.append(l.next.duplicate())
	_queue = []
	var gone := _gone
	_gone = []
	_task = WorkerThreadPool.add_task(_builder.run.bind(fresh, pts, nexts, gone, Game.origin_x, Game.origin_z), false, "traffic lanes")

func _poll() -> void:
	if not is_instance_valid(Game.world) or Game.world.is_queued_for_deletion(): return
	var t0 := Time.get_ticks_usec()
	var reach := _range + (80.0 if _city else 170.0)
	_incoming = Game.world.get_lanes(player_pos, reach)
	stats.poll_us = maxf(stats.poll_us, Time.get_ticks_usec() - t0)
	_poll_n += 1
	if _incoming.is_empty(): _merged = _poll_n
	for id: int in _controlled:
		if tracks.has(id): tracks[id].control = null
	_controlled.clear()
	for c in Game.world.get_controls(player_pos, reach):
		if tracks.has(c.lane):
			tracks[c.lane].control = c
			_controlled.append(c.lane)
	any_controls = not _controlled.is_empty()
	_vote_side()

## Match a few of the world's lanes with what we already have. Big cities offer over a thousand.
func _merge(budget: int) -> void:
	for i in mini(budget, _incoming.size()):
		var l: Lane = _incoming.pop_back()
		var t: TrafficTrack = tracks.get(l.id)
		if t == null:
			_queue.append(l)
			continue
		t.seen = _poll_n
		t.stale = false
		t.lane = l
		if t.next_ids.size() != l.next.size(): t.next_ids = l.next.duplicate()
		if t.left_id != l.left or t.right_id != l.right:
			t.left_id = l.left
			t.right_id = l.right
	if _incoming.is_empty(): _merged = _poll_n

## Rolling pass over the tracks: drop unloaded ones, find those near the player, add up road for the density.
func _audit(budget: int) -> void:
	var back := _back_limit()
	var heading := player_vel if player_vel.length() > 5.0 else player_fwd
	for n in budget:
		if _audit_i >= _audit_ids.size():
			_finish_audit()
			return
		var id := _audit_ids[_audit_i]
		_audit_i += 1
		var t: TrafficTrack = tracks.get(id)
		if t == null: continue
		if t.seen < _merged:
			t.stale = true
			if t.cars.is_empty():
				tracks.erase(id)
				_close.erase(t)
				t.unlink()
				_gone.append(t)
			continue
		if t.nexts.size() < t.next_ids.size(): _link(t)
		if (t.left == null and t.left_id >= 0) or (t.right == null and t.right_id >= 0): _link_sides(t)
		if t.aabb.grow(28.0).has_point(player_pos): _close_next.append(t)
		# Count only road that traffic is kept on: in range, and not far behind a moving player.
		var inside := 0
		var seen := 0
		for i in range(t.last / 2 if t.last < 24 else 0, t.last + 1, 12):
			var rel := t.pts[i] - player_pos
			var d := rel.length()
			seen += 1
			if d < _range and (d < back or rel.dot(heading) > 0.0): inside += 1
			if t.last < 24: break
		if inside == 0: continue
		var live := t.length * inside / seen
		_sum += live
		_sum_fast += live * t.speed
		_tracks_next.append(t)
		_cum_next.append(_sum)

func _finish_audit() -> void:
	_close = _close_next
	_spawn_tracks = _tracks_next
	_spawn_cum = _cum_next
	_city = _sum > 0.0 and _sum_fast / _sum < 17.0
	_range = city_range if _city else highway_range
	var per_km := (city_per_km if _city else highway_per_km) * Game.traffic_density
	target = mini(int(_sum * 0.001 * per_km), int(max_vehicles * minf(1.0, 0.35 + Game.traffic_density)))
	_spacing = 1000.0 / maxf(per_km, 0.5)
	_restart_audit()

func _restart_audit() -> void:
	_close_next = [] as Array[TrafficTrack]
	_tracks_next = [] as Array[TrafficTrack]
	_cum_next = PackedFloat32Array()
	_audit_ids = PackedInt64Array(tracks.keys())
	_audit_i = 0
	_sum = 0.0
	_sum_fast = 0.0

## Oncoming lanes on my left mean this place drives on the right.
func _vote_side() -> void:
	if _close.is_empty(): return
	var t := _close[randi() % _close.size()]
	var m := t.last / 2
	var p := t.pts[m]
	var d := t.dirs[m]
	for o in _close:
		if o.length < 25.0 or t.length < 25.0: continue
		var k := o.nearest_index(p)
		var r := o.pts[k] - p
		if o.dirs[k].dot(d) > -0.9 or r.length_squared() > 900.0 or absf(r.y) > 2.0: continue
		_side_votes = clampi(_side_votes + (1 if r.dot(Vector3(-d.z, 0, d.x)) < 0.0 else -1), -20, 20)
	if absi(_side_votes) > 2: slow_side = signi(_side_votes)

func _integrate() -> void:
	_task = -1
	for t: TrafficTrack in _builder.made:
		if tracks.has(t.id): continue
		t.seen = _poll_n
		tracks[t.id] = t
	for t: TrafficTrack in _builder.made:
		_link(t)
		_link_sides(t)
	_contacts = _builder.contacts
	_builder.made = [] as Array[TrafficTrack]
	_builder.contacts = [] as Array[Array]
	if _close.is_empty(): _audit(100000)
	if _close.is_empty(): _audit(100000)

## Turn the worker's findings into junction zones, a few at a time.
func _wire(budget: int) -> void:
	for i in mini(budget, _contacts.size()):
		var c: Array = _contacts.pop_back()
		var a: TrafficTrack = c[0]
		var b: TrafficTrack = c[1]
		if tracks.get(a.id) != a or tracks.get(b.id) != b: continue
		if c[7]:
			a.zips.append(b); a.zip_at.append(Vector4(c[2], c[3], c[4], c[5]))
			b.zips.append(a); b.zip_at.append(Vector4(c[4], c[5], c[2], c[3]))
			continue
		if c[6]:
			a.sibs.append(b); a.sib_end.append(c[3])
			b.sibs.append(a); b.sib_end.append(c[5])
			continue
		var za := TrafficTrack.Zone.new()
		var zb := TrafficTrack.Zone.new()
		za.track = a; za.z0 = c[2]; za.z1 = c[3]; za.other = zb
		zb.track = b; zb.z0 = c[4]; zb.z1 = c[5]; zb.other = za
		_insert(a, za)
		_insert(b, zb)

func _insert(t: TrafficTrack, z: TrafficTrack.Zone) -> void:
	var i := 0
	while i < t.zones.size() and t.zones[i].z0 < z.z0: i += 1
	t.zones.insert(i, z)

func _link(t: TrafficTrack) -> void:
	for id: int in t.next_ids:
		var n: TrafficTrack = tracks.get(id)
		if n and n != t and not t.nexts.has(n):
			t.nexts.append(n)
			n.prevs.append(t)

func _link_sides(t: TrafficTrack) -> void:
	if t.left == null and t.left_id >= 0: t.left = tracks.get(t.left_id)
	if t.right == null and t.right_id >= 0: t.right = tracks.get(t.right_id)
	var r := t
	var guard := 0
	while r.right and guard < 10:
		r = r.right
		guard += 1
	var n := 0
	var c := r
	while c and n < 10:
		n += 1
		c = c.left
	c = r
	var k := 0
	while c and k < 10:
		c.rank = k
		c.group = n
		k += 1
		c = c.left

# ---------------------------------------------------------------- queries

## Nearest vehicle each way from s on tr, following the road into neighbouring tracks.
func scan(tr: TrafficTrack, s: float, me: TrafficVehicle, at: float) -> void:
	ahead = null
	behind = null
	var fa := INF
	var fb := -INF
	for o in tr.cars:
		if o == me: continue
		var x := (o.s if o.track == tr else o.gs) + o.v * (at - o.t)
		if x >= s:
			if x < fa: fa = x; ahead = o
		elif x > fb: fb = x; behind = o
	var base := tr.length
	var n := tr
	while ahead == null and base - s < 170.0 and not n.nexts.is_empty():
		n = n.nexts[0]
		for o in n.cars:
			if o == me: continue
			var x := base + (o.s if o.track == n else o.gs) + o.v * (at - o.t)
			if x < fa: fa = x; ahead = o
		base += n.length
	base = 0.0
	n = tr
	while behind == null and s - base < 170.0 and not n.prevs.is_empty():
		n = n.prevs[0]
		base -= n.length
		for o in n.cars:
			if o == me: continue
			var x := base + (o.s if o.track == n else o.gs) + o.v * (at - o.t)
			if x > fb: fb = x; behind = o
	ahead_gap = fa - ahead.back - s - me.overhang if ahead else INF
	behind_gap = s - me.back - fb - behind.overhang if behind else INF

## How many other lanes in this direction hold something level with s (within pad bumper to bumper).
func occupied_lanes(tr: TrafficTrack, s: float, pad: float, me: TrafficVehicle) -> int:
	occ_ahead = 0
	occ_behind = 0
	var c := tr
	while c.right and c.right != tr: c = c.right
	var count := 0
	var guard := 0
	while c and guard < 10:
		guard += 1
		if c != tr:
			var x := s * c.length / tr.length
			var lo := x - me.back - pad
			var hi := x + me.overhang + pad
			var hit := _level(c, lo, hi, x, me)
			if not hit and lo < 0.0 and not c.prevs.is_empty():
				var p := c.prevs[0]
				hit = _level(p, lo + p.length, p.length + 30.0, x + p.length, me)
			if not hit and hi > c.length and not c.nexts.is_empty():
				hit = _level(c.nexts[0], -30.0, hi - c.length, x - c.length, me)
			if hit: count += 1
		c = c.left
	return count

func _level(c: TrafficTrack, lo: float, hi: float, x: float, me: TrafficVehicle) -> bool:
	for o in c.cars:
		if o == me or o.is_player: continue
		var y := (o.s if o.track == c else o.gs) + o.v * (now - o.t)
		if y + o.overhang > lo and y - o.back < hi:
			if y > x: occ_ahead += 1
			else: occ_behind += 1
			return true
	return false

## Is the player in this zone, or about to be at their present speed?
func player_crossing(z: TrafficTrack.Zone) -> bool:
	for e in _entries:
		if e.track == null: continue
		var x := e.s
		if e.track != z.track:
			if not z.track.prevs.has(e.track): continue
			x -= e.track.length
		if x + player_half.y + maxf(e.v, 0.0) * 1.6 > z.z0 and x - player_half.y < z.z1: return true
	return false

## Somebody with the right of way will reach this zone within a few seconds.
func priority_traffic(z: TrafficTrack.Zone) -> bool:
	for p in z.track.prevs:
		if p.control and p.control.kind != RoadControl.Kind.SIGNAL: continue
		for c in p.cars:
			if not c.is_player and c.track == p and c.v > 2.0 and p.length - c.s + z.z0 < c.v * 3.0: return true
	return false

## The player is boxed in behind me: neighbours spread out so that I, or they, can move over.
func open_up(v: TrafficVehicle) -> void:
	for side: TrafficTrack in [v.track.left, v.track.right]:
		if side == null: continue
		scan(side, v.s * side.length / v.track.length, v, now)
		if behind and not behind.is_player and behind_gap < 25.0:
			behind.wall_k = 0.82
			behind.wall_until = now + 1.5
		if ahead and not ahead.is_player and ahead_gap < 15.0:
			ahead.wall_k = 1.15
			ahead.wall_until = now + 1.5

## Take a junction back from vehicles that claimed it but are standing short of it. False if somebody is under way.
func reclaim(z: TrafficTrack.Zone) -> bool:
	var idle: Array[TrafficVehicle] = []
	var from: Array[TrafficTrack] = [z.track]
	from.append_array(z.track.prevs)
	for p in from:
		for c in p.cars:
			if not c.holds.has(z): continue
			if c.v > 0.5 or c.odo > c.hold_from: return false
			idle.append(c)
	for c in idle: c.release_all()
	return z.holds <= 0

# ---------------------------------------------------------------- the player on the road

func _detach_entry(e: TrafficVehicle) -> void:
	if e.track: e.track.cars.erase(e)
	e.track = null

func _place_player() -> void:
	if Game.car and Game.car.spec: player_half = Vector2(Game.car.spec.width, Game.car.spec.length) * 0.5
	var k := 0
	for e in _entries: _detach_entry(e)
	for t in _close:
		if not t.aabb.grow(8.0).has_point(player_pos):
			t.near_i = -1
			continue
		if t.near_i < 0: t.near_i = t.nearest_index(player_pos)
		var s := t.project(player_pos, t.near_i / t.inv)
		t.near_i = int(s * t.inv)
		if s <= 0.0 or s >= t.length: 
			t.near_i = -1
			if t.pos_at(s).distance_squared_to(player_pos) > 16.0: continue
		var d := player_pos - t.pos_at(s)
		if absf(d.y) > 3.0: continue
		var f := t.dir_at(s)
		var lat := d.dot(Vector3(-f.z, 0, f.x))
		if absf(lat) > t.width * 0.5 + player_half.x - 0.15: continue
		var e := _entries[k]
		e.track = t
		e.s = s
		e.half_w = player_half.x
		e.overhang = player_half.y
		e.back = player_half.y
		e.v = player_vel.dot(f)
		e.t = now
		e.off = lat
		t.cars.append(e)
		k += 1
		if k == _entries.size(): break

## Tell the first vehicle in front of a fast player that somebody is coming.
func _warn_ahead_of_player() -> void:
	for e in _entries:
		if e.track == null or e.v < 6.0: continue
		scan(e.track, e.s, e, now)
		var gap := ahead_gap
		for k in 2:
			var c := ahead
			if c == null or c.is_player: break
			c.chase_t = now
			c.chase_gap = gap
			c.chase_dv = e.v - c.v
			c.chase_side = e.off
			if k == 1 or c.track == null: break
			scan(c.track, c.s, c, now)
			gap += ahead_gap + c.length

func _player_highbeam() -> bool:
	var car := Game.car
	if not is_instance_valid(car):
		_car_vis = null
		return false
	if not is_instance_valid(_car_vis) or _car_vis.get_parent() != car:
		_car_vis = null
		for c in car.get_children():
			if c is CarVisual:
				_car_vis = c
				break
	return _car_vis != null and (_car_vis.highbeam or _car_vis.highbeam_flash > 0.35)

## When the player flashes high-beams at night/dusk toward oncoming traffic, some drivers briefly flash back.
func _check_highbeam_flash() -> void:
	var hb := _player_highbeam()
	var trigger := hb and (not _hb_was or now >= _hb_next) and dark > 0.20
	if trigger:
		_hb_next = now + 0.75
		for v in _near:
			if v.is_player or v.dying or now < v.flash_cool: continue
			var rel := v.front - player_pos
			if absf(rel.y) > 6.0: continue
			var d := Vector2(rel.x, rel.z).length()
			if d < 10.0 or d > 95.0: continue
			if rel.dot(player_fwd) < d * 0.72: continue
			if v.dir.dot(player_fwd) > -0.65: continue
			if (-rel).dot(v.dir) < d * 0.65: continue
			v.flash_cool = now + 12.0
			if randf() < 0.42:
				v.flash_at = now + randf_range(0.14, 0.30)
				v.flash_until = v.flash_at + randf_range(0.32, 0.42)
	_hb_was = hb
	for v in _near:
		if v.is_player or v.flash_until < now - 0.5: continue
		var base_dim := clampf((dark - v.light_at) * 8.0, 0.0, 1.0)
		var want_b := (maxf(base_dim, 1.0) + 1.5) if (now >= v.flash_at and now < v.flash_until) else base_dim
		if absf(v.custom.b - want_b) > 0.01:
			v.custom.b = want_b
			send_custom(v)

# ---------------------------------------------------------------- life cycle

func _hidden(p: Vector3, d: float) -> bool:
	return (p - _cam_pos).dot(_cam_fwd) < d * 0.35 - 6.0

func _back_limit() -> float:
	return lerpf(_range, 160.0 if _city else 260.0, clampf(player_vel.length() / 30.0, 0.0, 1.0))

func _after_step(v: TrafficVehicle) -> void:
	var d := v.pd
	if v.dying:
		v.fade -= 0.18
		if v.fade <= 0.0:
			_remove(v)
			return
		_send_color(v)
	elif v.fade < 1.0:
		v.fade = minf(v.fade + 0.12, 1.0)
		_send_color(v)
	if d > 105.0 or target == 0:
		var hid := _hidden(v.front, d)
		if d > _range + 70.0 or (hid and d > _back_limit()) or (hid and v.stuck > 40.0) \
				or (v.track.stale and (hid or d > 200.0)) or (hid and vehicles.size() > target * 1.15 + 3 and d > 120.0):
			_remove(v)
			return
		if target == 0: v.dying = true
	elif not v.nearby and not v.dying:
		v.nearby = true
		v.prev_ahead = 0.0
		_near.append(v)

func _try_spawn() -> void:
	if vehicles.size() >= target or _spawn_cum.is_empty() or not _contacts.is_empty(): return
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam:
		_cam_pos = cam.global_position
		_cam_fwd = -cam.global_basis.z
	else:
		_cam_pos = player_pos
		_cam_fwd = player_fwd
	var fill := now < _fill_until
	for i in (24 if fill else 8):
		var k := _spawn_cum.bsearch(randf() * _spawn_cum[-1])
		if k >= _spawn_tracks.size(): continue
		var tr := _spawn_tracks[k]
		if tr.stale: continue
		var s := randf() * tr.length
		var p := tr.pos_at(s)
		var d := Vector2(p.x - player_pos.x, p.z - player_pos.z).length()
		if d > _range: continue
		if fill:
			if d < 45.0: continue
		elif _hidden(p, d):
			if d < 110.0 or d > _back_limit() - 20.0: continue
		elif d < _range - 110.0: continue
		if _spawn(tr, s): return

func _spawn(tr: TrafficTrack, s: float) -> bool:
	var type := TrafficTypes.pick(tr.speed, tr.vmin, tr.group > 2 and tr.from_slow(slow_side) > 1)
	if type < 0: return false
	var spec: Dictionary = TrafficTypes.LIST[type]
	var v := TrafficVehicle.new()
	v.overhang = spec.overhang
	v.back = spec.length - spec.overhang
	if s < v.back + 1.0 and tr.prevs.is_empty(): return false
	if s + 20.0 > tr.length and tr.nexts.is_empty(): return false
	for z in tr.zones:
		if s + v.overhang + 12.0 > z.z0 and s - v.back - 2.0 < z.z1: return false
	for z in tr.zip_at:
		if s + v.overhang + 10.0 > z.x and s - v.back - 5.0 < z.y: return false
	for k in tr.sibs.size():
		if s - v.back < tr.sib_end[k]: return false
	for p in tr.prevs:
		for z in p.zones:
			if z.z1 > p.length + s - v.back - 3.0: return false
	scan(tr, s, v, now)
	var room := _spacing * randf_range(0.35, 0.9) + 4.0
	if ahead_gap < room or behind_gap < room: return false
	var lane_k := 1.0
	if tr.group > 1:
		var same := (tr.left == null or absf(tr.left.speed - tr.speed) < 0.5) and (tr.right == null or absf(tr.right.speed - tr.speed) < 0.5)
		if same: lane_k = 0.9 + 0.2 * tr.from_slow(slow_side) / (tr.group - 1.0)
	v.temper = lane_k * randf_range(0.93, 1.08) * float(spec.pace)
	v.type = type
	v.kind = spec.kind
	v.length = spec.length
	v.half_w = spec.width * 0.5
	v.height = spec.height
	v.wheelbase = spec.wheelbase
	v.mass = spec.mass
	v.accel = spec.accel
	v.headway = randf_range(1.0, 1.6)
	v.color = spec.colors[randi() % spec.colors.size()]
	v.light_at = randf_range(0.1, 0.5)
	v.sim = self
	v.track = tr
	v.s = s
	v.v = minf(tr.speed * v.temper, tr.vlim[int(s * tr.inv)])
	if ahead: v.v = minf(v.v, ahead.v + ahead_gap * 0.15)
	v.t = now
	v.next_think = now + randf() * 2.0
	for z in tr.zones:
		var gap := z.z0 - s - v.overhang - 6.0
		if gap > 0.0: v.v = minf(v.v, sqrt(4.4 * gap))
	if tr.control:
		var line := tr.length - s - v.overhang - 6.0
		if line < 1.0: return false
		v.v = minf(v.v, sqrt(4.4 * line))
	for n in tr.nexts:
		if n.zones.is_empty(): continue
		var gap := tr.length - s + n.zones[0].z0 - v.overhang - 6.0
		if gap < 1.0: return false
		v.v = minf(v.v, sqrt(4.4 * gap))
	if tr.group > 2 and occupied_lanes(tr, s, 10.0, v) >= tr.group - 1: return false
	v.slot = _take_slot(type, v)
	if spec.has("trailer"): v.slot2 = _take_slot(TrafficTypes.LIST.size(), v)
	v.settle()
	tr.cars.append(v)
	v._extend()
	vehicles.append(v)
	v.pd = 999.0
	v.custom.b = clampf((dark - v.light_at) * 8.0, 0.0, 1.0)
	_draw_one(v)
	_send_color(v)
	send_custom(v)
	return true

func _remove(v: TrafficVehicle) -> void:
	v.leave()
	_drop_bodies(v)
	if v.nearby:
		v.nearby = false
		_near.erase(v)
	_free_slot(v.type, v.slot)
	if v.slot2 >= 0: _free_slot(TrafficTypes.LIST.size(), v.slot2)
	v.slot = -1
	v.slot2 = -1
	var i := vehicles.find(v)
	vehicles[i] = vehicles[-1]
	vehicles.pop_back()

# ---------------------------------------------------------------- contact

## Forgiving bumps: a soft shell trades momentum so both keep rolling; the solid core is a little
## smaller than the bodywork and is only felt in a really hard hit.
func _touch(dt: float) -> void:
	var car := Game.car
	var pf := Vector2(player_fwd.x, player_fwd.z).normalized()
	var pr := Vector2(-pf.y, pf.x)
	var pc := Vector2(player_pos.x, player_pos.z)
	for i in range(_near.size() - 1, -1, -1):
		var v := _near[i]
		if v.pd < COLLIDER_RANGE + 12.0 or (_tick + i) % 6 == 0: v.pose(now)
		if v.push != 0.0 or v.push_v != 0.0:
			var k := 0.0 if now - v.hit_t < 0.35 else 3.4
			v.push_v += (-k * v.push - 3.6 * v.push_v) * dt
			v.push = clampf(v.push + v.push_v * dt, -2.5, 2.5)
			if absf(v.push) < 0.005 and absf(v.push_v) < 0.01:
				v.push = 0.0
				v.push_v = 0.0
		if v.custom.a > 1.5 and now >= v.hazard_until:
			v.custom.a = 0.0
			send_custom(v)
		var rel := v.front - player_pos
		var d2 := rel.x * rel.x + rel.z * rel.z
		if d2 > 13000.0 and v.push == 0.0:
			_drop_bodies(v)
			v.nearby = false
			_near.remove_at(i)
			continue
		if d2 > COLLIDER_RANGE * COLLIDER_RANGE:
			var to := rel.x * pf.x + rel.z * pf.y
			if to < 0.0 or to > COLLIDER_AHEAD or absf(rel.x * pr.x + rel.z * pr.y) > 6.0 + to * 0.25:
				_drop_bodies(v)
				continue
			if v.bodies.is_empty(): _take_bodies(v)
			elif (_tick + i) % 6 == 0: _move_bodies(v)
			continue
		if v.bodies.is_empty(): _take_bodies(v)
		_move_bodies(v)
		var c := v.global_position
		var u := Vector2(c.x, c.z) - pc
		var along := u.dot(pf)
		var side := u.dot(pr)
		if v.prev_ahead * along < 0.0 and absf(side) < 5.5 and absf(c.y - player_pos.y) < 3.0:
			var diff := (player_vel - v.dir * v.v).length()
			if diff > 5.0: near_pass.emit(v, diff, side)
		v.prev_ahead = along
		if car == null or car.freeze or absf(c.y - player_pos.y) > v.height + 0.5: continue
		if d2 > 700.0: continue
		if v.slot2 >= 0:
			_bump(v, car, v.front - v.dir * 1.5, v.dir, Vector2(v.half_w, 2.9), pc, pf, dt)
			_bump(v, car, v.tail + v.tdir * 3.25, v.tdir, Vector2(v.half_w, 6.25), pc, pf, dt)
		else:
			_bump(v, car, c, v.dir, Vector2(v.half_w, v.length * 0.5), pc, pf, dt)

func _bump(v: TrafficVehicle, car: Car, centre: Vector3, vdir: Vector3, half: Vector2, pc: Vector2, pf: Vector2, dt: float) -> void:
	var vf := Vector2(vdir.x, vdir.z).normalized()
	var gap := pc - Vector2(centre.x, centre.z)
	var best := INF
	var n := Vector2.ZERO
	var vr := Vector2(-vf.y, vf.x)
	var pr := Vector2(-pf.y, pf.x)
	for ax: Vector2 in [vf, vr, pf, pr]:
		var reach := absf(ax.dot(vf)) * half.y + absf(ax.dot(vr)) * half.x + absf(ax.dot(pf)) * player_half.y + absf(ax.dot(pr)) * player_half.x
		var g := gap.dot(ax)
		var depth := reach - absf(g)
		if depth <= 0.0: return
		if depth < best:
			best = depth
			n = ax * (1.0 if g >= 0.0 else -1.0)
	v.hit_t = now
	var n3 := Vector3(n.x, 0, n.y)
	var pv := car.linear_velocity
	var tv := v.dir * v.v + Vector3(-v.dir.z, 0, v.dir.x) * v.push_v
	var vn := (pv - tv).dot(n3)
	var mt := minf(v.mass, 2600.0) * 0.75
	if vn < 0.0:
		var j := -vn / (1.0 / car.mass + 1.0 / mt) * clampf(softness - vn * 0.015 + best * 1.6, 0.0, 1.0)
		car.apply_central_impulse(n3 * j)
		var dv := -n3 * j / mt
		v.v = clampf(v.v + dv.dot(v.dir) * 1.12, 0.0, 44.0)
		v.push_v = clampf(v.push_v + dv.dot(Vector3(-v.dir.z, 0, v.dir.x)) * 1.25, -7.2, 7.2)
	car.apply_central_force(n3 * minf(best, 0.6) * 50000.0)
	car.angular_velocity *= 1.0 - minf(dt * 5.0, 0.5)
	v.push_v -= n3.dot(Vector3(-v.dir.z, 0, v.dir.x)) * minf(best, 0.5) * 30.0 * dt
	# Blink amber hazard lights for ~4 s and fire tactile shunt feedback once per hit.
	if vn < -0.9 or best > 0.07:
		v.hazard_until = now + randf_range(3.8, 4.4)
		if v.custom.a < 1.5:
			v.custom.a = 2.0
			send_custom(v)
		if now - v.shunt_fx_t > 0.35:
			v.shunt_fx_t = now
			var rel_v := pv - tv
			var closing := maxf(-vn, rel_v.length() * 0.25)
			var intensity := clampf(closing / 16.0, 0.22, 1.0)
			var mid := Vector3((centre.x + player_pos.x) * 0.5, player_pos.y + 0.55, (centre.z + player_pos.z) * 0.5)
			var contact_p := mid.lerp(player_pos - n3 * minf(player_half.x, 0.95) + Vector3.UP * 0.55, 0.55)
			vehicle_shunted.emit(v, intensity, contact_p, n3)
			if car.has_method("report_impact"):
				car.report_impact(Car.ImpactTier.TRAFFIC, intensity, contact_p, n3, rel_v)

func _take_bodies(v: TrafficVehicle) -> void:
	for i in (2 if v.slot2 >= 0 else 1):
		var b: AnimatableBody3D
		if _pool.is_empty():
			b = AnimatableBody3D.new()
			b.sync_to_physics = false
			b.collision_layer = 4
			b.collision_mask = 0
			b.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
			var cs := CollisionShape3D.new()
			cs.shape = BoxShape3D.new()
			b.add_child(cs)
		else: b = _pool.pop_back()
		var len := v.length if v.slot2 < 0 else (5.8 if i == 0 else 12.5)
		var shape: BoxShape3D = b.get_child(0).shape
		shape.size = Vector3(maxf(v.half_w * 2.0 - 0.6, 0.6), v.height - 0.3, len - 1.1)
		b.get_child(0).position.y = v.height * 0.5 + 0.15
		v.bodies.append(b)
		_move_body(v, i, b)
		add_child(b)

func _move_bodies(v: TrafficVehicle) -> void:
	for i in v.bodies.size(): _move_body(v, i, v.bodies[i])

func _move_body(v: TrafficVehicle, i: int, b: AnimatableBody3D) -> void:
	if v.slot2 < 0: b.transform = _frame_of(v.global_position, v.dir)
	elif i == 0: b.transform = _frame_of(v.front - v.dir * 1.5, v.dir)
	else: b.transform = _frame_of(v.tail + v.tdir * 3.25, v.tdir)

func _drop_bodies(v: TrafficVehicle) -> void:
	for b in v.bodies:
		remove_child(b)
		_pool.append(b)
	v.bodies.clear()

# ---------------------------------------------------------------- drawing

func _frame_of(p: Vector3, d: Vector3) -> Transform3D:
	var r := Vector3(-d.z, 0, d.x).normalized()
	return Transform3D(r, r.cross(d), -d, p)

func _process(_dt: float) -> void:
	var t0 := Time.get_ticks_usec()
	_frame += 1
	dark = maxf(Game.night_amount(), Game.rain * 0.7)
	# The car is drawn between its last two physics ticks; match that moment.
	draw(now + (Engine.get_physics_interpolation_fraction() - 1.0) / Engine.physics_ticks_per_second)
	stats.draw_us += Time.get_ticks_usec() - t0
	stats.frames += 1

func draw(at: float) -> void:
	var i := _frame
	for v in vehicles:
		i += 1
		var d := v.pd
		# Far away a vehicle moves less than a pixel per frame, so take turns.
		if d > 350.0 and i & 1: continue
		v.pose(at)
		var x := v.dir
		var r := Vector3(-x.z, 0, x.x).normalized()
		RenderingServer.multimesh_instance_set_transform(_rid[v.type], v.slot, Transform3D(r, r.cross(x), -x, v.front))
		if v.slot2 >= 0: _draw_trailer(v)
		if d < 60.0:
			v.custom.r = fposmod(v.odo + v.v * (at - v.t), WHEEL_TURN) / WHEEL_TURN
			send_custom(v)

func _draw_one(v: TrafficVehicle) -> void:
	RenderingServer.multimesh_instance_set_transform(_rid[v.type], v.slot, _frame_of(v.front, v.dir))
	if v.slot2 >= 0: _draw_trailer(v)

func _draw_trailer(v: TrafficVehicle) -> void:
	RenderingServer.multimesh_instance_set_transform(_rid[-1], v.slot2, _frame_of(v.tail + v.tdir * v.TRAILER_WB, v.tdir))

func send_custom(v: TrafficVehicle) -> void:
	RenderingServer.multimesh_instance_set_custom_data(_rid[v.type], v.slot, v.custom)
	if v.slot2 >= 0: RenderingServer.multimesh_instance_set_custom_data(_rid[-1], v.slot2, v.custom)

func _send_color(v: TrafficVehicle) -> void:
	v.color.a = clampf(v.fade, 0.0, 1.0)
	RenderingServer.multimesh_instance_set_color(_rid[v.type], v.slot, v.color)
	if v.slot2 >= 0: RenderingServer.multimesh_instance_set_color(_rid[-1], v.slot2, v.color)

func _take_slot(kind: int, v: TrafficVehicle) -> int:
	var a := _slots[kind]
	a.append(v)
	_mm[kind].visible_instance_count = a.size()
	_nodes[kind].visible = true
	return a.size() - 1

func _free_slot(kind: int, slot: int) -> void:
	var a := _slots[kind]
	var last: TrafficVehicle = a.pop_back()
	if slot < a.size():
		a[slot] = last
		if kind == TrafficTypes.LIST.size(): last.slot2 = slot
		else: last.slot = slot
		_draw_one(last)
		_send_color(last)
		send_custom(last)
	_mm[kind].visible_instance_count = a.size()
	_nodes[kind].visible = not a.is_empty()
