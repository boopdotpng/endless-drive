extends RouteWorld
## The Blue Ridge Parkway, all 469 miles: Rockfish Gap, Virginia to the Great Smoky Mountains.
## CLI: --season=summer|early|autumn|late|bare (or 0..2), --place=NAME or KM from Rockfish Gap, --mile=MILEPOST.

const FOREST_JOBS := 5
var kit: MountainKit
var forest := MountainForest.new()
var stops: RoadsidePlacer
var ridges: Node3D
var _cache := {}                       ## Decoded terrain for planting: key -> Ground, newest last.
var _cache_lock := Mutex.new()
var _portals: Array = []               ## [station, direction into the hill]
var _tick2 := 0
var _args := {}

func _init() -> void:
	folder = "res://data/routes/blue_ridge"

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		_args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	CityMaterials.ensure_globals()
	kit = MountainKit.new(folder)
	forest.name = "forest"
	forest.setup(kit, _ground_for, _job)
	super()
	if data.count == 0:
		return
	forest.position = root.position
	add_child(forest)
	ridges = kit.ridges()
	add_child(ridges)
	for t: Dictionary in data.meta.tunnels:
		_portals.append([int(t.a), 1.0])
		_portals.append([int(t.b), -1.0])
	set_season(_args.get("season", "autumn"))
	var cam := get_viewport().get_camera_3d()
	if cam:
		cam.far = 100000.0
	var atmo := _atmosphere()
	if atmo and "city_glow" in atmo:
		atmo.city_glow["blue_ridge"] = 0.05     # dark skies
	# Sparse, understated Appalachian mountain lodges, classic diners and vintage service stations.
	stops = RoadsidePlacer.new()
	stops.name = "roadside_stops"
	stops.region = "appalachia"
	stops.kinds = ["motel_l", "diner_car", "gas", "bait"]
	stops.every_km = 0.45
	stops.min_gap = 3500.0
	stops.max_slope = 3.4
	stops.max_grade = 0.072
	stops.min_straight = 0.90
	stops.world_seed = 1986
	stops.ground = _ground_at
	stops.clear = _site_clear
	stops.claimed.connect(func(at: Transform3D, size: Vector2) -> void:
		forest.clear_lot(Transform3D(at.basis, at.origin + Vector3(Game.origin_x, 0.0, Game.origin_z)), size))
	add_child(stops)
	_follow(1.0)

## Bilinear height from loaded fine terrain tiles (level 0 or 1); returns NAN until fine ground is loaded.
func _ground_at(sx: float, sz: float) -> float:
	var mx := sx + Game.origin_x
	var mz := sz + Game.origin_z
	var t := _finest(mx, mz)
	if t == null or t.empty or t.level > 1:
		return NAN
	var fx := (mx - t.ix * t.size) / t.cell
	var fz := (mz - t.iz * t.size) / t.cell
	var i := clampi(int(fx), 0, RouteTerrain.N - 1)
	var j := clampi(int(fz), 0, RouteTerrain.N - 1)
	fx = clampf(fx - i, 0.0, 1.0)
	fz = clampf(fz - j, 0.0, 1.0)
	var k := (j + 1) * RouteTerrain.W + i + 1
	var p := t.h[k]
	var q := t.h[k + RouteTerrain.W + 1]
	return p + (t.h[k + 1] - p) * fx + (q - t.h[k + 1]) * fz if fx > fz else p + (t.h[k + RouteTerrain.W] - p) * fz + (q - t.h[k + RouteTerrain.W]) * fx

## Keep mountain stops well clear of bridges/viaducts, tunnels, scenic overlooks, and stone guard walls.
func _site_clear(at: Transform3D, size: Vector2) -> bool:
	var mx := at.origin.x + Game.origin_x
	var mz := at.origin.z + Game.origin_z
	var st := data.nearest(mx, mz, station)
	for br: Dictionary in data.meta.spans:
		if st >= int(br.a) - 32 and st <= int(br.b) + 32:
			return false
	for tn: Dictionary in data.meta.tunnels:
		if st >= int(tn.a) - 32 and st <= int(tn.b) + 32:
			return false
	for ov: Dictionary in data.meta.overlooks:
		if absi(st - int(ov.i)) < 24:
			return false
	for pad: Dictionary in data.meta.pads:
		if Vector2(mx - float(pad.x), mz - float(pad.z)).length_squared() < 75.0 * 75.0:
			return false
	var back := -at.basis.z
	var right_side := back.dot(data.right(st)) > 0.0
	var wall_bits := (16 | 64) if right_side else (8 | 32)
	var half_span := maxi(int(size.x * 0.5 / data.step), 4)
	for i in range(maxi(st - half_span, 0), mini(st + half_span + 1, data.count)):
		if data.flags[i] & (4 | 128 | wall_bits) != 0:
			return false
	return true

func _exit_tree() -> void:
	Plants.set_season(0.0)
	super()

## Name from MountainKit.SEASONS or a number 0..2.
func set_season(s: Variant) -> void:
	kit.season = MountainKit.SEASONS[s] if MountainKit.SEASONS.has(str(s)) else float(str(s))
	# Verge grass follows the year.
	var x := smoothstep(0.5, 1.9, kit.season)
	mats.grass.set_shader_parameter("c_dry", Vector3(0.10, 0.155, 0.035).lerp(Vector3(0.27, 0.205, 0.09), x))
	mats.grass.set_shader_parameter("c_green", Vector3(0.055, 0.10, 0.025).lerp(Vector3(0.18, 0.13, 0.06), x))

func milepost(i: int) -> float:
	var m: Array = data.meta.miles
	for k in range(1, m.size()):
		if i <= int(m[k][0]):
			return remap(i, m[k - 1][0], m[k][0], m[k - 1][1], m[k][1])
	return m[-1][1]

func _atmosphere() -> Node:
	return get_parent().get_node_or_null("atmosphere") if get_parent() else null

# ---------------------------------------------------------------- hooks into the route engine

func _process(dt: float) -> void:
	super(dt)
	if data.count and Game.car:
		var t := Time.get_ticks_usec()
		_follow(dt)
		_note("follow", t)

func _follow(dt: float) -> void:
	var p := Game.car.global_position
	var cam := get_viewport().get_camera_3d()
	kit.update(dt, Vector2(p.x, p.z), cam.global_position if cam else p, _atmosphere())
	_tick2 += 1
	if _tick2 % 30 == 0:
		kit.place_ridges(ridges, Vector2(p.x, p.z))
	if _tick2 % 12 == 5:
		_tunnel_light()
	if _tick2 % 10 == 0 or dt >= 1.0:
		_cut_portals()

## The engine lifts a car that has sunk below the ground; inside a tunnel the hill above is not the floor.
func _catch(mx: float, mz: float) -> void:
	for i in range(maxi(station - 3, 0), mini(station + 4, data.count)):
		if data.flags[i] & 128:
			return
	super(mx, mz)

## Daylight that reaches into the mouths, and headlights on from 60 m before a tunnel until its end.
func _tunnel_light() -> void:
	var atmo := _atmosphere()
	if atmo:
		var day: Vector3 = (atmo.haze_color if "haze_color" in atmo else Vector3(atmo.env.fog_light_color.r, atmo.env.fog_light_color.g, atmo.env.fog_light_color.b)) * 0.85
		mats.stone.set_shader_parameter("daylight", day)
		mats.tunnel_road.set_shader_parameter("daylight", day)
	var dark := false
	for i in range(maxi(station - 20, 0), mini(station + 21, data.count)):
		dark = dark or data.flags[i] & 128 != 0
	for v in Game.car.get_children():
		if v is CarVisual and "headlights" in v:
			v.headlights = 1 if dark else -1

func shift_origin(offset: Vector3) -> void:
	super(offset)
	kit._tick = 0.0
	kit.place_ridges(ridges, Vector2(Game.car.global_position.x, Game.car.global_position.z))
	_follow(0.0)
	_cut_portals()

## Tell the ground shader where to open the hillside: the eight nearest portals.
func _cut_portals() -> void:
	var near: Array = []
	for q: Array in _portals:
		if absi(int(q[0]) - station) < 700:
			near.append(q)
	near.sort_custom(func(a: Array, b: Array) -> bool: return absi(int(a[0]) - station) < absi(int(b[0]) - station))
	var ps := PackedVector4Array()
	var ds := PackedVector4Array()
	for i in 8:
		if i < near.size():
			var p := _scene(int(near[i][0]))
			var t: Vector3 = data.tangent(int(near[i][0])) * float(near[i][1])
			var h := Vector2(t.x, t.z).normalized()
			ps.append(Vector4(p.x, p.y, p.z, 17.0))
			ds.append(Vector4(h.x, h.y, ParkwayParts.BORE + 0.25, ParkwayParts.CROWN + 0.25))
		else:
			ps.append(Vector4.ZERO)
			ds.append(Vector4.ZERO)
	mats.terrain.set_shader_parameter("hole_p", ps)
	mats.terrain.set_shader_parameter("hole_d", ds)
	mats.terrain.set_shader_parameter("hole_count", mini(near.size(), 8))

func _stream(boot: bool) -> void:
	if not mats.has("stone"):
		kit.adopt_terrain(mats.terrain)
		var stone := ShaderMaterial.new()
		stone.shader = load("res://src/worlds/blue_ridge/stone.gdshader")
		stone.set_shader_parameter("stone", load(MountainKit.DIR + "textures/stone.png"))
		mats.stone = kit.follow(stone)
		var tr := ShaderMaterial.new()
		tr.shader = load("res://src/worlds/blue_ridge/tunnel_road.gdshader")
		mats.tunnel_road = kit.follow(tr)
		kit._set_all("floor_map", kit.ridge.get_shader_parameter("floor_map"))
		if _args.has("mile"):
			_start_at_mile(float(_args.mile))
	super(boot)

func station_at(m: float) -> int:
	var k: Array = data.meta.miles
	for q in range(1, k.size()):
		if m <= k[q][1]:
			return clampi(int(remap(m, k[q - 1][1], k[q][1], k[q - 1][0], k[q][0])), 4, data.count - 5)
	return data.count - 5

func _start_at_mile(m: float) -> void:
	station = station_at(m)
	Game.origin_x = roundf(data.x(station))
	Game.origin_z = roundf(data.z(station))
	_boot_at = Vector2(data.x(station), data.z(station))
	root.position = Vector3(-Game.origin_x, 0, -Game.origin_z)
	_spawn = pose(station, 1 if not _args.has("north") else -1)

## A finished road chunk goes back to a worker for its parkway details before it is shown.
func _road_done(k: RouteRoad.Chunk) -> void:
	_job(func() -> Array: return [ParkwayParts.dress(data, k, mats), _boulders(k)], _dressed)

## The boulder field that Linn Cove Viaduct was built to spare. Worker thread.
func _boulders(k: RouteRoad.Chunk) -> PackedFloat32Array:
	var buf := PackedFloat32Array()
	for br: Dictionary in data.meta.spans:
		if br.style != "linn_cove":
			continue
		for i in range(maxi(int(br.a) - 12, k.id * RouteRoad.LEN), mini(int(br.b) + 12, (k.id + 1) * RouteRoad.LEN)):
			for q in 5:
				var r := MountainForest._hash(i, q, 51)
				var u := (MountainForest._hash(i, q, 52) - 0.5) * 64.0
				var s := 0.5 + 3.4 * r * r * r
				var right := data.right(i)
				var mx := data.x(i) + right.x * u + MountainForest._hash(i, q, 53) * 3.0
				var mz := data.z(i) + right.z * u
				var g := _ground_for(Vector2i(floori(mx / 64.0), floori(mz / 64.0)))
				if g == null:
					continue
				var ix := clampi(int((mx - g.ox) / g.step), 0, g.w - 2)
				var iz := clampi(int((mz - g.oz) / g.step), 0, g.w - 2)
				var y := g.h[iz * g.w + ix]
				if absf(u) < 7.0 + s and data.y(i) - y < s * 1.3 + 3.4:
					continue
				var a := MountainForest._hash(i, q, 54) * TAU
				var c := cos(a) * s
				var n := sin(a) * s
				var t := 0.6 + 0.5 * MountainForest._hash(i, q, 55)
				buf.append_array([c, 0.0, n, mx - k.ox, 0.0, s * t, 0.0, y + s * 0.12, -n, 0.0, c * 1.2, mz - k.oz, r, a, 0.0, 0.0])
	return buf

func _dressed(made: Array) -> void:
	var k: RouteRoad.Chunk = made[0]
	super._road_done(k)
	if not (made[1] as PackedFloat32Array).is_empty():
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = _multimesh(made[1], RouteFlora.near.rock)
		mi.visibility_range_end = 900.0
		k.node.add_child(mi)
	var a := k.id * RouteRoad.LEN
	for t: Dictionary in data.meta.tunnels:
		# Darkness inside: interior probes replace the sky's light for the car and everything else. They end just inside the mouths.
		var length := (int(t.b) - int(t.a)) * data.step - 2.4
		var count := ceili(length / 40.0)
		for q in count:
			var i := int(t.a) + roundi((1.2 + length * (q + 0.5) / count) / data.step)
			if i < a or i >= a + RouteRoad.LEN:
				continue
			var r := ReflectionProbe.new()
			r.interior = true
			r.ambient_mode = ReflectionProbe.AMBIENT_COLOR
			r.ambient_color = Color(0.13, 0.13, 0.15)
			r.cull_mask = 0
			r.size = Vector3(11.0, 9.0, length / count)
			r.blend_distance = 0.5
			var tg := data.tangent(i)
			r.transform = Transform3D(Basis.looking_at(Vector3(tg.x, 0, tg.z)), data.rel(i, k.ox, k.oz) + Vector3.UP * 3.0)
			k.node.add_child(r)

func _solid_done(faces: PackedVector3Array, id: Vector3i, at: Vector3) -> void:
	faces = open_mouths(faces, at)
	if faces.is_empty():
		faces = PackedVector3Array([Vector3(0, -500, 0), Vector3(1, -500, 0), Vector3(0, -500, 1)])
	super(faces, id, at)

## Ground triangles inside a tunnel mouth are left out, as in the shader. "at" is the piece's map position.
func open_mouths(faces: PackedVector3Array, at: Vector3) -> PackedVector3Array:
	for q: Array in _portals:
		var e := int(q[0])
		if absi(e - station) > 200:
			continue
		var t := data.tangent(e) * float(q[1])
		var f := Vector2(t.x, t.z).normalized()
		var o := Vector3(data.x(e) - at.x, data.y(e), data.z(e) - at.z)
		if absf(o.x) > 400.0 or absf(o.z) > 400.0:
			continue
		var out := PackedVector3Array()
		for i in range(0, faces.size(), 3):
			var c := (faces[i] + faces[i + 1] + faces[i + 2]) / 3.0 - o
			var into := c.x * f.x + c.z * f.y
			var side := absf(-c.x * f.y + c.z * f.x)
			var low := minf(minf(faces[i].y, faces[i + 1].y), faces[i + 2].y) - o.y
			if into > -1.5 and into < 17.0 and side < ParkwayParts.BORE + 2.0 and low < ParkwayParts.CROWN:
				continue
			out.append_array([faces[i], faces[i + 1], faces[i + 2]])
		faces = out
	return faces

## The engine's stored trees are not used: the kit's forest scatters its own.
func _stream_plants(mx: float, mz: float, cap: int) -> void:
	var v := Vector2(Game.car.linear_velocity.x, Game.car.linear_velocity.z)
	forest.stream(mx, mz, v, mini(cap - _busy, FOREST_JOBS if _ready_to_drive else 12))

## Wooden park signs instead of neon.
func _sign(at: Transform3D, s: Dictionary) -> Node3D:
	if not s.has("parkway"):
		return super(at, s)
	var n := Node3D.new()
	n.transform = at
	var text: String = s.text
	var w := maxf(text.length() * 0.165, 1.7) + 0.5
	var m := ParkwayParts.M.new()
	var brown := ParkwayParts.TIMBER * Color(0.75, 0.5, 0.34, 1)
	for x: float in [-w * 0.5 - 0.1, w * 0.5 + 0.1]:
		m.post(Vector3(x, -0.6, 0), 2.55, Vector3(0.09, 0, 0), Vector3(0, 0, 0.09), ParkwayParts.TIMBER)
	m.post(Vector3(0, 0.85, 0), 0.92, Vector3(w * 0.5, 0, 0), Vector3(0, 0, 0.045), brown)
	var mesh := ArrayMesh.new()
	m.add_to(mesh, mats.stone)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.visibility_range_end = 260.0
	n.add_child(mi)
	for q in 4:
		var line := q % 2
		var back := q > 1
		var l := Label3D.new()
		l.text = text if line == 0 else s.sub
		l.font_size = 72
		l.pixel_size = 0.0036 if line == 0 else 0.0022
		l.outline_size = 0
		l.shaded = true
		l.double_sided = false
		l.modulate = Color(0.85, 0.82, 0.72)
		l.position = Vector3(0, 1.43 if line == 0 else 1.06, -0.065 if back else 0.065)
		l.rotation.y = PI if back else 0.0
		l.visibility_range_end = 130.0
		n.add_child(l)
	return n

# ---------------------------------------------------------------- ground for planting (worker threads)

func _ground_for(cell: Vector2i) -> MountainForest.Ground:
	var x := (cell.x + 0.5) * MountainForest.CELL
	var z := (cell.y + 0.5) * MountainForest.CELL
	for l in 5:
		var size := float(data.meta.cell) * (1 << l) * RouteTerrain.N
		var ix := floori(x / size)
		var iz := floori(z / size)
		var k := RouteData.key(l, ix, iz)
		if not data.tiles.has(k):
			continue
		_cache_lock.lock()
		var g: MountainForest.Ground = _cache.get(k)
		_cache_lock.unlock()
		if g:
			return g
		var t := RouteTerrain.Tile.new()
		t.key = k
		t.level = l
		RouteTerrain.decode(data, t)
		g = MountainForest.Ground.new()
		g.ox = ix * size
		g.oz = iz * size
		g.step = size / RouteTerrain.N
		g.w = RouteTerrain.M
		g.wood.resize(g.w * g.w)
		g.gravel.resize(g.w * g.w)
		for j in g.w:
			g.h.append_array(t.h.slice((j + 1) * RouteTerrain.W + 1, (j + 1) * RouteTerrain.W + 1 + g.w))
		for i in g.w * g.w:
			g.wood[i] = t.cover[i] >> 4
			g.gravel[i] = t.cover[i] & 15
		g.edge = t.edge
		_cache_lock.lock()
		_cache[k] = g
		if _cache.size() > 64:
			_cache.erase(_cache.keys()[0])
		_cache_lock.unlock()
		return g
	return null
