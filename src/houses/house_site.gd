class_name HouseSite
## Works out what real map data does not say: which street a building faces, its setback, lot width,
## tract, order along the street, and which small buildings are detached garages. Thread-safe.

const CELL := 48.0

static func _key(p: Vector2) -> Vector2i:
	return Vector2i(int(floorf(p.x / CELL)), int(floorf(p.y / CELL)))

## buildings: Array of {poly: PackedVector2Array (x, z), height, year, tag, id, units, levels}
## roads: Array of {points: PackedVector2Array, half: float (half width in metres), id: int}; leave out motorways and service lanes
## pools: Array[PackedVector2Array]. verge: kerb to front lot line, i.e. the pavement and strip.
## Returns one info Dictionary per building (see HouseKit). Take buildings a lot's depth beyond the
## chunk edge into account by passing them too and ignoring their results.
static func derive(buildings: Array, roads: Array, region: String, pools: Array = [], verge := 2.6) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var grid := {}
	for ri in roads.size():
		var pts: PackedVector2Array = roads[ri].points
		var s := 0.0
		for i in pts.size() - 1:
			var a := pts[i]
			var b := pts[i + 1]
			var l := a.distance_to(b)
			var n := maxi(1, int(l / 20.0))
			for j in n:
				var k := _key(a.lerp(b, (j + 0.5) / n))
				if not grid.has(k):
					grid[k] = []
				grid[k].append([a.lerp(b, float(j) / n), a.lerp(b, float(j + 1) / n), ri, s + l * j / n])
			s += l
	var mid := PackedVector2Array()
	var area := PackedFloat32Array()
	var near := {}
	for bi in buildings.size():
		var poly: PackedVector2Array = buildings[bi].poly
		var c := Vector2.ZERO
		for q in poly:
			c += q
		c /= maxi(poly.size(), 1)
		mid.append(c)
		area.append(absf(HouseRoof.area(poly)) if poly.size() > 2 else 0.0)
		var k := _key(c)
		if not near.has(k):
			near[k] = []
		near[k].append(bi)
	var order := []
	for bi in buildings.size():
		var src: Dictionary = buildings[bi]
		var info := {"region": region, "year": src.get("year", 0), "tag": src.get("tag", "yes"), "units": src.get("units", 1), "street": Vector2(0, 1), "setback": 7.0,
			"left": 2.5, "right": 2.5, "back": 8.0, "tract": 0, "index": bi, "garage": true, "pools": []}
		if src.get("levels", 0) > 0:
			info.levels = src.levels
		out.append(info)
		var c := mid[bi]
		var best := 1e9
		var hit := []
		var k0 := _key(c)
		for ring in 3:
			for gx in range(-ring, ring + 1):
				for gy in range(-ring, ring + 1):
					if maxi(absi(gx), absi(gy)) != ring:
						continue
					for g: Array in grid.get(k0 + Vector2i(gx, gy), []):
						var q := Geometry2D.get_closest_point_to_segment(c, g[0], g[1])
						var d: float = c.distance_to(q) - roads[g[2]].half
						if d < best:
							best = d
							hit = [q, g]
			if best < CELL * ring:
				break
		if hit.is_empty():
			continue
		var g: Array = hit[1]
		var t: Vector2 = (g[1] - g[0]).normalized()
		var f := Vector2(-t.y, t.x)
		var side := 1
		if f.dot(hit[0] - c) < 0.0:
			f = -f
			side = 0
		# Past the end of a street (cul-de-sac): face the end itself.
		if absf((hit[0] - c).normalized().dot(f)) < 0.85:
			f = (hit[0] - c).normalized()
		f = _settle(buildings[bi].poly, f)
		info.street = f
		var fwd := -1e9
		for q: Vector2 in src.poly:
			fwd = maxf(fwd, q.dot(f))
		info.setback = maxf(hit[0].dot(f) - roads[g[2]].half - verge - fwd, 0.6)
		var s: float = g[3] + g[0].distance_to(hit[0])
		info.tract = hash(Vector4i(roads[g[2]].get("id", g[2]), int(s / 260.0), int(src.get("year", 0)) / 6, side))
		order.append([g[2] * 2 + side, s, bi])
	order.sort_custom(func(x: Array, y: Array) -> bool: return x[0] < y[0] or (x[0] == y[0] and x[1] < y[1]))
	var count := 0
	for j in order.size():
		if area[order[j][2]] >= 62.0:
			count += 1
		out[order[j][2]].index = count
	# Neighbours: half the gap to each side and behind.
	for bi in buildings.size():
		if area[bi] < 62.0:
			continue
		var info := out[bi]
		var f: Vector2 = info.street
		var r := Vector2(f.y, -f.x)
		var bb := HousePlan._bounds(buildings[bi].poly, f, r)
		var gl := 14.0
		var gr := 14.0
		var gb := 34.0
		var k0 := _key(mid[bi])
		for gx in range(-1, 2):
			for gy in range(-1, 2):
				for o: int in near.get(k0 + Vector2i(gx, gy), []):
					if o == bi or mid[o].distance_squared_to(mid[bi]) > 3600.0:
						continue
					var ob := HousePlan._bounds(buildings[o].poly, f, r)
					if area[o] < 62.0:
						# A small building behind and within the plot width is this house's garage or shed.
						if ob.get_center().y < bb.get_center().y and ob.get_center().x > bb.position.x - 5.0 and ob.get_center().x < bb.end.x + 5.0 and bb.position.y - ob.end.y < 16.0:
							if area[o] > 26.0:
								info.garage = false
							out[o].street = f
							out[o].tract = info.tract
							out[o].index = info.index
							out[o].owner = bi
						continue
					if ob.end.y > bb.position.y + 1.0 and ob.position.y < bb.end.y - 1.0:
						if ob.get_center().x < bb.get_center().x: gl = minf(gl, maxf(bb.position.x - ob.end.x, 0.4))
						else: gr = minf(gr, maxf(ob.position.x - bb.end.x, 0.4))
					elif ob.end.y < bb.position.y + 1.0 and ob.end.x > bb.position.x and ob.position.x < bb.end.x:
						gb = minf(gb, bb.position.y - ob.end.y)
		info.left = clampf(gl * 0.5, 0.3, 5.0)
		info.right = clampf(gr * 0.5, 0.3, 5.0)
		info.back = clampf(gb * 0.5, 0.8, 16.0)
	for pool: PackedVector2Array in pools:
		if pool.size() < 3:
			continue
		var c := Vector2.ZERO
		for q in pool:
			c += q / pool.size()
		var best := 900.0
		var who := -1
		var k0 := _key(c)
		for gx in range(-1, 2):
			for gy in range(-1, 2):
				for o: int in near.get(k0 + Vector2i(gx, gy), []):
					var d := mid[o].distance_squared_to(c)
					if area[o] >= 62.0 and d < best:
						best = d
						who = o
		if who >= 0:
			out[who].pools.append(pool)
	return out

## Turn the facing onto the building's own axis when they nearly agree, so street walls count as street walls.
static func _settle(poly: PackedVector2Array, f: Vector2) -> Vector2:
	var best := f
	var bl := 0.0
	for i in poly.size():
		var e := poly[(i + 1) % poly.size()] - poly[i]
		var l := e.length()
		if l < 1.5:
			continue
		var n := Vector2(-e.y, e.x) / l
		if n.dot(f) < 0.0:
			n = -n
		var w := l * pow(maxf(n.dot(f), 0.0), 6.0)
		if n.dot(f) > 0.76 and w > bl:
			bl = w
			best = n
	return best
