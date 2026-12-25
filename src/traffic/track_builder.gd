extends RefCounted
## Runs on a worker thread: resamples new lanes and finds where they cross, merge or fork.
## Owns a segment hash in map space, so origin shifts do not touch it.
const CELL := 8.0
const TOUCH := 2.7     ## Centrelines closer than this cannot both be occupied.

var grid := {}          ## Vector2i -> Array of [track id, segment] pairs, flattened.
var known := {}         ## id -> TrafficTrack
var made: Array[TrafficTrack] = []
var contacts: Array[Array] = [] ## [track a, track b, a0, a1, b0, b1, fork, zip]

func run(fresh: Array[Lane], points: Array[PackedVector3Array], nexts: Array[Array], gone: Array[TrafficTrack], ox: float, oz: float) -> void:
	made = []
	contacts = []
	for t in gone: _hash(t, ox, oz, false)
	var ids := {}
	for i in fresh.size():
		# A world may list a lane twice, or again before we have dropped it.
		if known.has(fresh[i].id) or ids.has(fresh[i].id): continue
		ids[fresh[i].id] = true
		var t := _resample(fresh[i], points[i])
		if t:
			t.next_ids = nexts[i]
			made.append(t)
	for t in made:
		_find_contacts(t, ox, oz)
		_hash(t, ox, oz, true)

func _cell(t: TrafficTrack, i: int, ox: float, oz: float) -> Vector2i:
	var m := (t.pts[i] + t.pts[i + 1]) * 0.5
	return Vector2i(floori((m.x + ox) / CELL), floori((m.z + oz) / CELL))

func _hash(t: TrafficTrack, ox: float, oz: float, add: bool) -> void:
	if add: known[t.id] = t
	elif known.get(t.id) == t: known.erase(t.id)
	else: return
	for i in t.last + 1:
		if add:
			var c := _cell(t, i, ox, oz)
			# Remembered, because after an origin shift rounding could name a different cell.
			t.cells.append(c)
			if not grid.has(c): grid[c] = []
			grid[c].append(t.id)
			grid[c].append(i)
		elif grid.has(t.cells[i]):
			var a: Array = grid[t.cells[i]]
			for k in range(a.size() - 2, -1, -2):
				if a[k] == t.id:
					a.remove_at(k + 1)
					a.remove_at(k)
			if a.is_empty(): grid.erase(t.cells[i])
	if not add: t.cells.clear()

func _resample(l: Lane, src: PackedVector3Array) -> TrafficTrack:
	var n := src.size()
	if n < 2: return null
	var total := 0.0
	for i in n - 1: total += src[i].distance_to(src[i + 1])
	if total < 0.5: return null
	var t := TrafficTrack.new()
	t.id = l.id
	t.lane = l
	t.left_id = l.left
	t.right_id = l.right
	t.speed = maxf(l.speed, 2.0)
	t.width = l.width
	var count := maxi(1, ceili(total / (2.5 if total < 45.0 else 5.0)))
	var ds := total / count
	t.length = total
	t.inv = 1.0 / ds
	t.last = count - 1
	var out := PackedVector3Array()
	out.resize(count + 1)
	var seg := 0
	var at := 0.0
	var sl := src[0].distance_to(src[1])
	for i in count + 1:
		var want := i * ds
		while seg < n - 2 and at + sl < want:
			at += sl
			seg += 1
			sl = src[seg].distance_to(src[seg + 1])
		out[i] = src[seg].lerp(src[seg + 1], clampf((want - at) / maxf(sl, 0.0001), 0.0, 1.0))
	t.pts = out
	var dirs := PackedVector3Array()
	dirs.resize(count + 1)
	for i in count + 1:
		dirs[i] = (out[mini(i + 1, count)] - out[maxi(i - 1, 0)]).normalized()
	if count > 1:
		# One-sided chords lag the curve; extrapolate so consecutive lanes agree on direction where they join.
		dirs[0] = (dirs[0] * 1.5 - (out[2] - out[1]).normalized() * 0.5).normalized()
		dirs[count] = (dirs[count] * 1.5 - (out[count - 1] - out[count - 2]).normalized() * 0.5).normalized()
	t.dirs = dirs
	var lim := PackedFloat32Array()
	lim.resize(count + 1)
	for i in count + 1:
		var a := maxi(i - 1, 0)
		var b := mini(i + 1, count)
		var turn := dirs[a].angle_to(dirs[b]) / maxf((b - a) * ds, 0.1)
		lim[i] = clampf(sqrt(2.6 / maxf(turn, 0.0004)), 3.5, 90.0)
		t.vmin = minf(t.vmin, lim[i])
	for i in range(count - 1, -1, -1):
		lim[i] = minf(lim[i], sqrt(lim[i + 1] * lim[i + 1] + 3.0 * ds))
	t.vlim = lim
	var box := AABB(out[0], Vector3.ZERO)
	for p in out: box = box.expand(p)
	t.aabb = box
	return t

func _find_contacts(t: TrafficTrack, ox: float, oz: float) -> void:
	var hits := {}
	for i in t.last + 1:
		var c := _cell(t, i, ox, oz)
		var p0 := t.pts[i]
		var p1 := t.pts[i + 1]
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				var a: Array = grid.get(c + Vector2i(dx, dz), [])
				for k in range(0, a.size(), 2):
					var id: int = a[k]
					var u: TrafficTrack = known.get(id)
					var j: int = a[k + 1]
					if u == null or j > u.last: continue
					var q0 := u.pts[j]
					var q1 := u.pts[j + 1]
					if absf(p0.y - q0.y) > 3.0: continue
					var near := Geometry3D.get_closest_points_between_segments(p0, p1, q0, q1)
					if near[0].distance_squared_to(near[1]) > TOUCH * TOUCH: continue
					if t.next_ids.has(id) or u.next_ids.has(t.id): continue
					var e := p1 - p0
					var f := q1 - q0
					var sn := absf(e.x * f.z - e.z * f.x) / maxf(e.length() * f.length(), 0.01)
					var a0 := i / t.inv
					var a1 := a0 + e.length()
					var b0 := j / u.inv
					var b1 := b0 + f.length()
					if sn > 0.4:
						var h := TOUCH / sn
						var ac := a0 + near[0].distance_to(p0)
						var bc := b0 + near[1].distance_to(q0)
						a0 = ac - h; a1 = ac + h; b0 = bc - h; b1 = bc + h
					if hits.has(id):
						var o: PackedFloat32Array = hits[id]
						hits[id] = PackedFloat32Array([minf(o[0], a0), maxf(o[1], a1), minf(o[2], b0), maxf(o[3], b1)])
					else:
						hits[id] = PackedFloat32Array([a0, a1, b0, b1])
	for id: int in hits:
		var h: PackedFloat32Array = hits[id]
		var u: TrafficTrack = known[id]
		# A long shallow taper, or lanes drawn too close together: take turns like a zip, not one at a time.
		var mid := t.dir_at((h[0] + h[1]) * 0.5).dot(u.dir_at((h[2] + h[3]) * 0.5))
		if mid > 0.9 and h[1] - h[0] > 25.0 and h[3] - h[2] > 25.0 and not (h[0] < 2.6 and h[2] < 2.6 and h[1] < 45.0):
			contacts.append([t, u, h[0], h[1], h[2], h[3], false, true])
			continue
		if h[1] - h[0] > 70.0 and h[3] - h[2] > 70.0: continue
		var fork := h[0] < 2.6 and h[2] < 2.6 and t.dirs[0].dot(u.dirs[0]) > 0.5 and t.pts[0].distance_to(u.pts[0]) < 1.5
		contacts.append([t, u, maxf(h[0], 0.0), minf(h[1], t.length), maxf(h[2], 0.0), minf(h[3], u.length), fork, false])
