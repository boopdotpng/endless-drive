class_name MountainForest extends Node3D
## Grows a forest around a moving point. Trees are not stored: every 64 m cell scatters its own from a hash,
## so the same tree always stands in the same place. Per-instance LOD happens in the shaders:
## mesh to ~85 m, camera-facing card to 620 m, then the terrain itself carries the canopy.

const CELL := 64.0
const TILE := 256.0
const SUBS := 4
const NEAR := 96.0
const FAR := 640.0
const SPACING := 5.6                   ## Metres between trees in closed forest.
const SHADOWS := 170.0
const KIND_MAP := [
	["willow_oak", 18.0 / 16.0], ["maple", 18.0 / 14.0], ["tulip_poplar", 18.0 / 21.0],
	["spruce", 1.0], ["spruce", 1.0], ["white_pine", 18.0 / 19.0],
]

## heights(cell: Vector2i, out: Ground) -> bool fills a Ground on a worker thread. False: no data here yet.
class Ground extends RefCounted:
	var ox := 0.0                      ## Map position of the first sample.
	var oz := 0.0
	var step := 2.0
	var w := 0                         ## Samples per side.
	var h := PackedFloat32Array()
	var wood := PackedByteArray()      ## 0..15
	var gravel := PackedByteArray()    ## 0..15
	var edge := PackedByteArray()      ## Quarter metres to the pavement, may be empty.

class Cell extends RefCounted:
	var id := Vector2i.ZERO
	var node: Node3D
	var loading := false
	var count := 0

var kit: MountainKit
var ground: Callable                   ## func(cell_x, cell_z) -> Ground or null. Worker thread.
var queue: Callable                    ## func(work: Callable, finish: Callable). Runs work on a worker, finish on main.
var density := 1.0
var stats := {"cells": 0, "trees": 0}
var _tiles := {}                       ## Vector2i (256 m) -> Cell
var _under := {}                       ## Vector2i (64 m) -> Cell
var _clear_lots: Array = []            ## [{inv: Transform3D (map space), hw: float, depth: float, center: Vector2, r: float}]
var _clear_lock := Mutex.new()
var _tick := 0
var _walked := Vector2(INF, INF)        ## Where the cells were last checked with nothing left to do.

func setup(k: MountainKit, ground_at: Callable, run_job: Callable) -> void:
	kit = k
	ground = ground_at
	queue = run_job
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	Plants.prepare("aerial")

## mx, mz map position; vx, vz speed, so cells ahead come first. slots: jobs that may be started now.
func stream(mx: float, mz: float, vel: Vector2, slots: int) -> void:
	if _walked.distance_squared_to(Vector2(mx, mz)) < 36.0:
		return
	_tick += 1
	var want: Array = []
	var tx := floori(mx / TILE)
	var tz := floori(mz / TILE)
	var tn := int((FAR + TILE * 0.5) / TILE) + 1
	for j in range(-tn, tn + 1):
		for i in range(-tn, tn + 1):
			var id := Vector2i(tx + i, tz + j)
			var to := Vector2((id.x + 0.5) * TILE - mx, (id.y + 0.5) * TILE - mz)
			var d := to.length()
			if d > FAR + TILE * 0.71:
				continue
			if not _tiles.has(id):
				var ahead := d - clampf(to.dot(vel) / maxf(d, 1.0), -20.0, 60.0) * 1.5
				want.append([ahead, id, 0])
	var cx := floori(mx / CELL)
	var cz := floori(mz / CELL)
	var cn := int((NEAR + 60.0) / CELL) + 1
	for j in range(-cn, cn + 1):
		for i in range(-cn, cn + 1):
			var id := Vector2i(cx + i, cz + j)
			var to := Vector2((id.x + 0.5) * CELL - mx, (id.y + 0.5) * CELL - mz)
			var d := to.length()
			if d > NEAR + 60.0:
				continue
			if not _under.has(id):
				var ahead := d - clampf(to.dot(vel) / maxf(d, 1.0), -20.0, 60.0) * 1.5
				want.append([ahead - 400.0, id, 1])
	if not want.is_empty():
		want.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
		for k in mini(slots, want.size()):
			var id: Vector2i = want[k][1]
			var c := Cell.new()
			c.id = id
			c.loading = true
			if want[k][2] == 0:
				_tiles[id] = c
				queue.call(_grow_tile.bind(id), _tile_done.bind(c))
			else:
				_under[id] = c
				queue.call(_grow_under.bind(id), _under_done.bind(c))
	else:
		_walked = Vector2(mx, mz)
	if _tick % 3 == 0 or want.is_empty():
		_tidy(mx, mz)

func _tidy(mx: float, mz: float) -> void:
	for id: Vector2i in _tiles.keys():
		var c: Cell = _tiles[id]
		var d := Vector2((id.x + 0.5) * TILE - mx, (id.y + 0.5) * TILE - mz).length()
		if d > FAR + TILE * 1.5 and not c.loading:
			if c.node:
				c.node.queue_free()
			stats.trees = maxi(0, int(stats.trees) - c.count)
			_tiles.erase(id)
			stats.cells = _tiles.size()
	for id: Vector2i in _under.keys():
		var c: Cell = _under[id]
		var d := Vector2((id.x + 0.5) * CELL - mx, (id.y + 0.5) * CELL - mz).length()
		if d > NEAR + 130.0 and not c.loading:
			if c.node:
				c.node.queue_free()
			_under.erase(id)

func clear_cells() -> void:
	for c: Cell in _tiles.values():
		if c.node:
			c.node.queue_free()
	for c: Cell in _under.values():
		if c.node:
			c.node.queue_free()
	_tiles.clear()
	_under.clear()
	stats.cells = 0
	stats.trees = 0
	_walked = Vector2(INF, INF)

## Keep mountain trees and understory out of a claimed roadside stop lot (map space).
func clear_lot(map_at: Transform3D, size: Vector2) -> void:
	var c3 := map_at * Vector3(0.0, 0.0, -size.y * 0.5)
	var lot := {
		"inv": map_at.affine_inverse(),
		"hw": size.x * 0.5 + 4.0,
		"depth": size.y + 4.0,
		"center": Vector2(c3.x, c3.z),
		"r": size.length() * 0.65 + 7.0,
	}
	_clear_lock.lock()
	_clear_lots.append(lot)
	if _clear_lots.size() > 64:
		_clear_lots.pop_front()
	_clear_lock.unlock()
	# Drop only the 1-2 loaded cells touching this lot so they re-grow cleanly without trees inside it.
	var c: Vector2 = lot.center
	var r: float = lot.r
	for id: Vector2i in _tiles.keys():
		if c.x + r >= id.x * TILE and c.x - r <= (id.x + 1) * TILE and c.y + r >= id.y * TILE and c.y - r <= (id.y + 1) * TILE:
			var cell: Cell = _tiles[id]
			if not cell.loading:
				if cell.node:
					cell.node.queue_free()
				stats.trees = maxi(0, int(stats.trees) - cell.count)
				_tiles.erase(id)
	for id: Vector2i in _under.keys():
		if c.x + r >= id.x * CELL and c.x - r <= (id.x + 1) * CELL and c.y + r >= id.y * CELL and c.y - r <= (id.y + 1) * CELL:
			var cell: Cell = _under[id]
			if not cell.loading:
				if cell.node:
					cell.node.queue_free()
				_under.erase(id)
	_walked = Vector2(INF, INF)

func _lots_for(x0: float, z0: float, span: float) -> Array:
	_clear_lock.lock()
	var out: Array = []
	for lot: Dictionary in _clear_lots:
		var c: Vector2 = lot.center
		var r: float = lot.r
		if c.x + r >= x0 and c.x - r <= x0 + span and c.y + r >= z0 and c.y - r <= z0 + span:
			out.append(lot)
	_clear_lock.unlock()
	return out

static func _in_lots(lots: Array, mx: float, mz: float) -> bool:
	for lot: Dictionary in lots:
		var q: Vector3 = (lot.inv as Transform3D) * Vector3(mx, 0.0, mz)
		if absf(q.x) < float(lot.hw) and q.z < 5.5 and q.z > -float(lot.depth):
			return true
	return false

# ---------------------------------------------------------------- worker thread

static func _hash(x: int, z: int, s: int) -> float:
	var v := (x * 374761393 + z * 668265263 + s * 974634777) & 0xffffffff
	v = ((v ^ (v >> 13)) * 1274126177) & 0xffffffff
	return ((v ^ (v >> 16)) & 0xffffff) / 16777216.0

## Trees of one cell as [x, y, z, scale, kind, id, phase, ...], x and z relative to the cell corner.
func _trees(g: Ground, id: Vector2i) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var lots := _lots_for(id.x * CELL, id.y * CELL, CELL)
	var per := int(CELL / SPACING)
	var pitch := CELL / per
	for j in per:
		for i in per:
			var a := id.x * per + i
			var b := id.y * per + j
			var x := (i + 0.12 + 0.76 * _hash(a, b, 1)) * pitch
			var z := (j + 0.12 + 0.76 * _hash(a, b, 2)) * pitch
			if not lots.is_empty() and _in_lots(lots, id.x * CELL + x, id.y * CELL + z):
				continue
			var fx := (id.x * CELL + x - g.ox) / g.step
			var fz := (id.y * CELL + z - g.oz) / g.step
			var ix := clampi(int(fx), 0, g.w - 2)
			var iz := clampi(int(fz), 0, g.w - 2)
			var k := iz * g.w + ix
			var wood := minf(minf(g.wood[k], g.wood[k + 1]), minf(g.wood[k + g.w], g.wood[k + g.w + 1])) / 15.0
			var roll := _hash(a, b, 3)
			if roll > smoothstep(0.4, 0.85, wood) * density or g.gravel[k] > 6:
				continue
			if not g.edge.is_empty() and mini(mini(g.edge[k], g.edge[k + 1]), mini(g.edge[k + g.w], g.edge[k + g.w + 1])) < 26:
				continue                     # 6.5 m, so no crown reaches over a bridge deck
			fx -= ix
			fz -= iz
			var p := g.h[k]
			var q := g.h[k + g.w + 1]
			var y := p + (g.h[k + 1] - p) * fx + (q - g.h[k + 1]) * fz if fx > fz else p + (g.h[k + g.w] - p) * fz + (q - g.h[k + g.w]) * fx
			var steep := maxf(absf(g.h[k + 1] - p), absf(g.h[k + g.w] - p)) / g.step
			if steep > 1.5:
				continue
			var kr := _hash(a, b, 4)
			var fir := smoothstep(kit.fir_line - 90.0, kit.fir_line + 110.0, y + (_hash(a >> 3, b >> 3, 5) - 0.5) * 160.0)
			var kind := int(kr * 2.999)
			if _hash(a, b, 6) < fir:
				kind = 3 if kr < 0.6 else 4
			elif _hash(a, b, 7) < 0.05 + 0.10 * _hash(a >> 4, b >> 4, 8):
				kind = 5 if y < 1250.0 else 3
			var size := 0.62 + 0.62 * _hash(a, b, 9)
			# Wind keeps the high forest short.
			size *= lerpf(1.08, 0.62, smoothstep(1300.0, 1850.0, y))
			# Stands: neighbours tend to share a species and therefore a colour.
			var tone := fposmod(_stand(a, b) * 0.72 + 0.42 * _hash(a, b, 10), 1.0)
			out.append_array([x, y - 0.25 - steep * 0.5, z, size, kind, tone, _hash(a, b, 11)])
	return out

static func _stand(a: int, b: int) -> float:
	var u := a / 9.0
	var v := b / 9.0
	var i := floori(u)
	var j := floori(v)
	var f := smoothstep(0.0, 1.0, u - i)
	var g := smoothstep(0.0, 1.0, v - j)
	return lerpf(lerpf(_hash(i, j, 21), _hash(i + 1, j, 21), f), lerpf(_hash(i, j + 1, 21), _hash(i + 1, j + 1, 21), f), g)

func _put(buf: PackedFloat32Array, o: int, x: float, y: float, z: float, s: float, a: float, c0: float, c1: float, c2: float, tall := 1.0) -> void:
	var c := cos(a) * s
	var n := sin(a) * s
	buf[o] = c; buf[o + 1] = 0.0; buf[o + 2] = n; buf[o + 3] = x
	buf[o + 4] = 0.0; buf[o + 5] = s * tall; buf[o + 6] = 0.0; buf[o + 7] = y
	buf[o + 8] = -n; buf[o + 9] = 0.0; buf[o + 10] = c; buf[o + 11] = z
	buf[o + 12] = c0; buf[o + 13] = c1; buf[o + 14] = c2; buf[o + 15] = 0.0

func _multi(mesh: Mesh, buf: PackedFloat32Array) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = buf.size() / 16
	mm.buffer = buf
	return mm

func _grow_tile(tid: Vector2i) -> Array:
	var bufs := {}
	var total := 0
	for dz in SUBS:
		for dx in SUBS:
			var sid := Vector2i(tid.x * SUBS + dx, tid.y * SUBS + dz)
			var g: Ground = ground.call(sid)
			if g == null:
				continue
			var t := _trees(g, sid)
			var ox := dx * CELL
			var oz := dz * CELL
			for i in t.size() / 7:
				var o := i * 7
				var km: Array = KIND_MAP[int(t[o + 4])]
				var sp: String = km[0]
				if not bufs.has(sp):
					bufs[sp] = PackedFloat32Array()
				Plants.put(bufs[sp], ox + t[o], t[o + 1], oz + t[o + 2], t[o + 3] * float(km[1]), t[o + 6] * TAU * 3.0)
				total += 1
	if total == 0:
		return [null, 0]
	var node := Node3D.new()
	node.position = Vector3(tid.x * TILE, 0, tid.y * TILE)
	for sp: String in bufs:
		node.add_child(Plants.place(sp, bufs[sp], {"set": "aerial", "view": FAR}))
	return [node, total]

func _grow_under(id: Vector2i) -> Node3D:
	var g: Ground = ground.call(id)
	if g == null:
		return null
	var lots := _lots_for(id.x * CELL, id.y * CELL, CELL)
	# Understory: rhododendron thickets, saplings on the edge, ferns, and fireflies over the grass.
	var rh := PackedFloat32Array()
	var sa := PackedFloat32Array()
	var fe := PackedFloat32Array()
	var ff := PackedFloat32Array()
	var one := PackedFloat32Array()
	one.resize(16)
	for q in 700:
		var a := id.x * 977 + q
		var b := id.y * 977 - q
		var x := _hash(a, b, 31) * CELL
		var z := _hash(a, b, 32) * CELL
		if not lots.is_empty() and _in_lots(lots, id.x * CELL + x, id.y * CELL + z):
			continue
		var fx := (id.x * CELL + x - g.ox) / g.step
		var fz := (id.y * CELL + z - g.oz) / g.step
		var ix := clampi(int(fx), 0, g.w - 2)
		var iz := clampi(int(fz), 0, g.w - 2)
		var k := iz * g.w + ix
		var wood := g.wood[k] / 15.0
		if g.gravel[k] > 3 or g.gravel[k + 1] > 3 or g.gravel[k + g.w] > 3 or g.gravel[k + g.w + 1] > 3:
			continue
		var edge := g.edge[k] * 0.25 if not g.edge.is_empty() else 30.0
		var y := lerpf(lerpf(g.h[k], g.h[k + 1], fx - ix), lerpf(g.h[k + g.w], g.h[k + g.w + 1], fx - ix), fz - iz)
		if maxf(absf(g.h[k + 1] - g.h[k]), absf(g.h[k + g.w] - g.h[k])) / g.step > 1.4:
			continue
		var r := _hash(a, b, 33)
		var s := _hash(a, b, 34)
		var rim := clampf(1.0 - absf(wood - 0.55) * 2.4, 0.0, 1.0)
		if q < 130:
			if wood < 0.95:
				_put(one, 0, x, y + 0.5 + 1.7 * s, z, 1.0, 0.0, r, s, 0.0)
				ff.append_array(one)
			continue
		if edge < 3.2:
			continue
		var thicket := smoothstep(0.45, 0.7, _hash(floori((id.x * CELL + x) / 14.0), floori((id.y * CELL + z) / 14.0), 35)) * smoothstep(500.0, 900.0, y)
		if q < 270:
			if r < thicket * smoothstep(0.3, 0.7, wood) + rim * 0.35:
				Plants.put(rh, x, y - 0.15, z, 0.75 + 0.75 * s, r * 40.0)
		elif q < 350:
			if r < rim * 0.9:
				Plants.put(sa, x, y - 0.1, z, 0.65 + 0.75 * s, r * 40.0)
		elif r < smoothstep(0.6, 0.9, wood) * 0.85:
			Plants.put(fe, x, y - 0.05, z, 0.7 + 0.8 * s, r * 40.0)
	if rh.is_empty() and sa.is_empty() and fe.is_empty() and ff.is_empty():
		return null
	var node := Node3D.new()
	node.position = Vector3(id.x * CELL, 0, id.y * CELL)
	if not rh.is_empty():
		node.add_child(Plants.place("rhododendron", rh, {"set": "aerial", "view": 100.0, "shadow": true, "solid": false}))
	if not sa.is_empty():
		node.add_child(Plants.place("sapling", sa, {"set": "aerial", "view": 100.0, "shadow": true, "solid": false}))
	if not fe.is_empty():
		node.add_child(Plants.place("fern", fe, {"set": "aerial", "view": 95.0, "shadow": false, "solid": false}))
	if not ff.is_empty():
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = _multi(firefly_mesh(), ff)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = 95.0
		node.add_child(mi)
	return node

static var _fly: QuadMesh
func firefly_mesh() -> QuadMesh:
	if _fly == null or _fly.material != kit.firefly:
		var m := QuadMesh.new()
		m.size = Vector2(2, 2)
		m.material = kit.firefly
		_fly = m
	return _fly

# ---------------------------------------------------------------- main thread

func _tile_done(made: Array, c: Cell) -> void:
	c.loading = false
	var node: Node3D = made[0]
	if not _tiles.has(c.id) or _tiles[c.id] != c:
		if node:
			node.free()
		return
	c.node = node
	c.count = int(made[1])
	if node:
		add_child(node)
		stats.trees = int(stats.trees) + c.count
	stats.cells = _tiles.size()

func _under_done(node: Node3D, c: Cell) -> void:
	c.loading = false
	if not _under.has(c.id) or _under[c.id] != c:
		if node:
			node.free()
		return
	c.node = node
	if node:
		add_child(node)
