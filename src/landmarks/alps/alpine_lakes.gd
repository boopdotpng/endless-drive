class_name AlpineLakes
## Renders turquoise Swiss Alpine glacial lakes (Rhonegletschersee, Gletschsee, Schwärziseeli)
## from real OSM water polygons in data/alps/landmarks.json with shore-to-deep glacial flour shading.

static func build(lakes: Array) -> Node3D:
	var root := Node3D.new()
	root.name = "alpine_lakes"
	if lakes.is_empty():
		return root

	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()

	for lk: Dictionary in lakes:
		var raw_pts: Array = lk.get("pts", [])
		if raw_pts.size() < 3:
			continue
		var y: float = float(lk.y)
		var poly := PackedVector2Array()
		var cx := 0.0
		var cz := 0.0
		for q: Array in raw_pts:
			var p2 := Vector2(float(q[0]), float(q[1]))
			poly.append(p2)
			cx += p2.x
			cz += p2.y
		cx /= poly.size()
		cz /= poly.size()

		# Triangulate the real lake shoreline polygon cleanly (supports arbitrary concave glacial basins!)
		var tris := Geometry2D.triangulate_polygon(poly)
		if tris.is_empty():
			continue
		# Subdivide large triangles once at their midpoint so deep-water vertices get dark teal while shoreline stays turquoise
		for t in range(0, tris.size(), 3):
			var p0 := poly[tris[t]]
			var p1 := poly[tris[t + 1]]
			var p2 := poly[tris[t + 2]]
			var area := absf((p1 - p0).cross(p2 - p0)) * 0.5
			if area > 400.0:
				var m01 := (p0 + p1) * 0.5
				var m12 := (p1 + p2) * 0.5
				var m20 := (p2 + p0) * 0.5
				for tri_pts: Array in [[p0, m01, m20], [m01, p1, m12], [m20, m12, p2], [m01, m12, m20]]:
					_emit_tri(v, n, c, tri_pts[0], tri_pts[1], tri_pts[2], y, poly)
			else:
				_emit_tri(v, n, c, p0, p1, p2, y, poly)

	if v.is_empty():
		return root

	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_COLOR] = c
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)

	var mat := ShaderMaterial.new()
	mat.shader = load("res://src/worlds/alps/alps_water.gdshader")
	mat.set_shader_parameter("noise_tex", load("res://src/worlds/route/textures/noise.png"))
	mesh.surface_set_material(0, mat)

	var mi := MeshInstance3D.new()
	mi.name = "glacial_water"
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 12000.0
	root.add_child(mi)
	return root

static func _shore_factor(p: Vector2, ring: PackedVector2Array) -> float:
	var best := 1e9
	var n := ring.size()
	for i in n:
		var a := ring[i]
		var b := ring[(i + 1) % n]
		var ab := b - a
		var l2 := ab.length_squared()
		var t := clampf((p - a).dot(ab) / maxf(l2, 1e-6), 0.0, 1.0)
		best = minf(best, p.distance_to(a + ab * t))
	return 1.0 - smoothstep(0.0, 42.0, best)

static func _emit_tri(v: PackedVector3Array, n: PackedVector3Array, c: PackedColorArray, a: Vector2, b: Vector2, d: Vector2, y: float, ring: PackedVector2Array) -> void:
	# Ensure upward-facing winding (+Y normal in Godot clockwise front face)
	var v0 := Vector3(a.x, y, a.y)
	var v1 := Vector3(b.x, y, b.y)
	var v2 := Vector3(d.x, y, d.y)
	if (v2 - v0).cross(v1 - v0).y < 0.0:
		var tmp := v1
		v1 = v2
		v2 = tmp
		var tmp2 := b
		b = d
		d = tmp2
	v.append_array([v0, v1, v2])
	n.append_array([Vector3.UP, Vector3.UP, Vector3.UP])
	c.append_array([
		Color(_shore_factor(a, ring), 0.0, 0.0),
		Color(_shore_factor(b, ring), 0.0, 0.0),
		Color(_shore_factor(d, ring), 0.0, 0.0),
	])
