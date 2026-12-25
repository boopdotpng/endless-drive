extends RouteWorld
## The Overseas Highway, US 1 from the mainland to the end of Whitehead Street in Key West.
## Streams with RouteWorld; adds the shallow sea, the cloud ring, bridges old and new, towns, boats and pelicans.
## CLI: --place=NAME, see "places" in tools/mapdata/keys/config.json, or --place=KM from the mainland end.

const Parts := preload("res://src/worlds/keys/keys_parts.gd")
const Flora := preload("res://src/worlds/keys/keys_flora.gd")
const Pelicans := preload("res://src/worlds/keys/pelicans.gd")
const DIR := "res://src/worlds/keys/"
const DUSK := 18.15               ## Default time: a little before sunset.
const PART_FAR := 4200.0
const STOPS_NEAR := 6             ## Chunks each way that get motels and neon; their last detail level ends at 1500 m.

var parts := Parts.new()
var stops: RoadsidePlacer
var _cleared_lots: Array = []
var _parts := {}                  ## chunk -> Parts.Part, or null while loading
var _stops_busy := 0
var _ring: MeshInstance3D
var _sky_t := 0.0
var _bolt := Vector4.ZERO
var _bolt_t := 4.0
var _shore: Array = []
var _towns: Array = []         ## [map x, map z, glow]

func _init() -> void:
	folder = "res://data/routes/keys"
	plant_species["shrub"] = "shrub"

func _ready() -> void:
	var timed := false
	var wet := false
	for a in OS.get_cmdline_user_args():
		timed = timed or a.begins_with("--time=")
		wet = wet or a.begins_with("--wet=") or a.begins_with("--rain=")
	if not timed:
		Game.time_of_day = DUSK
	if not wet:
		Game.wetness = 0.12
		Game.rain = 0.0
	super()
	var air := _atmosphere()
	if air:
		air.snap()

func _atmosphere() -> Node:
	return get_parent().get_node_or_null("atmosphere") if get_parent() else null

## RouteWorld calls this after its materials and plants exist and before anything streams.
func _make_sea() -> void:
	parts.mats = mats
	var extra := parts.open(data, folder + "/keys.json")
	_shore = extra.shore
	_towns = extra.towns
	mats.terrain.shader = load(DIR + "ground.gdshader")
	var noise := load("res://src/atmosphere/textures/noise.res")
	mats.build = _shader("build.gdshader")
	mats.build.set_shader_parameter("noise_tex", noise)
	RoadsideKit.materials()        # Its shaders and word texture belong to the main thread.
	var clouds := load(DIR + "textures/clouds.png")
	var sea := _shader("sea.gdshader")
	sea.set_shader_parameter("noise_tex", noise)
	sea.set_shader_parameter("waves_tex", load("res://src/atmosphere/textures/waves.res"))
	sea.set_shader_parameter("shore_tex", load(DIR + "textures/shore.png"))
	sea.set_shader_parameter("shore_rect", Vector4(_shore[0], _shore[1], _shore[2], _shore[3]))
	sea.set_shader_parameter("clouds_tex", clouds)
	mats.water = sea
	super()
	mats.ring = _shader("sky_ring.gdshader")
	mats.ring.set_shader_parameter("clouds_tex", clouds)
	mats.ring.render_priority = -100
	_ring = MeshInstance3D.new()
	_ring.mesh = _cylinder()
	_ring.material_override = mats.ring
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ring.ignore_occlusion_culling = true
	_ring.extra_cull_margin = 16000.0
	add_child(_ring)
	# Lights of the towns you have yet to reach, on the night horizon.
	var towns: Array = []
	for t: Array in _towns:
		towns.append(["town", t[0], t[1], {"y": 1.0, "glow": t[2]}])
	add_child(DistantCity.many(towns, {"water_y": 0.0, "dome": 0.6}))
	var birds := Pelicans.new()
	birds.world = self
	add_child(birds)
	# Extra Keys roadside motels, seafood/bait shacks and vintage gas stations on quiet dry island stretches.
	stops = RoadsidePlacer.new()
	stops.name = "roadside_stops"
	stops.region = "keys"
	stops.kinds = ["motel_l", "motel_two", "bait", "gas", "ice_cream", "diner_car"]
	stops.every_km = 1.4
	stops.min_gap = 2000.0
	stops.max_slope = 1.6
	stops.min_ground = 0.75
	stops.world_seed = 1986
	stops.ground = _ground_at
	stops.clear = _site_clear
	stops.claimed.connect(_on_stop_claimed)
	add_child(stops)
	_update_sky()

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

## Strictly keep Keys stops on solid dry islands: never near water bridges, turning circles, or existing Keys buildings.
func _site_clear(at: Transform3D, size: Vector2) -> bool:
	var mx := at.origin.x + Game.origin_x
	var mz := at.origin.z + Game.origin_z
	var st := data.nearest(mx, mz, station)
	for br: Dictionary in parts.bridges:
		if st >= int(br.a) - 32 and st <= int(br.b) + 32:
			return false
	for br: Dictionary in parts.old:
		if br.st.size() > 0 and st >= int(br.st[0]) - 20 and st <= int(br.st[-1]) + 20:
			return false
	if st > data.count - 2500:
		return false                    # Key West already has dense hand-placed Conch houses and Duval Street.
	for pad: Dictionary in data.meta.pads:
		if Vector2(mx - float(pad.x), mz - float(pad.z)).length_squared() < 75.0 * 75.0:
			return false
	var back := -at.basis.z
	var side_bit := 2 if back.dot(data.right(st)) > 0.0 else 1
	var half_span := maxi(int(size.x * 0.5 / data.step), 4)
	for i in range(maxi(st - half_span, 0), mini(st + half_span + 1, data.count)):
		if data.flags[i] & (4 | side_bit) != 0:
			return false
	# Keep clear of all pre-baked Keys buildings, Conch houses, tiki bars and stops.
	var c0 := st / RouteRoad.LEN
	var lot_mid := at * Vector3(0.0, 0.0, -size.y * 0.5)
	var lmx := lot_mid.x + Game.origin_x
	var lmz := lot_mid.z + Game.origin_z
	var pad_r := size.length() * 0.5 + 32.0
	for cid in range(c0 - 1, c0 + 2):
		var chunk_data: Dictionary = parts.by_chunk.get(cid, {})
		for b: Dictionary in chunk_data.get("b", []):
			var bx := float(b.get("fx", b.x))
			var bz := float(b.get("fz", b.z))
			if Vector2(bx - lmx, bz - lmz).length_squared() < pad_r * pad_r:
				return false
	return true

func _on_stop_claimed(at: Transform3D, size: Vector2) -> void:
	var map_at := Transform3D(at.basis, at.origin + Vector3(Game.origin_x, 0.0, Game.origin_z))
	var center3 := map_at * Vector3(0.0, 0.0, -size.y * 0.5)
	var lot := {
		"inv": map_at.affine_inverse(),
		"hw": size.x * 0.5 + 3.0,
		"depth": size.y + 3.0,
		"center": Vector2(center3.x, center3.z),
		"r": size.length() * 0.65 + 5.0,
	}
	_cleared_lots.append(lot)
	if _cleared_lots.size() > 64:
		_cleared_lots.pop_front()
	var tile_size: float = data.meta.tree_tile
	for id: Vector2i in _plants:
		var node: Node3D = _plants[id]
		if node != null and _tile_hits_lot(id, tile_size, lot):
			_prune_plants(node, lot)

func _plants_done(n: Node3D, id: Vector2i) -> void:
	if _plants.has(id) and not _cleared_lots.is_empty():
		var tile_size: float = data.meta.tree_tile
		for lot: Dictionary in _cleared_lots:
			if _tile_hits_lot(id, tile_size, lot):
				_prune_plants(n, lot)
	super(n, id)

static func _tile_hits_lot(id: Vector2i, tile_size: float, lot: Dictionary) -> bool:
	var c: Vector2 = lot.center
	var r: float = lot.r
	var x0 := id.x * tile_size
	var z0 := id.y * tile_size
	return c.x + r >= x0 and c.x - r <= x0 + tile_size and c.y + r >= z0 and c.y - r <= z0 + tile_size

func _prune_plants(tile_node: Node3D, lot: Dictionary) -> void:
	var ox := tile_node.position.x
	var oz := tile_node.position.z
	_prune_branch(tile_node, ox, oz, lot.inv, lot.hw, lot.depth)

func _prune_branch(node: Node, ox: float, oz: float, inv: Transform3D, hw: float, depth: float) -> void:
	if node is MultiMeshInstance3D:
		var mm := (node as MultiMeshInstance3D).multimesh
		if mm != null and mm.instance_count > 0:
			var buf := mm.buffer
			var stride := 16 if mm.use_custom_data else 12
			var changed := false
			for i in mm.instance_count:
				var o := i * stride
				var q := inv * Vector3(ox + buf[o + 3], buf[o + 7], oz + buf[o + 11])
				if absf(q.x) < hw and q.z < 5.5 and q.z > -depth:
					buf[o] = 0.0; buf[o + 1] = 0.0; buf[o + 2] = 0.0
					buf[o + 4] = 0.0; buf[o + 5] = 0.0; buf[o + 6] = 0.0
					buf[o + 7] = -500.0
					buf[o + 8] = 0.0; buf[o + 9] = 0.0; buf[o + 10] = 0.0
					changed = true
			if changed:
				mm.buffer = buf
	elif node.get("trunks") is Dictionary and node.get("state") is Dictionary:
		var trunks: Dictionary = node.get("trunks")
		var states: Dictionary = node.get("state")
		for k: Vector2i in trunks:
			var arr: PackedFloat32Array = trunks[k]
			var st: PackedByteArray = states[k]
			for i in st.size():
				var q := inv * Vector3(ox + arr[i * 4], arr[i * 4 + 1], oz + arr[i * 4 + 2])
				if absf(q.x) < hw and q.z < 5.5 and q.z > -depth:
					st[i] = 2
	for ch in node.get_children():
		_prune_branch(ch, ox, oz, inv, hw, depth)

static func _shader(file: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load(DIR + file)
	return m

## Open cylinder with vertices at their true directions, 23 degrees tall.
static func _cylinder() -> ArrayMesh:
	const R := 21000.0
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 48:
		var a := TAU * i / 48.0
		var b := TAU * (i + 1) / 48.0
		var p := Vector3(sin(a), 0, -cos(a)) * R
		var q := Vector3(sin(b), 0, -cos(b)) * R
		var u := Vector3.UP * R * 0.43
		var l := Vector3.UP * -60.0
		for v: Vector3 in [p + l, p + u, q + u, p + l, q + u, q + l]:
			st.add_vertex(v)
	return st.commit()

func _process(dt: float) -> void:
	super(dt)
	if _ring == null:
		return
	var cam := get_viewport().get_camera_3d()
	if cam:
		_ring.global_position = Vector3(cam.global_position.x, 0, cam.global_position.z)
	mats.water.set_shader_parameter("map_origin", Vector2(Game.origin_x, Game.origin_z))
	_sky_t -= dt
	if _sky_t < 0.0:
		_sky_t = 0.2
		_update_sky()
	_lightning(dt)
	_stream_parts()

## Copy the live sky colours, so far clouds and water agree with the atmosphere at every hour.
func _update_sky() -> void:
	var air := _atmosphere()
	if air == null or not "_sky_mat" in air:
		return
	var s: ShaderMaterial = air._sky_mat
	for pair: Array in [["c_lit", "cloud_lit"], ["c_dark", "cloud_dark"], ["c_glow", "glow"], ["c_horizon", "horizon"], ["c_zenith", "zenith"],
			["sun_dir", "sun_dir"], ["moon_dir", "moon_dir"], ["night_k", "night_k"], ["overcast", "overcast"]]:
		var v: Variant = s.get_shader_parameter(pair[1])
		if v != null:
			mats.ring.set_shader_parameter(pair[0], v)
			mats.water.set_shader_parameter(pair[0], v)

## Heat lightning, silent and far off, from dusk to dawn.
func _lightning(dt: float) -> void:
	_bolt = _bolt.lerp(Vector4.ZERO, 1.0 - exp(-dt * 9.0))
	_bolt_t -= dt
	if _bolt_t < 0.0:
		var night := smoothstep(0.1, 0.8, Game.night_amount())
		_bolt_t = randf_range(0.05, 0.16) if randf() < 0.6 else randf_range(1.5, 7.0)
		if night > 0.0:
			_bolt[randi() % 4 if randf() < 0.5 else randi() % 2] += randf_range(0.5, 2.2) * night
	mats.ring.set_shader_parameter("bolts", _bolt)
	mats.water.set_shader_parameter("bolts", _bolt)

## Lawns. The same as RouteWorld's, but without its rule that land under 4 m by the sea stays bare.
func _stream_grass(mx: float, mz: float, cap: int) -> void:
	var span := float(data.meta.cell) * RouteTerrain.PIECE
	var per := RouteTerrain.N / RouteTerrain.PIECE
	var n := int(GRASS / span) + 1
	var cx := floori(mx / span)
	var cz := floori(mz / span)
	for j in range(-n, n + 1):
		for i in range(-n, n + 1):
			var id := Vector3i(cx + i, cz + j, 0)
			if _grass.has(id) or _busy >= cap or Vector2((id.x + 0.5) * span - mx, (id.y + 0.5) * span - mz).length() > GRASS + 22.0:
				continue
			var k := RouteData.key(0, floori(id.x / float(per)), floori(id.y / float(per)))
			var t: RouteTerrain.Tile = _tiles.get(k)
			if t == null or not t.ready or t.empty:
				continue
			_grass[id] = null
			var tile := t
			var px := posmod(id.x, per)
			var pz := posmod(id.y, per)
			_job(func() -> MultiMesh:
				var b := RouteTerrain.grass(tile, px, pz, GRASS_COUNT, false)
				return _multimesh(b, RouteFlora.grass) if not b.is_empty() else null, _grass_done.bind(id, Vector3(t.ix * t.size, 0, t.iz * t.size)))
	for id: Vector3i in _grass.keys():
		if _grass[id] != null and Vector2((id.x + 0.5) * span - mx, (id.y + 0.5) * span - mz).length() > GRASS + 60.0:
			_grass[id].queue_free()
			_grass.erase(id)

# ---------------------------------------------------------------- parts that ride along with the road chunks

func _road_done(k: RouteRoad.Chunk) -> void:
	super(k)
	_parts[k.id] = null
	_job(parts.build.bind(k.id), _part_done.bind(k.id), absi(k.id - station / RouteRoad.LEN) < 3)

func _part_done(p: Parts.Part, id: int) -> void:
	var k: RouteRoad.Chunk = _chunks.get(id)
	if k == null or k.node == null:
		_parts.erase(id)
		return
	p.node = Node3D.new()
	for q in 2:
		var mesh := p.near if q == 0 else p.far
		if mesh.get_surface_count() == 0:
			continue
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		if q == 0:
			mi.visibility_range_end = ROAD_NEAR
		else:
			mi.visibility_range_begin = ROAD_NEAR
			mi.visibility_range_end = PART_FAR
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		p.node.add_child(mi)
	for t: Array in p.texts:
		var l := Label3D.new()
		l.text = t[1]
		l.font_size = 96
		var lines := String(t[1]).count("\n") + 1
		l.pixel_size = float(t[3]) / 70.0 * (0.72 if lines > 1 else 1.0)
		l.line_spacing = -18.0
		l.outline_size = 0
		var c: Color = t[2]
		l.modulate = Color(c.r * t[4], c.g * t[4], c.b * t[4])
		l.transform = t[0]
		l.double_sided = false
		l.visibility_range_end = 320.0 if t[3] > 0.35 else 130.0
		p.node.add_child(l)
	k.node.add_child(p.node)
	if p.has_meta("k"):
		var s: RouteRoad.Chunk = p.get_meta("k")
		p.walls = s.faces
		k.lamps.append_array(s.lamps)
		k.lamp_colors.append_array(s.lamp_colors)
		p.remove_meta("k")
	for i in p.lamps.size():
		k.lamps.append(Transform3D(Basis.IDENTITY, p.lamps[i]))
		k.lamp_colors.append(p.lamp_colors[i])
	_parts[id] = p

## Motels and lettering, two chunks at a time and outside RouteWorld's job limit, so they never hold up the ground.
func _stream_stops(here: int) -> void:
	for q in STOPS_NEAR * 2 + 1:
		if _stops_busy >= 2:
			return
		var id := here + ((q + 1) / 2) * (1 if q % 2 == 1 else -1)
		var p: Parts.Part = _parts.get(id)
		if p == null or p.stops != 0:
			continue
		p.stops = 2
		if not parts.has_stops(id, p):
			continue
		p.stops = 1
		_stops_busy += 1
		_job(parts.build_stops.bind(id, p.names), _stops_done.bind(id, p))
		_busy -= 1

func _stops_done(made: Array, id: int, p: Parts.Part) -> void:
	_busy += 1                     # settles _drain's count for a job that was never in it
	_stops_busy -= 1
	p.stops = 2
	if _parts.get(id) != p or not is_instance_valid(p.node):
		return
	for s: Array in made[0]:
		var n: Node3D
		if s[1].size() == 3:
			n = RoadsideKit.assemble(s[1])
		else:
			n = MeshInstance3D.new()
			n.mesh = s[1][0]
			n.visibility_range_end = 420.0
		n.transform = s[0]
		p.node.add_child(n)
	p.walls = p.walls + made[1]
	if p.body:
		p.body.queue_free()        # rebuilt with the new walls by _stream_parts
		p.body = null

func settled() -> bool:
	return super() and _stops_busy == 0

func _stream_parts() -> void:
	if _tick % 10 != 0:
		return
	var here := station / RouteRoad.LEN
	_stream_stops(here)
	for id: int in _parts.keys():
		var p: Parts.Part = _parts[id]
		if p == null:
			continue
		if not _chunks.has(id):
			if p.body:
				p.body.queue_free()
			_parts.erase(id)
		elif absi(id - here) <= 1 and p.body == null and not p.walls.is_empty():
			p.body = make_body(p.walls, Vector3(_chunks[id].ox, 0, _chunks[id].oz))
			return
		elif absi(id - here) > 2 and p.body:
			p.body.queue_free()
			p.body = null
