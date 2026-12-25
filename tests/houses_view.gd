extends Node3D
## Pictures of the house generator. tools/run.sh gpu res://tests/houses_view.tscn -- --view=sheet|street|hero
##   --region=valley --times=14,18.3,21.5 --out=/abs/prefix [--lod=0] [--seed=1] [--style=ranch] [--cols=8] [--cam=x,y,z,tx,ty,tz]
const Data := preload("res://tests/houses_data.gd")
var args := {}
var cam := Camera3D.new()
var tris := 0
var root: Node3D
var spots := []
static var _seen := {}

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	Game.day_length_min = 0.0
	Game.wetness = float(args.get("wet", "0.05"))
	Game.mode = "valley"
	get_viewport().scaling_3d_mode = Viewport.SCALING_3D_MODE_METALFX_TEMPORAL
	get_viewport().scaling_3d_scale = 0.75
	var atmo: Variant = load("res://src/atmosphere/atmosphere.gd").new()
	add_child(atmo)
	HouseKit.prepare()
	add_child(cam)
	cam.far = 1500.0
	cam.make_current()
	_ground()
	# Several pictures per run, because the queue for the GPU is long: --jobs="view=sheet&region=miami|view=street"
	var base := args.duplicate()
	var jobs: PackedStringArray = args.get("jobs", "x=1").split("|")
	for job in jobs:
		args = base.duplicate()
		for kv: String in job.split("&"):
			args[kv.get_slice("=", 0)] = kv.get_slice("=", 1)
		root = Node3D.new()
		add_child(root)
		match args.get("view", "sheet"):
			"sheet": _sheet()
			"street": _street()
			"hero": _heroes()
		if args.has("tour"):
			await _tour(atmo)
			root.queue_free()
			continue
		if args.has("cam"):
			var c: PackedFloat64Array = args.cam.split_floats(",")
			cam.position = Vector3(c[0], c[1], c[2])
			cam.look_at(Vector3(c[3], c[4], c[5]))
		if args.has("fov"):
			cam.fov = float(args.fov)
		for t: String in args.get("times", "14").split(","):
			Game.time_of_day = float(t)
			atmo.set("lock_weather", true)
			if atmo.has_method("snap"): atmo.snap()
			for k in 22:
				await get_tree().process_frame
			await RenderingServer.frame_post_draw
			var im := get_viewport().get_texture().get_image()
			im.save_png(args.get("out", "/tmp/houses") + "%s_%s.png" % [args.get("tag", ""), t])
		print(args.get("tag", ""), " tris in scene: ", tris, " drawn prims: ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME), " draws: ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
		root.queue_free()
	get_tree().quit()

func _ground() -> void:
	var mi := MeshInstance3D.new()
	var pl := PlaneMesh.new()
	pl.size = Vector2(3000, 3000)
	pl.material = CityMaterials.sidewalk()
	mi.mesh = pl
	mi.position.y = -0.04
	add_child(mi)

func _area(radius: float) -> Dictionary:
	var region: String = args.get("region", "valley")
	var spot: Array = {"valley": [34.1660, -118.4560], "miami": [25.7790, -80.1330]}.get(region, [34.1660, -118.4560])
	if args.has("at"):
		var c: PackedFloat64Array = args.at.split_floats(",")
		spot = [c[0], c[1]]
	var k := "%s %s %s" % [region, spot, radius]
	if not _seen.has(k):
		_seen[k] = Data.load_area("miami" if region == "miami" else "valley", spot[0], spot[1], radius)
	return _seen[k]

## Real footprints lifted out of the map and lined up in rows.
func _sheet() -> void:
	var region: String = args.get("region", "valley")
	var d := _area(float(args.get("radius", "420")))
	var infos := HouseSite.derive(d.buildings, d.roads, region, d.pools)
	var cols := int(args.get("cols", "7"))
	var rows := int(args.get("rows", "4"))
	spots = []
	var pick := []
	var rng := RandomNumberGenerator.new()
	rng.seed = int(args.get("seed", "1"))
	for i in d.buildings.size():
		var a := absf(HouseRoof.area(d.buildings[i].poly))
		if a > float(args.get("amin", "90")) and a < float(args.get("amax", "700")) and d.buildings[i].height < 30.0:
			pick.append([rng.randf(), i])
	pick.sort()
	var b := HouseBatch.new()
	var n := 0
	var pitch := Vector2(float(args.get("px", "34")), float(args.get("pz", "46")))
	for e: Array in pick:
		if n >= cols * rows:
			break
		var src: Dictionary = d.buildings[e[1]]
		var info: Dictionary = infos[e[1]].duplicate()
		var f: Vector2 = info.street
		var ang := f.angle_to(Vector2(0, 1))
		var bb := HousePlan._bounds(src.poly, f, Vector2(f.y, -f.x))
		if bb.size.x > pitch.x - 5.0 or bb.size.y > pitch.y - 9.0:
			continue
		var at := Vector2((n % cols - (cols - 1) * 0.5) * pitch.x, -(n / cols) * pitch.y)
		var move := func(poly: PackedVector2Array) -> PackedVector2Array:
			var o := PackedVector2Array()
			for q in poly:
				o.append((q - f * bb.end.y - Vector2(f.y, -f.x) * bb.get_center().x).rotated(ang) + at)
			return o
		info.street = Vector2(0, 1)
		info.setback = 7.0
		info.left = (pitch.x - bb.size.x) * 0.5 - 0.5
		info.right = info.left
		info.back = minf(info.back, 6.0)
		if region in ["charlotte", "blue_ridge"]:
			info.year = 0
			info.index = n
			info.tract = n / 5
			info.tag = "house"
		if args.has("style"):
			info.style = args.style
			info.index = n
			info.tract = n / 3
		var ps := []
		for q: PackedVector2Array in info.pools:
			ps.append(move.call(q))
		info.pools = ps
		var p := HouseKit.plan(move.call(src.poly), src.height, info, src.id)
		var lod := int(args.get("lod", "0"))
		HouseKit.emit(p, lod, b)
		HouseKit.lot(p, lod, b)
		var l := Label3D.new()
		l.text = "%s %d h%.1f" % [p.get("style", "?"), info.year, src.height]
		l.position = Vector3(at.x, 0.25, at.y + 8.3)
		l.rotation_degrees.x = -50
		l.pixel_size = 0.018
		l.modulate = Color(1, 0.9, 0.3)
		root.add_child(l)
		spots.append([Vector3(at.x - 13.0, 3.6, at.y + 17.0), Vector3(at.x, 1.6, at.y - 3.0), p.get("style", "")])
		n += 1
	tris = b.triangles()
	root.add_child(b.make_nodes())
	var w := cols * pitch.x
	cam.fov = 38
	cam.position = Vector3(0, w * 0.30, w * 0.62)
	cam.look_at(Vector3(0, 0, -rows * pitch.y * 0.36))

func _street() -> void:
	var region: String = args.get("region", "valley")
	var d := _area(float(args.get("radius", "260")))
	var infos := HouseSite.derive(d.buildings, d.roads, region, d.pools)
	var near := HouseBatch.new()
	var far := HouseBatch.new()
	var t0 := Time.get_ticks_usec()
	for i in d.buildings.size():
		var p := HouseKit.plan(d.buildings[i].poly, d.buildings[i].height, infos[i], d.buildings[i].id)
		var lod := int(args.get("lod", "0"))
		if args.has("mix"): # Levels as a world streams them, seen from the middle.
			var away: float = d.buildings[i].poly[0].length()
			lod = 0 if away < 90.0 else (1 if away < 350.0 else 2)
		HouseKit.emit(p, lod, near if lod == 0 else far)
		HouseKit.lot(p, lod, near if lod == 0 else far)
	print("houses ", d.buildings.size(), " us each ", (Time.get_ticks_usec() - t0) / d.buildings.size())
	tris = near.triangles() + far.triangles()
	print("near tris ", near.triangles(), " far tris ", far.triangles())
	root.add_child(near.make_nodes())
	root.add_child(far.make_nodes())
	var road := HouseBatch.Surf.new()
	var walk := HouseBatch.Surf.new()
	for r: Dictionary in d.roads:
		var s := 0.0
		for i in r.points.size() - 1:
			var a: Vector2 = r.points[i]
			var e: Vector2 = r.points[i + 1]
			var l := a.distance_to(e)
			if l < 0.1:
				continue
			var o := (e - a).orthogonal() / l
			for k: Array in [[r.half, 0.01, road], [r.half + 2.4, -0.01, walk]]:
				var w: Vector2 = o * k[0]
				var y: float = k[1] + (0.0 if k[2] == road else 0.0)
				k[2].quad_uv(Vector3(a.x + w.x, y, a.y + w.y), Vector3(a.x - w.x, y, a.y - w.y), Vector3(e.x - w.x, y, e.y - w.y), Vector3(e.x + w.x, y, e.y + w.y), Vector3.UP, Color(0, 0, 0, 1), Vector2(-k[0], s), Vector2(k[0], s), Vector2(k[0], s + l), Vector2(-k[0], s + l), Vector2(k[0], 2))
				k[2].quad_uv(Vector3(a.x - w.x, y, a.y - w.y), Vector3(a.x + w.x, y, a.y + w.y), Vector3(e.x + w.x, y, e.y + w.y), Vector3(e.x - w.x, y, e.y - w.y), Vector3.UP, Color(0, 0, 0, 1), Vector2(k[0], s), Vector2(-k[0], s), Vector2(-k[0], s + l), Vector2(k[0], s + l), Vector2(k[0], 2))
			s += l
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, road.arrays())
	m.surface_set_material(0, CityMaterials.road())
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, walk.arrays())
	m.surface_set_material(1, CityMaterials.sidewalk())
	var mi := MeshInstance3D.new()
	mi.mesh = m
	root.add_child(mi)
	# Stand in the right-hand lane of the residential street nearest the middle.
	var a := Vector2.ZERO
	var dir := Vector2.RIGHT
	var bd := 1e9
	for r: Dictionary in d.roads:
		if r.half > 5.5:
			continue
		for i in r.points.size() - 1:
			var q := Geometry2D.get_closest_point_to_segment(Vector2.ZERO, r.points[i], r.points[i + 1])
			if q.length() < bd:
				bd = q.length()
				a = q
				dir = (r.points[i + 1] - r.points[i]).normalized()
	if args.has("back"):
		dir = -dir
	a += dir * float(args.get("fwd", "0"))
	var side := Vector2(-dir.y, dir.x) * 1.8
	cam.fov = float(args.get("fov", "62"))
	cam.position = Vector3(a.x + side.x, 1.5, a.y + side.y)
	var yaw := deg_to_rad(float(args.get("yaw", "14")))
	var ld := dir.rotated(yaw)
	cam.look_at(cam.position + Vector3(ld.x, 0.02, ld.y))
	if args.has("high"):
		cam.position += Vector3(-dir.x * 30.0, float(args.high), -dir.y * 30.0)
		cam.look_at(Vector3(a.x + dir.x * 40.0, 0, a.y + dir.y * 40.0))

func _heroes() -> void:
	var ids: Array = args.get("ids", "").split(",") if args.has("ids") else HouseHeroes.LIST.keys()
	var b := HouseBatch.new()
	var x := 0.0
	spots = []
	var lod := int(args.get("lod", "0"))
	for id: String in ids:
		var h: Dictionary = HouseHeroes.LIST[id]
		x += h.lot_w * 0.5
		var before := b.triangles()
		var t0 := Time.get_ticks_usec()
		HouseKit.hero(id, lod, b, HouseKit.hero_xform(id, Vector2(x, 0), 0.0, Vector2(0, 1)))
		print("hero ", id, " tris ", b.triangles() - before, " us ", Time.get_ticks_usec() - t0)
		var d: float = maxf(h.w * 1.02, 15.0)
		var dir := float(args.get("dir", "-1"))
		spots.append([Vector3(x + dir * d * 0.55, 2.4 + h.w * 0.07, d * 0.85 - h.setback * 0.6), Vector3(x, 2.2, -h.setback - 1.0), id])
		x += h.lot_w * 0.5 + 1.0
	tris = b.triangles()
	root.add_child(b.make_nodes())
	if true:
		cam.fov = 40
		cam.position = Vector3(x * 0.5, 9.0, x * 0.78)
		cam.look_at(Vector3(x * 0.5, 2.0, -8))

## One close picture of every subject, tiled into contact sheets.
func _tour(atmo: Variant) -> void:
	var cols := int(args.get("tcols", "4"))
	var size := Vector2i(576, 360)
	cam.fov = 48
	for t: String in args.get("times", "14").split(","):
		Game.time_of_day = float(t)
		if atmo.has_method("snap"): atmo.snap()
		var sheet := Image.create_empty(size.x * cols, size.y * ceili(float(spots.size()) / cols), false, Image.FORMAT_RGB8)
		for i in spots.size():
			cam.position = spots[i][0]
			cam.look_at(spots[i][1])
			for k in 9:
				await get_tree().process_frame
			await RenderingServer.frame_post_draw
			var im := get_viewport().get_texture().get_image()
			im.convert(Image.FORMAT_RGB8)
			im.resize(size.x, size.y, Image.INTERPOLATE_LANCZOS)
			sheet.blit_rect(im, Rect2i(Vector2i.ZERO, size), Vector2i(i % cols, i / cols) * size)
		sheet.save_png(args.get("out", "/tmp/houses") + "%s_%s.png" % [args.get("tag", ""), t])
	print(args.get("tag", ""), " ", spots.map(func(s: Array) -> String: return s[2]))
