extends RefCounted
## Finds where a passage may start or end on the lanes of a world. Pure functions of a snapshot, so they run on a worker.

const STEP := 4.0               ## Metres between samples, everywhere in src/journey/.

## What a plan returns.
class Plan:
	var ok := false
	var at := 0.0               ## Metres from the start of the search to the first sample.
	var line := PackedVector3Array()   ## Lane centre, every STEP metres.
	var tilt := PackedFloat32Array()   ## Cross slope, + rises to the right.
	var lo := -2.6              ## Carriageway left and right of the lane centre.
	var hi := 2.6
	var speed := 20.0
	var ids := {}               ## Lanes the line runs on.
	var added: Array[Lane] = [] ## Lanes followed past the end of the autopilot's own path.
	var dead_end := false       ## The road stops at the end of the line.
	var why := ""

## The lane line from a point, `length` metres on. lead: points already decided (the autopilot's path), last: lane they end on.
static func chain(lanes: Array[Lane], p: Vector3, fwd: Vector3, length: float, lead := PackedVector3Array(), last := -1, reach := 7.0) -> Plan:
	var out := Plan.new()
	var by := {}
	for l in lanes:
		by[l.id] = l
	var pts := PackedVector3Array()
	var lane: Lane
	var from := 0
	if lead.size() > 3:
		pts = lead.duplicate()
		lane = by.get(last)
		if lane:
			from = lane.points.size()
	else:
		var best := INF
		for l in lanes:
			for i in l.points.size() - 1:
				var a := l.points[i]
				var b := l.points[i + 1]
				if minf(a.x, b.x) > p.x + reach or maxf(a.x, b.x) < p.x - reach or minf(a.z, b.z) > p.z + reach or maxf(a.z, b.z) < p.z - reach:
					continue
				var q := Geometry3D.get_closest_point_to_segment(p, a, b)
				var d := Vector2(q.x - p.x, q.z - p.z).length() + absf(q.y - p.y) * 0.8 + 9.0 * (1.0 - fwd.dot((b - a).normalized()))
				if d < best:
					best = d
					lane = l
					from = i + 1
					pts = PackedVector3Array([q])
		if lane == null or best > reach:
			out.why = "no lane here"
			return out
	if lane:
		out.ids[lane.id] = true
		out.speed = lane.speed
	var run := 0.0
	for i in pts.size() - 1:
		run += pts[i].distance_to(pts[i + 1])
	while lane and run < length:
		for i in range(from, lane.points.size()):
			var q := lane.points[i]
			var d := pts[-1].distance_to(q)
			if d > 0.3:
				pts.append(q)
				run += d
		if lane.next.is_empty():
			out.dead_end = true
			break
		var dir := (pts[-1] - pts[maxi(pts.size() - 3, 0)]).normalized()
		var turn := -2.0
		var pick: Lane
		for id in lane.next:
			var n: Lane = by.get(id)
			if n and n.points.size() > 1:
				var t := dir.dot((n.points[mini(3, n.points.size() - 1)] - n.points[0]).normalized())
				if t > turn:
					turn = t
					pick = n
		if pick == null or out.ids.has(pick.id):
			break
		lane = pick
		from = 0
		out.ids[lane.id] = true
		out.added.append(lane)
	out.line = resample(pts)
	out.ok = out.line.size() > 8
	return out

static func resample(pts: PackedVector3Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	if pts.is_empty():
		return out
	out.append(pts[0])
	var last := pts[0]
	for i in range(1, pts.size()):
		while last.distance_to(pts[i]) >= STEP:
			last = last.move_toward(pts[i], STEP)
			out.append(last)
	for pass_i in 4:            ## Round off corners and lane joints.
		var q := out.duplicate()
		for i in range(1, out.size() - 1):
			out[i] = q[i].lerp((q[i - 1] + q[i + 1]) * 0.5, 0.6)
	return out

static func flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0, v.z).normalized()

## Pick `need` metres of road that a tube can cover, between near and far metres along the line.
static func fit(road: Plan, lanes: Array[Lane], near: float, far: float, need: float, max_grade := 0.14) -> Plan:
	var out := Plan.new()
	var n := road.line.size()
	var count := int(need / STEP)
	if n < count + 4:
		out.why = "road too short (%.0f m)" % (n * STEP)
		return out
	var best := 1e9
	var pick := -1
	var bend := PackedFloat32Array()
	var grade := PackedFloat32Array()
	var crest := PackedFloat32Array()
	bend.resize(n)
	grade.resize(n)
	crest.resize(n)
	for i in range(1, n - 1):
		grade[i] = (road.line[i + 1].y - road.line[i - 1].y) / (2.0 * STEP)
	for i in range(2, n - 2):
		bend[i] = absf(flat(road.line[i] - road.line[i - 2]).signed_angle_to(flat(road.line[i + 2] - road.line[i]), Vector3.UP)) / (2.0 * STEP)
		crest[i] = absf(grade[i + 1] - grade[i - 1]) / (2.0 * STEP)
	var cross := _crossings(road.line, lanes)
	for a in range(int(near / STEP), mini(int(far / STEP), n - count - 1), 3):
		var worst := 0.0
		var turn := 0.0
		var mess := 0.0
		var worst_crest := 0.0
		var worst_grade := 0.0
		var crest_sum := 0.0
		for i in range(a, a + count):
			worst = maxf(worst, bend[i])
			turn += bend[i] * STEP
			mess += 1.0 if cross[i] else 0.0
			worst_crest = maxf(worst_crest, crest[i])
			worst_grade = maxf(worst_grade, absf(grade[i]))
			crest_sum += crest[i] * STEP
		if worst > 0.030 or turn > 1.5 or worst_crest > 0.018 or worst_grade > max_grade:
			continue
		var lip := 0.0          ## The mouth itself wants a straight, clear piece of road.
		for i in range(maxi(a - 8, 0), a + 6):
			lip += bend[i] * 40.0 + crest[i] * 50.0 + (1.5 if cross[i] else 0.0)
		var tail := 0.0
		for i in range(a + count - 6, mini(a + count + 8, n)):
			tail += bend[i] * 20.0 + crest[i] * 40.0 + (1.0 if cross[i] else 0.0)
		var score := a * STEP * 0.004 + mess * 0.12 + lip * 0.5 + tail * 0.3 + turn + crest_sum * 6.0 + worst_grade * 4.0
		if score < best:
			best = score
			pick = a
	if pick < 0:
		out.why = "no straight piece in %.0f m" % (n * STEP)
		return out
	out.ok = true
	out.at = pick * STEP
	out.line = road.line.slice(pick, pick + count + 1)
	out.ids = road.ids
	out.speed = road.speed
	out.added = road.added
	_width(out, lanes)
	return out

## True where another road crosses the line at the same level.
static func _crossings(line: PackedVector3Array, lanes: Array[Lane]) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(line.size())
	var cells := {}
	for i in line.size():
		cells[Vector2i(floori(line[i].x / 12.0), floori(line[i].z / 12.0))] = i
	for l in lanes:
		for j in l.points.size() - 1:
			var a := l.points[j]
			var b := l.points[j + 1]
			var n := mini(int(a.distance_to(b) / 9.0) + 1, 60)
			for k in n:
				var q := a.lerp(b, float(k) / n)
				var i: int = cells.get(Vector2i(floori(q.x / 12.0), floori(q.z / 12.0)), -1)
				if i < 1 or i >= line.size() - 1 or absf(q.y - line[i].y) > 4.0:
					continue
				if absf(flat(b - a).dot(flat(line[i + 1] - line[i - 1]))) < 0.8:
					out[i] = 1
	return out

## Which lanes the tube covers: ours, those that run beside it our way, or on a two-lane road the oncoming one.
static func _width(p: Plan, lanes: Array[Lane]) -> void:
	var found: Array[Array] = []
	for i: int in [3, p.line.size() / 3, p.line.size() / 2, p.line.size() * 3 / 4, p.line.size() - 4]:
		found.append(_beside(p.line[i], flat(p.line[i + 1] - p.line[i - 1]), lanes))
	p.lo = -30.0
	p.hi = 30.0
	for f in found:
		p.lo = maxf(p.lo, f[0])
		p.hi = minf(p.hi, f[1])
	# Cross slope from the neighbour with the widest reach.
	p.tilt.resize(p.line.size())
	var near := _corridor(p.line, lanes)
	for i in p.line.size():
		var a := p.line[i]
		var r := flat(p.line[mini(i + 1, p.line.size() - 1)] - p.line[maxi(i - 1, 0)]).cross(Vector3.UP)
		var wide := 2.0
		for s: Array in near.get(Vector2i(floori(a.x / 16.0), floori(a.z / 16.0)), []):
			if minf(s[0].x, s[1].x) > a.x + 12.0 or maxf(s[0].x, s[1].x) < a.x - 12.0 or minf(s[0].z, s[1].z) > a.z + 12.0 or maxf(s[0].z, s[1].z) < a.z - 12.0:
				continue
			var q := Geometry3D.get_closest_point_to_segment(a, s[0], s[1]) - a
			var side := q.dot(r)
			if absf(side) > wide and side > p.lo - 0.5 and side < p.hi + 0.5 and absf(q.y) < 1.2 and absf(q.length() - absf(side)) < 0.6 and absf(flat(s[1] - s[0]).dot(r)) < 0.2:
				wide = absf(side)
				p.tilt[i] = clampf(q.y / side, -0.12, 0.12)
	for pass_i in 6:
		var q := p.tilt.duplicate()
		for i in range(1, q.size() - 1):
			p.tilt[i] = (q[i - 1] + q[i] * 2.0 + q[i + 1]) * 0.25

static func _corridor(line: PackedVector3Array, lanes: Array[Lane]) -> Dictionary:
	var out := {}
	for q in line:
		for x in [-1, 0, 1]:
			for z in [-1, 0, 1]:
				out.get_or_add(Vector2i(floori(q.x / 16.0) + x, floori(q.z / 16.0) + z), [])
	for l in lanes:
		for j in l.points.size() - 1:
			var a := l.points[j]
			var b := l.points[j + 1]
			var seen := {}
			var n := mini(int(a.distance_to(b) / 8.0) + 1, 80)
			for k in n + 1:
				var q := a.lerp(b, float(k) / n)
				var c := Vector2i(floori(q.x / 16.0), floori(q.z / 16.0))
				if out.has(c) and not seen.has(c):
					seen[c] = true
					out[c].append([a, b])
	return out

static func _beside(p: Vector3, dir: Vector3, lanes: Array[Lane]) -> Array:
	var right := dir.cross(Vector3.UP)
	var same: Array[Vector2] = [Vector2(0, 3.5)]
	var against: Array[Vector2] = []
	for l in lanes:
		for j in l.points.size() - 1:
			var a := l.points[j]
			var b := l.points[j + 1]
			if minf(a.x, b.x) > p.x + 18.0 or maxf(a.x, b.x) < p.x - 18.0 or minf(a.z, b.z) > p.z + 18.0 or maxf(a.z, b.z) < p.z - 18.0:
				continue
			var q := Geometry3D.get_closest_point_to_segment(p, a, b) - p
			if absf(q.dot(dir)) > 2.5 or absf(q.y) > 2.0:
				continue
			var face := flat(b - a).dot(dir)
			if face > 0.95:
				same.append(Vector2(q.dot(right), l.width))
			elif face < -0.95:
				against.append(Vector2(q.dot(right), l.width))
	var lo := -1.8
	var hi := 1.8
	for pass_i in 4:
		for o in same:
			if o.x > hi and o.x - o.y * 0.5 < hi + 0.9 and o.x + o.y * 0.5 - lo < 15.0:
				hi = o.x + o.y * 0.5
			if o.x < lo and o.x + o.y * 0.5 > lo - 0.9 and hi - o.x + o.y * 0.5 < 15.0:
				lo = o.x - o.y * 0.5
	if hi - lo < 4.6:
		for o in against:
			if o.x < 0.0 and o.x + o.y * 0.5 > lo - 1.6:
				lo = minf(lo, o.x - o.y * 0.5)
			elif o.x > 0.0 and o.x - o.y * 0.5 < hi + 1.6:
				hi = maxf(hi, o.x + o.y * 0.5)
	return [lo, hi]

## Ids of the lanes that run through or across the tube of a plan. Traffic keeps off them while it stands.
static func under(p: Plan, lanes: Array[Lane]) -> Dictionary:
	var out := {}
	var cells := {}
	for i in p.line.size():
		for x in [-1, 0, 1]:
			for z in [-1, 0, 1]:
				cells[Vector2i(floori(p.line[i].x / 8.0) + x, floori(p.line[i].z / 8.0) + z)] = i
	for l in lanes:
		for j in l.points.size() - 1:
			if out.has(l.id):
				break
			var a := l.points[j]
			var b := l.points[j + 1]
			var n := mini(int(a.distance_to(b) / 4.0) + 1, 100)
			for k in n + 1:
				var q := a.lerp(b, float(k) / n)
				var i: int = cells.get(Vector2i(floori(q.x / 8.0), floori(q.z / 8.0)), -1)
				if i < 0 or absf(q.y - p.line[i].y) > 3.5:
					continue
				var d := flat(p.line[mini(i + 1, p.line.size() - 1)] - p.line[maxi(i - 1, 0)])
				var side := (q - p.line[i]).dot(d.cross(Vector3.UP))
				if side > p.lo - 0.4 and side < p.hi + 0.4 and absf((q - p.line[i]).dot(d)) < 9.0:
					out[l.id] = true
					break
	return out
