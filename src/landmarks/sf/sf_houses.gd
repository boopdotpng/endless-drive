class_name SfHouses
## San Francisco row houses on real footprints and real slopes. Geometry goes into a HouseBatch, so it shares the house shaders.
##
## Worker:  var infos := SfHouses.derive(buildings, roads, ground_at)
##          for b in chunk: var p := SfHouses.plan(b.poly, b.height, infos[i], b.id)
##            SfHouses.emit(p, 0, near); SfHouses.emit(p, 1, mid); SfHouses.emit(p, 2, far)
## Main:    HouseKit.prepare() once before any worker starts, then add_child(batch.make_nodes(begin, end)).
## Footprints are (x, z) in metres near the chunk origin, y is the caller's height; ground_at(x, z) -> y must be thread-safe.
## buildings / roads: as HouseSite.derive (poly, height, id, tag / points, half, id). One building may carry `district`.
##
## info keys: street Vector2 (unit, towards the street), ground_at Callable or ground float, setback (wall to pavement edge),
##   party PackedFloat32Array per footprint edge: roof height of the house against it, or -1e9 when open; roof float (absolute),
##   side Vector2 second street on a corner, tract int, index int, district, style (force one of STYLES), colours (palette index).
const S := preload("res://src/houses/house_style.gd")
const STYLES := ["italianate", "stick", "queen_anne", "edwardian", "marina", "sunset", "shop", "lady"]
const DISTRICTS := {
	"victorian": ["italianate", 4, "stick", 3, "queen_anne", 3, "edwardian", 3],
	"edwardian": ["edwardian", 6, "italianate", 2, "marina", 1],
	"marina": ["marina", 8, "edwardian", 1],
	"sunset": ["sunset", 9, "marina", 1],
}
## [body, trim, accent]: soft colours that sit together in a row.
const PAINTED := [["#C9BFA6", "#F0EADB", "#5B6B62"], ["#8FA5A6", "#EFE9DC", "#7A3B33"], ["#D8B9A0", "#F3ECDF", "#6B4A52"], ["#A9B596", "#F0EAD8", "#4C5A48"],
	["#D9C68F", "#F5EFDF", "#8A5A3C"], ["#8E9BB5", "#EEEAE2", "#3E4763"], ["#C98F7E", "#F2E8DA", "#5C2F33"], ["#B7A7BC", "#F1ECE6", "#5A4668"], ["#E2D9C6", "#FBF7EC", "#7C8A93"], ["#7F9480", "#EDE6D3", "#9A5B3A"]]
const PASTEL := [["#E8D3B4", "#F7F0E2", "#8A5A44"], ["#E3BFAE", "#F6EDE1", "#7A4B46"], ["#CBD5C4", "#F4F0E4", "#5F7264"], ["#EBDDAF", "#F8F3E4", "#8C6A3F"], ["#C5D3DA", "#F3F1EA", "#566878"], ["#EFE6D6", "#FBF8F0", "#94694E"], ["#D9C3C6", "#F5EEE9", "#76525C"], ["#D3C7AE", "#F2ECDD", "#6B5B45"]]
## The seven Painted Ladies, 710 to 722 Steiner Street, south to north. [osm way, lat, lon, body, trim, accent]
const LADIES := [[261412896, 37.776068, -122.432707, "#B9C7B4", "#F4EFE0", "#6E7F6C"], [261412895, 37.776131, -122.432721, "#E7D9A8", "#FBF6E6", "#A8743E"], [261412900, 37.776196, -122.432736, "#9DB4C4", "#F5F1E8", "#4E6580"],
	[261412894, 37.776258, -122.432747, "#E4C5A9", "#FAF3E6", "#9A5546"], [261412879, 37.776320, -122.432759, "#C9CDB0", "#F6F2E2", "#77804F"], [261412899, 37.776383, -122.432771, "#D9B7B0", "#F8F0E8", "#7C4650"], [261412887, 37.776465, -122.432771, "#A7B8A8", "#F3EEDF", "#54685C"]]
const ROOF_C := Color(0.40, 0.38, 0.36)
const NONE := -1e9

## A sensible default when the map says nothing about a quarter.
static func district(lat: float, lon: float) -> String:
	if lon < -122.4625 and lat < 37.788:
		return "sunset"
	if lat > 37.7985 and lon < -122.4305 and lon > -122.449:
		return "marina"
	return "victorian" if lat < 37.796 and lon < -122.418 else "edwardian"

static func roof_height(b: Dictionary, ground: float) -> float:
	var h: float = b.get("height", 0.0)
	return ground + (h if h > 3.0 else 8.6 + 2.8 * fposmod(int(b.get("id", 0)) * 0.6180339, 1.0))

## Street, setback, neighbours, shared walls and corners for a list of buildings.
static func derive(buildings: Array, roads: Array, ground_at: Callable, pavement := 3.0) -> Array[Dictionary]:
	var out := HouseSite.derive(buildings, roads, "sf", [], pavement)
	var grid := {}
	var roofs := PackedFloat32Array()
	for i in buildings.size():
		var c := _centre(buildings[i].poly)
		roofs.append(roof_height(buildings[i], ground_at.call(c.x, c.y)))
		var bb := _bounds(buildings[i].poly).grow(1.0)
		for gx in range(int(floorf(bb.position.x / 24.0)), int(floorf(bb.end.x / 24.0)) + 1):
			for gy in range(int(floorf(bb.position.y / 24.0)), int(floorf(bb.end.y / 24.0)) + 1):
				var k := Vector2i(gx, gy)
				if not grid.has(k):
					grid[k] = PackedInt32Array()
				grid[k].append(i)
	for i in buildings.size():
		var poly: PackedVector2Array = buildings[i].poly
		var info := out[i]
		info.ground_at = ground_at
		info.roof = roofs[i]
		if buildings[i].has("district"):
			info.district = buildings[i].district
		var party := PackedFloat32Array()
		for e in poly.size():
			var a := poly[e]
			var b := poly[(e + 1) % poly.size()]
			var n := _normal(poly, e)
			var hit := 0
			var low := 1e9
			for k in 5:
				var q := a.lerp(b, 0.1 + 0.2 * k) + n * 0.45
				for o: int in grid.get(Vector2i(int(floorf(q.x / 24.0)), int(floorf(q.y / 24.0))), PackedInt32Array()):
					if o != i and Geometry2D.is_point_in_polygon(q, buildings[o].poly):
						hit += 1
						low = minf(low, roofs[o])
						break
			party.append(low if hit >= 5 else NONE)
		info.party = party
		# A second street close to a side wall makes a corner house.
		var f: Vector2 = info.street
		for e in poly.size():
			var n := _normal(poly, e)
			if party[e] > NONE or absf(n.dot(f)) > 0.35 or poly[e].distance_to(poly[(e + 1) % poly.size()]) < 5.0:
				continue
			var m := (poly[e] + poly[(e + 1) % poly.size()]) * 0.5
			for r: Dictionary in roads:
				var pts: PackedVector2Array = r.points
				for j in pts.size() - 1:
					if info.has("side"):
						break
					if absf((pts[j + 1] - pts[j]).normalized().dot(n)) < 0.4 and Geometry2D.segment_intersects_segment(m, m + n * (r.half + pavement + 5.0), pts[j], pts[j + 1]) != null:
						info.side = n
	return out

static func _centre(p: PackedVector2Array) -> Vector2:
	var c := Vector2.ZERO
	for q in p:
		c += q
	return c / maxi(p.size(), 1)

static func _bounds(p: PackedVector2Array) -> Rect2:
	var r := Rect2(p[0], Vector2.ZERO) if p.size() > 0 else Rect2()
	for q in p:
		r = r.expand(q)
	return r

static func _area(p: PackedVector2Array) -> float:
	var s := 0.0
	for i in p.size():
		s += p[i].cross(p[(i + 1) % p.size()])
	return s * 0.5

static func _normal(p: PackedVector2Array, i: int) -> Vector2:
	var d := (p[(i + 1) % p.size()] - p[i]).normalized()
	return Vector2(d.y, -d.x) * signf(_area(p))

## Settle the design of one house. Thread-safe. Empty for a degenerate footprint; emit() accepts that.
static func plan(footprint: PackedVector2Array, height: float, info: Dictionary, seed: int) -> Dictionary:
	if footprint.size() < 3 or absf(_area(footprint)) < 6.0:
		return {}
	var poly := footprint.duplicate()
	var party: PackedFloat32Array = info.get("party", PackedFloat32Array())
	if party.size() != poly.size():
		party = PackedFloat32Array()
		party.resize(poly.size())
		party.fill(NONE)
	var f: Vector2 = (info.get("street", Vector2(0, 1)) as Vector2).normalized()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(seed)
	var tract: int = info.get("tract", seed)
	var index: int = info.get("index", seed)
	var block := RandomNumberGenerator.new()
	block.seed = hash(tract)
	# The facade: the longest open wall that looks at the street.
	var front := -1
	var best := 0.0
	for i in poly.size():
		var l := poly[i].distance_to(poly[(i + 1) % poly.size()])
		if party[i] <= NONE and _normal(poly, i).dot(f) > 0.8 and l > best:
			best = l
			front = i
	var p := {"poly": poly, "party": party, "front": front, "f": f, "seed": seed, "hs": posmod(seed * 7 + 13, 63), "side": info.get("side", Vector2.ZERO),
		"ground_at": info.get("ground_at", func(_x: float, _z: float) -> float: return info.get("ground", 0.0)), "setback": info.get("setback", 1.5)}
	# Whole streets were built by one hand; every fourth house or so breaks ranks.
	var mix: Array = DISTRICTS.get(info.get("district", "victorian"), DISTRICTS.victorian)
	var style: String = S.weighted(rng if rng.randf() < 0.25 else block, mix)
	if p.side != Vector2.ZERO and rng.randf() < 0.55:
		style = "shop"
	p.style = info.get("style", style)
	var set_: Array = PASTEL if p.style in ["marina", "sunset"] else PAINTED
	var c: Array = info.colours if info.get("colours") is Array else set_[posmod(info.get("colours", block.randi() % 7 + index * 3), set_.size())]
	p.body = Color.html(c[0])
	p.trim = Color.html(c[1])
	p.accent = Color.html(c[2])
	p.flip = (index % 2 == 0) if p.style in ["edwardian", "marina"] else block.randf() < 0.5
	var ga: Callable = p.ground_at
	var gmin := 1e9
	var gmax := NONE
	for q in poly:
		var g: float = ga.call(q.x, q.y)
		gmin = minf(gmin, g)
		gmax = maxf(gmax, g)
	p.gmin = gmin
	var mid := _centre(poly)
	p.top = maxf(info.get("roof", roof_height({"height": height, "id": seed}, ga.call(mid.x, mid.y))), gmax + 3.2)
	if front < 0:
		p.main = gmax
		p.floors = 1
		return p
	var a := poly[front]
	var b := poly[(front + 1) % poly.size()]
	var n := _normal(poly, front)
	var rt := Vector2(n.y, -n.x)
	if (b - a).dot(rt) < 0.0:
		var t := a
		a = b
		b = t
	p.a = a
	p.d = (b - a).normalized()
	p.n = n
	p.w = a.distance_to(b)
	var gl: float = ga.call(a.x + n.x * 0.3, a.y + n.y * 0.3)
	var gr: float = ga.call(b.x + n.x * 0.3, b.y + n.y * 0.3)
	# The garage goes into the low side of the slope, the door on the high side.
	if absf(gl - gr) > 0.35:
		p.flip = gl > gr            # true: door left, garage right
	p.garage = p.style in ["marina", "sunset"] or (p.style in ["edwardian", "stick", "italianate", "queen_anne"] and rng.randf() < 0.6)
	p.garage = p.garage and p.w > 5.2 and p.top - minf(gl, gr) > 6.2 and p.style != "shop"
	var gx: float = p.w * (0.70 if p.flip else 0.30)
	p.gx = gx
	p.gw = minf(2.7, p.w * 0.46)
	p.gy = lerpf(gl, gr, gx / p.w)
	p.main = maxf(maxf(gl, gr) + {"italianate": 1.1, "stick": 1.0, "queen_anne": 1.3, "lady": 1.9}.get(p.style, 0.2), p.gy + (2.75 if p.garage else 0.0))
	if p.style == "shop":
		p.main = maxf(gl, gr) + 0.12
	if p.top - p.main < 2.8:
		p.top = p.main + 2.8
	p.gable = p.style in ["queen_anne", "lady"]
	var clear: float = p.top - p.main - (0.35 if p.gable else 0.7)
	p.floors = clampi(roundi(clear / 3.25), 1, 12)
	p.fh = clear / p.floors
	p.dx = p.w * (0.18 if p.flip else 0.82)
	p.gl = gl
	p.gr = gr
	return p

# ------------------------------------------------------------------ geometry
static func _v(p: Dictionary, u: float, y: float, out := 0.0) -> Vector3:
	var q: Vector2 = p.a + p.d * u + p.n * out
	return Vector3(q.x, y, q.y)

static func _d3(p: Dictionary) -> Vector3: return Vector3(p.d.x, 0, p.d.y)
static func _n3(p: Dictionary) -> Vector3: return Vector3(p.n.x, 0, p.n.y)

static func _c(c: Color, p: Dictionary, k := 1.0) -> Color: return Color(minf(c.r * k, 1.0), minf(c.g * k, 1.0), minf(c.b * k, 1.0), p.hs / 63.0)

## A box on the facade: middle u, bottom y, standing out from `back` to `back + deep`.
static func _box(p: Dictionary, b: HouseBatch, u: float, y: float, w: float, h: float, back: float, deep: float, col: Color, kind := S.PAINT, faces := 61) -> void:
	b.s[HouseBatch.WALL].box(_v(p, u, y, back + deep * 0.5), _d3(p) * w * 0.5, _n3(p) * deep * 0.5, h, _c(col, p), Vector2(kind, 50), faces)

## A window, door or gate. x left edge vector frame: o bottom middle, r along the wall, n outwards.
static func _open(p: Dictionary, b: HouseBatch, o: Vector3, r: Vector3, n: Vector3, w: float, h: float, kind: int, col: Color, deep := true) -> void:
	var s := fposmod(sin(o.x * 12.99 + o.y * 78.23 + o.z * 37.72) * 43758.55, 1.0) * 0.98
	var q := o + n * 0.025
	b.s[HouseBatch.OPENING].quad(q - r * w * 0.5, q + r * w * 0.5, q + r * w * 0.5 + Vector3.UP * h, q - r * w * 0.5 + Vector3.UP * h, n, Color(col.r, col.g, col.b, s),
		Rect2(0, 0, w, h), Vector2((kind + (32 if deep else 0)) * 64 + w, p.hs * 32 + h))

static func emit(p: Dictionary, lod: int, b: HouseBatch) -> void:
	if p.is_empty():
		return
	_shell(p, lod, b)
	if p.front < 0:
		return
	if lod >= 2:
		for k in p.floors:
			_open(p, b, _v(p, p.w * 0.5, p.main + p.fh * k), _d3(p), _n3(p), p.w - 0.2, p.fh, S.GRID_WALL, p.body)
		_box(p, b, p.w * 0.5, p.top - 0.55, p.w, 0.55, 0.0, 0.35, p.trim, S.PAINT, 17)
		if p.gable:
			_gable(p, lod, b)
		return
	_front(p, lod, b)

static func _shell(p: Dictionary, lod: int, b: HouseBatch) -> void:
	var wall := b.s[HouseBatch.WALL]
	var poly: PackedVector2Array = p.poly
	var lo: float = p.gmin - 1.2
	var hi: float = p.top + (0.0 if p.get("gable", false) else 0.35)
	var plain := {"sunset": S.STUCCO, "marina": S.STUCCO}.get(p.style, S.LAP) as int
	for i in poly.size():
		var from: float = lo
		if p.party[i] > NONE:
			from = p.party[i] - 0.4
			if from >= hi - 0.05:
				continue
		var a := poly[i]
		var c := poly[(i + 1) % poly.size()]
		var n := _normal(poly, i)
		if (c - a).dot(Vector2(n.y, -n.x)) < 0.0:
			var t := a
			a = c
			c = t
		var l := a.distance_to(c)
		var main: bool = i == p.front
		wall.quad(Vector3(a.x, from, a.y), Vector3(c.x, from, c.y), Vector3(c.x, hi, c.y), Vector3(a.x, hi, a.y), Vector3(n.x, 0, n.y), _c(p.body, p, 1.0 if main else 0.93),
			Rect2(0, from - p.gmin, l, hi - from), Vector2(plain, hi - p.gmin))
		if main or lod > 1 or l < 3.0 or p.party[i] > NONE:
			continue
		# Other open walls: a street side gets full windows, a yard side a few.
		var street: bool = n.dot(p.side) > 0.8
		var count := maxi(int(l / (3.0 if street else 4.6)), 1)
		var r := Vector3((c - a).normalized().x, 0, (c - a).normalized().y)
		for k in p.floors:
			for j in count:
				var q := a.lerp(c, (j + 0.5) / count)
				var y: float = p.main + p.get("fh", 3.2) * k + 0.8
				var g: float = p.ground_at.call(q.x + n.x, q.y + n.y)
				if y > g + 0.6 and y + 1.7 < p.top:
					_open(p, b, Vector3(q.x, y, q.y), r, Vector3(n.x, 0, n.y), 1.0, 1.7, S.HUNG, p.trim)
	b.s[HouseBatch.ROOF].flat(poly, p.top, Color(ROOF_C.r, ROOF_C.g, ROOF_C.b, p.hs / 63.0), Vector2(S.GRAVEL, 0))

static func _front(p: Dictionary, lod: int, b: HouseBatch) -> void:
	var near := lod == 0
	var w: float = p.w
	var style: String = p.style
	var y0: float = p.main
	var top: float = p.top
	# Which side carries the bay: over the garage, away from the door.
	var bx: float = w * (0.66 if p.flip else 0.34)
	var bw := clampf(w * 0.44, 1.8, 3.2)
	if style == "shop":
		_shop(p, lod, b)
	elif p.garage:
		_garage(p, near, b)
	var first := 1 if style == "shop" else 0
	if style == "sunset":
		_sunset(p, lod, b, bx)
	elif style == "marina":
		_bay(p, b, lod, bx, minf(w * 0.5, 3.6), y0, y0 + p.fh * p.floors, 0.75, "round")
		for k in range(1, p.floors):
			_window(p, b, near, p.dx, y0 + p.fh * k + 0.8, 0.95, 1.6, S.ARCHED if k == p.floors - 1 else S.CASEMENT)
	else:
		var shape: String = {"italianate": "slant", "stick": "square", "queen_anne": "slant", "lady": "slant", "edwardian": "round", "shop": "round"}[style]
		var from: float = y0 + p.fh * first
		if p.floors > first:
			if style in ["edwardian", "shop"] and w > 7.0:
				for u: float in [w * 0.25, w * 0.75]:
					if style == "shop" or u != p.dx:
						_bay(p, b, lod, u, minf(w * 0.34, 3.0), from + (p.fh if style == "edwardian" and absf(u - p.dx) < w * 0.3 else 0.0), y0 + p.fh * p.floors, 0.9, shape)
			else:
				_bay(p, b, lod, bx, bw, from, y0 + p.fh * p.floors, 0.9 if shape != "square" else 0.75, shape)
				for k in range(maxi(first, 1), p.floors):
					_window(p, b, near, p.dx, y0 + p.fh * k + 0.75, 1.0, 1.85, S.ARCHED if style == "italianate" else S.HUNG)
	if style != "shop":
		_door(p, near, b)
	# Crown.
	if p.gable:
		_gable(p, lod, b)
		if style == "queen_anne" and w > 6.4 and int(p.seed) % 3 == 0:
			_turret(p, lod, b, w - 1.5 if p.flip else 1.5)
	elif style == "marina":
		_box(p, b, w * 0.5, top + 0.35, w, 0.16, -0.25, 0.45, p.trim)
		if near:   # A strip of clay tile over the parapet.
			b.s[HouseBatch.ROOF].quad(_v(p, 0, top - 0.05, 0.55), _v(p, w, top - 0.05, 0.55), _v(p, w, top + 0.4, 0.0), _v(p, 0, top + 0.4, 0.0), (_n3(p) + Vector3.UP).normalized(), Color(0.66, 0.36, 0.25, p.hs / 63.0), Rect2(0, 0, w, 0.7), Vector2(S.CLAY, 0))
	elif style == "sunset":
		_box(p, b, w * 0.5, top + 0.33, w, 0.12, -0.2, 0.32, p.trim)
	else:
		var deep := 0.75 if style in ["italianate", "stick"] else 0.55
		_box(p, b, w * 0.5, top - 0.85, w, 0.45, 0.0, 0.10, p.accent)
		_box(p, b, w * 0.5, top - 0.05, w, 0.42, -0.1, deep + 0.1, p.trim)
		if near:
			_box(p, b, w * 0.5, top - 0.98, w, 0.13, 0.0, 0.18, p.trim)
			var n := maxi(int(w / 0.72), 4)
			for i in n:
				_box(p, b, (i + 0.5) * w / n, top - 0.62, 0.15, 0.58, 0.0, deep * 0.72, p.trim, S.PAINT, 45)
	if near:   # Corner boards and floor lines.
		for u: float in [0.09, w - 0.09]:
			_box(p, b, u, minf(p.gl, p.gr), 0.18, top - minf(p.gl, p.gr), 0.0, 0.05, p.trim, S.PAINT, 13)
		if style != "shop":
			_box(p, b, w * 0.5, y0 - 0.12, w, 0.14, 0.0, 0.07, p.trim)

static func _window(p: Dictionary, b: HouseBatch, near: bool, u: float, y: float, w: float, h: float, kind: int) -> void:
	if y + h > p.top - 0.6:
		h = p.top - 0.7 - y
	if h < 0.7:
		return
	_open(p, b, _v(p, u, y), _d3(p), _n3(p), w, h, kind, p.trim)
	if near:
		_box(p, b, u, y + h + 0.05, w + 0.42, 0.18, 0.0, 0.20, p.trim)
		_box(p, b, u, y - 0.12, w + 0.3, 0.10, 0.0, 0.14, p.trim, S.PAINT, 17)
		for sg: float in [-1.0, 1.0]:
			_box(p, b, u + sg * (w * 0.5 + 0.08), y - 0.05, 0.14, h + 0.1, 0.0, 0.05, p.trim, S.PAINT, 1)

## A stacked bay. slant: canted sides; square: a box; round: a shallow bow.
static func _bay(p: Dictionary, b: HouseBatch, lod: int, u: float, w: float, y0: float, y1: float, deep: float, shape: String) -> void:
	if y1 - y0 < 2.2:
		return
	var wall := b.s[HouseBatch.WALL]
	var h := w * 0.5
	u = clampf(u, h + 0.1, p.w - h - 0.1)
	var pts: Array = {"slant": [[-h, 0.0], [-h * 0.52, deep], [h * 0.52, deep], [h, 0.0]], "square": [[-h, 0.0], [-h, deep], [h, deep], [h, 0.0]],
		"round": [[-h, 0.0], [-h * 0.78, deep * 0.72], [-h * 0.28, deep], [h * 0.28, deep], [h * 0.78, deep * 0.72], [h, 0.0]]}[shape]
	var plain := S.STUCCO if p.style == "marina" else S.LAP
	var floors := maxi(roundi((y1 - y0) / p.fh), 1)
	var out := PackedVector2Array()
	for i in pts.size():
		var q := _v(p, u + pts[i][0], 0, pts[i][1])
		out.append(Vector2(q.x, q.z))
		if i == 0:
			continue
		var a := _v(p, u + pts[i - 1][0], y0, pts[i - 1][1])
		var c := _v(p, u + pts[i][0], y0, pts[i][1])
		var r := (c - a).normalized()
		var n := Vector3.UP.cross(r) * -1.0
		if n.dot(_n3(p)) < -0.01 or (absf(n.dot(_n3(p))) <= 0.01 and n.dot(_d3(p)) * pts[i][0] < 0.0):
			n = -n
		var l := a.distance_to(c)
		var up := Vector3.UP * (y1 - y0)
		wall.quad(a, c, c + up, a + up, n, _c(p.body, p), Rect2(0, y0 - p.gmin, l, y1 - y0), Vector2(plain, y1 - p.gmin))
		for k in floors:
			var y: float = p.fh * k
			var ww := l - 0.34
			if ww > 0.38:
				_open(p, b, (a + c) * 0.5 + Vector3.UP * (y + 0.78), r, n, ww, p.fh - 1.35, S.HUNG if shape != "round" or p.style != "marina" else S.CASEMENT, p.trim)
			if lod == 0:
				# Panel below, hood above.
				var m := (a + c) * 0.5 + Vector3.UP * y + n * 0.04
				wall.quad(m - r * (l * 0.5 - 0.14) + Vector3.UP * 0.18, m + r * (l * 0.5 - 0.14) + Vector3.UP * 0.18, m + r * (l * 0.5 - 0.14) + Vector3.UP * 0.62, m - r * (l * 0.5 - 0.14) + Vector3.UP * 0.62, n, _c(p.accent, p), Rect2(0, 0, l, 0.44), Vector2(S.PAINT, 50))
				wall.box(m + Vector3.UP * (p.fh - 0.50), r * l * 0.52, n * 0.09, 0.16, _c(p.trim, p), Vector2(S.PAINT, 50), 49)
	wall.flat(out, y0, _c(p.trim, p, 0.8), Vector2(S.PAINT, 50), false)
	wall.flat(out, y1, _c(p.trim, p), Vector2(S.PAINT, 50))
	_box(p, b, u, y1 - 0.10, w + 0.1, 0.22, 0.0, deep + 0.14, p.trim)

static func _garage(p: Dictionary, near: bool, b: HouseBatch) -> void:
	_open(p, b, _v(p, p.gx, p.gy - 0.02), _d3(p), _n3(p), p.gw, 2.25, S.GARAGE_WOOD if int(p.seed) % 3 == 0 else S.GARAGE, p.accent if int(p.seed) % 2 == 0 else p.trim)
	if not near:
		return
	_box(p, b, p.gx, p.gy + 2.25, p.gw + 0.36, 0.2, 0.0, 0.14, p.trim)
	# The drive is level at the door and follows the pavement at its foot.
	var out := clampf(p.setback, 0.4, 5.0)
	var h: float = p.gw * 0.5 + 0.1
	var foot := []
	for sg: float in [-1.0, 1.0]:
		var q := _v(p, p.gx + sg * h, 0, out)
		q.y = p.ground_at.call(q.x, q.z) + 0.03
		foot.append(q)
	b.s[HouseBatch.GROUND].quad(foot[0], foot[1], _v(p, p.gx + h, p.gy), _v(p, p.gx - h, p.gy), Vector3.UP, Color(0.66, 0.64, 0.60, 0.5), Rect2(0, 0, p.gw, out), Vector2(1, 0))
	var wall := b.s[HouseBatch.WALL]
	for k in 2:   # Low cheek walls where the drive is cut into the hill.
		var sg := -1.0 if k == 0 else 1.0
		var a := _v(p, p.gx + sg * h, p.gy - 0.8)
		var c: Vector3 = foot[k] - Vector3.UP * 0.8
		var ga: float = p.ground_at.call(a.x, a.z)
		var up_a := maxf(ga - p.gy, 0.0) + 0.95
		for e: float in [-1.0, 1.0]:
			var l := c if e * sg < 0.0 else a
			var r := a if e * sg < 0.0 else c
			wall.quad(l, r, r + Vector3.UP * (up_a if r == a else 0.85), l + Vector3.UP * (up_a if l == a else 0.85), _d3(p) * e, Color(0.62, 0.60, 0.56, 0.4), Rect2(0, 0, out, 1), Vector2(S.CONCRETE, 50))

## Front door. With room in front a flight of steps climbs from the pavement; without, the door is at street level.
static func _door(p: Dictionary, near: bool, b: HouseBatch) -> void:
	var u: float = p.dx
	var at := _v(p, u, 0, 0.3)
	var g: float = p.ground_at.call(at.x, at.z)
	var rise: float = p.main - g
	var steps := maxi(ceili(rise / 0.18), 1)
	var run := steps * 0.27 + 0.9
	var stoop: bool = run <= p.setback + 1.1 and rise < 3.4
	var y: float = p.main if stoop else maxf(g, p.gl if u < p.w * 0.5 else p.gr) + 0.17
	var dw := 1.15
	_open(p, b, _v(p, u, y), _d3(p), _n3(p), dw, 2.35, S.DOOR_ARCH if p.style == "marina" else S.DOOR, p.accent)
	var warm := Color(1.0, 0.74, 0.42)
	b.lights.append([_v(p, u, y + 2.5, 0.7), warm, 6.0])
	var q := _v(p, u, y + 1.9, 0.06)
	var gl := b.s[HouseBatch.GLOW]
	gl.quad(q - _d3(p) * 1.5 - Vector3.UP * 1.5, q + _d3(p) * 1.5 - Vector3.UP * 1.5, q + _d3(p) * 1.5 + Vector3.UP * 1.5, q - _d3(p) * 1.5 + Vector3.UP * 1.5, _n3(p), _c(warm, p), Rect2(-1, -1, 2, 2), Vector2(0, 0))
	if not near:
		if stoop:
			_box(p, b, u, g - 0.4, 1.5, rise + 0.4, 0.0, run * 0.6, Color(0.70, 0.67, 0.62), S.CONCRETE, 29)
		return
	var stone := Color(0.72, 0.69, 0.64)
	if stoop:
		_box(p, b, u, g - 1.0, 1.5, p.main - g + 1.0, 0.0, 0.9, stone, S.CONCRETE, 29)
		for i in steps - 1:
			# Each tread reaches below the pavement, so the flight meets a sloping street at both its ends.
			var out := 0.9 + i * 0.27
			_box(p, b, u, g - 1.0, 1.5, p.main - g + 1.0 - (i + 1) * rise / steps, out, 0.27, stone, S.CONCRETE, 29)
		for sg: float in [-1.0, 1.0]:
			var a := _v(p, u + sg * 0.78, p.main, 0.1)
			var c := _v(p, u + sg * 0.78, g + 0.15, run)
			var o := b.s[HouseBatch.OPENING]
			var l := a.distance_to(c)
			o.quad(a, c, c + Vector3.UP * 0.95, a + Vector3.UP * 0.95, _d3(p) * sg, Color(p.accent.r, p.accent.g, p.accent.b, 0.4), Rect2(0, 0, l, 0.95), Vector2(S.RAIL * 64 + l, p.hs % 30 * 32 + 0.95))
			o.quad(c, a, a + Vector3.UP * 0.95, c + Vector3.UP * 0.95, _d3(p) * -sg, Color(p.accent.r, p.accent.g, p.accent.b, 0.4), Rect2(0, 0, l, 0.95), Vector2(S.RAIL * 64 + l, p.hs % 30 * 32 + 0.95))
	if p.style != "sunset":   # A small porch hood on brackets.
		_box(p, b, u, y + 2.55, 1.75, 0.22, 0.0, 0.85, p.trim)
		for sg: float in [-1.0, 1.0]:
			if stoop:
				_box(p, b, u + sg * 0.72, p.main, 0.14, 2.55, 0.62, 0.14, p.trim, S.PAINT, 13)
			else:
				_box(p, b, u + sg * 0.72, y + 1.95, 0.12, 0.6, 0.0, 0.5, p.trim, S.PAINT, 45)

## Stucco box of the avenues: garage below, one wide picture window above, a hint of Spain or of the ocean liner on top.
static func _sunset(p: Dictionary, lod: int, b: HouseBatch, bx: float) -> void:
	for k in p.floors:
		var y: float = p.main + p.fh * k
		var ww := minf(p.w * 0.48, 3.4)
		_open(p, b, _v(p, bx, y + 0.65), _d3(p), _n3(p), ww, minf(1.75, p.fh - 0.95), S.PICTURE, p.trim)
		if k > 0 or p.floors == 1:
			_open(p, b, _v(p, p.dx, y + 1.0), _d3(p), _n3(p), 0.8, 1.2, [S.PORTHOLE, S.CASEMENT, S.ARCHED][int(p.seed) % 3], p.trim)
		if lod == 0:
			_box(p, b, bx, y + 0.45, ww + 0.5, 0.16, 0.0, 0.32, p.trim)
			_box(p, b, bx, y + 0.65 + minf(1.75, p.fh - 0.95), ww + 0.3, 0.14, 0.0, 0.14, p.trim)
	if lod == 0 and int(p.seed) % 2 == 0:
		b.s[HouseBatch.ROOF].quad(_v(p, 0, p.top - 0.35, 0.5), _v(p, p.w, p.top - 0.35, 0.5), _v(p, p.w, p.top + 0.05, 0.0), _v(p, 0, p.top + 0.05, 0.0), (_n3(p) + Vector3.UP).normalized(), Color(0.64, 0.35, 0.25, p.hs / 63.0), Rect2(0, 0, p.w, 0.65), Vector2(S.CLAY, 0))

## Corner shop: glass and an awning on the street, flats above. The floor is level, the bulkhead takes up the slope.
static func _shop(p: Dictionary, lod: int, b: HouseBatch) -> void:
	var w: float = p.w
	_open(p, b, _v(p, w * 0.5, p.main + 0.35), _d3(p), _n3(p), w - 1.0, 2.35, S.STORE, p.accent)
	_box(p, b, w * 0.5, p.main + 2.75, w, 0.5, 0.0, 0.12, p.accent)
	if lod == 0:
		var a := _v(p, 0.4, p.main + 2.35, 1.2)
		var r := _d3(p) * (w - 0.8)
		var k := _v(p, 0.4, p.main + 2.95, 0.12)
		b.s[HouseBatch.WALL].quad(a, a + r, k + r, k, (_n3(p) + Vector3.UP * 1.6).normalized(), _c(p.accent, p), Rect2(0, 0, w - 0.8, 1.2), Vector2(16, 50))
		b.s[HouseBatch.WALL].quad(k, k + r, a + r, a, -(_n3(p) + Vector3.UP * 1.6).normalized(), _c(p.accent, p, 0.7), Rect2(0, 0, w - 0.8, 1.2), Vector2(16, 50))
	var warm := Color(1.0, 0.76, 0.46)
	b.lights.append([_v(p, w * 0.5, p.main + 2.2, 1.6), warm, 9.0])

static func _gable(p: Dictionary, lod: int, b: HouseBatch) -> void:
	var w: float = p.w
	var h: float = w * (0.52 if p.style == "lady" else 0.46)
	var deep := 0.0
	for q: Vector2 in p.poly:
		deep = maxf(deep, (p.a - q).dot(p.n))
	deep = minf(deep, 11.0)
	var y: float = p.top
	var l := _v(p, 0, y)
	var r := _v(p, w, y)
	var t := _v(p, w * 0.5, y + h)
	var back := _n3(p) * -deep
	var wall := b.s[HouseBatch.WALL]
	var roof := b.s[HouseBatch.ROOF]
	wall.tri(l, r, t, _n3(p), _c(p.body, p, 0.96), Vector2(0, 0), Vector2(w, 0), Vector2(w * 0.5, h), Vector2(S.SHINGLE_W, 50))
	wall.tri(r + back, l + back, t + back, -_n3(p), _c(p.body, p, 0.9), Vector2(0, 0), Vector2(w, 0), Vector2(w * 0.5, h), Vector2(S.LAP, 50))
	var rc := Color(0.36, 0.33, 0.33, p.hs / 63.0)
	var over := _n3(p) * 0.35
	var sl := sqrt(h * h + w * w * 0.25)
	roof.quad(l + back, l + over, t + over, t + back, (Vector3.UP * w * 0.5 - _d3(p) * h).normalized(), rc, Rect2(0, 0, deep, sl), Vector2(S.ASPHALT, 0))
	roof.quad(r + over, r + back, t + back, t + over, (Vector3.UP * w * 0.5 + _d3(p) * h).normalized(), rc, Rect2(0, 0, deep, sl), Vector2(S.ASPHALT, 0))
	if h > 2.4:
		_open(p, b, _v(p, w * 0.5, y + 0.55), _d3(p), _n3(p), 1.5, minf(1.35, h * 0.42), S.HUNG, p.trim)
	if lod > 0:
		return
	# Barge boards, a sunburst panel at the peak, a belt of trim at the foot.
	for sg: float in [-1.0, 1.0]:
		var e := (l if sg < 0.0 else r) + over
		var n := _n3(p)
		var dn := Vector3.DOWN * 0.34
		if sg < 0.0:
			wall.quad(e + dn, t + over + dn, t + over, e, n, _c(p.trim, p), Rect2(0, 0, sl, 0.3), Vector2(S.PAINT, 50))
		else:
			wall.quad(t + over + dn, e + dn, e, t + over, n, _c(p.trim, p), Rect2(0, 0, sl, 0.3), Vector2(S.PAINT, 50))
	var k := 0.30
	var c := _n3(p) * 0.06
	var pl := l.lerp(t, 1.0 - k) + c
	var pr := r.lerp(t, 1.0 - k) + c
	for i in 4:
		wall.tri(pl.lerp(pr, i / 4.0), pl.lerp(pr, (i + 1) / 4.0), t + c - Vector3.UP * 0.1, _n3(p), _c(p.accent if i % 2 == 0 else p.trim, p), Vector2.ZERO, Vector2(1, 0), Vector2(0.5, 1), Vector2(S.PAINT, 50))
	_box(p, b, w * 0.5, y - 0.12, w, 0.24, 0.0, 0.42, p.trim)
	var n2 := maxi(int(w / 0.62), 5)
	for i in n2:
		_box(p, b, (i + 0.5) * w / n2, y - 0.42, 0.13, 0.32, 0.0, 0.3, p.trim, S.PAINT, 13)

## Round corner tower with a witch's hat.
static func _turret(p: Dictionary, lod: int, b: HouseBatch, u: float) -> void:
	var y0: float = p.main + p.fh * (p.floors - 1)
	var o := _v(p, u, y0 - 0.3, 0.25)
	var sides := 10 if lod == 0 else 6
	var h: float = p.top + 1.0 - y0
	b.s[HouseBatch.WALL].post(o, 1.35, 1.35, h + 0.3, sides, _c(p.body, p), Vector2(S.SHINGLE_W, 50), false)
	b.s[HouseBatch.WALL].post(o - Vector3.UP * 0.9, 0.3, 1.35, 0.9, sides, _c(p.trim, p), Vector2(S.PAINT, 50), false)
	b.s[HouseBatch.WALL].post(o + Vector3.UP * (h + 0.2), 1.6, 1.6, 0.2, sides, _c(p.trim, p), Vector2(S.PAINT, 50))
	b.s[HouseBatch.ROOF].post(o + Vector3.UP * (h + 0.4), 1.62, 0.04, 3.0, sides, Color(0.36, 0.33, 0.33, p.hs / 63.0), Vector2(S.ASPHALT, 0), false)
	for a: float in [-0.85, 0.0, 0.85]:
		var n := _n3(p) * cos(a) + _d3(p) * sin(a)
		_open(p, b, o + n * 1.34 + Vector3.UP * 1.0, Vector3.UP.cross(n), n, 0.75, 1.6, S.HUNG, p.trim)

## The seven Painted Ladies as finished plans in map metres. Skip generic buildings with the OSM ids in LADIES.
static func ladies(ground_at: Callable, lat0: float, lon0: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var f := Vector2(sin(deg_to_rad(261.0)), -cos(deg_to_rad(261.0)))
	var r := Vector2(f.y, -f.x)
	for i in LADIES.size():
		var e: Array = LADIES[i]
		var c := SfLandmarks.to_map(e[1], e[2], lat0, lon0)
		var w := 6.95 if i < 6 else 9.0
		var d := 16.0 if i < 6 else 19.0
		var poly := PackedVector2Array([c + f * d / 2 - r * w / 2, c + f * d / 2 + r * w / 2, c - f * d / 2 + r * w / 2, c - f * d / 2 - r * w / 2])
		var g: float = ground_at.call(c.x + f.x * d / 2, c.y + f.y * d / 2)
		out.append(plan(poly, 9.2, {"street": f, "ground_at": ground_at, "roof": g + (9.0 if i < 6 else 10.0), "setback": 3.6, "style": "lady", "colours": e.slice(3), "index": i, "tract": 7}, e[0]))
	return out
