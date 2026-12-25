extends Node3D
## Everything hand-made in Miami, placed from data/miami/places.json. One direct child of the world, in map metres,
## so origin shifts move it whole. Meshes are built on workers and attached within a small budget, nearest first.

const Geo := preload("res://src/worlds/miami/geo.gd")
const Look := preload("res://src/worlds/miami/look.gd")
const Letters := preload("res://src/worlds/miami/letters.gd")
const Deco := preload("res://src/worlds/miami/deco.gd")
const Props := preload("res://src/worlds/miami/props.gd")
const Marks := preload("res://src/worlds/miami/landmarks.gd")
const Harbor := preload("res://src/worlds/miami/harbor.gd")
const G := 2.2
const CELL := 144.0
const DETAIL := ["halo", "pool", "terrazzo", "shadow"]
const LIGHTS := 6
const PAINTS := ["f4f0e6", "c9302c", "f3b8c2", "86cfc8", "f2d56b", "1d1f24", "8fb4d9", "7a1f2b", "d9d4c4", "e8743c", "2e4f7a", "b9b9b4", "5b3a24", "ffffff"]
const DEG := PI / 180.0
const KX := 100328.2           ## Metres per degree at the map origin, as in tools/mapdata/miami/common.py.
const KZ := 110771.5

var data: Dictionary
var ready_meshes := false
var _done: Array = []
var _attach: Array = []
var _mutex := Mutex.new()
var _tasks: Array[int] = []
var _cells := {}               ## Vector2i -> {faces, boxes, body}
var _light_spots: Array = []   ## [position, colour]
var _lights: Array[OmniLight3D] = []
var _lclock := 0.0
var _clouds: Array[MeshInstance3D] = []
var _trains: Array[Dictionary] = []
var _train_t := 0.0
var _shapes := {}
var _live := false             ## The car is on the road, so frames matter.
var worst_us := 0
var stats := {"tris": 0, "meshes": 0}

static func geo_xz(lon: float, lat: float) -> Vector3:
	return Vector3((lon + 80.15) * KX, G, -(lat - 25.78) * KZ)

func setup() -> void:
	position = Vector3(-Game.origin_x, 0, -Game.origin_z)
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	Look.warm()
	Letters.warm()
	Plants.prepare()
	var _ms := preload("res://src/core/map_store.gd")
	var f := FileAccess.open(_ms.resolve("res://data/miami/places.json"), FileAccess.READ)
	data = JSON.parse_string(f.get_as_text())
	_queue()
	for i in LIGHTS:
		var l := OmniLight3D.new()
		l.omni_range = 17.0
		l.omni_attenuation = 1.2
		l.light_energy = 0.0
		l.light_specular = 0.8
		l.visible = false
		add_child(l)
		_lights.append(l)
	_make_clouds()
	_make_trains()

func _cell_of(x: float, z: float) -> Vector2i:
	return Vector2i(floori(x / CELL), floori(z / CELL))

func _task(centre: Vector3, reach: float, near: float, fn: Callable) -> void:
	_tasks.append(WorkerThreadPool.add_task(_run.bind(centre, reach, near, fn), false, "miami"))

func _run(centre: Vector3, reach: float, near: float, fn: Callable) -> void:
	var k := Geo.new()
	fn.call(k)
	# Rebase on the centre: single precision stays fine and culling gets honest bounds.
	for n: String in k.surfs:
		var v: PackedVector3Array = k.surfs[n].v
		for i in v.size(): v[i] -= centre
		k.surfs[n].v = v
	var tris := 0
	for n: String in k.surfs: tris += k.surfs[n].idx.size() / 3
	var out := []
	var body := k.commit(Look.all, [], DETAIL if near > 0.0 else [])
	if body: out.append([body, centre, reach, true])
	if near > 0.0:
		var fine := k.commit(Look.all, DETAIL)
		if fine: out.append([fine, centre, near, false])
	_mutex.lock()
	stats.tris += tris
	_done.append([out, k.faces, centre])
	_mutex.unlock()

func _queue() -> void:
	var by_cell := {}
	var ocean_i := 0
	for h: Dictionary in data.hotels:
		var idx := -1
		if h.k == 2:
			idx = ocean_i
			ocean_i += 1
			var n := Vector3(h.n[0], 0, h.n[1])
			var hue: Color = Look.NEON[Deco.NEONS[int(h.s) % Deco.NEONS.size()]]
			if h.w > 11.0 and idx % 3 != 2 and idx / 3 * 2 + idx % 3 < Deco.SHEET.size(): hue = Look.NEON[Deco.SHEET[idx / 3 * 2 + idx % 3][6]]
			_light_spots.append([Vector3(h.o[0], G + 4.6, h.o[1]) + n * minf(h.gap, 6.0), hue])
		var c := _cell_of(h.o[0], h.o[1])
		if not by_cell.has(c): by_cell[c] = []
		by_cell[c].append([h, idx])
	for c: Vector2i in by_cell:
		var list: Array = by_cell[c]
		var top: int = 0
		for e: Array in list: top = maxi(top, int(e[0].k))
		_task(Vector3((c.x + 0.5) * CELL, 0, (c.y + 0.5) * CELL), [420.0, 650.0, 1300.0][top], [200.0, 330.0, 520.0][top], func(k: Geo) -> void:
			for e: Array in list: Deco.new().build(k, e[0], G + 0.14, e[1]))
	_queue_marks()
	_queue_water()
	_queue_props()
	_queue_houses()

## Island villas and bungalows from the shared house kit, in 200 m cells at three levels of detail.
func _queue_houses() -> void:
	HouseKit.prepare()
	var b: Array = []
	for h: Dictionary in data.houses:
		b.append({"poly": _poly(h.p), "height": h.h, "year": 1932 + int(h.i) % 54, "tag": "house", "id": int(h.i)})
	var roads: Array = []
	for r: Dictionary in data.streets: roads.append({"points": _poly(r.p), "half": r.w, "id": roads.size()})
	var pools: Array[PackedVector2Array] = []
	for p: Array in data.yard_pools: pools.append(_poly(p))
	_tasks.append(WorkerThreadPool.add_task(func() -> void:
		var info := HouseSite.derive(b, roads, "miami", pools)
		var cells := {}
		for i in b.size(): _push(cells, Vector2i((b[i].poly[0] / 200.0).floor()), i)
		for c: Vector2i in cells:
			var o := (Vector2(c) + Vector2(0.5, 0.5)) * 200.0
			var lods: Array[HouseBatch] = [HouseBatch.new(), HouseBatch.new(), HouseBatch.new()]
			var k := Geo.new()
			for i: int in cells[c]:
				var poly := PackedVector2Array()
				for q: Vector2 in b[i].poly: poly.append(q - o)
				var e: Dictionary = info[i]
				e["ground"] = G + 0.14
				if e.has("pools"):
					var moved: Array[PackedVector2Array] = []
					for w: PackedVector2Array in e.pools: moved.append(w * Transform2D(0.0, o))
					e["pools"] = moved
				var p := HouseKit.plan(poly, b[i].height, e, b[i].id)
				for l in 3:
					HouseKit.emit(p, l, lods[l])
					if l < 2: HouseKit.lot(p, l, lods[l])
				for j in poly.size():
					var u := poly[j] + o
					var v := poly[(j + 1) % poly.size()] + o
					k.face_quad(Vector3(u.x, G, u.y), Vector3(v.x, G, v.y), Vector3(v.x, G + 5.0, v.y), Vector3(u.x, G + 5.0, u.y))
			var out := []
			for l in 3: out.append([lods[l].make_nodes([0.0, 170.0, 520.0][l], [170.0, 520.0, 3200.0][l]), Vector3(o.x, 0, o.y)])
			_mutex.lock()
			_done.append([out, k.faces, Vector3.ZERO])
			_mutex.unlock(), false, "miami houses"))

static func _poly(a: Array) -> PackedVector2Array:
	var p := PackedVector2Array()
	for q: Array in a: p.append(Vector2(q[0], q[1]))
	return p

func _queue_marks() -> void:
	var east := Vector3.RIGHT
	var se := Vector3(0.8, 0, 0.6).normalized()
	_task(geo_xz(-80.1915, 25.7723), 0.0, 0.0, func(k: Geo) -> void:
		Marks.tiered_tower(k, geo_xz(-80.1915, 25.7723), Vector3(0.9, 0, -0.42).normalized()))
	_task(geo_xz(-80.1877, 25.7722), 0.0, 0.0, func(k: Geo) -> void:
		Marks.finance_tower(k, geo_xz(-80.1877, 25.7722), Vector3(0.6, 0, -0.8))
		Marks.wedge_tower(k, geo_xz(-80.1868, 25.7722) + Vector3(18, 0, 10), east, 148, Color(0.80, 0.70, 0.56, 0.61))
		Marks.wedge_tower(k, geo_xz(-80.1855, 25.7726), se, 112, Color(0.84, 0.77, 0.64, 0.22))
		Marks.ribbed_tower(k, geo_xz(-80.1880, 25.7739), east, 25, 17, 150, Color(0.66, 0.62, 0.55, 0.73), 14))
	_task(geo_xz(-80.1897, 25.7803), 0.0, 0.0, func(k: Geo) -> void: Marks.freedom_tower(k, geo_xz(-80.1897, 25.7803), east))
	_task(geo_xz(-80.1951, 25.7746), 0.0, 0.0, func(k: Geo) -> void: Marks.courthouse(k, geo_xz(-80.1951, 25.7746), Vector3.FORWARD))
	_task(geo_xz(-80.1962, 25.7690), 0.0, 0.0, func(k: Geo) -> void:
		Marks.rail_bridge(k, geo_xz(-80.1962, 25.7655) - Vector3(0, G, 0), geo_xz(-80.1962, 25.7735) - Vector3(0, G, 0), 24.0))
	# Signature Brickell Avenue & Miami Riverfront glass skyscrapers.
	_task(geo_xz(-80.1903, 25.7631), 0.0, 0.0, func(k: Geo) -> void:
		Marks.brickell_glass_tower(k, geo_xz(-80.1903, 25.7631), east, 23.0, 17.5, 252.0, Color(0.46, 0.66, 0.78, 0.42), "neon_aqua", Color(0.08, 0.82, 0.96), true)
		Marks.brickell_glass_tower(k, geo_xz(-80.1925, 25.7660), Vector3(0.96, 0, -0.26).normalized(), 20.0, 16.0, 218.0, Color(0.42, 0.58, 0.72, 0.71), "neon_pink", Color(0.96, 0.20, 0.58), true))
	_task(geo_xz(-80.1917, 25.7590), 0.0, 0.0, func(k: Geo) -> void:
		Marks.brickell_glass_tower(k, geo_xz(-80.1917, 25.7590), east, 22.0, 18.0, 238.0, Color(0.56, 0.64, 0.72, 0.25), "neon_lemon", Color(1.0, 0.76, 0.28), true))
	_task(geo_xz(-80.1882, 25.7706), 0.0, 0.0, func(k: Geo) -> void:
		Marks.brickell_sail_tower(k, geo_xz(-80.1882, 25.7706), se, 242.0, Color(0.48, 0.70, 0.80, 0.53), "neon_aqua", Color(0.18, 0.88, 0.98)))
	_task(Vector3(-4000, 0, 0), 0.0, 0.0, func(k: Geo) -> void:
		var f := k.s("sky")
		var boxes: Array = data.sky.duplicate()
		# The hand-made towers join in: x, z, half axes, height, seed.
		for t: Array in [
			[-80.1877, 25.7722, 24, 20, 230, 611], [-80.1880, 25.7739, 25, 17, 148, 377], [-80.1865, 25.7722, 22, 15, 146, 120], [-80.1855, 25.7726, 20, 14, 110, 845],
			[-80.1903, 25.7631, 23, 17, 250, 219], [-80.1917, 25.7590, 22, 18, 236, 483], [-80.1925, 25.7660, 20, 16, 216, 709], [-80.1882, 25.7706, 24, 16, 240, 912],
		]:
			var o := geo_xz(t[0], t[1])
			boxes.append([o.x, o.z, t[2], 0, 0, t[3], t[4], t[5]])
		for b: Array in boxes:
			var o := Vector3(b[0], 0, b[1])
			var u := Vector3(b[2], 0, b[3])
			var v := Vector3(b[4], 0, b[5])
			var c := [o - u - v, o + u - v, o + u + v, o - u + v]
			for i in 4:
				var p: Vector3 = c[i]
				var q: Vector3 = c[(i + 1) % 4]
				var l := p.distance_to(q)
				var n := ((p + q) * 0.5 - o).normalized()
				f.quad(p + n * 0.4 + Vector3.UP * 5, q + n * 0.4 + Vector3.UP * 5, q + n * 0.4 + Vector3.UP * b[6], p + n * 0.4 + Vector3.UP * b[6], n, Vector2(0, 5), Vector2(l, 5), Vector2(l, b[6]), Vector2(0, b[6]), Vector2(b[6], b[7] / 999.0), Color.WHITE)
			if b[6] > 60.0: Marks.spark(k, o + Vector3.UP * (float(b[6]) + 3.0), 1.1, Marks.RED, 1.5, b[7] / 999.0)
		# Glow standing over downtown, Brickell and, fainter, over the beach.
		for g: Array in [[Vector3(-5600, 0, 700), 5200.0, 1500.0, Vector3.RIGHT], [Vector3(-4200, 0, 1800), 4600.0, 1400.0, Vector3(0.65, 0, 0.76).normalized()], [Vector3(2600, 0, -1200), 4200.0, 700.0, Vector3.LEFT]]:
			var r: Vector3 = Vector3.UP.cross(g[3]) * float(g[1]) * 0.5
			k.s("dome").quad(g[0] - r, g[0] + r, g[0] + r + Vector3.UP * g[2], g[0] - r + Vector3.UP * g[2], g[3], Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0), Vector2.ZERO, Color.WHITE))
	for b: Array in data.bascules:
		var mid := Vector3(b[0], b[1], b[2])
		_task(mid, 2600.0, 0.0, func(k: Geo) -> void: Marks.bascule(k, mid, Vector3(-sin(b[3]), 0, -cos(b[3])), b[4]))
	for m: Dictionary in data.mansions:
		var o := Vector3(m.o[0], G + 0.14, m.o[1])
		_task(o, 1500.0, 500.0, func(k: Geo) -> void: Marks.mansion(k, m.kind, o, Vector3(m.n[0], 0, m.n[1]), m.w))

func _queue_water() -> void:
	var names := ["AURORA BAY", "SOUTHERN BELLE"]
	for i in data.ships.size():
		var s: Array = data.ships[i]
		var o := Vector3(s[0], 0, s[1])
		_task(o, 0.0, 0.0, func(k: Geo) -> void: Harbor.liner(k, o, Vector3(-sin(s[2]), 0, -cos(s[2])), names[i]))
	_task(Vector3(data.cranes[2][0], G, data.cranes[2][1]), 0.0, 0.0, func(k: Geo) -> void:
		for i in data.cranes.size():
			var c: Array = data.cranes[i]
			Harbor.crane(k, Vector3(c[0], G, c[1]), Vector3(sin(c[2]), 0, cos(c[2])), i % 3 != 1))
	var cells := {}
	for d: Dictionary in data.docks: _push(cells, _cell_of(d.r[0][0] / 3.0, d.r[0][1] / 3.0), [0, d])
	for p: Array in data.pools: _push(cells, _cell_of(p[0][0] / 3.0, p[0][1] / 3.0), [1, p])
	for c: Vector2i in cells:
		var list: Array = cells[c]
		_task(Vector3((c.x + 0.5) * CELL * 3.0, 0, (c.y + 0.5) * CELL * 3.0), 1100.0, 450.0, func(k: Geo) -> void:
			for e: Array in list:
				if e[0] == 0: Harbor.dock(k, e[1])
				else: Harbor.pool(k, e[1], G + 0.17))
	_task(Vector3(0, 0, 0), 0.0, 0.0, func(k: Geo) -> void:
		for v: Array in data.steam: k.steam(Vector3(v[0], G + 0.03, v[1]), 2.6, 3.4, Color(0.55, 0.36, 0.30, fmod(absf(v[0]) * 0.37, 1.0))))
	# Lights out at sea.
	_task(Vector3(5500, 0, 0), 0.0, 0.0, func(k: Geo) -> void:
		Harbor.freighter(k, Vector3(5200, 0, 900), Vector3(0.5, 0, -0.86), 190)
		Harbor.freighter(k, Vector3(6900, 0, -900), Vector3(-0.2, 0, -0.98), 230)
		Harbor.freighter(k, Vector3(7600, 0, 2600), Vector3(0.9, 0, 0.43), 210)
		for i in 14:
			var a := i * 2.39996
			Marks.spark(k, Vector3(4200 + fmod(i * 733.0, 3600.0), 5.0 + fmod(i * 3.0, 9.0), sin(a) * 3200.0), 1.3, [Color(1, 0.9, 0.7), Color(1, 0.6, 0.25), Color(0.2, 1, 0.5)][i % 3], 0.8))
	var rows: Array = data.beach
	for s in range(0, rows.size() - 1, 16):
		var part := rows.slice(s, mini(s + 17, rows.size()))
		_task(Vector3(part[0][2], 0, part[part.size() / 2][0]), 2400.0, 0.0, func(k: Geo) -> void: _beach(k, part))

static func _profile(t: float, w: float) -> float:
	# t metres from the promenade, w metres to the waterline.
	if t < 12.0: return lerpf(G + 0.12, G + 0.55, smoothstep(0.0, 9.0, t))
	var s := (t - 12.0) / maxf(w - 12.0, 1.0)
	if s <= 1.0: return lerpf(G + 0.55, 0.0, 0.55 * s + 0.45 * pow(s, 4.0))
	return -0.075 * (t - w)

func _beach(k: Geo, rows: Array) -> void:
	var f := k.s("sand")
	var g := k.s("surf")
	var nt := 16
	for i in rows.size():
		var w: float = rows[i][2] - rows[i][1]
		for j in nt + 1:
			var t := lerpf(-0.6, w + 34.0, pow(float(j) / nt, 0.9))
			var wet := smoothstep(w - 13.0, w - 3.0, t)
			f.vert(Vector3(rows[i][1] + t, _profile(maxf(t, 0.0), w), rows[i][0]), Vector3.UP, Vector2.ZERO, Vector2.ZERO, Color(wet, 0, 0))
		for j in 9:
			var t := lerpf(w + 34.0, w - 9.0, j / 8.0)
			g.vert(Vector3(rows[i][1] + t, maxf(_profile(t, w), 0.0) + 0.05, rows[i][0]), Vector3.UP, Vector2(j / 8.0, rows[i][0]), Vector2.ZERO, Color.WHITE)
	for i in rows.size() - 1:
		for j in nt:
			var a := i * (nt + 1) + j
			f.tri(a, a + 1, a + nt + 2)
			f.tri(a, a + nt + 2, a + nt + 1)
			k.faces.append_array([f.v[a], f.v[a + 1], f.v[a + nt + 2], f.v[a], f.v[a + nt + 2], f.v[a + nt + 1]])
		for j in 8:
			var a := i * 9 + j
			g.tri(a, a + 1, a + 10)
			g.tri(a, a + 10, a + 9)

static func _push(d: Dictionary, key: Variant, v: Variant) -> void:
	if not d.has(key): d[key] = []
	d[key].append(v)

# ------------------------------------------------------------------ props
func _queue_props() -> void:
	var sets := {}   ## key [prop, variant] -> {cell -> [Transform3D, Color]}
	var add := func(prop: String, kind: int, x: float, y: float, z: float, yaw: float, size: float, col: Color, box: Vector3) -> void:
		var key := "%s:%d" % [prop, kind]
		if not sets.has(key): sets[key] = {}
		var t := Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(size, size, size)), Vector3(x, y, z))
		_push(sets[key], _cell_of(x, z), [t, col])
		if box != Vector3.ZERO:
			var c := _cell_of(x, z)
			if not _cells.has(c): _cells[c] = {"faces": [], "boxes": [], "body": RID()}
			_cells[c].boxes.append([box, Transform3D(Basis(Vector3.UP, yaw), Vector3(x, y + box.y * 0.5, z))])
	var palms := {}  ## Vector2i (256 m tile) -> {species -> PackedFloat32Array}
	for p: Array in data.palms:
		var r := int(p[2])
		var kind := (2 if r % 3 != 0 else 1) if float(p[0]) < -3500.0 else (r % 3 if r % 11 > 1 else 0)
		var sp := "royal_palm" if kind == 2 else "coconut"
		var mult: float = [0.80, 1.07, 0.92][kind]
		var tc := Vector2i(floori(p[0] / 256.0), floori(p[1] / 256.0))
		if not palms.has(tc): palms[tc] = {}
		if not palms[tc].has(sp): palms[tc][sp] = PackedFloat32Array()
		Plants.put(palms[tc][sp], p[0] - tc.x * 256.0, G + 0.05, p[1] - tc.y * 256.0, (0.82 + (r % 17) * 0.025) * mult, r * 0.77)
	_tasks.append(WorkerThreadPool.add_task(func() -> void:
		var out := []
		for tc: Vector2i in palms:
			var o := Vector3(tc.x * 256.0, 0, tc.y * 256.0)
			for sp: String in palms[tc]:
				out.append([Plants.place(sp, palms[tc][sp], {"view": 900.0}), o])
		_mutex.lock()
		_done.append([out, PackedVector3Array(), Vector3.ZERO])
		_mutex.unlock(), false, "miami palms"))
	for c: Array in data.cars:
		var r := int(c[3])
		var kind: int = [0, 1, 1, 5, 2, 4, 3, 0, 1, 4, 5, 3][r % 12]
		add.call("car", kind, c[0], G + 0.01, c[1], c[2], 1.0, Look.lin(PAINTS[(r / 12) % PAINTS.size()]), Vector3(1.8, 1.25, 4.6))
	for m: Array in data.mopeds:
		for i in 4:
			var d := Vector3(-sin(m[2]), 0, -cos(m[2])) * i * 0.75
			add.call("moped", 0, m[0] + d.x, G + 0.15, m[1] + d.z, m[2] + PI * 0.5 + 0.2, 1.0, Look.lin(PAINTS[(i * 5 + int(absf(m[1]))) % PAINTS.size()]), Vector3.ZERO)
	for b: Array in data.booths: add.call("booth", 0, b[0], G + 0.14, b[1], b[2] + PI * 0.5, 1.0, Color.WHITE, Vector3(0.9, 2.4, 0.9))
	for w: Array in data.wall: add.call("coral", 0, w[0], G + 0.1, w[1], w[2], 1.0, Color.WHITE, Vector3(0.5, 0.65, 4.05))
	for i in data.towers.size():
		var t: Array = data.towers[i]
		add.call("tower", i % Props.TOWERS, t[0], _sand_at(t[0], t[1]), t[1], -PI * 0.5, 1.0, Color.WHITE, Vector3(3.6, 5, 3.6))
	for c: Array in data.cabanas: add.call("cabana", int(c[3]) % 3, c[0], _sand_at(c[0], c[1]), c[1], -PI * 0.5 + c[2], 1.0, Color.WHITE, Vector3.ZERO)
	for y: Array in data.yachts: add.call("yacht", int(y[3]) % Props.YACHTS, y[0], 0.0, y[1], y[2] + (PI if int(y[3]) % 5 < 2 else 0.0), 0.85 + (int(y[3]) % 7) * 0.06, Color.WHITE, Vector3.ZERO)
	const RANGE := {"palm": [0.0, 150.0], "car": [0.0, 380.0], "moped": [0.0, 150.0], "booth": [0.0, 320.0], "coral": [0.0, 420.0], "tower": [0.0, 1500.0], "cabana": [0.0, 500.0], "yacht": [0.0, 1500.0]}
	for key: String in sets:
		var kind := key.get_slice(":", 0)
		var v := int(key.get_slice(":", 1))
		_tasks.append(WorkerThreadPool.add_task(_props_task.bind(kind, v, sets[key], RANGE[kind]), false, "miami props"))

func _props_task(kind: String, v: int, cells: Dictionary, span: Array) -> void:
	var meshes := []
	match kind:
		"palm": meshes = [[Props.palm(v, 0), 0.0, 150.0, true], [Props.palm(v, 1), 150.0, 900.0, false]]
		"car": meshes = [[Props.car(v), 0.0, span[1], true]]
		"moped": meshes = [[Props.moped(), 0.0, span[1], false]]
		"booth": meshes = [[Props.booth(), 0.0, span[1], false]]
		"coral": meshes = [[Props.coral(), 0.0, span[1], false]]
		"cabana": meshes = [[Props.cabana(v), 0.0, span[1], false]]
		"tower": meshes = [[Props.tower(v), 0.0, span[1], true]]
		"yacht": meshes = [[Props.yacht(v), 0.0, span[1], false]]
	var out := []
	for c: Vector2i in cells:
		var list: Array = cells[c]
		var o := Vector3((c.x + 0.5) * CELL, 0, (c.y + 0.5) * CELL)
		for m: Array in meshes:
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_custom_data = kind == "car" or kind == "moped"
			mm.mesh = m[0]
			mm.instance_count = list.size()
			for i in list.size():
				var t: Transform3D = list[i][0]
				t.origin -= o
				mm.set_instance_transform(i, t)
				if mm.use_custom_data: mm.set_instance_custom_data(i, list[i][1])
			out.append([mm, o, m[1], m[2], m[3]])
	_mutex.lock()
	_done.append([out, PackedVector3Array(), Vector3.ZERO])
	_mutex.unlock()

func _sand_at(x: float, z: float) -> float:
	for r: Array in data.beach:
		if absf(r[0] - z) < 9.0: return _profile(x - r[1], r[2] - r[1])
	return G

# ------------------------------------------------------------------ per frame
func _process(dt: float) -> void:
	var t0 := Time.get_ticks_usec()
	var cam := get_viewport().get_camera_3d()
	var eye := (cam.global_position if cam else Vector3.ZERO) - position
	_mutex.lock()
	for d: Array in _done:
		for m: Array in d[0]: _attach.append(m)
		if not d[1].is_empty(): _file_faces(d[1])
	_done.clear()
	_mutex.unlock()
	if not _attach.is_empty() and _attach.size() > 3 and Engine.get_process_frames() % 20 == 0:
		_attach.sort_custom(func(a: Array, b: Array) -> bool: return a[1].distance_squared_to(eye) > b[1].distance_squared_to(eye))
	while not _attach.is_empty() and Time.get_ticks_usec() - t0 < (1200 if _live else 9000):
		_add(_attach.pop_back())
	if not ready_meshes and _attach.is_empty():
		ready_meshes = _tasks.all(func(id: int) -> bool: return WorkerThreadPool.is_task_completed(id))
		if ready_meshes:
			for id in _tasks: WorkerThreadPool.wait_for_task_completion(id)
			_tasks.clear()
			if OS.is_debug_build(): print("miami dressing: %d meshes, %d k tris built" % [stats.meshes, stats.tris / 1000])
	_step_collision((Game.car.global_position if Game.car else Vector3.ZERO) - position)
	_step_lights(dt)
	_step_trains(dt)
	if not _live and get_parent().is_ready_to_drive(): _live = true
	for c in _clouds:
		var a: float = c.get_meta(&"az")
		c.global_position = (cam.global_position if cam else Vector3.ZERO) * Vector3(1, 0, 1) + Vector3(sin(a), 0, -cos(a)) * 8200.0 + Vector3(0, c.get_meta(&"h") * 0.5 - 90.0, 0)
	worst_us = maxi(worst_us, Time.get_ticks_usec() - t0)

func _add(m: Array) -> void:
	if m[0] is Node3D:
		m[0].position = m[1]
		stats.meshes += m[0].get_child_count()
		add_child(m[0])
		return
	var g: GeometryInstance3D
	if m[0] is MultiMesh:
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = m[0]
		mi.visibility_range_begin = m[2]
		mi.visibility_range_end = m[3]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if m[4] else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		g = mi
	else:
		var mi := MeshInstance3D.new()
		mi.mesh = m[0]
		mi.visibility_range_end = m[2]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if m[3] and m[2] > 0.0 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		g = mi
	g.position = m[1]
	stats.meshes += 1
	add_child(g)

## Sort collision triangles into cells by their middle.
func _file_faces(v: PackedVector3Array) -> void:
	for i in range(0, v.size(), 3):
		var m := (v[i] + v[i + 1] + v[i + 2]) / 3.0
		var c := _cell_of(m.x, m.z)
		if not _cells.has(c): _cells[c] = {"faces": [], "boxes": [], "body": RID()}
		if _cells[c].body.is_valid(): _drop(_cells[c])
		var f: Array = _cells[c].faces
		f.append(v[i]); f.append(v[i + 1]); f.append(v[i + 2])

func _step_collision(p: Vector3) -> void:
	var home := _cell_of(p.x, p.z)
	var made := false
	for c: Vector2i in _cells:
		var e: Dictionary = _cells[c]
		var d := maxi(absi(c.x - home.x), absi(c.y - home.y))
		if d > 2 and e.body.is_valid(): _drop(e)
		elif d <= 1 and not e.body.is_valid() and not made:
			made = true
			_make_body(c, e)

func _make_body(c: Vector2i, e: Dictionary) -> void:
	var ps := PhysicsServer3D
	var b := ps.body_create()
	ps.body_set_mode(b, PhysicsServer3D.BODY_MODE_STATIC)
	ps.body_set_collision_layer(b, 1)
	ps.body_set_collision_mask(b, 0)
	ps.body_set_param(b, PhysicsServer3D.BODY_PARAM_FRICTION, 0.35)
	var o := Vector3((c.x + 0.5) * CELL, 0, (c.y + 0.5) * CELL)
	if not e.faces.is_empty():
		var f := PackedVector3Array(e.faces)
		for i in f.size(): f[i] -= o
		var s := ps.concave_polygon_shape_create()
		ps.shape_set_data(s, {"faces": f, "backface_collision": true})
		ps.body_add_shape(b, s)
		e["own"] = s
	for q: Array in e.boxes:
		if not _shapes.has(q[0]):
			var s := ps.box_shape_create()
			ps.shape_set_data(s, q[0] * 0.5)
			_shapes[q[0]] = s
		var t: Transform3D = q[1]
		t.origin -= o
		ps.body_add_shape(b, _shapes[q[0]], t)
	ps.body_set_state(b, PhysicsServer3D.BODY_STATE_TRANSFORM, Transform3D(Basis.IDENTITY, o + position))
	ps.body_set_space(b, get_world_3d().space)
	e.body = b

func _drop(e: Dictionary) -> void:
	PhysicsServer3D.free_rid(e.body)
	e.body = RID()
	if e.has("own"):
		PhysicsServer3D.free_rid(e.own)
		e.erase("own")

## Called after this node has been moved by an origin shift.
func moved() -> void:
	for c: Vector2i in _cells:
		if _cells[c].body.is_valid():
			PhysicsServer3D.body_set_state(_cells[c].body, PhysicsServer3D.BODY_STATE_TRANSFORM, Transform3D(Basis.IDENTITY, Vector3((c.x + 0.5) * CELL, 0, (c.y + 0.5) * CELL) + position))

func has_ground(p: Vector3) -> bool:
	var c := _cell_of(p.x, p.z)
	if _cells.has(c):
		return _cells[c].body.is_valid()
	return ready_meshes

func _exit_tree() -> void:
	for id in _tasks: WorkerThreadPool.wait_for_task_completion(id)
	_tasks.clear()
	for d: Array in _done: _attach.append_array(d[0])
	for m: Array in _attach:
		if m[0] is Node3D: m[0].free()
	for c: Vector2i in _cells:
		if _cells[c].body.is_valid(): _drop(_cells[c])
	for s: Vector3 in _shapes: PhysicsServer3D.free_rid(_shapes[s])
	_shapes.clear()

## The nearest hotel fronts get a real light, so the car and the wet street pick up their colour.
func _step_lights(dt: float) -> void:
	var night := Game.night_amount()
	var p := (Game.car.global_position if Game.car else Vector3.ZERO) - position
	_lclock -= dt
	if _lclock <= 0.0:
		_lclock = 0.15
		var near := []
		for s: Array in _light_spots:
			var d: float = s[0].distance_to(p)
			if d < 62.0: near.append([d, s])
		near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
		near.resize(mini(near.size(), LIGHTS))
		var free: Array[OmniLight3D] = []
		for l in _lights:
			var kept := false
			for e: Array in near:
				if l.visible and l.position.distance_squared_to(e[1][0]) < 0.1:
					near.erase(e)
					kept = true
					break
			if not kept: free.append(l)
		for l in free:
			l.visible = not near.is_empty()
			if l.visible:
				var e: Array = near.pop_front()
				l.position = e[1][0]
				l.light_color = e[1][1]
				l.light_energy = 0.0
	for l in _lights:
		if l.visible:
			var want := 3.2 * night * (1.0 - smoothstep(38.0, 60.0, l.position.distance_to(p)))
			l.light_energy = lerpf(l.light_energy, want, 1.0 - exp(-dt * 6.0))

# ------------------------------------------------------------------ weather on the horizon
func _make_clouds() -> void:
	var spec := [[72.0, 5200.0, 2300.0, 1.0], [104.0, 6400.0, 2900.0, 2.0], [138.0, 4400.0, 1900.0, 3.0], [38.0, 3800.0, 1500.0, 4.0], [318.0, 4200.0, 1300.0, 5.0], [215.0, 3600.0, 1200.0, 6.0]]
	for s: Array in spec:
		var mi := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(s[1], s[2])
		var m: ShaderMaterial = Look.all["cloud"].duplicate()
		m.set_shader_parameter("seed", s[3])
		q.material = m
		mi.mesh = q
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.set_meta(&"az", s[0] * DEG)
		mi.set_meta(&"h", s[2])
		mi.rotation.y = -s[0] * DEG
		mi.custom_aabb = AABB(Vector3(-9000, -9000, -9000), Vector3(18000, 18000, 18000))
		add_child(mi)
		_clouds.append(mi)
	_tint_clouds()
	var t := Timer.new()
	t.wait_time = 0.5
	t.autostart = true
	t.timeout.connect(_tint_clouds)
	add_child(t)

func _tint_clouds() -> void:
	var h := Game.time_of_day
	var gold := smoothstep(16.8, 18.4, h) * (1.0 - smoothstep(21.0, 21.5, h)) + smoothstep(5.2, 6.0, h) * (1.0 - smoothstep(6.8, 8.0, h))
	var lit := Vector3(0.80, 0.80, 0.82).lerp(Vector3(0.62, 0.21, 0.24), gold)
	var shade := Vector3(0.40, 0.47, 0.58).lerp(Vector3(0.20, 0.075, 0.19), gold)
	var sun := 1.0 - smoothstep(18.9, 20.3, h) if h > 12.0 else smoothstep(5.2, 6.4, h)
	for c in _clouds:
		var m: ShaderMaterial = (c.mesh as QuadMesh).material
		m.set_shader_parameter("lit", lit)
		m.set_shader_parameter("shade", shade)
		m.set_shader_parameter("low_sun", sun)

## Twin animated Metrorail trains gliding smoothly in opposite directions along the elevated river guideway.
func _make_trains() -> void:
	var a := geo_xz(-80.1962, 25.7655) - Vector3(0, G, 0)
	var b := geo_xz(-80.1962, 25.7735) - Vector3(0, G, 0)
	var span := b - a
	var length := span.length()
	var fwd := span / length
	var side := Vector3.UP.cross(fwd).normalized()
	var k := Geo.new()
	Marks.rail_train(k, 4)
	var mesh := k.commit(Look.all)
	if mesh == null:
		return
	var margin := 54.0
	var travel := maxf(length - margin * 2.0, 100.0)
	for i in 2:
		var dir_sign := 1.0 if i == 0 else -1.0
		var heading := fwd * dir_sign
		var right := Vector3.UP.cross(heading).normalized()
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.visibility_range_end = 2600.0
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		mi.basis = Basis(right, Vector3.UP, heading)
		add_child(mi)
		_trains.append({
			"node": mi,
			"a": a + Vector3.UP * 24.52 + side * (1.95 * dir_sign),
			"fwd": fwd,
			"margin": margin,
			"travel": travel,
			"dir": dir_sign,
			"speed": 21.0 if i == 0 else 18.5,
			"phase": 0.18 if i == 0 else 0.62,
		})
	_step_trains(0.0)

func _step_trains(dt: float) -> void:
	if _trains.is_empty():
		return
	_train_t += dt
	for tr: Dictionary in _trains:
		var travel: float = tr.travel
		var u := fposmod(_train_t * float(tr.speed) / travel + float(tr.phase), 1.0)
		var s: float = float(tr.margin) + (u if float(tr.dir) > 0.0 else (1.0 - u)) * travel
		(tr.node as MeshInstance3D).position = (tr.a as Vector3) + (tr.fwd as Vector3) * s
