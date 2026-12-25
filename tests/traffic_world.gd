extends DriveWorld
## Lanes for exercising traffic: a curving, rolling 4+4 highway loop, or a 7x7 grid of 2+2 streets with junctions.
const LW := 3.5
const MEDIAN := 2.0
const CHUNK := 40
var kind := "highway"
var lanes: Array[Lane] = []
var boxes: Array[AABB] = []
var centre := PackedVector3Array()
var right := PackedVector3Array()
var step_len := 4.0
var pieces := 0
var controls: Array[RoadControl] = []
var mirror := false ## Drive on the left.

func _ready() -> void:
	if kind == "highway": _highway()
	elif kind == "grid": _grid()
	if mirror:
		for l in lanes:
			for i in l.points.size(): l.points[i].x *= -1.0
			var was := l.left
			l.left = l.right
			l.right = was
		for i in boxes.size(): boxes[i].position.x = -boxes[i].end.x

func get_lanes(near: Vector3, radius: float) -> Array[Lane]:
	var out: Array[Lane] = []
	for i in lanes.size():
		if boxes[i].grow(radius).has_point(near): out.append(lanes[i])
	return out

func get_controls(_near: Vector3, _radius: float) -> Array[RoadControl]:
	return controls

func shift_origin(o: Vector3) -> void:
	for i in lanes.size():
		lanes[i].points = Transform3D(Basis.IDENTITY, o) * lanes[i].points
		boxes[i].position += o
	for c in controls: c.position += o
	centre = Transform3D(Basis.IDENTITY, o) * centre

func get_spawn() -> Transform3D:
	if kind == "highway":
		var i := 20
		var f := (centre[i + 1] - centre[i]).normalized()
		return Transform3D(Basis.looking_at(f), centre[i] + right[i] * (MEDIAN + LW * 1.5))
	if kind == "grid": return Transform3D(Basis.IDENTITY, Vector3(LW * 0.5, 0, 50))
	return Transform3D.IDENTITY

func _add(id: int, pts: PackedVector3Array, speed: float) -> Lane:
	var l := Lane.new()
	l.id = id
	l.points = pts
	l.speed = speed
	l.width = LW
	lanes.append(l)
	var b := AABB(pts[0], Vector3.ZERO)
	for p in pts: b = b.expand(p)
	boxes.append(b)
	return l

func _highway() -> void:
	var raw := PackedVector3Array()
	for i in 4000:
		var a := TAU * i / 4000.0
		var r := 1100.0 + 170.0 * sin(a * 3.0) + 60.0 * sin(a * 7.0 + 1.0)
		raw.append(Vector3(cos(a) * r, 9.0 + 8.0 * sin(a * 5.0), sin(a) * r))
	var total := 0.0
	for i in raw.size(): total += raw[i].distance_to(raw[(i + 1) % raw.size()])
	pieces = roundi(total / (CHUNK * step_len))
	var n := pieces * CHUNK
	step_len = total / n
	var j := 0
	var at := 0.0
	var sl := raw[0].distance_to(raw[1])
	for i in n:
		while at + sl < i * step_len:
			at += sl
			j += 1
			sl = raw[j].distance_to(raw[(j + 1) % raw.size()])
		centre.append(raw[j].lerp(raw[(j + 1) % raw.size()], (i * step_len - at) / sl))
	for i in n:
		var f := (centre[(i + 1) % n] - centre[(i - 1 + n) % n]).normalized()
		right.append(Vector3(-f.z, 0, f.x).normalized())
	for c in pieces:
		for k in 8:
			var fwd := k < 4
			var o := MEDIAN + LW * ((k % 4) + 0.5)
			var pts := PackedVector3Array()
			for q in CHUNK + 1:
				var i := (c * CHUNK + (q if fwd else CHUNK - q)) % n
				pts.append(centre[i] + right[i] * (o if fwd else -o))
			var l := _add(c * 16 + k, pts, 29.0)
			l.next = [posmod(c + (1 if fwd else -1), pieces) * 16 + k]
			if k % 4 > 0: l.left = c * 16 + k - 1
			if k % 4 < 3: l.right = c * 16 + k + 1
		_ribbon(c * CHUNK, n)

func _ribbon(start: int, n: int) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half := MEDIAN + LW * 4.0 + 2.0
	for q in CHUNK + 1:
		var i := (start + q) % n
		for x: float in [-half, half]:
			st.set_uv(Vector2(x, (start + q) * step_len))
			st.set_uv2(Vector2(half, 8))
			st.set_color(Color(0, 0, 0))
			st.set_normal(Vector3.UP)
			st.add_vertex(centre[i] + right[i] * x)
	for q in CHUNK:
		for k: int in [0, 2, 1, 1, 2, 3]: st.add_index(q * 2 + k)
	_solid(st.commit())

func _solid(m: ArrayMesh) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = CityMaterials.road()
	add_child(mi)
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	cs.shape = m.create_trimesh_shape()
	(cs.shape as ConcavePolygonShape3D).backface_collision = true
	body.add_child(cs)
	add_child(body)

func _grid() -> void:
	const N := 7
	const D := 100.0
	const J := 10.0
	var dirs: Array[Vector3] = [Vector3(0, 0, -1), Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(-1, 0, 0)]
	var node := func(x: int, z: int) -> Vector3: return Vector3((x - 3) * D, 0, (z - 3) * D)
	var ok := func(x: int, z: int) -> bool: return x >= 0 and z >= 0 and x < N and z < N
	var road_id := func(x: int, z: int, d: int, k: int) -> int: return (x + z * N) * 64 + d * 2 + k
	for z in N:
		for x in N:
			for d in 4:
				var tx := x + int(dirs[d].x)
				var tz := z + int(dirs[d].z)
				if not ok.call(tx, tz): continue
				var r := Vector3(-dirs[d].z, 0, dirs[d].x)
				for k in 2:
					var o := r * LW * (k + 0.5)
					var l := _add(road_id.call(x, z, d, k), PackedVector3Array([node.call(x, z) + dirs[d] * J + o, node.call(tx, tz) - dirs[d] * J + o]), 13.0)
					# A chequerboard: lights, then two-way stops, yields, or nothing at all.
					var sort := (tx + tz * 3) % 4
					if sort == 0 or sort == 2 or (sort < 3 and d % 2 == 0):
						var c := RoadControl.new()
						c.id = tx + tz * N
						c.kind = RoadControl.Kind.SIGNAL if sort % 2 == 0 else (RoadControl.Kind.STOP if tx % 2 else RoadControl.Kind.YIELD)
						c.lane = l.id
						c.position = l.points[1]
						c.direction = dirs[d]
						c.phase = d % 2
						c.green = 10.0
						controls.append(c)
					if k == 1: l.left = road_id.call(x, z, d, 0)
					else: l.right = road_id.call(x, z, d, 1)
					# Through both lanes, right from the outer, left from the inner.
					var outs: Array[int] = [d, (d + (1 if k == 1 else 3)) % 4]
					for e in outs:
						if not ok.call(tx + int(dirs[e].x), tz + int(dirs[e].z)): continue
						var er := Vector3(-dirs[e].z, 0, dirs[e].x)
						var p0: Vector3 = node.call(tx, tz) - dirs[d] * J + o
						var p2: Vector3 = node.call(tx, tz) + dirs[e] * J + er * LW * (k + 0.5)
						var p1 := (p0 + p2) * 0.5
						if e != d: p1 = Vector3(p0.x if dirs[d].x == 0.0 else p2.x, 0, p0.z if dirs[d].z == 0.0 else p2.z)
						var pts := PackedVector3Array()
						for q in 11: pts.append(p0.lerp(p1, q / 10.0).lerp(p1.lerp(p2, q / 10.0), q / 10.0))
						var cid: int = (tx + tz * N) * 64 + 16 + d * 8 + e * 2 + k
						var c := _add(cid, pts, 13.0 if e == d else 7.0)
						c.next = [road_id.call(tx, tz, e, k)]
						l.next.append(cid)
	var pm := PlaneMesh.new()
	pm.size = Vector2(900, 900)
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, pm.get_mesh_arrays())
	_solid(am)
