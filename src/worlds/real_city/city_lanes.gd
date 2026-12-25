extends RefCounted
## Baked traffic lanes: lookup by position, cached Lane objects in scene space.
var start: PackedInt32Array
var points: PackedVector3Array     ## Map space.
var width: PackedFloat32Array
var speed: PackedFloat32Array
var left: PackedInt32Array
var right: PackedInt32Array
var next_start: PackedInt32Array
var next: PackedInt32Array
var chain: PackedInt32Array        ## -1 for a link through an intersection.
var _cells := {}                   ## Vector2i -> Vector2i(first, end) into _cell_lane
var _cell_lane: PackedInt32Array
var _live := {}                    ## id -> Lane

func _init(data: Dictionary) -> void:
	start = data.start.to_int32_array()
	points = data.points.to_vector3_array()
	width = data.width.to_float32_array()
	speed = data.speed.to_float32_array()
	left = data.left.to_int32_array()
	right = data.right.to_int32_array()
	next_start = data.next_start.to_int32_array()
	next = data.next.to_int32_array()
	chain = data.chain.to_int32_array()
	_cell_lane = data.cell_lane.to_int32_array()
	var k: PackedInt32Array = data.cell_key.to_int32_array()
	var s: PackedInt32Array = data.cell_start.to_int32_array()
	for i in s.size() - 1:
		_cells[Vector2i(k[i * 2], k[i * 2 + 1])] = Vector2i(s[i], s[i + 1])

func ids_near(x: float, z: float, radius: float) -> Dictionary:
	var out := {}
	for cx in range(floori((x - radius) / 128.0), floori((x + radius) / 128.0) + 1):
		for cz in range(floori((z - radius) / 128.0), floori((z + radius) / 128.0) + 1):
			var r: Vector2i = _cells.get(Vector2i(cx, cz), Vector2i.ZERO)
			for i in range(r.x, r.y):
				out[_cell_lane[i]] = true
	return out

func fetch(near: Vector3, radius: float, ox: float, oz: float) -> Array[Lane]:
	var out: Array[Lane] = []
	var keep := {}
	for id: int in ids_near(near.x + ox, near.z + oz, radius):
		var l: Lane = _live.get(id)
		if l == null:
			l = _make(id, ox, oz)
		keep[id] = l
		out.append(l)
	if _live.size() > keep.size() * 3 + 500:
		_live = keep
	else:
		_live.merge(keep)
	return out

func _make(id: int, ox: float, oz: float) -> Lane:
	var l := Lane.new()
	l.id = id
	var p := points.slice(start[id], start[id + 1])
	for i in p.size():
		p[i] = Vector3(p[i].x - ox, p[i].y, p[i].z - oz)
	l.points = p
	l.width = width[id]
	l.speed = speed[id]
	for i in range(next_start[id], next_start[id + 1]):
		l.next.append(next[i])
	l.left = left[id]
	l.right = right[id]
	return l

func shift(offset: Vector3) -> void:
	for l: Lane in _live.values():
		var p := l.points
		for i in p.size():
			p[i] += offset
		l.points = p

## Closest lane point to a map position: {id, i, pos, dir} or empty. `heading` (map x, z) prefers lanes going that way.
func nearest(x: float, y: float, z: float, heading := Vector2.ZERO, links := false) -> Dictionary:
	for r: float in [60.0, 300.0, 1500.0]:
		var best := INF
		var out := {}
		for id: int in ids_near(x, z, r):
			if not links and chain[id] < 0:
				continue
			for i in range(start[id], start[id + 1] - 1):
				var p := points[i]
				var d := Vector2(p.x - x, p.z - z).length() + absf(p.y - y) * 0.7
				if d >= best:
					continue
				var dir := points[i + 1] - p
				if heading != Vector2.ZERO and Vector2(dir.x, dir.z).normalized().dot(heading) < 0.35:
					continue
				best = d
				out = {"id": id, "i": i, "pos": p, "dir": dir.normalized(), "dist": d}
		if not out.is_empty():
			return out
	return {}
