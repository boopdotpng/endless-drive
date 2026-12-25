class_name TrafficVehicle extends RefCounted
## One vehicle. `step` thinks about ten times a second; between steps the pose is an exact
## continuation, so motion is smooth at any frame rate. s is the front axle's distance along `track`.

## What a listener needs. Same names as a Node3D, so sound code can treat it like one.
var global_position: Vector3:
	get: return front - dir * (length * 0.5 - overhang)
var velocity: Vector3:
	get: return dir * v
var kind := &"sedan"

var sim: Traffic
var is_player := false
var type := 0
var slot := -1
var slot2 := -1
var length := 4.6
var half_w := 0.92
var height := 1.4
var overhang := 0.9       ## Front bumper ahead of the front axle.
var back := 3.7           ## Rear bumper behind the front axle.
var wheelbase := 2.7
var mass := 1500.0
var color := Color.WHITE
var temper := 1.0         ## Speed preference.
var headway := 1.4
var accel := 2.0

var track: TrafficTrack
var route: Array[TrafficTrack] = []
var s := 0.0
var v := 0.0
var a := 0.0
var t := 0.0
var odo := 0.0
var off := 0.0            ## Lateral offset from the centreline, right positive.
var offv := 0.0
var bias := 0.0           ## Courtesy drift inside the lane.
var push := 0.0           ## Offset left over from being nudged.
var push_v := 0.0
var hit_t := -99.0
var hazard_until := -99.0 ## Amber hazard blinkers active after being shunted.
var shunt_fx_t := -99.0

var ghost: TrafficTrack   ## Lane being left during a change; still occupied.
var gs := 0.0
var lc_from := 0.0
var lc_t := -99.0
var lc_len := 3.6
var lc_dir := 0
var lc_go := 0.0          ## Indicator is on; move at this time. 0 = none.
var next_think := 0.0
var wall_until := 0.0
var wall_k := 1.0
var next_wall := 0.0

var chase_t := -99.0      ## Player coming up behind: when last seen, gap, closing speed.
var chase_gap := 0.0
var chase_dv := 0.0
var chase_side := 0.0
var held_up := 0.0        ## Seconds the player has been sitting right behind.
var lead: TrafficVehicle
var lead_gap := INF
var stuck := 0.0
var holds: Array[TrafficTrack.Zone] = []
var hold_end := PackedFloat32Array()
var hold_from := 0.0      ## odo at which the claimed zones begin.
var sign_limit := 99.0    ## Easing off for a yield line.
var give_way := false     ## The sign ahead says others go first.
var halted: RoadControl   ## Stop sign already honoured.
var halt_t := 0.0
var braking_for: RoadControl ## Light we have decided to stop at.
var refused := 0.0        ## When the current junction wait began.

var pd := 999.0           ## Distance to the player.
var nearby := false
var prev_ahead := 0.0
var bodies: Array[AnimatableBody3D] = []
var fade := 0.0
var dying := false
var light_at := 0.25
var flash_at := -99.0
var flash_until := -99.0
var flash_cool := -99.0
var custom := Color(0, 0, 0, 0)
var ind := 0.0

var front := Vector3.ZERO
var rear := Vector3.ZERO
var dir := Vector3.FORWARD
var tail := Vector3.ZERO  ## Trailer axle.
var tdir := Vector3.FORWARD

const HITCH := 3.9
const TRAILER_WB := 8.6
const LOOK := 170.0

func on(tr: TrafficTrack) -> float:
	return s if track == tr else gs

## Rendering and colliders both call this. The rear axle is towed by the front, which gives
## real cornering lines and hides every kink in the lane data.
func pose(now: float) -> void:
	var tau := now - t
	var x := s + v * tau
	var tr := track
	if x > tr.length and not route.is_empty():
		x -= tr.length
		tr = route[0]
	var q := x * tr.inv
	var i := int(q)
	if q < 0.0:
		q = 0.0
		i = 0
	elif i > tr.last:
		i = tr.last
		q = minf(q, i + 1.0)
	var d := tr.dirs[i].lerp(tr.dirs[i + 1], q - i)
	var o := off + offv * tau + push
	front = tr.pts[i].lerp(tr.pts[i + 1], q - i)
	front.x -= d.z * o
	front.z += d.x * o
	dir = (front - rear).normalized()
	rear = front - dir * wheelbase
	if slot2 >= 0:
		var pin := front - dir * HITCH
		tdir = (pin - tail).normalized()
		tail = pin - tdir * TRAILER_WB

func settle() -> void:
	dir = track.dir_at(s).normalized()
	front = track.pos_at(s)
	rear = front - dir * wheelbase
	tdir = dir
	tail = front - dir * (HITCH + TRAILER_WB)
	pose(t)

func shift(offset: Vector3) -> void:
	front += offset
	rear += offset
	tail += offset

func release_all() -> void:
	for z in holds: z.holds -= 1
	holds.clear()
	hold_end.clear()

func leave() -> void:
	release_all()
	hazard_until = -99.0
	if track: track.cars.erase(self)
	if ghost: ghost.cars.erase(self)
	ghost = null
	track = null
	route.clear()
	lead = null

func step(now: float) -> void:
	var dt := now - t
	t = now
	s += v * dt
	odo += v * dt
	off += offv * dt
	while s > track.length:
		if route.is_empty() and not _extend():
			s = track.length
			if track.next_ids.is_empty() or pd > 150.0 or stuck > 4.0: dying = true
			v = 0.0
			break
		s -= track.length
		halted = null
		track.cars.erase(self)
		track = route.pop_front()
		if track == ghost: ghost = null
		if not track.cars.has(self): track.cars.append(self)
	if ghost:
		gs += v * dt
		# No sliding sideways on the spot: a change waits for forward speed.
		lc_t += dt * (1.0 - clampf(v / 3.0, 0.0, 1.0))
		if now > lc_t + lc_len: _drop_ghost()
		elif gs > ghost.length:
			var side: TrafficTrack = null
			for n in ghost.nexts:
				var beside := n.right if lc_dir > 0 else n.left
				if side == null or (beside and (beside == track or route.has(beside))): side = n
			gs -= ghost.length
			ghost.cars.erase(self)
			ghost = null
			if side and side != track and not side.cars.has(self):
				ghost = side
				side.cars.append(self)
	while not holds.is_empty() and odo > hold_end[0]:
		holds.pop_front().holds -= 1
		hold_end.remove_at(0)
	_extend()

	var pp := sim.player_pos - front
	pd = sqrt(pp.x * pp.x + pp.z * pp.z)
	var chased := now - chase_t < 0.35
	held_up = held_up + dt if chased and chase_gap < 25.0 else 0.0

	# How fast the road allows.
	var i := mini(int(s * track.inv), track.last)
	var want := track.speed * temper
	var lim := track.vlim[i]
	if not route.is_empty():
		var n := route[0]
		var room := track.length - s
		lim = minf(lim, sqrt(n.vlim[0] * n.vlim[0] + 3.0 * room))
		if n.speed * temper < want:
			want = minf(want, sqrt(n.speed * n.speed * temper * temper + 3.0 * room))
	want = minf(minf(want, lim), sign_limit)
	if now < wall_until: want *= wall_k
	elif chased and (chase_dv > 5.0 or held_up > 1.5): want *= 1.12
	want = maxf(want, 1.5)
	var acc: float
	if v <= want:
		var r := v / want
		r *= r
		acc = accel * (1.0 - r * r)
	else:
		acc = maxf((want - v) * 0.7, -3.0)

	# Whoever is ahead.
	_find_lead(track, s, now)
	# Pull up well short of a parked player, leaving room to steer round.
	if lead: acc = minf(acc, _follow(lead_gap - (4.5 if lead.is_player and lead.v < 1.0 and ghost == null else 0.0), lead.v, acc))
	if ghost:
		var keep := lead
		var kg := lead_gap
		_find_lead(ghost, gs, now, false, off + push - lc_from)
		if lead and (lead.is_player or off * lc_dir < -1.0): acc = minf(acc, _follow(lead_gap, lead.v, acc))
		if keep and (lead == null or kg < lead_gap):
			lead = keep
			lead_gap = kg

	# Lights, junctions and dead ends.
	var stop := _obey(now)
	if stop == INF: stop = _junction(now)
	else: refused = 0.0
	if not holds.is_empty(): stop = minf(stop, _mind_player())
	if route.is_empty() and track.next_ids.is_empty(): stop = minf(stop, track.length - s - overhang)
	if stop < 999.0: acc = minf(acc, _follow(stop + 1.6, 0.0, acc))
	a = maxf(acc, -9.0)
	# A shove from behind passes along the queue instead of crushing it.
	if lead and not lead.is_player and lead_gap < 0.7 and v > lead.v and now - hit_t < 1.5:
		lead.v = v
		lead.hit_t = now
	v = maxf(v + a * 0.1, 0.0)
	stuck = stuck + dt if v < 0.3 else 0.0
	# A road that just ends: do not queue there for ever.
	if stuck > 8.0 and pd > 60.0 and track.next_ids.is_empty(): dying = true

	_think(now, chased)
	_lateral(now, chased)
	_lights(now)

func _follow(gap: float, lv: float, free: float) -> float:
	var g := maxf(gap, 0.05)
	var dv := v - lv
	var ss := 2.4 + maxf(0.0, v * headway + v * dv / (2.0 * sqrt(accel * 2.6)))
	var r := ss / g
	var acc := minf(free, accel) - accel * r * r
	# Being cut up is no emergency: brake hard only if the numbers demand it.
	var need := dv * dv / (2.0 * maxf(g - 1.2, 0.2)) if dv > 0.0 else 0.0
	return maxf(acc, -maxf(2.4, need * 1.3))

func _find_lead(tr: TrafficTrack, from: float, now: float, along_route := true, lat := off + push) -> void:
	lead = null
	lead_gap = INF
	var best := INF
	for o in tr.cars:
		if o == self: continue
		var x := (o.s if o.track == tr else o.gs) + o.v * (now - o.t)
		if x < from or x > best: continue
		if x == from and o.get_instance_id() < get_instance_id(): continue
		if o.is_player and absf(o.off - lat) > half_w + o.half_w + 0.12: continue
		best = x
		lead = o
	for k in tr.sibs.size():
		for o in tr.sibs[k].cars:
			if o.track != tr.sibs[k] or o == self or o.is_player: continue
			var x := o.s + o.v * (now - o.t)
			if x > from and x < best and x - o.back < tr.sib_end[k]:
				best = x
				lead = o
	best = _zip(tr, from, 0.0, best, now)
	var base := tr.length - from
	if lead == null and along_route:
		for n in route:
			if base > LOOK: break
			for o in n.cars:
				if o == self: continue
				var x := (o.s if o.track == n else o.gs) + o.v * (now - o.t) + base + from
				if x > best: continue
				if o.is_player and absf(o.off - lat) > half_w + o.half_w + 0.12: continue
				best = x
				lead = o
			for k in n.sibs.size():
				for o in n.sibs[k].cars:
					if o.track != n.sibs[k] or o == self or o.is_player: continue
					var x := o.s + o.v * (now - o.t) + base + from
					if x < best and x - o.back - base - from < n.sib_end[k]:
						best = x
						lead = o
			if base < 70.0: best = _zip(n, -base, base + from, best, now)
			if lead: break
			base += n.length
	if lead: lead_gap = best - lead.back - from - overhang

## Where two lanes squeeze together, whoever is ahead on the neighbour counts as ahead of me.
## `me` is my place on tr (negative if I have yet to reach it); add shifts results to the caller's scale.
func _zip(tr: TrafficTrack, me: float, add: float, best: float, now: float) -> float:
	for k in tr.zips.size():
		var z := tr.zip_at[k]
		if me < z.x - 60.0 or me - back > z.y: continue
		var ratio := (z.y - z.x) / maxf(z.w - z.z, 1.0)
		for o in tr.zips[k].cars:
			if o == self or o.is_player or o.track != tr.zips[k]: continue
			var os := o.s + o.v * (now - o.t)
			if os < z.z - 60.0 or os - o.back > z.w: continue
			var x := z.x + (os - z.z) * ratio
			if x > me and x + add < best:
				best = x + add
				lead = o
	return best

func _extend() -> bool:
	var far := track.length - s
	for r in route: far += r.length
	while far < LOOK and route.size() < 6:
		var last: TrafficTrack = track if route.is_empty() else route[-1]
		if last.nexts.is_empty(): break
		var pick: TrafficTrack = last.nexts[0]
		if last.nexts.size() > 1:
			var best := -1.0
			var d := last.dirs[-1]
			for n in last.nexts:
				if n.stale: continue
				var w := (0.25 + maxf(0.0, d.dot(n.dirs[-1]))) * randf()
				if length > 8.0 and n.vmin < 9.0: w *= 0.001
				if n.next_ids.is_empty(): w *= 0.02
				if w > best:
					best = w
					pick = n
		route.append(pick)
		far += pick.length
	return not route.is_empty()

## Distance to a light or sign we must stop at, or INF.
func _obey(now: float) -> float:
	sign_limit = 99.0
	give_way = false
	if not sim.any_controls: return INF
	var look := v * v / 4.4 + 25.0
	var d := track.length - s - overhang
	var tr := track
	for k in route.size() + 1:
		if k > 0:
			tr = route[k - 1]
			d += tr.length
		if d > look: break
		var c := tr.control
		if c == null or d < -1.2: continue
		if c.kind == RoadControl.Kind.SIGNAL:
			var st := c.state(sim.clock)
			if st == RoadControl.GREEN:
				braking_for = null
				continue
			var need := v * v / (2.0 * maxf(d, 0.1))
			# Amber: carry on unless stopping is easy. Red: stop unless it would take a skid.
			if need > (2.8 if st == RoadControl.AMBER and braking_for != c else 7.5) and v > 3.0: continue
			braking_for = c
			# The light changed before we got there: give the junction back.
			if not holds.is_empty() and odo < hold_from: release_all()
			return maxf(d, 0.0)
		give_way = true
		if c.kind == RoadControl.Kind.YIELD:
			sign_limit = minf(sign_limit, sqrt(30.0 + 4.0 * maxf(d, 0.0)))
			break
		if halted == c: break
		if v < 0.35 and d < 3.0:
			if halt_t == 0.0: halt_t = now
			if now - halt_t > 0.7 + temper * 0.3:
				halted = c
				halt_t = 0.0
				break
		return maxf(d, 0.0)
	return INF

## Having the right of way is no use against somebody who runs the light: ease off for the player.
func _mind_player() -> float:
	var stop := INF
	for i in holds.size():
		var z := holds[i]
		if z.other == null or not sim.player_crossing(z.other): continue
		var enter := hold_end[i] - odo - (z.z1 - z.z0) - back - overhang
		if enter > 0.0 and v * v < 16.0 * enter + 1.0: stop = minf(stop, enter)
	return stop

## Distance to stop in, or INF to go. Zones close together are taken all at once or not at all,
## so two vehicles can never each hold half of a junction.
func _junction(now: float) -> float:
	var look := v * v / 4.4 + 14.0
	var base := -s
	var need: Array[TrafficTrack.Zone] = []
	var ends := PackedFloat32Array()
	var first := 0.0
	var cluster := 0.0
	var tr := track
	for k in route.size() + 1:
		if k > 0:
			base += tr.length
			tr = route[k - 1]
		if base - overhang > look and need.is_empty(): break
		for z in tr.zones:
			var d0 := base + z.z0 - overhang
			var d1 := base + z.z1 + back
			if d1 < 0.0 or holds.has(z): continue
			if need.is_empty():
				if d0 > look: break
				# Wait at the junction's mouth, not part-way into a turn.
				first = minf(d0, base - overhang - 0.4) if k > 0 and tr.length < 45.0 and z.z0 < 14.0 else d0
				cluster = base + z.z1
			elif d0 > cluster + length + 1.0: break
			need.append(z)
			ends.append(odo + d1)
			cluster = maxf(cluster, base + z.z1)
		if not need.is_empty() and base + tr.length > cluster + length + 1.0: break
	if need.is_empty():
		refused = 0.0
		return INF
	var inside := first < -0.3
	# Do not enter without room to leave.
	if not inside and lead and lead.v < 2.0 and lead_gap < cluster + back + 1.0 and (refused == 0.0 or now - refused < 20.0):
		if refused == 0.0: refused = now
		return first
	var ok := true
	var clear := true
	for z in need:
		var o := z.other
		if o == null: continue
		if o.holds > 0: ok = false
		elif now - o.asked < 0.4 and refused == 0.0 and now - o.since > 4.0: ok = false
		elif refused > 0.0 and now - o.asked < 0.4 and o.since < refused - 4.0: ok = false
		for c in o.track.cars:
			if c == self: continue
			var x := c.on(o.track)
			var lo := x - c.back
			var hi := x + c.overhang
			if hi > o.z0 and lo < o.z1:
				ok = false
				clear = false
		if sim.player_crossing(o):
			ok = false
			clear = false
		if give_way and ok and (refused == 0.0 or now - refused < 10.0) and sim.priority_traffic(o): ok = false
		if o.holds > 0 and clear and refused > 0.0 and now - refused > 12.0:
			clear = sim.reclaim(o)
	# Nobody waits for ever: after a while an empty junction is fair game.
	if not ok and clear and refused > 0.0 and now - refused > 12.0: ok = true
	if ok or inside or (v > 4.0 and first < v * v / 15.0):
		if holds.is_empty(): hold_from = odo + first
		for k in need.size():
			need[k].holds += 1
			holds.append(need[k])
			hold_end.append(ends[k])
		if sim.debug and not ok: print("  FORCED t=%.1f %s id %d s %.1f v %.1f first %.1f inside %s refused %.1f need %d" % [now, kind, track.id, s, v, first, inside, now - refused, need.size()])
		# Releases are popped in order.
		for k in range(1, holds.size()):
			hold_end[k] = maxf(hold_end[k], hold_end[k - 1])
		refused = 0.0
		return INF
	if refused == 0.0: refused = now
	for z in need:
		if now - z.asked > 0.5: z.since = refused
		z.asked = now
	return first

## Lane choice, a few times per second at most.
func _think(now: float, chased: bool) -> void:
	if ghost:
		# Barely started and the player has shot into that lane: think better of it.
		if chased and chase_dv > 4.0 and chase_gap < chase_dv * 3.0 and now - lc_t < lc_len * 0.45:
			var home := track.right if lc_dir < 0 else track.left
			if home == ghost:
				var d := -lc_dir
				_drop_ghost()
				lc_dir = d
				_change(d, now)
		return
	if not holds.is_empty(): return
	if held_up > 2.5 and track.group > 1: sim.open_up(self)
	if lc_go > 0.0:
		if now >= lc_go:
			lc_go = 0.0
			if _can_change(lc_dir, now): _change(lc_dir, now)
			else:
				lc_dir = 0
				next_think = now + 1.0
		return
	if now > next_wall and track.group > 1:
		next_wall = now + 0.4 + randf() * 0.2
		_break_wall(now, chased)
	if now < next_think: return
	next_think = now + 0.7 + randf() * 0.8
	if track.group < 2: return
	var dirn := 0
	var must := route.is_empty() and track.next_ids.is_empty() and track.length - s < 260.0
	if must: dirn = -1 if track.left and not track.left.next_ids.is_empty() else 1
	elif chased and chase_dv > 5.0 and chase_gap / chase_dv > 5.0 and chase_gap / chase_dv < 9.0:
		dirn = sim.slow_side if (track.right if sim.slow_side > 0 else track.left) else -sim.slow_side
		if not _can_change(dirn, now): dirn = -dirn
		next_think = now + 2.5
	elif held_up > 1.2 and v > 2.0:
		dirn = sim.slow_side if (track.right if sim.slow_side > 0 else track.left) else -sim.slow_side
		if not _can_change(dirn, now): dirn = -dirn
	elif lead and lead.is_player and lead.v < 1.5 and v < 3.0:
		dirn = -sim.slow_side if (track.left if sim.slow_side > 0 else track.right) else sim.slow_side
		if not _can_change(dirn, now): dirn = -dirn
	elif lead and lead_gap < v * 3.2 + 6.0 and lead.v < track.speed * temper - 1.8:
		dirn = -sim.slow_side if (track.left if sim.slow_side > 0 else track.right) else sim.slow_side
		if not _can_change(dirn, now): dirn = -dirn
	elif randf() < 0.02: dirn = sim.slow_side if randf() < 0.65 else -sim.slow_side
	if dirn == 0 or not _can_change(dirn, now): return
	lc_dir = dirn
	lc_go = now + (1.1 if v > 6.0 else 0.6)

func _can_change(d: int, now: float) -> bool:
	var nt := track.left if d < 0 else track.right
	if nt == null or nt.stale or absf(push) > 0.3: return false
	if length > 7.0 and d != sim.slow_side and nt.group > 2 and nt.from_slow(sim.slow_side) > 1: return false
	if v < 1.0 and not (lead and lead.is_player) and not track.next_ids.is_empty(): return false
	var travel := v * 4.5 + 25.0
	for tr: TrafficTrack in [track, nt]:
		for z in tr.zones:
			if z.z1 > s - 15.0 and z.z0 < s + travel: return false
	if track.length - s < travel and track.next_ids.size() != 0 and (route.is_empty() or route[0].group < 2 or not route[0].zones.is_empty()): return false
	var x := nt.project(front, s * nt.length / track.length)
	if x < 1.0 or x > nt.length - 1.0: return false
	if track.next_ids.is_empty() and track.length - s < 14.0: return false
	if nt.pos_at(x).distance_squared_to(front) > 40.0: return false
	sim.scan(nt, x, self, now)
	var f := sim.ahead
	if f and sim.ahead_gap < 5.0 + v * 0.45 + maxf(0.0, v - f.v) * 3.5: return false
	var b := sim.behind
	if b:
		var dv := maxf(0.0, b.v - v)
		if sim.behind_gap < (12.0 + dv * 5.5 if b.is_player else 5.0 + v * 0.35 + dv * (3.5 if stuck < 6.0 else 2.4)): return false
	# Never slide towards the player, whichever lane the maths says they are in.
	if pd < 14.0:
		var side := (sim.player_pos - front).dot(Vector3(-dir.z, 0, dir.x))
		if side * d > 0.0: return false
	# Leave the last open lane open.
	return track.group < 3 or sim.occupied_lanes(track, s, 16.0, self) < track.group - (1 if now - chase_t < 0.4 else 2) or track.next_ids.is_empty()

func _change(d: int, now: float) -> void:
	var nt := track.left if d < 0 else track.right
	var tau := 0.0
	var p := track.pos_at(s + v * tau)
	var pr := track.dir_at(s)
	p += Vector3(-pr.z, 0, pr.x) * off
	var x := nt.project(p, s * nt.length / track.length)
	var nr := nt.dir_at(x)
	ghost = track
	gs = s
	track = nt
	s = x
	nt.cars.append(self)
	off = (p - nt.pos_at(x)).dot(Vector3(-nr.z, 0, nr.x).normalized())
	lc_from = off - bias
	lc_t = now
	lc_len = clampf(2.4 + v * 0.055, 2.6, 4.4) * (1.25 if length > 8.0 else 1.0)
	next_think = now + lc_len + 2.0 + randf() * 4.0
	route.clear()
	_extend()

func _drop_ghost() -> void:
	ghost.cars.erase(self)
	ghost = null
	lc_dir = 0

## Vehicles level with each other in every lane: the hindmost eases off, the foremost presses on.
func _break_wall(now: float, chased: bool) -> void:
	var level := sim.occupied_lanes(track, s, 18.0, self)
	var full := level >= track.group - 1
	if not full and (track.group < 4 or level < track.group - 2): return
	if sim.occ_behind == 0 and not chased:
		wall_k = 0.84 if full else 0.91
		if full: temper = maxf(temper * 0.985, 0.84)
	elif sim.occ_ahead == 0:
		wall_k = 1.13 if full else 1.07
		if full: temper = minf(temper * 1.015, 1.2)
	else: return
	wall_until = now + 3.0

func _lateral(now: float, chased: bool) -> void:
	var room := clampf(track.width * 0.5 - half_w - 0.12, 0.0, 0.6)
	var goal := 0.0
	if pd < 26.0:
		var pp := sim.player_pos - front
		var side := pp.x * -dir.z + pp.z * dir.x
		if absf(side) < 3.8 and absf(side) > 0.35: goal = -signf(side) * room
		# Somebody parked half in the lane: squeeze past, and keep the line until clear of them.
		for e in sim._entries:
			if e.track == null or absf(e.v) > 1.0 or (e.track != track and not route.has(e.track)): continue
			var need := half_w + e.half_w + 0.3 - absf(e.off)
			if absf(e.off) > 0.5 and need < 1.5: goal = -signf(e.off) * maxf(need, 0.0)
	elif chased and chase_dv > 5.0: goal = -signf(chase_side) * room
	bias = move_toward(bias, goal, 0.09)
	var target := bias
	var k := (now + 0.1 - lc_t) / lc_len
	if k < 1.0: target += lc_from * (1.0 - k * k * k * (k * (k * 6.0 - 15.0) + 10.0))
	offv = (target - off) * 10.0

func _lights(now: float) -> void:
	var brk := 1.0 if a < -0.9 or v < 0.2 else 0.0
	var dim := clampf((sim.dark - light_at) * 8.0, 0.0, 1.0)
	if now >= flash_at and now < flash_until:
		dim = maxf(dim, 1.0) + 1.5
	var turn := 0.0
	if now < hazard_until:
		turn = 2.0
	elif lc_go > 0.0 or (ghost and now < lc_t + lc_len * 0.7): turn = lc_dir
	elif v < 14.0 and not route.is_empty():
		var n := route[0]
		var c := n if n.length < 45.0 else track
		if (c == track or track.length - s < 40.0) and c.length < 45.0:
			var y := c.dirs[0].cross(c.dirs[-1]).y
			if absf(y) > 0.5: turn = -signf(y)
	if brk != custom.g or dim != custom.b or turn != custom.a:
		custom.g = brk
		custom.b = dim
		custom.a = turn
		sim.send_custom(self)
