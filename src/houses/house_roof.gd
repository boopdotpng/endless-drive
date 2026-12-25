class_name HouseRoof
## Weighted straight skeleton of a simple polygon, as the pieces each edge sweeps while it moves inwards.
## An edge of weight 1 sweeps a sloping roof face; weight 0 stands still and so sweeps a vertical gable.
## Pieces meet exactly by construction, so the roof is closed for every input that finishes.

const EPS := 0.01

## Shoelace area; footprints in this kit are kept negative, so that walls read left to right from outside.
static func area(p: PackedVector2Array) -> float:
	var a := 0.0
	var q := p[p.size() - 1]
	for b in p:
		a += q.x * b.y - b.x * q.y
		q = b
	return a * 0.5

## Remove noise: repeated points, straight-through points and spikes; then set the winding.
static func clean(p: PackedVector2Array, tol := 0.12) -> PackedVector2Array:
	var out := p.duplicate()
	if out.size() > 1 and out[0].distance_to(out[out.size() - 1]) < 0.05:
		out.remove_at(out.size() - 1)
	var again := true
	while again and out.size() > 3:
		again = false
		var n := out.size()
		for i in n:
			var a := out[(i + n - 1) % n]
			var b := out[i]
			var c := out[(i + 1) % n]
			var ac := c - a
			var l := ac.length()
			var ab := b - a
			var dev := absf(ac.cross(ab)) / l if l > 0.01 else 0.0
			if ab.length() < 0.25 or dev < tol or (ab.normalized().dot((c - b).normalized()) < -0.985):
				out.remove_at(i)
				again = true
				break
	if out.size() >= 3 and area(out) > 0.0:
		out.reverse()
	return out

## Move each edge outwards by its own distance (mitred). Returns the same vertex count.
static func offset(p: PackedVector2Array, d: PackedFloat32Array) -> PackedVector2Array:
	var n := p.size()
	var out := PackedVector2Array()
	out.resize(n)
	for i in n:
		var e0 := (p[i] - p[(i + n - 1) % n]).normalized()
		var e1 := (p[(i + 1) % n] - p[i]).normalized()
		var n0 := Vector2(-e0.y, e0.x)
		var n1 := Vector2(-e1.y, e1.x)
		var a := d[(i + n - 1) % n]
		var b := d[i]
		var det := n0.cross(n1)
		var m: Vector2
		if absf(det) < 0.05:
			m = (n0 + n1).normalized() * maxf(a, b)
		else:
			m = Vector2(a * n1.y - b * n0.y, n0.x * b - n1.x * a) / det
			var lim := 2.6 * maxf(absf(a), absf(b))
			if m.length() > lim:
				m = m.normalized() * lim
		out[i] = p[i] + m
	return out

## Like offset, but shrinks the distances until no edge turns inside out. Scales d in place.
static func eaves(p: PackedVector2Array, d: PackedFloat32Array) -> PackedVector2Array:
	var n := p.size()
	for tries in 6:
		var e := offset(p, d)
		var good := true
		for i in n:
			var j := i + 1 if i + 1 < n else 0
			if (e[j] - e[i]).dot(p[j] - p[i]) < 0.03 * p[i].distance_to(p[j]):
				good = false
				break
		if good:
			return e
		for i in n:
			d[i] *= 0.6 if tries < 5 else 0.0
	return p

static func _velocities(e: PackedInt32Array, nrm: PackedVector2Array, w: PackedFloat32Array) -> PackedVector2Array:
	var n := e.size()
	var out := PackedVector2Array()
	out.resize(n)
	for i in n:
		var ea := e[i - 1] if i > 0 else e[n - 1]
		var eb := e[i]
		var na := nrm[ea]
		var nb := nrm[eb]
		var wa := w[ea]
		var wb := w[eb]
		var det := na.x * nb.y - na.y * nb.x
		if absf(det) < 0.002:
			if absf(wa - wb) > 0.01: # A gable in line with an eave: it hips from here up.
				w[ea] = maxf(wa, wb)
				w[eb] = w[ea]
				return _velocities(e, nrm, w)
			out[i] = na * wa
		else:
			out[i] = Vector2(wa * nb.y - wb * na.y, na.x * wb - nb.x * wa) / det
	return out

## poly: negative shoelace. weight per edge. Stops at tmax and closes with flat caps.
## Returns {ok, faces: Array of [edge, a0, b0, b1, a1, t0, t1, weight], caps: Array of [points, t],
## ridges: Array of [a, b, t], top}.
static func sweep(poly: PackedVector2Array, weight: PackedFloat32Array, tmax := 1e9) -> Dictionary:
	var n0 := poly.size()
	var w := weight.duplicate()
	var dir := PackedVector2Array()
	var nrm := PackedVector2Array()
	var pc := poly[0]
	var pts := PackedVector2Array()
	var eid := PackedInt32Array()
	for i in n0:
		var d := (poly[(i + 1) % n0] - poly[i]).normalized()
		dir.append(d)
		nrm.append(Vector2(d.y, -d.x))
		pts.append(poly[i] - pc)
		eid.append(i)
	var faces := []
	var caps := []
	var ridges := []
	var top := 0.0
	var ok := true
	var zero := PackedFloat32Array()
	zero.resize(n0)
	# A loop: points, edge ids, start left, start right, start time, time.
	var stack := [[pts, eid, pts.duplicate(), _rot(pts), zero, 0.0]]
	var guard := n0 * 8 + 16
	while not stack.is_empty():
		var lp: Array = stack.pop_back()
		var p: PackedVector2Array = lp[0]
		var e: PackedInt32Array = lp[1]
		var sa: PackedVector2Array = lp[2]
		var sb: PackedVector2Array = lp[3]
		var st: PackedFloat32Array = lp[4]
		var t: float = lp[5]
		var n := p.size()
		guard -= 1
		var vel := _velocities(e, nrm, w)
		var best := tmax - t
		var hit_v := -1
		var hit_e := -1
		# Edges that shrink to nothing.
		for i in n:
			var j := i + 1 if i + 1 < n else 0
			var d := dir[e[i]]
			var rate := d.dot(vel[j] - vel[i])
			if rate < -1e-5:
				var dt := maxf(d.dot(p[j] - p[i]), 0.0) / -rate
				if dt < best:
					best = dt
		# Reflex corners that run into another edge.
		if n > 4:
			for i in n:
				var pe := e[i - 1] if i > 0 else e[n - 1]
				if dir[pe].cross(dir[e[i]]) <= 0.002:
					continue
				var pv := p[i]
				var vv := vel[i]
				var im := i - 1 if i > 0 else n - 1
				for j in n:
					if j == i or j == im:
						continue
					var nn := nrm[e[j]]
					var close := w[e[j]] - vv.dot(nn)
					if close < 1e-5:
						continue
					var dist := (pv - p[j]).dot(nn)
					if dist < -EPS or dist > close * best:
						continue
					var dt := maxf(dist, 0.0) / close
					var x := pv + vv * dt
					var j2 := j + 1 if j + 1 < n else 0
					var dj := dir[e[j]]
					if dj.dot(x - p[j] - vel[j] * dt) < -EPS or dj.dot(p[j2] + vel[j2] * dt - x) < -EPS:
						continue
					if dt < best - 1e-6 or hit_v < 0:
						best = dt
						hit_v = i
						hit_e = j
		if guard < 0:
			ok = false
			best = 0.0
		best = maxf(best, 0.0)
		t += best
		top = maxf(top, t)
		for i in n:
			p[i] += vel[i] * best
		if t >= tmax - 1e-5 or guard < 0:
			for i in n:
				faces.append([e[i], sa[i] + pc, sb[i] + pc, p[(i + 1) % n] + pc, p[i] + pc, st[i], t, w[e[i]]])
			var cp := PackedVector2Array()
			for q in p:
				cp.append(q + pc)
			caps.append([cp, t])
			continue
		# New loops as [points, edges, source slot].
		var parts := []
		if hit_v >= 0:
			var p1 := PackedVector2Array()
			var e1 := PackedInt32Array()
			var s1 := PackedInt32Array()
			var k := hit_v
			while true:
				p1.append(p[k]); e1.append(e[k]); s1.append(k)
				if k == hit_e:
					break
				k = (k + 1) % n
			var p2 := PackedVector2Array([p[hit_v]])
			var e2 := PackedInt32Array([e[hit_e]])
			var s2 := PackedInt32Array([-1])
			k = (hit_e + 1) % n
			while k != hit_v:
				p2.append(p[k]); e2.append(e[k]); s2.append(k)
				k = (k + 1) % n
			parts = [[p1, e1, s1], [p2, e2, s2]]
		else:
			var ids := PackedInt32Array()
			for i in n:
				ids.append(i)
			parts = [[p.duplicate(), e.duplicate(), ids]]
		var kept := PackedByteArray()
		kept.resize(n)
		for part: Array in parts:
			var q: PackedVector2Array = part[0]
			var qe: PackedInt32Array = part[1]
			var qs: PackedInt32Array = part[2]
			var r0 := ridges.size()
			_tidy(q, qe, qs, dir, ridges)
			for i in range(r0, ridges.size()):
				ridges[i] = [ridges[i][0] + pc, ridges[i][1] + pc, t]
			var m := q.size()
			if m < 3:
				if m == 2:
					ridges.append([q[0] + pc, q[1] + pc, t])
				continue
			var girth := 0.0
			for i in m:
				girth += q[i].distance_to(q[i - 1])
			if area(q) > -0.012 * girth: # A sliver a centimetre or two wide: this is the ridge.
				var far := 0
				for i in m:
					if q[i].distance_squared_to(q[i - 1]) > q[far].distance_squared_to(q[far - 1]):
						far = i
				ridges.append([q[far] + pc, q[far - 1] + pc, t])
				continue
			var na := PackedVector2Array()
			var nb := PackedVector2Array()
			var nt := PackedFloat32Array()
			for i in m:
				var o := qs[i]
				if o >= 0 and qs[i - 1 if i > 0 else m - 1] == (o + n - 1) % n and qs[(i + 1) % m] == (o + 1) % n:
					kept[o] = 1
					na.append(sa[o]); nb.append(sb[o]); nt.append(st[o])
				else:
					na.append(q[i]); nb.append(q[(i + 1) % m]); nt.append(t)
			stack.append([q, qe, na, nb, nt, t])
		for i in n:
			if kept[i] == 0 and t - st[i] > 1e-5:
				faces.append([e[i], sa[i] + pc, sb[i] + pc, p[(i + 1) % n] + pc, p[i] + pc, st[i], t, w[e[i]]])
	return {"ok": ok, "faces": faces, "caps": caps, "ridges": ridges, "top": top}

static func _rot(p: PackedVector2Array) -> PackedVector2Array:
	var q := p.slice(1)
	q.append(p[0])
	return q

## Drop vanished edges and flat spikes after an event.
static func _tidy(p: PackedVector2Array, e: PackedInt32Array, s: PackedInt32Array, dir: PackedVector2Array, ridges: Array) -> void:
	var i := 0
	var calm := 0
	while p.size() >= 3 and calm < p.size():
		var n := p.size()
		i = i % n
		var j := (i + 1) % n
		if p[i].distance_squared_to(p[j]) < EPS * EPS:
			p.remove_at(i); e.remove_at(i); s.remove_at(i)
			calm = 0
			i = maxi(i - 1, 0)
			continue
		var h := (i + n - 1) % n
		if dir[e[h]].dot(dir[e[i]]) < -0.99999:
			if p[h].distance_squared_to(p[i]) <= p[i].distance_squared_to(p[j]):
				ridges.append([p[h], p[i]])
				e[h] = e[i]
				s[h] = s[i]
			else:
				ridges.append([p[i], p[j]])
			p.remove_at(i); e.remove_at(i); s.remove_at(i)
			calm = 0
			i = maxi(mini(i, h) - 1, 0)
			continue
		i += 1
		calm += 1

## Ground area covered by a sweep, to check that it closed.
static func covered(r: Dictionary) -> float:
	var a := 0.0
	for f: Array in r.faces:
		a -= area(PackedVector2Array([f[1], f[2], f[3], f[4]]))
	for c: Array in r.caps:
		a -= area(c[0])
	return a

## Snap nearly square plans to square, and drop jogs too small to read. Falls back to the input.
static func square_up(p: PackedVector2Array) -> PackedVector2Array:
	var n := p.size()
	if n < 4:
		return p
	var acc := Vector2.ZERO # Dominant direction, folded over 90 degrees.
	for i in n:
		var d := p[(i + 1) % n] - p[i]
		acc += Vector2.from_angle(d.angle() * 4.0) * d.length()
	var base := acc.angle() / 4.0
	var mid := PackedVector2Array()
	var dir := PackedVector2Array()
	for i in n:
		var a := p[i]
		var b := p[(i + 1) % n]
		var ang := (b - a).angle()
		var snap := base + roundf((ang - base) / (PI * 0.5)) * PI * 0.5
		var dv := Vector2.from_angle(snap if absf(angle_difference(ang, snap)) < 0.16 else ang)
		var m := (a + b) * 0.5
		var k := dir.size() - 1
		if k >= 0 and absf(dir[k].cross(dv)) < 0.02 and dir[k].dot(dv) > 0.0:
			mid[k] = (mid[k] + m) * 0.5
		else:
			dir.append(dv)
			mid.append(m)
	if dir.size() > 3 and absf(dir[0].cross(dir[dir.size() - 1])) < 0.02 and dir[0].dot(dir[dir.size() - 1]) > 0.0:
		dir.remove_at(dir.size() - 1)
		mid.remove_at(mid.size() - 1)
	n = dir.size()
	var out := PackedVector2Array()
	for i in n:
		var h := (i + n - 1) % n
		var det := dir[h].cross(dir[i])
		if absf(det) < 0.1:
			return p
		out.append(mid[h] + dir[h] * ((mid[i] - mid[h]).cross(dir[i]) / det))
	var a0 := area(p)
	if absf(area(out) - a0) > absf(a0) * 0.06:
		return p
	for i in n:
		if (out[(i + 1) % n] - out[i]).dot(dir[i]) < 0.2:
			return p
	return out if not Geometry2D.triangulate_polygon(out).is_empty() else p
