class_name RouteTerrain
## Builds one terrain tile on a worker thread: heights, render mesh with morph targets, collision pieces, grass.

const N := 64                 ## Cells per tile side.
const W := N + 3              ## Stored heights per side, with a one-cell border.
const M := N + 1              ## Vertices per side.
const REACH := 1.5            ## A tile splits when closer than this many tile sizes.
const PIECE := 16             ## Cells per collision or grass piece.

static var _index := PackedInt32Array()

class Tile extends RefCounted:
	var key := 0
	var level := 0
	var ix := 0
	var iz := 0
	var size := 128.0
	var cell := 2.0
	var lo := 0.0
	var hi := 0.0
	var empty := false
	var ready := false
	var loading := false
	var used := 0
	var h := PackedFloat32Array()      ## W x W, metres.
	var cover := PackedByteArray()     ## M x M, lushness << 4 | gravel.
	var edge := PackedByteArray()      ## M x M, quarter metres to the pavement (level 0).
	var mesh: ArrayMesh
	var node: MeshInstance3D
	var kids: Array = []               ## Four Tiles once looked up; empty when the data stops here.
	var leaf := false

static func prepare() -> void:
	if not _index.is_empty():
		return
	var ii := PackedInt32Array()
	for j in N:
		for i in N:
			var a := j * M + i
			ii.append_array([a, a + 1, a + M + 1, a, a + M + 1, a + M])
	# Skirt: one lowered copy of the border, in the order written by build().
	for s in 4:
		for k in N:
			var a := _border(s, k)
			var b := _border(s, k + 1)
			var c := M * M + s * M + k
			if s == 0 or s == 3:
				ii.append_array([a, c, c + 1, a, c + 1, b])
			else:
				ii.append_array([a, c + 1, c, a, b, c + 1])
	_index = ii

static func _border(s: int, k: int) -> int:
	match s:
		0: return k                     # north edge
		1: return N * M + k             # south edge
		2: return k * M                 # west edge
	return k * M + N                    # east edge

## Decode heights and cover. Returns false for a tile that is all under water.
static func decode(data: RouteData, t: Tile) -> void:
	var e: Array = data.tiles[t.key]
	var raw := data.read("tiles.bin", e[0], e[1]).decompress(W * W * 2 + M * M * 2, FileAccess.COMPRESSION_DEFLATE)
	var q: float = data.meta.quant[t.level]
	var base: int = e[2]
	var v := PackedInt32Array()
	v.resize(W * W)
	var out := PackedFloat32Array()
	out.resize(W * W)
	var hi := W * W
	var k := 0
	for j in W:
		for i in W:
			var r := raw[k] | (raw[hi + k] << 8)
			if i > 0:
				r += v[k - 1]
				if j > 0:
					r += v[k - W] - v[k - W - 1]
			elif j > 0:
				r += v[k - W]
			r &= 0xffff
			v[k] = r
			out[k] = (base + r) * q
			k += 1
	t.h = out
	t.cover = raw.slice(W * W * 2, W * W * 2 + M * M)
	if t.level == 0:
		t.edge = raw.slice(W * W * 2 + M * M, W * W * 2 + M * M * 2)

static func build(data: RouteData, t: Tile, parent: Tile, mats: Dictionary) -> void:
	decode(data, t)
	var h := t.h
	var c := t.cell
	var total := M * M + 4 * M
	var vx := PackedVector3Array()
	var nn := PackedVector3Array()
	var cc := PackedColorArray()
	var u2 := PackedVector2Array()
	var pn := PackedByteArray()
	vx.resize(total)
	nn.resize(total)
	cc.resize(total)
	u2.resize(total)
	pn.resize(total * 4)
	var reach := REACH * t.size * 2.0 if parent else 0.0
	# Parent samples under this tile: 33 x 33 heights and slopes.
	var ph := PackedFloat32Array()
	var ps := PackedVector2Array()
	const Q := N / 2 + 1
	if parent:
		ph.resize(Q * Q)
		ps.resize(Q * Q)
		var o := ((t.iz & 1) * N / 2 + 1) * W + (t.ix & 1) * N / 2 + 1
		var pp := parent.h
		var inv := 0.25 / c
		for j in Q:
			for i in Q:
				var k := o + j * W + i
				ph[j * Q + i] = pp[k]
				ps[j * Q + i] = Vector2(pp[k - 1] - pp[k + 1], pp[k - W] - pp[k + W]) * inv
	var inv2 := 0.5 / c
	var a := 0
	for j in M:
		var k := (j + 1) * W + 1
		for i in M:
			var y := h[k]
			var sx := (h[k - 1] - h[k + 1]) * inv2
			var sz := (h[k - W] - h[k + W]) * inv2
			vx[a] = Vector3(i * c, y, j * c)
			nn[a] = Vector3(sx, 1.0, sz).normalized()
			var cv := t.cover[a]
			cc[a] = Color((cv >> 4) / 15.0, (cv & 15) / 15.0, 0.0)
			if parent:
				var p := (j >> 1) * Q + (i >> 1)
				var p2 := p + (i & 1) + (j & 1) * Q    # the parent's diagonal runs the same way
				u2[a] = Vector2((ph[p] + ph[p2]) * 0.5 - y, reach)
				var s := (ps[p] + ps[p2]) * 0.5
				var m := Vector3(s.x, 1.0, s.y).normalized()
				pn[a * 4] = int(m.x * 127.0) & 255
				pn[a * 4 + 1] = int(m.y * 127.0) & 255
				pn[a * 4 + 2] = int(m.z * 127.0) & 255
			a += 1
			k += 1
	var drop := Vector3(0, -(1.0 + c * 1.5), 0)
	for s in 4:
		for k in M:
			var b := _border(s, k)
			vx[a] = vx[b] + drop
			nn[a] = nn[b]
			cc[a] = cc[b]
			u2[a] = u2[b]
			for q in 3:
				pn[a * 4 + q] = pn[b * 4 + q]
			a += 1
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = vx
	arr[Mesh.ARRAY_NORMAL] = nn
	arr[Mesh.ARRAY_COLOR] = cc
	arr[Mesh.ARRAY_TEX_UV2] = u2
	arr[Mesh.ARRAY_CUSTOM0] = pn
	arr[Mesh.ARRAY_INDEX] = _index
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, Mesh.ARRAY_CUSTOM_RGBA8_SNORM << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	mesh.surface_set_material(0, mats.terrain)
	if data.meta.sea and t.lo < -0.4 and t.level < 4:
		_surf(t, mesh, mats.water)
	t.mesh = mesh

## Broken water over the shallows, just above the open sea surface.
static func _surf(t: Tile, mesh: ArrayMesh, mat: Material) -> void:
	var m := RouteMesh.new()
	var foam := PackedFloat32Array()
	foam.resize(M * M)
	for j in M:
		for i in M:
			var h := t.h[(j + 1) * W + i + 1]
			foam[j * M + i] = smoothstep(-2.6, -0.6, h) * 0.75
	for j in N:
		for i in N:
			var a := j * M + i
			var f0 := foam[a]
			var f1 := foam[a + 1]
			var f2 := foam[a + M + 1]
			var f3 := foam[a + M]
			if f0 + f1 + f2 + f3 < 0.02 or t.h[(j + 1) * W + i + 1] > 1.5 + t.cell:
				continue
			var x := i * t.cell
			var z := j * t.cell
			var c := t.cell
			var n := m.v.size()
			m.quad(Vector3(x, 0.05, z), Vector3(x + c, 0.05, z), Vector3(x + c, 0.05, z + c), Vector3(x, 0.05, z + c), Color.WHITE)
			for k in 6:
				m.c[n + k] = Color(1, 1, 1, 1.0 - [f0, f1, f2, f0, f2, f3][k])
	m.add_to(mesh, mat)

## Collision triangles of a 16 x 16 cell piece, the same triangles as the mesh.
static func faces(t: Tile, px: int, pz: int) -> PackedVector3Array:
	var f := PackedVector3Array()
	f.resize(PIECE * PIECE * 6)
	var c := t.cell
	var a := 0
	for j in range(pz * PIECE, (pz + 1) * PIECE):
		for i in range(px * PIECE, (px + 1) * PIECE):
			var k := (j + 1) * W + i + 1
			var p := Vector3(i * c, t.h[k], j * c)
			var q := Vector3((i + 1) * c, t.h[k + W + 1], (j + 1) * c)
			f[a] = p
			f[a + 1] = Vector3(q.x, t.h[k + 1], p.z)
			f[a + 2] = q
			f[a + 3] = p
			f[a + 4] = q
			f[a + 5] = Vector3(p.x, t.h[k + W], q.z)
			a += 6
	return f

## Grass clumps for one 32 m piece of a level 0 tile, as a MultiMesh buffer (transform + custom).
static func grass(t: Tile, px: int, pz: int, per_piece: int, sea: bool) -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([t.key, px, pz])
	var buf := PackedFloat32Array()
	buf.resize(per_piece * 16)
	var a := 0
	var span := PIECE * t.cell
	for n in per_piece:
		var x := (px + rng.randf()) * span
		var z := (pz + rng.randf()) * span
		var i := int(x / t.cell)
		var j := int(z / t.cell)
		var m := j * M + i
		if t.edge[m] < 7 or t.edge[m + 1] < 7 or t.edge[m + M] < 7 or t.edge[m + M + 1] < 7:
			continue
		var cv := t.cover[m]
		if rng.randf() < (cv & 15) / 11.0:
			continue
		var k := (j + 1) * W + i + 1
		var fx := x / t.cell - i
		var fz := z / t.cell - j
		var p := t.h[k]
		var q := t.h[k + W + 1]
		var s := t.h[k + 1]
		var u := t.h[k + W]
		var y := p + (s - p) * fx + (q - s) * fz if fx > fz else p + (u - p) * fz + (q - u) * fx
		var steep := maxf(absf(s - p) + absf(q - s), absf(u - p) + absf(q - u)) / t.cell
		if steep > 1.25 or (sea and y < 4.0):
			continue
		var lush := (cv >> 4) / 15.0
		if rng.randf() < smoothstep(0.55, 0.9, lush) * 0.75:
			continue
		var r := rng.randf() * TAU
		var g := rng.randf_range(0.6, 1.35) * (1.0 - steep * 0.35)
		var cs := cos(r) * g * 1.15
		var sn := sin(r) * g * 1.15
		buf[a] = cs; buf[a + 1] = 0.0; buf[a + 2] = sn; buf[a + 3] = x
		buf[a + 4] = 0.0; buf[a + 5] = g * rng.randf_range(0.55, 1.0); buf[a + 6] = 0.0; buf[a + 7] = y - 0.04
		buf[a + 8] = -sn; buf[a + 9] = 0.0; buf[a + 10] = cs; buf[a + 11] = z
		buf[a + 12] = clampf(smoothstep(0.2, 0.6, lush) + rng.randf_range(-0.25, 0.25), 0.0, 1.0)
		buf[a + 13] = rng.randf()
		a += 16
	buf.resize(a)
	return buf
