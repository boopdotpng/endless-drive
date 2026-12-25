extends "res://src/worlds/shared_gen/stream_world.gd"
## Endless night highway. The road comes from highway_path.gd; this builds what stands on and beside it.
## --place=canyon|deck|tunnel|bridge|docks|outskirts starts in that kind of section;
## --place=interchange|cable|arch|rockmouth|toll|refinery|drivein|crest starts just before that hand-made place.

const Path := preload("res://src/worlds/highway/highway_path.gd")
const Pieces := preload("res://src/worlds/highway/set_pieces.gd")
const Towers := preload("res://src/worlds/shared_gen/towers.gd")
const AHEAD := 15
const BEHIND := 5
const LAND := 2100.0
const WATER_Y := -3.0
const FAR_CHUNKS := 155        ## ~40 km of road known ahead, for the cities on it.
const LANE_ID := 1 << 30
const SODIUM := Color(1.0, 0.47, 0.13)
const THEME := {
	"canyon": ["strip_pink", Color(1, 0.12, 0.55), SODIUM],
	"deck": ["strip_cyan", Color(0.08, 0.75, 1), SODIUM],
	"tunnel": ["strip_white", Color(0.75, 0.88, 1), Color(0.8, 0.9, 1)],
	"bridge": ["strip_violet", Color(0.5, 0.2, 1), SODIUM],
	"docks": ["strip_amber", Color(1, 0.45, 0.08), SODIUM],
	"outskirts": ["strip_mint", Color(0.15, 1, 0.6), SODIUM],
}

var path: Path
var spawn_chunk := 0
var _spawn_n := 8              ## Sample within that chunk.
var _bx := 0.0
var _bz := 0.0
var _cur := 0
var _water: MeshInstance3D
var _cities := {}              ## section -> DistantCity
var _city_clock := 0.5
var _grown := 0                ## Furthest chunk whose position is known.

func _ready() -> void:
	setup()
	path = Path.new(map_seed)
	spawn_chunk = 2
	var place: String = args.get("place", "")
	if Path.TYPES.has(place):
		var j := 0
		while path.section_type(j) != place:
			j += 1
		spawn_chunk = (path.boundary(j) + path.boundary(j + 1)) / 2
	elif Path.PIECES.has(place):
		spawn_chunk = 1
		while path.piece(spawn_chunk) != place:
			spawn_chunk += 1
		spawn_chunk -= 2 if place == "crest" else 1
	_spawn_n = 8 + int(float(args.get("skip", "0")) / Path.DS) # --skip=METRES further on.
	spawn_chunk += _spawn_n / Path.N
	_spawn_n %= Path.N
	var st := path.state(spawn_chunk)
	_bx = st[0]
	_bz = st[1]
	_cur = spawn_chunk
	_water = MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(24000, 24000)
	pm.subdivide_width = 32
	pm.subdivide_depth = 32
	pm.material = mats["water"]
	_water.mesh = pm
	_water.position.y = WATER_Y
	_water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_water.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_water)
	_grown = spawn_chunk
	# Pre-walk ~15 km ahead on startup so distant glowing city silhouettes appear on frame 1.
	for q in 60:
		_grown += 1
		path.state(_grown)
	_update_cities()

func _process(dt: float) -> void:
	super(dt)
	var t0 := Time.get_ticks_usec()
	var p := car_map()
	_water.position = Vector3(snappedf(p.x, 50.0), WATER_Y, snappedf(p.z, 50.0))
	# Lay out the far road a little every frame, so finding the next city never costs a hitch.
	if _grown < _cur + FAR_CHUNKS:
		for q in 3:
			_grown += 1
			path.state(_grown)
		path.state(maxi(_cur - 40, spawn_chunk - (_grown - spawn_chunk) / 3))
	_city_clock -= dt
	if _city_clock <= 0.0:
		_city_clock = 1.0
		_update_cities()
	_tunnel_headlights()
	stat_attach_us = maxi(stat_attach_us, Time.get_ticks_usec() - t0)

## Turn the car's headlights on inside highway tunnels even by day, matching Blue Ridge.
func _tunnel_headlights() -> void:
	if Game.car == null:
		return
	var dark := path.type_at(_cur) == "tunnel" or path.type_at(_cur + 1) == "tunnel"
	for v in Game.car.get_children():
		if v is CarVisual and "headlights" in v:
			v.headlights = 1 if dark else -1

## Interior ambient probes inside highway tunnels keep daytime bores moody so neon ribs and dashes pop.
func _attach_step(c: Chunk) -> bool:
	var fresh := c.node == null
	var done := super(c)
	if fresh and c.node != null and path.type_at(c.key) == "tunnel":
		_add_tunnel_probes(c)
	return done

func _add_tunnel_probes(c: Chunk) -> void:
	var ci: int = c.key
	var j := path.section_index(ci)
	var first := ci == path.boundary(j)
	var last := ci == path.boundary(j + 1) - 1
	var s := path.samples(ci, path.state(ci))
	var slots := 4
	for q in slots:
		var a0 := float(q) / slots * 256.0
		var a1 := float(q + 1) / slots * 256.0
		if first and q == 0:
			a0 += 6.0                     # Let daylight spill naturally into the entry mouth.
		if last and q == slots - 1:
			a1 -= 6.0                     # And at the exit mouth.
		var mid_a := (a0 + a1) * 0.5
		var seg_len := maxf(a1 - a0, 12.0)
		var i := clampi(int(mid_a / Path.DS) + Path.EXT, 0, s.p.size() - 1)
		var r := ReflectionProbe.new()
		r.interior = true
		r.ambient_mode = ReflectionProbe.AMBIENT_COLOR
		r.ambient_color = Color(0.08, 0.09, 0.12)
		r.cull_mask = 0
		r.size = Vector3(44.0, 8.2, seg_len + 4.0)
		r.blend_distance = 2.0
		var tg := Vector3(s.t[i].x, 0.0, s.t[i].z).normalized()
		r.transform = Transform3D(Basis.looking_at(tg, Vector3.UP), s.p[i] + Vector3(0.0, 3.6, 0.0))
		c.node.add_child(r)

## Every downtown canyon has a real skyline 2 km to its east/west, and long bridge/outskirts stretches catch
## a distant glowing city silhouette on the horizon so midnight interstate runs always have a beacon ahead.
func _update_cities() -> void:
	var j := path.section_index(_cur) - 5
	while path.boundary(j) < mini(_grown, _cur + FAR_CHUNKS):
		var stype := path.section_type(j)
		if (stype == "canyon" or stype == "bridge" or stype == "outskirts") and not _cities.has(j) and path.boundary(j + 1) < _grown and path.boundary(j) > _cur - 38:
			_cities[j] = _make_city(j, stype)
			add_child(_cities[j])
			break # One at a time.
		j += 1
	for k: int in _cities.keys():
		if path.boundary(k + 1) < _cur - 60 or path.boundary(k) > _cur + FAR_CHUNKS + 30:
			_cities[k].queue_free()
			_cities.erase(k)

func _make_city(j: int, stype := "canyon") -> Node3D:
	var r := RandomNumberGenerator.new()
	r.seed = hi(map_seed, j, 9, 71)
	var st := path.state((path.boundary(j) + path.boundary(j + 1)) / 2)
	var x: float = st[0] - _bx
	var z: float = st[1] - _bz
	var side := 1.0 if r.randf() < 0.5 else -1.0
	if stype != "canyon":
		# Far glowing silhouette across the bay or desert plain: never close enough to intrude on the road.
		var dist := r.randf_range(5200.0, 8600.0)
		var at := Vector2(x + side * dist, z - r.randf_range(800.0, 2600.0))
		var list := []
		if _road_gap(at, j) > 3200.0:
			var kind := "downtown" if stype == "bridge" else ("town" if r.randf() < 0.6 else "refinery")
			list.append([kind, at.x, at.y, {"seed": r.randi(), "scale": 0.65, "height": r.randf_range(190, 310), "glow": 1.15}])
		var mast_at := Vector2(x - side * r.randf_range(3400.0, 5200.0), z + r.randf_range(-1800.0, 1800.0))
		if _road_gap(mast_at, j) > 1200.0:
			list.append(["mast", mast_at.x, mast_at.y, {"seed": r.randi()}])
		if list.is_empty():
			list.append(["mast", x + side * 4200.0, z, {"seed": r.randi()}])
		return DistantCity.many(list, {"water_y": WATER_Y, "dome": 0.85})
	var list := [["downtown", x + side * 2150.0, z, {"seed": r.randi(), "scale": 0.7, "height": r.randf_range(240, 360)}]]
	for e: Array in [["airport", 5200.0], ["mast", 3300.0], ["water_tower", 1800.0], ["town", 6000.0], ["ferris_wheel", 2600.0]]:
		if r.randf() < 0.65:
			var sg := 1.0 if r.randf() < 0.5 else -1.0
			var at := Vector2(x + sg * float(e[1]) * r.randf_range(1.0, 1.5), z + r.randf_range(-5000, 5000))
			if _road_gap(at, j) > (2600.0 if e[0] in ["town", "airport"] else 500.0): # Never on the road itself.
				list.append([e[0], at.x, at.y, {"seed": r.randi(), "heading": r.randf_range(-0.6, 0.6)}])
	return DistantCity.many(list, {"water_y": WATER_Y})

func _road_gap(at: Vector2, j: int) -> float:
	var gap := INF
	for c in range(path.boundary(j) - 30, mini(path.boundary(j) + 60, _grown)):
		var st := path.state(c)
		gap = minf(gap, at.distance_to(Vector2(st[0] - _bx, st[1] - _bz)))
	return gap

# --- Streaming ----------------------------------------------------------------
func wanted_keys(x: float, z: float) -> Array:
	# The road always gains -Z, so the current chunk is found by z alone.
	while _bz + z < path.state(_cur + 1)[1]:
		_cur += 1
	while _bz + z > path.state(_cur)[1]:
		_cur -= 1
	var dir := 1
	if Game.car and Game.car.is_inside_tree() and Game.car.global_basis.z.z < -0.1:
		dir = -1
	var out := [_cur, _cur + dir, _cur - dir]
	for i in range(2, AHEAD + 1):
		out.append(_cur + i * dir)
		if i <= BEHIND:
			out.append(_cur - i * dir)
	for c: int in out:
		path.state(c) # Extend the chain here; workers only read it.
	return out

func spawn_keys() -> Array:
	return [spawn_chunk - 1, spawn_chunk, spawn_chunk + 1]

func get_spawn() -> Transform3D:
	var s := path.samples(spawn_chunk, path.state(spawn_chunk))
	var i := Path.EXT + _spawn_n
	return pose(s.p[i] + s.r[i] * (Path.INNER + Path.LANE_W * 1.5) - Vector3(Game.origin_x, 0, Game.origin_z), s.t[i])

func build(key: Variant) -> Chunk:
	var c: int = key
	var st := path.state(c)
	var b := Builder.new()
	b.path = path
	b.mats = mats
	b.sd = map_seed
	var out := Chunk.new()
	out.ox = st[0] - _bx
	out.oz = st[1] - _bz
	out.radius = 270.0
	b.run(c, st, out)
	return out

# --- Chunk construction (worker thread) ------------------------------------------
class Builder:
	var path: Path
	var mats: Dictionary
	var sd: int
	var c: int
	var s: Path.Samples
	var k := Kit.new()         ## Always visible.
	var d := Kit.new()         ## Fine detail, hidden far away.
	var r := RandomNumberGenerator.new()
	var type: String
	var piece: String
	var th: Array
	var out: Chunk
	const E := Path.EXT
	const N := Path.N
	const CONCRETE := Color(0.17, 0.17, 0.185)
	const DARK := Color(0.055, 0.055, 0.065)
	const STEEL := Color(0.1, 0.105, 0.12)

	func run(chunk: int, st: Array, o: Chunk) -> void:
		c = chunk
		out = o
		s = path.samples(c, st)
		type = path.type_at(c)
		piece = path.piece(c)
		th = THEME[type]
		r.seed = Stream.hi(sd, c, 7, 21)
		_road()
		_collision()
		_lanes()
		if type != "tunnel":
			_parapets()
			_skirts()
			_lamps()
			if posmod(c, 2) == 0 and piece == "":
				_gantry(r.randi_range(14, 26))
		_ground()
		match type:
			"canyon": _canyon()
			"deck": _deck()
			"tunnel": _tunnel()
			"bridge": _bridge()
			"docks": _docks()
			"outskirts": _outskirts()
		Pieces.build(self, piece)
		o.meshes.append_array([[k.commit(mats), 0.0, true], [d.commit(mats), 1050.0, false]])

	const Stream := preload("res://src/worlds/shared_gen/stream_world.gd")

	func up(i: int) -> Vector3:
		return s.r[i].cross(s.t[i]).normalized()

	## Position from metres along the chunk, metres across, metres above the road plane.
	func pt(a: float, u: float, h := 0.0) -> Vector3:
		return s.at(a / Path.DS, u, h)

	func tan_at(a: float) -> Vector3:
		return s.t[clampi(int(a / Path.DS) + E, 0, s.t.size() - 1)]

	func right_at(a: float) -> Vector3:
		var v := s.r[clampi(int(a / Path.DS) + E, 0, s.r.size() - 1)]
		return Vector3(v.x, 0, v.z)

	# --- Road -------------------------------------------------------------------
	func _road() -> void:
		var f := k.s("road")
		var n0 := path.lanes_at(c - 1)
		var n1 := path.lanes_at(c)
		var core := mini(n0, n1)          # Painted lanes; a merging lane is unpainted.
		var edge := Path.INNER + core * Path.LANE_W
		var hw := core * Path.LANE_W * 0.5
		var plain := Color(1, 1, 0, 1)
		var paint := Color(1, 0, 0, 1)
		for side: float in [1.0, -1.0]:
			_ribbon(f, side, 0.0, Path.INNER, Vector2(Path.INNER * 0.5, 1), plain)
			_ribbon(f, side, Path.INNER, edge, Vector2(hw, core), paint)
			_ribbon(f, side, edge, -1.0, Vector2(3, 1), plain)

	## Road strip between two offsets. u1 < 0 means "to the paved edge".
	func _ribbon(f: Kit.Surf, side: float, u0: float, u1: float, t2: Vector2, col: Color) -> void:
		var base := f.v.size()
		for n in N + 1:
			var i := n + E
			var a := u0
			var b := s.w[i] if u1 < 0.0 else u1
			var y := up(i)
			var along := fposmod(c * 256.0, 2560.0) + n * Path.DS # Every paint pattern divides 2560 m.
			var m := (a + b) * 0.5
			f.vert(s.p[i] + s.r[i] * a * side, y, Vector2((a - m) * side, along), t2, col)
			f.vert(s.p[i] + s.r[i] * b * side, y, Vector2((b - m) * side, along), t2, col)
			if n > 0:
				var q := base + n * 2
				f.tri(q - 2, q - 1, q)
				f.tri(q - 1, q + 1, q)

	func _collision() -> void:
		# One planar strip barrier to barrier, plus a one-sample overlap into the next chunk.
		for n in N + 1:
			var i := n + E
			var a := s.p[i]
			var b := s.p[i + 1]
			var al := a - s.r[i] * (s.w[i] + 0.3)
			var ar := a + s.r[i] * (s.w[i] + 0.3)
			var bl := b - s.r[i + 1] * (s.w[i + 1] + 0.3)
			var br := b + s.r[i + 1] * (s.w[i + 1] + 0.3)
			k.face_quad(al, ar, br, bl)
			var lo := Vector3(0, -0.4, 0)
			var hi := Vector3(0, 4.5, 0)
			for sg: float in [-1.0, 1.0]:
				var p0 := a + s.r[i] * s.w[i] * sg
				var p1 := b + s.r[i + 1] * s.w[i + 1] * sg
				k.face_quad(p0 + lo, p1 + lo, p1 + hi, p0 + hi)
				p0 = a + s.r[i] * 0.4 * sg
				p1 = b + s.r[i + 1] * 0.4 * sg
				k.face_quad(p0 + lo, p1 + lo, p1 + hi * 0.55, p0 + hi * 0.55)
		out.shapes = [k.faces]

	# --- Lanes ------------------------------------------------------------------
	static func lane_id(chunk: int, dir: int, lane: int) -> int:
		return (chunk + LANE_ID) * 16 + dir * 8 + lane

	func _lanes() -> void:
		var n0 := path.lanes_at(c - 1)
		var n1 := path.lanes_at(c)
		var cnt := maxi(n0, n1)
		for dir in 2:
			for i in cnt:
				var l := Lane.new()
				l.id = lane_id(c, dir, i)
				l.width = Path.LANE_W
				l.speed = [38.0, 35.0, 32.0, 29.0, 27.0][i]
				l.left = lane_id(c, dir, i - 1) if i > 0 else -1
				l.right = lane_id(c, dir, i + 1) if i < cnt - 1 else -1
				var pts := PackedVector3Array()
				for n in range(0, N + 1, 2):
					var f := smoothstep(0.0, 1.0, float(n) / N)
					var lat := lerpf(mini(i, n0 - 1), mini(i, n1 - 1), f)
					var u := Path.INNER + (lat + 0.5) * Path.LANE_W
					pts.append(s.p[n + E] + s.r[n + E] * u * (1.0 if dir == 0 else -1.0))
				if dir == 1:
					pts.reverse()
				l.points = pts
				# A lane that ends hands over to its neighbour; one that begins grows from the outermost.
				var nc := c + 1 if dir == 0 else c - 1
				var at_edge := n1 if dir == 0 else n0
				var beyond := maxi(at_edge, path.lanes_at(c + 1) if dir == 0 else path.lanes_at(c - 2))
				l.next.append(lane_id(nc, dir, mini(i, at_edge - 1)))
				if i == at_edge - 1 and beyond > at_edge:
					l.next.append(lane_id(nc, dir, at_edge))
				out.lanes.append(l)

	# --- Road furniture -----------------------------------------------------------
	## Sweeps a (u, h) profile along the road; u is measured outward from the paved edge (or from 0).
	func _sweep(f: Kit.Surf, side: float, prof: PackedVector2Array, t: Vector2, col: Color, from_edge := true, step := 2, n0 := 0, n1 := N) -> void:
		for q in prof.size() - 1:
			var e := prof[q + 1] - prof[q]
			var nn := Vector2(-e.y, e.x).normalized()
			for n in range(n0, n1, step):
				var i := n + E
				var j := i + step
				var wi := s.w[i] if from_edge else 0.0
				var wj := s.w[j] if from_edge else 0.0
				var ri := s.r[i] * side
				var rj := s.r[j] * side
				f.flat(s.p[i] + ri * (wi + prof[q].x) + Vector3(0, prof[q].y, 0), s.p[j] + rj * (wj + prof[q].x) + Vector3(0, prof[q].y, 0),
					s.p[j] + rj * (wj + prof[q + 1].x) + Vector3(0, prof[q + 1].y, 0), s.p[i] + ri * (wi + prof[q + 1].x) + Vector3(0, prof[q + 1].y, 0),
					ri * nn.x + Vector3(0, nn.y, 0), t, col)

	func _parapets() -> void:
		var p := k.s("prop")
		var rough := Vector2(0.75, 0.0)
		for sg: float in [-1.0, 1.0]:
			_sweep(p, sg, PackedVector2Array([Vector2(0, 0), Vector2(0.12, 0.35), Vector2(0.18, 0.95), Vector2(0.5, 0.95), Vector2(0.5, -1.4)]), rough, CONCRETE)
			if type != "outskirts" and type != "docks":
				_sweep(k.s(th[0]), sg, PackedVector2Array([Vector2(0.13, 0.72), Vector2(0.14, 0.80)]), Vector2.ZERO, Color.WHITE)
			_sweep(p, sg, PackedVector2Array([Vector2(0.4, 0), Vector2(0.24, 0.3), Vector2(0.14, 0.95), Vector2(0, 0.95)]) if sg > 0 else PackedVector2Array([Vector2(0.4, 0), Vector2(0.24, 0.3), Vector2(0.14, 0.95), Vector2(0, 0.95)]), rough, CONCRETE, false)
		# Reflector studs along both barriers.
		var g := d.s("glow")
		for n in range(0, N, 4):
			var i := n + E
			for sg: float in [-1.0, 1.0]:
				var q := s.p[i] + s.r[i] * sg * 0.3 + Vector3(0, 0.8, 0)
				g.box(q, s.r[i] * 0.05, Vector3(0, 0.05, 0), s.t[i] * 0.09, Vector2(3, 0), Color(1, 0.55, 0.1))

	func _skirts() -> void:
		var p := k.s("prop")
		if type == "deck" or type == "bridge":
			# Box-girder underside.
			for sg: float in [-1.0, 1.0]:
				_sweep(p, sg, PackedVector2Array([Vector2(0.5, -1.4), Vector2(-5, -3.2), Vector2(-12, -3.2)]), Vector2(0.8, 0), CONCRETE * 0.7, true, 4)
				_sweep(k.s(th[0]), sg, PackedVector2Array([Vector2(0.52, -1.0), Vector2(0.52, -1.18)]), Vector2.ZERO, Color.WHITE, true, 4)
			for a in range(16, 256, 32):
				if type == "bridge" and _spanned(a):
					continue
				var o := pt(a, 0, -3.2)
				var rr := right_at(a)
				var tt := tan_at(a)
				p.box(o + Vector3(0, -0.9, 0), rr * 15.0, Vector3(0, 0.9, 0), tt * 1.3, Vector2(0.8, 0), CONCRETE * 0.8, true)
				for sg: float in [-1.0, 1.0]:
					var top := o + rr * sg * 9.0 + Vector3(0, -1.6, 0)
					var hh := (top.y + 5.0) * 0.5
					p.box(top - Vector3(0, hh, 0), rr * 1.5, Vector3(0, hh, 0), tt * 1.2, Vector2(0.8, 0), CONCRETE * 0.8)
					if type == "deck":
						k.s(th[0]).box(top + tt * 1.22 - Vector3(0, hh, 0), rr * 0.08, Vector3(0, hh, 0), tt * 0.04, Vector2.ZERO, Color.WHITE)
		else:
			for sg: float in [-1.0, 1.0]:
				for n in range(0, N, 4): # Retaining wall to the ground.
					var i := n + E
					var a := s.p[i] + s.r[i] * sg * (s.w[i] + 0.5)
					var b := s.p[i + 4] + s.r[i + 4] * sg * (s.w[i + 4] + 0.5)
					p.flat(a - Vector3(0, 1.3, 0), b - Vector3(0, 1.3, 0), Vector3(b.x, -4, b.z), Vector3(a.x, -4, a.z), Vector3(s.r[i].x, 0, s.r[i].z) * sg, Vector2(0.85, 0), CONCRETE * 0.75)

	## Under a cable-stayed or arch span: no ordinary piers.
	func _spanned(a: float) -> bool:
		if piece == "cable" or piece == "arch":
			return true
		return (path.piece(c - 1) == "arch" and a < 130.0) or (path.piece(c + 1) == "arch" and a > 126.0)

	func _lamps() -> void:
		var p := k.s("prop")
		var g := k.s("glow")
		var gap: int = {"outskirts": 128, "canyon": 40, "bridge": 48}.get(type, 64) # Darkness between the pools.
		var warm: Color = th[2]
		# Phase carries across chunks so the rhythm never stumbles.
		var a := posmod(-c * 256, gap)
		if gap == 128 and piece == "toll":
			return
		while a < 256:
			var o := pt(a, 0)
			var rr := right_at(a)
			var tt := tan_at(a)
			if type != "bridge":
				p.strut(o, o + Vector3(0, 10.4, 0), 0.28, Vector2(0.4, 0.7), STEEL)
			for sg: float in [-1.0, 1.0]:
				var tip := o + rr * sg * 4.6 + Vector3(0, 10.9, 0)
				if type == "bridge":
					var w := s.w[int(a / 4.0) + E]
					o = pt(a, sg * (w + 0.3))
					tip = pt(a, sg * (w - 3.2), 9.4)
					p.strut(o, o + Vector3(0, 9.0, 0), 0.24, Vector2(0.4, 0.7), STEEL)
				p.strut(o + Vector3(0, 9.0 if type == "bridge" else 10.4, 0), tip, 0.16, Vector2(0.4, 0.7), STEEL)
				p.box(tip, rr * 0.75, Vector3(0, 0.07, 0), tt * 0.2, Vector2(0.4, 0.7), STEEL)
				g.flat(tip - rr * 0.65 - tt * 0.16 - Vector3(0, 0.08, 0), tip + rr * 0.65 - tt * 0.16 - Vector3(0, 0.08, 0), tip + rr * 0.65 + tt * 0.16 - Vector3(0, 0.08, 0), tip - rr * 0.65 + tt * 0.16 - Vector3(0, 0.08, 0), Vector3.DOWN, Vector2(9, 0), warm)
				k.spark(tip - Vector3(0, 0.2, 0), 0.34, warm, 11.0)
				var u := sg * 11.5
				var q := pt(a, u, 0.03)
				d.pool(q, pt(a, u + 10.5, 0.03) - q, pt(a + 17.0, u, 0.03) - q, warm, 0.1)
				out.lamps.append(tip - Vector3(0, 1.2, 0) + rr * sg * 3.0)
				out.lamp_colors.append(Color(warm, 1))
			a += gap

	func _gantry(n: int) -> void:
		var i := n + E
		var p := k.s("prop")
		var rr := Vector3(s.r[i].x, 0, s.r[i].z)
		var tt := s.t[i]
		var w := s.w[i] + 1.1
		var y := 7.2
		for sg: float in [-1.0, 0.0, 1.0]:
			var o := s.p[i] + s.r[i] * w * sg
			p.box(o + Vector3(0, y * 0.5, 0), rr * 0.2, Vector3(0, y * 0.5 + 0.6, 0), tt * 0.2, Vector2(0.5, 0.6), STEEL)
		for h: float in [0.0, 1.4]:
			for z: float in [-0.5, 0.5]:
				p.strut(s.p[i] - s.r[i] * w + Vector3(0, y + h, 0) + tt * z, s.p[i] + s.r[i] * w + Vector3(0, y + h, 0) + tt * z, 0.2, Vector2(0.5, 0.6), STEEL)
		var m := -w
		while m < w - 1.5: # Lattice
			p.strut(s.p[i] + s.r[i] * m + Vector3(0, y, 0) - tt * 0.5, s.p[i] + s.r[i] * (m + 1.5) + Vector3(0, y + 1.4, 0) - tt * 0.5, 0.1, Vector2(0.5, 0.6), STEEL)
			m += 1.5
		for sg: float in [-1.0, 1.0]:
			var face := -tt * sg
			for q in 2:
				var u := (6.6 + q * 8.6) * sg
				var o := s.p[i] + s.r[i] * u + Vector3(0, y + 0.9, 0) + face * 0.75
				k.panel("sign", o, face, 7.6, 3.8, Kit.gantry(r.randi() % 16), Color(1, 1, 1, 0.5), 1.1)
				p.box(o - face * 0.12, rr * 3.85, Vector3(0, 1.95, 0), face * 0.08, Vector2(0.6, 0.4), DARK, true)
			if type != "outskirts" and type != "docks":
				_glow_bar(s.p[i] + s.r[i] * sg * 2.0 + Vector3(0, y - 0.2, 0) + face * 0.5, s.p[i] + s.r[i] * sg * (w - 1.0) + Vector3(0, y - 0.2, 0) + face * 0.5, 0.12, th[0])

	func _glow_bar(a: Vector3, b: Vector3, w: float, strip: String) -> void:
		k.s(strip).strut(a, b, w, Vector2.ZERO, Color.WHITE)

	# --- Ground ------------------------------------------------------------------
	## Is there land at this sample? Bridges leave the shore shortly after their first ramp.
	func _land(n: int) -> bool:
		if type != "bridge":
			return true
		var j := path.section_index(c)
		var f := float(c) + float(n) / N
		return f - path.boundary(j) < 1.0 or path.boundary(j + 1) - f < 1.0

	## Height of a hill the road runs over or through: [height by the road, cliff height, spread].
	func _hill(n: int) -> Vector3:
		var g := c * N + n
		var road: float = s.p[n + E].y
		if type == "outskirts":
			var e := path.crest(g)
			if e > 0.0: # The road leaves its low embankment and climbs; near the top it cuts through rock.
				return Vector3((road - 1.7) * smoothstep(0.0, 0.25, e), 17.0 * smoothstep(0.72, 0.97, e), 460.0)
		elif type == "tunnel" and path.is_rock(path.section_index(c)):
			var j := path.section_index(c)
			var far := minf(g - path.boundary(j) * N, path.boundary(j + 1) * N - g) * Path.DS
			return Vector3(road + 13.0 + 62.0 * smoothstep(0.0, 420.0, far), 0.0, 620.0)
		return Vector3.ZERO

	## Ground height at sample n, x metres from the road along world X.
	func ground(n: int, x: float) -> float:
		var h := _hill(n)
		if h.x <= 0.0:
			return 0.0
		var u := absf(x) * absf(s.t[n + E].z)
		var g := h.x * (1.0 - smoothstep(60.0, h.z, u))
		if u > s.w[n + E] + 6.0:
			g += h.y * (1.0 - smoothstep(120.0, 380.0, u))
		if type == "tunnel" or u > s.w[n + E] + 6.0:
			var w := s.p[n + E] + Vector3(out.ox, 0, out.oz)
			var rough := sin((w.x + x) * 0.031 + sin(w.z * 0.017) * 2.0) * sin(w.z * 0.037) + 0.5 * sin((w.x + x) * 0.11 + w.z * 0.09)
			g += rough * 0.09 * (h.x + h.y) * (1.0 - smoothstep(60.0, h.z, u) if h.y <= 0.0 else 1.0 - smoothstep(120.0, 460.0, u))
		return maxf(g, 0.0)

	## Strips run along world X from the road. The road always gains -Z, so strips never overlap.
	func _ground() -> void:
		var wild := type == "outskirts" or type == "tunnel"
		var f := k.s("terrain" if wild else "road")
		var col := Color.WHITE if wild else Color(1, 1, 0, 1)
		var wet_side := _water_side()
		var x0 := -LAND if wet_side >= 0.0 else -170.0
		var x1 := LAND if wet_side <= 0.0 else 170.0
		var p := k.s("prop")
		var hilly := _hill(0).x > 0.0 or _hill(N / 2).x > 0.0 or _hill(N).x > 0.0
		if hilly:
			_hilly_ground(f, col)
			return
		for n in range(0, N, 8):
			if not _land(n):
				continue
			var a := s.p[n + E]
			var b := s.p[n + 8 + E]
			var q := [Vector3(a.x + x0, 0, a.z), Vector3(a.x + x1, 0, a.z), Vector3(b.x + x1, 0, b.z), Vector3(b.x + x0, 0, b.z)]
			f.quad(q[0], q[1], q[2], q[3], Vector3.UP, Vector2(x0, -a.z), Vector2(x1, -a.z), Vector2(x1, -b.z), Vector2(x0, -b.z), Vector2(40, 1), col)
			var down := Vector3(0, WATER_Y - 2.0, 0)
			if wet_side != 0.0:
				var e0: Vector3 = q[1] if wet_side > 0.0 else q[0]
				var e1: Vector3 = q[2] if wet_side > 0.0 else q[3]
				p.flat(e0, e1, e1 + down, e0 + down, Vector3(wet_side, 0, 0), Vector2(0.9, 0), CONCRETE * 0.6)
			if type == "bridge":
				if n + 8 >= N or not _land(n + 8):
					p.flat(q[2], q[3], q[3] + down, q[2] + down, Vector3(0, 0, -1), Vector2(0.9, 0), CONCRETE * 0.6)
				if n == 0 or not _land(n - 8):
					p.flat(q[0], q[1], q[1] + down, q[0] + down, Vector3(0, 0, 1), Vector2(0.9, 0), CONCRETE * 0.6)

	func _hilly_ground(f: Kit.Surf, col: Color) -> void:
		# Columns in metres square to the road; the pair near 30 m carries the rock face.
		var cols := [0.0, 14.0, -1.0, -2.0, 40.0, 58.0, 90.0, 135.0, 190.0, 270.0, 370.0, 500.0, 700.0, LAND]
		var rows := []
		for n in range(0, N + 1, 4):
			var row := PackedVector3Array()
			var i := n + E
			for sg: float in [-1.0, 1.0]:
				for q in range(cols.size() - 1, -1, -1) if sg < 0.0 else range(1, cols.size()):
					var u: float = cols[q]
					if u == -1.0:
						u = s.w[i] + 4.6
					elif u == -2.0: # Broken face, not a ruled wall.
						u = s.w[i] + 6.6 + 2.6 * absf(sin((c * N + n) * 0.9)) + 1.6 * absf(sin((c * N + n) * 2.3 + sg))
					var x := sg * u / absf(s.t[i].z)
					row.append(Vector3(s.p[i].x + x, ground(n, x), s.p[i].z))
			rows.append(row)
		for y in rows.size() - 1:
			var a: PackedVector3Array = rows[y]
			var b: PackedVector3Array = rows[y + 1]
			for x in a.size() - 1:
				var v := f.v.size()
				# Facets share no vertices: flat shading suits rock, and the terrain shader adds the grain.
				for t: Array in [[a[x], a[x + 1], b[x + 1]], [a[x], b[x + 1], b[x]]]:
					var nn: Vector3 = (t[1] - t[0]).cross(t[2] - t[0]).normalized()
					if nn.y < 0.0:
						nn = -nn
					for w: Vector3 in t:
						f.vert(w, nn, Vector2(w.x, w.z), Vector2.ZERO, col)
				f.tri(v, v + 1, v + 2)
				f.tri(v + 3, v + 4, v + 5)

	func _water_side() -> float:
		if type != "docks":
			return 0.0
		return 1.0 if Stream.h01(sd, path.section_index(c), 5, 31) < 0.5 else -1.0

	# --- Buildings -----------------------------------------------------------------
	## Road-aligned footprint, squeezed on the inside of bends so neighbours keep their gaps.
	func _lot(a0: float, a1: float, u0: float, u1: float) -> PackedVector2Array:
		var o := PackedVector2Array()
		for q: Vector2 in [Vector2(a0, u0), Vector2(a1, u0), Vector2(a1, u1), Vector2(a0, u1)]:
			var v := pt(q.x, q.y)
			o.append(Vector2(v.x, v.z))
		return o

	func _squeeze(a: float, u: float) -> float:
		return 1.0 - s.k[clampi(int(a / Path.DS) + E, 0, s.k.size() - 1)] * u

	## A row of buildings along one side, between u0 and u0+depth from the paved edge.
	func _row(sg: float, u0: float, depth: float, len: Vector2, h: Vector2, dname: String, gap: float, fill := 1.0, dress := 0.0) -> void:
		if piece == "interchange" and u0 < 125.0:
			return
		if piece == "refinery" and sg != _water_side() and u0 < 300.0:
			return
		var dd: Dictionary = Towers.DISTRICTS[dname]
		var a := r.randf_range(1.0, 5.0)
		while true:
			var l := r.randf_range(len.x, len.y)
			if a + l > 255.0:
				break
			var w := s.w[int(a / 4.0) + E]
			var ua := w + u0 + r.randf_range(0.0, 5.0)
			var ub := ua + depth * r.randf_range(0.75, 1.0)
			var a1 := a + l
			if r.randf() < fill and _squeeze(a + l * 0.5, ub * sg) > 0.45:
				var lot := _lot(a, a1, ua * sg, ub * sg)
				var hh := lerpf(h.x, h.y, pow(r.randf(), 1.7))
				var wall := Towers.street_wall(lot, Towers.build(k, lot, 0.0, hh, dd, r), 0, 1)
				if dress > 0.0:
					var road := pt(a + l * 0.5, w * sg).y
					var nn := right_at(a + l * 0.5) * -sg
					Towers.dress_wall(d, wall[0], wall[1], Vector2(nn.x, nn.z), road - 1.0, wall[2] - road + 1.0, dd, r, dress)
			a = a1 + r.randf_range(gap * 0.5, gap)

	func _canyon() -> void:
		var near := "glow" if Stream.h01(sd, path.section_index(c), 6, 32) < 0.6 else "core"
		for sg: float in [-1.0, 1.0]:
			_row(sg, 5.0, 34.0, Vector2(24, 46), Vector2(38, 210), near, 9.0, 0.95, 1.5)
			_row(sg, 56.0, 46.0, Vector2(34, 60), Vector2(110, 330), "core", 22.0, 0.9)
			_row(sg, 130.0, 60.0, Vector2(50, 80), Vector2(90, 380), "stacks", 40.0, 0.6)
		if posmod(c, 2) == 1 and piece == "": # Skybridge
			var a := r.randf_range(60, 200)
			var w := s.w[int(a / 4.0) + E] + 9.0
			var y := r.randf_range(17, 30)
			var o := pt(a, 0, y)
			var rr := right_at(a)
			var tt := tan_at(a)
			var q0 := o - rr * w
			var q1 := o + rr * w
			var poly := PackedVector2Array([Vector2(q0.x - tt.x * 5, q0.z - tt.z * 5), Vector2(q1.x - tt.x * 5, q1.z - tt.z * 5), Vector2(q1.x + tt.x * 5, q1.z + tt.z * 5), Vector2(q0.x + tt.x * 5, q0.z + tt.z * 5)])
			Towers.prism(k, poly, o.y, 0.02, 7.0, 40.0, 0.9, Color(0.4, 0.45, 0.6, r.randf()), true)
			for sg: float in [-1.0, 1.0]:
				_glow_bar(q0 + tt * 5.1 * sg, q1 + tt * 5.1 * sg, 0.3, th[0])
				Towers.big_screen(k, o + tt * sg * 5.7 + Vector3(0, 3.5, 0) + rr * sg * -9.0, tt * sg, 12.0, 6.0, r)
		if r.randf() < 0.55: # Hologram drifting over the parapet
			var sg := 1.0 if r.randf() < 0.5 else -1.0
			var a := r.randf_range(30, 220)
			var o := pt(a, sg * (s.w[int(a / 4.0) + E] + 3.0), 14.0)
			d.panel("holo", o, -tan_at(a) * sg, 13, 13, Kit.ad(r.randi() % 8), Color(1, 1, 1, r.randf()), 0.9)

	func _deck() -> void:
		for sg: float in [-1.0, 1.0]:
			_row(sg, 9.0, 24.0, Vector2(14, 34), Vector2(12, 34), "market", 8.0, 0.85, 0.5)
			_row(sg, 44.0, 30.0, Vector2(20, 40), Vector2(18, 70), "old", 12.0, 0.9)
			_row(sg, 90.0, 44.0, Vector2(30, 60), Vector2(30, 150), "stacks", 18.0, 0.85)
			_row(sg, 160.0, 60.0, Vector2(50, 70), Vector2(60, 300), "core", 30.0, 0.8)
			# Rooftop boards angled at the traffic.
			if r.randf() < 0.7:
				var a := r.randf_range(40, 210)
				var w := s.w[int(a / 4.0) + E]
				var o := pt(a, sg * (w + 13.0), r.randf_range(8.0, 13.0))
				var n := (-tan_at(a) * sg - right_at(a) * sg * 0.45).normalized()
				Towers.big_screen(k, o, n, 14.0, 9.0, r)
				k.s("prop").strut(Vector3(o.x, 0, o.z) - n * 0.6, o - n * 0.6, 0.7, Vector2(0.5, 0.6), STEEL)
			for q in 9: # Street light far below
				var o := pt(r.randf() * 256.0, sg * r.randf_range(8, 90))
				var cc := Towers.neon(Towers.DISTRICTS["market"], r)
				d.pool(Vector3(o.x, 0.06, o.z), Vector3(13, 0, 0), Vector3(0, 0, 13), cc, 0.35)

	func _tunnel() -> void:
		var j := path.section_index(c)
		var rock := path.is_rock(j)
		var first := c == path.boundary(j)
		var last := c == path.boundary(j + 1) - 1
		var p := k.s("prop")
		var rib: String = ["strip_cyan", "strip_violet", "strip_pink", "strip_amber"][posmod(c / 2, 4)]
		var ribc: Color = Mats.STRIPS[rib]
		var top := 7.0
		for sg: float in [-1.0, 1.0]:
			_sweep(p, sg, PackedVector2Array([Vector2(0, 0), Vector2(0.12, 0.35), Vector2(0.18, 0.95), Vector2(0.6, 0.95)]), Vector2(0.7, 0), CONCRETE)
			_sweep(p, sg, PackedVector2Array([Vector2(0.6, 0.9), Vector2(0.6, 4.2)]), Vector2(0.22, 0.1), Color(0.34, 0.37, 0.41))
			_sweep(p, sg, PackedVector2Array([Vector2(0.6, 4.2), Vector2(0.2, 5.6), Vector2(-2.0, top), Vector2(-30.0, top)]), Vector2(0.7, 0.1), Color(0.075, 0.08, 0.095))
			_sweep(p, sg, PackedVector2Array([Vector2(0.4, 0), Vector2(0.24, 0.3), Vector2(0.14, 0.95), Vector2(0, 0.95)]), Vector2(0.7, 0), CONCRETE, false)
			_sweep(k.s(rib), sg, PackedVector2Array([Vector2(0.55, 1.02), Vector2(0.55, 1.14)]), Vector2.ZERO, Color.WHITE)
			_sweep(k.s("strip_white"), sg, PackedVector2Array([Vector2(0.52, 4.2), Vector2(0.50, 4.3)]), Vector2.ZERO, Color.WHITE)
		var g := k.s("strip_white")
		for n in range(0, N, 2): # Ceiling dashes: the beat of the tunnel.
			var i := n + E
			for u: float in [-15.5, -7.0, 7.0, 15.5]:
				var o := s.at(n + 0.5, u, top - 0.07)
				g.box(o, s.r[i] * 0.14, Vector3(0, 0.04, 0), s.t[i] * 1.6, Vector2.ZERO, Color.WHITE, true)
			if n % 4 == 0: # Columns between the bores
				p.box(s.p[i] + Vector3(0, top * 0.5, 0), s.r[i] * 0.3, Vector3(0, top * 0.5, 0), s.t[i] * 0.45, Vector2(0.6, 0), CONCRETE)
			if n % 6 == 2:
				for u: float in [-11.0, 11.0]:
					out.lamps.append(s.at(n, u, 5.6))
					out.lamp_colors.append(Color(0.72, 0.85, 1.0, 0.5))
			if n % 8 == 0: # Coloured ribs that pull the eye round the bend
				for sg: float in [-1.0, 1.0]:
					var w := s.w[i]
					var arc := [Vector2(w + 0.5, 0.95), Vector2(w + 0.5, 4.2), Vector2(w + 0.1, 5.6), Vector2(w - 2.0, top - 0.1), Vector2(0.4, top - 0.1)]
					for q in arc.size() - 1:
						_glow_bar(s.at(n, arc[q].x * sg, arc[q].y), s.at(n, arc[q + 1].x * sg, arc[q + 1].y), 0.13, rib)
					var o := s.at(n, sg * 12.0, 0.03)
					k.s("pool").quad(o + s.r[i] * 11.0 - s.t[i] * 13.0, o + s.r[i] * 11.0 + s.t[i] * 13.0, o - s.r[i] * 11.0 + s.t[i] * 13.0, o - s.r[i] * 11.0 - s.t[i] * 13.0, Vector3.UP, Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1), Vector2(-1, -1), Vector2(0.09, 1), ribc.lerp(Color(0.7, 0.85, 1), 0.5))
		# Outside: the shell is hidden inside a ridge of stacked housing.
		for sg: float in [-1.0, 1.0]:
			for n in range(0, N, 8):
				var i := n + E
				var a := s.p[i] + s.r[i] * sg * (s.w[i] + 1.4)
				var b := s.p[i + 8] + s.r[i + 8] * sg * (s.w[i + 8] + 1.4)
				var y0 := s.p[i].y + top + 1.6
				var y1 := s.p[i + 8].y + top + 1.6
				p.flat(Vector3(a.x, -4, a.z), Vector3(b.x, -4, b.z), Vector3(b.x, y1, b.z), Vector3(a.x, y0, a.z), Vector3(s.r[i].x, 0, s.r[i].z) * sg, Vector2(0.9, 0), CONCRETE * 0.5)
				p.flat(Vector3(a.x, y0, a.z), Vector3(b.x, y1, b.z), Vector3(s.p[i + 8].x, y1, s.p[i + 8].z), Vector3(s.p[i].x, y0, s.p[i].z), Vector3.UP, Vector2(0.9, 0), CONCRETE * 0.5)
			if rock:
				continue
			_row(sg, 6.0, 40.0, Vector2(30, 60), Vector2(26, 130), "stacks", 6.0)
			_row(sg, 60.0, 50.0, Vector2(40, 70), Vector2(40, 220), "stacks", 20.0, 0.8)
		if rock:
			return
		if first:
			_portal(0, -1.0)
		if last:
			_portal(N, 1.0)

	func _portal(n: int, out_dir: float) -> void:
		var i := n + E
		var tt := s.t[i] * out_dir
		var rr := Vector3(s.r[i].x, 0, s.r[i].z)
		var o := s.p[i]
		var w := s.w[i]
		var dd: Dictionary = Towers.DISTRICTS["stacks"]
		var side := func(a: float, b: float, z0: float, z1: float) -> PackedVector2Array:
			var l := PackedVector2Array()
			for q: Vector2 in [Vector2(a, z0), Vector2(b, z0), Vector2(b, z1), Vector2(a, z1)]:
				var v := o + rr * q.x + tt * q.y
				l.append(Vector2(v.x, v.z))
			return l
		var lintel: float = o.y + 8.6
		Towers.prism(k, side.call(-w - 0.9, w + 0.9, -22.0, 3.0), 0.0, lintel, lintel + 34.0, 90.0, 0.3, Color(0.4, 0.42, 0.42, 0.37), true)
		for sg: float in [-1.0, 1.0]:
			Towers.build(k, side.call((w + 0.9) * sg, (w + 34.0) * sg, -24.0, 5.0), 0.0, 64.0 + 26.0 * r.randf(), dd, r)
			_glow_bar(o + rr * sg * (w + 0.8) + tt * 5.2, o + rr * sg * (w + 0.8) + tt * 5.2 + Vector3(0, 8.4, 0), 0.4, "strip_cyan")
		_glow_bar(o - rr * (w + 0.8) + tt * 5.2 + Vector3(0, 8.4, 0), o + rr * (w + 0.8) + tt * 5.2 + Vector3(0, 8.4, 0), 0.4, "strip_cyan")
		k.panel("screen", o + tt * 3.3 + Vector3(0, 22.0, 0), tt, 34.0, 12.0, Rect2(0, 0, 1, 1), Color(1, 1, 1, 0.4))

	func _bridge() -> void:
		var j := path.section_index(c)
		var f := path.boundary(j)
		var e := path.boundary(j + 1)
		var shore := c == f or c == e - 1
		if shore:
			for sg: float in [-1.0, 1.0]:
				_row(sg, 40.0, 40.0, Vector2(24, 50), Vector2(16, 90), "glow", 18.0, 0.7)
				_row(sg, 110.0, 50.0, Vector2(30, 60), Vector2(40, 200), "core", 30.0, 0.7)
		elif piece == "cable":
			_pylon(N / 2)
		else: # Boats
			for q in 3:
				var o := pt(r.randf() * 256.0, (1.0 if r.randf() < 0.5 else -1.0) * r.randf_range(90, 420))
				o.y = WATER_Y
				var l := r.randf_range(8, 26)
				var x := Vector3(cos(q * 2.0 + c), 0, sin(q * 2.0 + c))
				var z := Vector3(-x.z, 0, x.x)
				k.s("prop").box(o + Vector3(0, 1.2, 0), x * l, Vector3(0, 1.8, 0), z * l * 0.2, Vector2(0.6, 0.2), Color(0.08, 0.06, 0.07))
				k.s("prop").box(o + Vector3(0, 4.6, 0) - x * l * 0.6, x * l * 0.2, Vector3(0, 2.4, 0), z * l * 0.15, Vector2(0.6, 0.2), Color(0.3, 0.3, 0.32))
				k.s("glow").box(o + Vector3(0, 5.2, 0) - x * l * 0.6, x * l * 0.205, Vector3(0, 0.5, 0), z * l * 0.155, Vector2(2.2, 0), Color(1, 0.7, 0.35))
				k.s("glow").box(o + Vector3(0, 3.05, 0), x * l, Vector3(0, 0.08, 0), z * l * 0.205, Vector2(2.5, 0), th[1])

	func _pylon(n: int) -> void:
		var i := n + E
		var p := k.s("prop")
		var rr := Vector3(s.r[i].x, 0, s.r[i].z)
		var tt := s.t[i]
		var o := s.p[i]
		var w := s.w[i] + 3.4
		var h := 96.0
		var strip: String = th[0]
		var col := CONCRETE * 0.85
		for sg: float in [-1.0, 1.0]:
			var foot := Vector3(o.x, WATER_Y - 3.0, o.z) + rr * sg * (w + 7.0)
			var knee := o + rr * sg * w
			var head := o + rr * sg * 6.0 + Vector3(0, h, 0)
			for q: Array in [[foot, knee], [knee, head]]:
				var a: Vector3 = q[0]
				var b: Vector3 = q[1]
				p.box((a + b) * 0.5, rr * 1.5, (b - a) * 0.5, tt * 2.4, Vector2(0.75, 0), col)
				for z: float in [-1.0, 1.0]:
					k.s(strip).box((a + b) * 0.5 + tt * 2.42 * z, rr * 0.12, (b - a) * 0.49, tt * 0.04, Vector2.ZERO, Color.WHITE)
			p.box(Vector3(foot.x, WATER_Y, foot.z), rr * 6, Vector3(0, 2.0, 0), tt * 7, Vector2(0.9, 0), col)
			k.s("glow").box(head + Vector3(0, 1.0, 0), rr * 0.8, Vector3(0, 0.8, 0), tt * 0.8, Vector2(9, 2), Color(1, 0.05, 0.03, 0.3))
			# Stay cables, every third one lit.
			for q in range(1, 16):
				for z: float in [-1.0, 1.0]:
					var m := n + z * q * 3.6
					var e := s.at(m, sg * (s.w[clampi(int(m) + E, 0, s.w.size() - 1)] + 0.35), 0.9)
					var a := head - Vector3(0, (15 - q) * 2.6, 0) + (knee - head).normalized() * 0.5
					if q % 3 == 0:
						k.s(strip).strut(a, e, 0.13, Vector2.ZERO, Color.WHITE)
					else:
						p.strut(a, e, 0.17, Vector2(0.4, 0.6), Color(0.3, 0.3, 0.34))
		for y: float in [0.38, 0.72]:
			var at := o + Vector3(0, h * y, 0)
			var x := lerpf(w, 6.0, y)
			p.box(at, rr * x, Vector3(0, 1.8, 0), tt * 1.9, Vector2(0.75, 0), col, true)
			_glow_bar(at - rr * x + tt * 2.0 - Vector3(0, 1.8, 0), at + rr * x + tt * 2.0 - Vector3(0, 1.8, 0), 0.2, strip)
			_glow_bar(at - rr * x - tt * 2.0 - Vector3(0, 1.8, 0), at + rr * x - tt * 2.0 - Vector3(0, 1.8, 0), 0.2, strip)
		p.box(o + Vector3(0, -4.6, 0), rr * (w + 1.0), Vector3(0, 1.4, 0), tt * 2.4, Vector2(0.75, 0), col, true)

	func _docks() -> void:
		var wet := _water_side()
		var p := k.s("prop")
		var hues := [Color(0.42, 0.1, 0.07), Color(0.07, 0.2, 0.32), Color(0.45, 0.27, 0.06), Color(0.09, 0.28, 0.2), Color(0.32, 0.32, 0.33), Color(0.28, 0.08, 0.24)]
		for sg: float in [-1.0, 1.0]:
			var a := 6.0
			while a < 236.0 and not (piece == "refinery" and sg != wet):
				for lane in 3:
					var u := s.w[int(a / 4.0) + E] + 14.0 + lane * 24.0
					if r.randf() < 0.22:
						continue
					for bay in 2:
						for lvl in r.randi_range(1, 5):
							var o := pt(a + 6.5, sg * (u + bay * 2.8))
							o.y = 1.35 + lvl * 2.65
							var tt := tan_at(a)
							var rr := right_at(a)
							var cc: Color = hues[r.randi() % 6] * r.randf_range(0.7, 1.2)
							p.box(o, tt * 6.05, Vector3(0, 1.28, 0), rr * 1.2, Vector2(0.6, 0.3), cc)
							if r.randf() < 0.12:
								d.panel("sign", o - rr * sg * 1.23, -rr * sg, 5.0, 1.25, Kit.shop(r.randi() % 28), Color(0.9, 0.9, 0.9, 0.2), 0.5)
				a += 14.0
			if sg != wet:
				_row(sg, 90.0, 50.0, Vector2(50, 90), Vector2(14, 26), "stacks", 24.0, 0.8)
				_row(sg, 160.0, 60.0, Vector2(40, 70), Vector2(30, 110), "stacks", 30.0, 0.5)
		for q in 4: # Flood masts
			var sg := 1.0 if q % 2 == 0 else -1.0
			var o := pt(30.0 + q * 62.0, sg * (s.w[E] + 9.0))
			p.strut(Vector3(o.x, 0, o.z), Vector3(o.x, 27, o.z), 0.5, Vector2(0.4, 0.7), STEEL)
			k.s("glow").box(Vector3(o.x, 27, o.z), Vector3(1.8, 0, 0), Vector3(0, 0.35, 0), Vector3(0, 0, 1.8), Vector2(10, 0), Color(1, 0.72, 0.42), true)
			k.pool(Vector3(o.x, 0.05, o.z), Vector3(34, 0, 0), Vector3(0, 0, 34), Color(1, 0.62, 0.3), 0.55)
		if wet != 0.0:
			for q in 2:
				_crane(70.0 + q * 120.0, wet)
			if posmod(c, 3) == 0: # Freighter at the quay
				var o := s.p[E + 32]
				var x := wet * 205.0
				var m := Vector3(o.x + x, WATER_Y, o.z)
				p.box(m + Vector3(0, 6, 0), Vector3(17, 0, 0), Vector3(0, 9, 0), Vector3(0, 0, 105), Vector2(0.6, 0.2), Color(0.16, 0.03, 0.03))
				Towers.prism(k, PackedVector2Array([Vector2(m.x - 14, m.z + 70), Vector2(m.x + 14, m.z + 70), Vector2(m.x + 14, m.z + 88), Vector2(m.x - 14, m.z + 88)]), 12.0, 0.1, 22.0, 22.0, 0.3, Color(0.8, 0.8, 0.8, 0.4))
				for b in 12:
					for y in r.randi_range(1, 4):
						p.box(m + Vector3(0, 13.4 + y * 2.65, -92.0 + b * 13.0), Vector3(14, 0, 0), Vector3(0, 1.3, 0), Vector3(0, 0, 6.0), Vector2(0.6, 0.3), hues[r.randi() % 6])

	func _crane(a: float, sg: float) -> void:
		var o := pt(a, 0)
		o = Vector3(o.x + sg * 148.0, 0, o.z)
		var p := k.s("prop")
		var col := Color(0.4, 0.08, 0.05) if r.randf() < 0.6 else Color(0.08, 0.2, 0.36)
		var t := Vector2(0.5, 0.4)
		for x: float in [-13.0, 13.0]:
			for z: float in [-9.0, 9.0]:
				p.strut(o + Vector3(x, 0, z), o + Vector3(x, 44, z), 1.6, t, col)
			p.strut(o + Vector3(x, 26, -9), o + Vector3(x, 26, 9), 1.4, t, col)
			p.strut(o + Vector3(x, 0.5, -9), o + Vector3(x, 26, 9), 0.7, t, col)
		for z: float in [-4.0, 4.0]:
			p.strut(o + Vector3(-sg * 40, 44, z), o + Vector3(sg * 78, 44 + r.randf() * 0.1, z), 1.6, t, col)
			p.strut(o + Vector3(sg * 13, 72, 0), o + Vector3(sg * 74, 45, z), 0.45, t, col)
			p.strut(o + Vector3(sg * 13, 72, 0), o + Vector3(-sg * 38, 45, z), 0.45, t, col)
			p.strut(o + Vector3(sg * 13, 44, z), o + Vector3(sg * 13, 72, 0), 1.2, t, col)
		k.s("glow").box(o + Vector3(sg * 13, 73, 0), Vector3(0.7, 0, 0), Vector3(0, 0.7, 0), Vector3(0, 0, 0.7), Vector2(9, 2), Color(1, 0.05, 0.03, r.randf()))
		for q in 7:
			k.s("glow").box(o + Vector3(sg * (-32.0 + q * 17.0), 42.7, 0), Vector3(0.7, 0, 0), Vector3(0, 0.2, 0), Vector3(0, 0, 0.7), Vector2(8, 0), Color(1, 0.8, 0.55), true)

	func _scrub(sg: float, count: int) -> void:
		for q in count:
			var n := r.randi_range(0, N - 1)
			var x := sg * r.randf_range(s.w[E] + 12.0, 170.0) / absf(s.t[n + E].z)
			var v := s.p[n + E] + Vector3(x, 0, 0)
			var z := r.randf_range(0.4, 1.7)
			d.s("prop").box(Vector3(v.x, ground(n, x) + z * 0.2, v.z), Vector3(z, r.randf() * 0.4, z * 0.5), Vector3(0.2, z * 0.7, 0.1), Vector3(-z * 0.5, 0, z), Vector2(0.95, 0), Color(0.07, 0.085, 0.05) * r.randf_range(0.6, 1.4))

	## Scattered porch, yard and street lights over the plain, thickening into little grids.
	func _town_lights(sg: float, count: int) -> void:
		var centre := Vector2(r.randf_range(0, 256), r.randf_range(380, 1200))
		for q in count:
			var a := centre.x + r.randfn(0.0, 90.0)
			var u := centre.y + r.randfn(0.0, 170.0)
			if q % 3 == 0:
				a = r.randf_range(0, 256)
				u = r.randf_range(130, LAND)
			if u < 110.0 or a < 0.0 or a > 256.0:
				continue
			var i := int(a / 4.0) + E
			var x := sg * u / absf(s.t[i].z)
			var col := SODIUM if q % 5 < 3 else (Color(1.0, 0.75, 0.45) if q % 5 == 3 else Color(0.6, 1.0, 0.85))
			k.spark(Vector3(s.p[i].x + x, r.randf_range(3.0, 8.0), s.p[i].z), r.randf_range(0.3, 0.6), col, r.randf_range(6.0, 15.0))

	## Motels, diners and petrol stations on a frontage road, from src/roadside.
	func _stops(sg: float) -> bool:
		var h := Stream.h01(sd, c, int(sg) + 2, 33)
		if h > 0.62:
			return false
		var road := k.s("road")
		for n in range(0, N, 2): # Two-lane service road at ground level.
			var i := n + E
			var v := []
			for q: Vector2 in [Vector2(i, 6.0), Vector2(i, 13.0), Vector2(i + 2, 13.0), Vector2(i + 2, 6.0)]:
				var j := int(q.x)
				var w := s.p[j] + Vector3(s.r[j].x, 0, s.r[j].z) * sg * (s.w[j] + q.y)
				v.append(Vector3(w.x, 0.09, w.z))
			var a0 := n * 4.0
			road.quad(v[0], v[1], v[2], v[3], Vector3.UP, Vector2(-3.5 * sg, a0), Vector2(3.5 * sg, a0), Vector2(3.5 * sg, a0 + 8.0), Vector2(-3.5 * sg, a0 + 8.0), Vector2(3.5, 2), Color(0, 0, 0, 1))
		var region := "desert" if h < 0.36 else "california"
		var a := r.randf_range(4.0, 40.0)
		while a < 250.0:
			var id := r.randi()
			var kind := RoadsideKit.pick(region, id)
			if kind == "drive_in": # The Starlite has that covered.
				kind = "gas"
			var size := RoadsideKit.size_of(kind)
			if a + size.x > 252.0:
				break
			var mid := a + size.x * 0.5
			var at := pt(mid, sg * (s.w[int(mid / 4.0) + E] + 15.5))
			var face := right_at(mid) * -sg
			var tr := Transform3D(Basis(Vector3.UP.cross(face).normalized(), Vector3.UP, face), Vector3(at.x, 0.05, at.z))
			for lod in range(1, 3): # Never closer than the hard shoulder, so the finest level is not needed.
				out.meshes.append([RoadsideKit.to_mesh(RoadsideKit.build(kind, region, id, lod)), [170.0, 1500.0][lod - 1], false, [0.0, 170.0][lod - 1], tr])
			a += size.x + r.randf_range(14.0, 90.0)
		return true

	func _outskirts() -> void:
		var p := k.s("prop")
		var g := k.s("glow")
		var on_hill := _hill(0).x > 0.0 or _hill(N).x > 0.0 or _hill(32).x > 0.0
		for sg: float in [-1.0, 1.0]:
			if on_hill:
				_scrub(sg, 60)
				continue
			if not (piece == "drivein" and sg > 0.0):
				_town_lights(sg, 300)
			if piece in ["drivein", "toll"]:
				_scrub(sg, 26)
				continue
			# Glasshouses: long barns glowing amber, the odd one under violet grow lamps.
			if _stops(sg):
				pass
			elif r.randf() < 0.45:
				var a := r.randf_range(10, 90)
				var u := s.w[E] + r.randf_range(26, 60)
				for q in r.randi_range(3, 7):
					var a0 := a + q * 17.0
					var lot := _lot(a0, a0 + 12.0, sg * u, sg * (u + 74.0))
					var cc := Color(0.75, 0.25, 0.9) if q == 1 else Color(1.0, 0.62, 0.28)
					for w in 4:
						var v := lot[w]
						var v2 := lot[(w + 1) % 4]
						var nn := Vector3(v2.y - v.y, 0, v.x - v2.x).normalized()
						g.flat(Vector3(v.x, 0.6, v.y), Vector3(v2.x, 0.6, v2.y), Vector3(v2.x, 3.4, v2.y), Vector3(v.x, 3.4, v.y), nn, Vector2(0.45, 0), cc)
						p.strut(Vector3(v.x, 0, v.y), Vector3(v.x, 4.0, v.y), 0.3, Vector2(0.5, 0.4), DARK)
						p.strut(Vector3(v.x, 3.5, v.y), Vector3(v2.x, 3.5, v2.y), 0.35, Vector2(0.5, 0.4), DARK)
					var r0 := Vector3((lot[0].x + lot[1].x) * 0.5, 6.4, (lot[0].y + lot[1].y) * 0.5)
					var r1 := Vector3((lot[2].x + lot[3].x) * 0.5, 6.4, (lot[2].y + lot[3].y) * 0.5)
					var l0 := Vector3(lot[0].x, 3.5, lot[0].y)
					var l1 := Vector3(lot[1].x, 3.5, lot[1].y)
					var l2 := Vector3(lot[2].x, 3.5, lot[2].y)
					var l3 := Vector3(lot[3].x, 3.5, lot[3].y)
					g.flat(l0, l3, r1, r0, Vector3.UP, Vector2(0.16, 0), cc)
					g.flat(l1, l2, r1, r0, Vector3.UP, Vector2(0.16, 0), cc)
					for w in 13: # Glazing bars
						var f := w / 12.0
						for e: Array in [[l0, l3], [l1, l2]]:
							var foot: Vector3 = e[0].lerp(e[1], f)
							p.strut(foot, r0.lerp(r1, f), 0.18, Vector2(0.5, 0.4), DARK)
							p.strut(foot, foot - Vector3(0, 3.0, 0), 0.14, Vector2(0.5, 0.4), DARK)
				var m := pt(a + 40.0, sg * (u - 8.0))
				k.pool(Vector3(m.x, 0.08, m.z), tan_at(a) * 70.0, right_at(a) * 26.0, Color(1.0, 0.6, 0.28), 0.2)
			else:
				_row(sg, r.randf_range(30, 90), 26.0, Vector2(16, 36), Vector2(5, 15), "old", 70.0, 0.6)
			_row(sg, 190.0, 40.0, Vector2(20, 40), Vector2(8, 30), "stacks", 90.0, 0.35)
			_scrub(sg, 26)
		if on_hill:
			return
		# Power line marching beside the road, one tower per 128 m, wires reaching into the next chunk.
		var line := []
		for q in 3:
			var o := pt(20.0 + q * 128.0, -(s.w[E] + 17.0))
			line.append(Vector3(o.x, 0, o.z))
		for q in 2:
			var o: Vector3 = line[q]
			var x := right_at(20.0 + q * 128.0)
			var tt := tan_at(20.0 + q * 128.0)
			for v: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
				p.strut(o + x * v.x * 3.0 + tt * v.y * 3.0, o + Vector3(0, 30, 0) + (x * v.x + tt * v.y) * 0.5, 0.3, Vector2(0.5, 0.6), STEEL)
			for y: float in [20.0, 25.0]:
				p.strut(o + Vector3(0, y, 0) - x * 7.0, o + Vector3(0, y, 0) + x * 7.0, 0.35, Vector2(0.5, 0.6), STEEL)
				for sg: float in [-1.0, 1.0]:
					var a: Vector3 = o + Vector3(0, y, 0) + x * 6.6 * sg
					var b: Vector3 = line[q + 1] + Vector3(0, y, 0) + right_at(148.0 + q * 128.0) * 6.6 * sg
					var prev := a
					for m in range(1, 9):
						var f := m / 8.0
						var w := a.lerp(b, f) - Vector3(0, 16.0 * f * (1.0 - f), 0)
						d.s("prop").strut(prev, w, 0.07, Vector2(0.5, 0.6), DARK)
						prev = w
			g.box(o + Vector3(0, 30.4, 0), Vector3(0.35, 0, 0), Vector3(0, 0.35, 0), Vector3(0, 0, 0.35), Vector2(9, 2), Color(1, 0.05, 0.03, r.randf()))
		if r.randf() < 0.5: # A lone billboard
			var sg := 1.0 if r.randf() < 0.6 else -1.0
			var a := r.randf_range(60, 200)
			var o := pt(a, sg * (s.w[E] + 12.0), 9.0)
			var n := (-tan_at(a) * sg - right_at(a) * sg * 0.35).normalized()
			for x: float in [-4.0, 4.0]:
				var q := o + Vector3.UP.cross(n) * x - n * 0.7
				p.strut(Vector3(q.x, 0, q.z), q, 0.45, Vector2(0.5, 0.6), STEEL)
			Towers.big_screen(k, o, n, 15.0, 8.0, r)
