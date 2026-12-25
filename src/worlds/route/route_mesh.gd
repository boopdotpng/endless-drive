class_name RouteMesh extends RefCounted
## Small triangle collector for props: vertices, normals, colours, UVs. Thread-safe per instance.
var v := PackedVector3Array()
var n := PackedVector3Array()
var c := PackedColorArray()
var uv := PackedVector2Array()
var uv2 := PackedVector2Array()
var use_uv2 := false
var washing := false              ## Write "wash" into UV2: night floodlight strength, hue 0 teal .. 1 pink.
var wash := Vector2.ZERO

## Corners clockwise seen from the front (Godot's front face).
func quad(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, col: Color, t := Rect2(0, 0, 1, 1)) -> void:
	var nn := (p2 - p0).cross(p1 - p0).normalized()
	v.append_array([p0, p1, p2, p0, p2, p3])
	n.append_array([nn, nn, nn, nn, nn, nn])
	c.append_array([col, col, col, col, col, col])
	var a := t.position
	var b := t.end
	uv.append_array([a, Vector2(b.x, a.y), b, a, b, Vector2(a.x, b.y)])
	if washing:
		uv2.append_array([wash, wash, wash, wash, wash, wash])

func tri(p0: Vector3, p1: Vector3, p2: Vector3, col: Color) -> void:
	var nn := (p2 - p0).cross(p1 - p0).normalized()
	v.append_array([p0, p1, p2])
	n.append_array([nn, nn, nn])
	c.append_array([col, col, col])
	uv.append_array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])
	if washing:
		uv2.append_array([wash, wash, wash])

## Hexahedron from two four-corner rings. Each ring: left-bottom, right-bottom, right-top, left-top, seen from a to b.
func hull(a: Array, b: Array, col: Color, caps := true) -> void:
	for i in 4:
		var j := (i + 1) % 4
		quad(a[i], a[j], b[j], b[i], col)
	if caps:
		quad(a[3], a[2], a[1], a[0], col)
		quad(b[0], b[1], b[2], b[3], col)

## Box between two points along f, with half widths along r (sideways) and u (up).
func beam(p: Vector3, q: Vector3, r: Vector3, u: Vector3, col: Color, caps := true) -> void:
	hull([p - r - u, p + r - u, p + r + u, p - r + u], [q - r - u, q + r - u, q + r + u, q - r + u], col, caps)

## Upright box standing on p (bottom centre). r and f are half extents.
func post(p: Vector3, height: float, r: Vector3, f: Vector3, col: Color) -> void:
	var u := Vector3.UP * height
	hull([p - f - r, p - f + r, p - f + r + u, p - f - r + u], [p + f - r, p + f + r, p + f + r + u, p + f - r + u], col)

func empty() -> bool:
	return v.is_empty()

func add_to(mesh: ArrayMesh, mat: Material) -> void:
	if v.is_empty():
		return
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_COLOR] = c
	arr[Mesh.ARRAY_TEX_UV] = uv
	if use_uv2 or washing:
		arr[Mesh.ARRAY_TEX_UV2] = uv2
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	mesh.surface_set_material(mesh.get_surface_count() - 1, mat)

## Ribbon surface from rows of points (all rows the same length), smooth normals supplied per point.
static func ribbon(mesh: ArrayMesh, mat: Material, cols: int, vx: PackedVector3Array, nn: PackedVector3Array, tex: PackedVector2Array, tex2: PackedVector2Array, cc: PackedColorArray, breaks := {}) -> void:
	var rows := vx.size() / cols
	var ii := PackedInt32Array()
	for j in rows - 1:
		if breaks.has(j):
			continue
		for i in cols - 1:
			var a := j * cols + i
			# Columns run left to right, rows run forward.
			ii.append_array([a, a + cols, a + cols + 1, a, a + cols + 1, a + 1])
	if ii.is_empty():
		return
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = vx
	arr[Mesh.ARRAY_NORMAL] = nn
	arr[Mesh.ARRAY_TEX_UV] = tex
	arr[Mesh.ARRAY_TEX_UV2] = tex2
	arr[Mesh.ARRAY_COLOR] = cc
	arr[Mesh.ARRAY_INDEX] = ii
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	mesh.surface_set_material(mesh.get_surface_count() - 1, mat)
