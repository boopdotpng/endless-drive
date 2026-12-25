extends Node3D
## Contact sheets and skyline line-ups for src/landmarks/nyc.
## tools/run.sh gpu res://tests/landmarks_nyc.tscn -- --dir=/abs --ids=a,b --lod=0 --times=noon,dusk,night [--tag=x]
##   one row per id: columns are the times (three-quarter view), then the street view and the crown at night.
## ... -- --dir=/abs --sky=brooklyn,queens,jersey,harbour --times=night    line-ups from the real viewpoints, LOD 2
## tools/run.sh cpu res://tests/landmarks_nyc.tscn -- --check               build everything headless, print costs
const TIME := {"noon": 12.5, "dusk": 18.75, "night": 22.5}
const VIEWS := { # camera lat, lon, y, look-at lat, lon, y, fov
	"brooklyn": [40.70525, -73.99565, 47.3, 40.7093, -74.0065, 95.0, 58.0],
	"queens": [40.7465, -73.9575, 9.0, 40.7510, -73.9790, 110.0, 38.0],
	"far": [40.7300, -73.9200, 40.0, 40.7420, -73.9900, 130.0, 42.0],
	"jersey": [40.7520, -74.0230, 40.0, 40.7530, -73.9850, 100.0, 46.0],
	"harbour": [40.6950, -74.0420, 5.0, 40.7105, -74.0110, 150.0, 30.0],
	"battery": [40.7010, -74.0165, 6.0, 40.6900, -74.0440, 40.0, 24.0],
	"square": [40.75835, -73.98515, 10.5, 40.7562, -73.98655, 34.0, 68.0],
	"duffy": [40.7575, -73.98585, 10.5, 40.75968, -73.98465, 34.0, 65.0],
	"bb": [40.7020, -73.9930, 5.0, 40.7060, -73.9975, 50.0, 50.0],
	"bbroad": [40.70455, -73.99482, 38.5, 40.7075, -73.99885, 58.0, 62.0],
	"mb": [40.7040, -73.9945, 5.0, 40.7072, -73.9905, 55.0, 60.0],
	"wb": [40.7105, -73.9765, 5.0, 40.7135, -73.9720, 60.0, 70.0],
	"qb": [40.7535, -73.9605, 5.0, 40.7575, -73.9560, 55.0, 60.0],
	"gwb": [40.8445, -73.9475, 6.0, 40.8508, -73.9520, 85.0, 62.0],
	"liberty": [40.6876, -74.0423, 14.0, 40.68924, -74.04454, 48.0, 32.0],
	"nj": [40.7480, -74.0110, 8.0, 40.7440, -74.0300, 30.0, 50.0],
	"wtc": [40.7072, -74.0170, 14.0, 40.7117, -74.0130, 190.0, 75.0],
	"deuce": [40.75655, -73.98785, 13.5, 40.75735, -73.98985, 24.0, 65.0],
	"el": [40.81235, -73.96065, 13.0, 40.8158, -73.9584, 20.0, 60.0],
	"met": [40.77865, -73.96205, 32.0, 40.77935, -73.96300, 40.0, 60.0],
	"cpw": [40.7790, -73.9690, 18.0, 40.7800, -73.9770, 40.0, 75.0],
}
var args := {}
var cam := Camera3D.new()
var atmo: Node
var N: Script = load("res://src/landmarks/nyc/nyc_landmarks.gd")

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	if args.has("check"):
		_check()
		get_tree().quit()
		return
	Game.day_length_min = 0.0
	get_window().size = Vector2i(1280, 960)
	get_viewport().msaa_3d = Viewport.MSAA_2X
	cam.far = 40000.0
	cam.near = 0.5
	add_child(cam)
	cam.make_current()
	atmo = load("res://src/atmosphere/atmosphere.gd").new()
	atmo.name = "atmosphere"
	add_child(atmo)
	atmo.set("weather_locked", true)
	var floor_ := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(60000, 60000)
	floor_.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.09, 0.10, 0.11)
	gm.roughness = 0.35
	floor_.material_override = gm
	floor_.position.y = -0.3
	add_child(floor_)
	if args.has("sky"):
		await _sky()
	else:
		await _sheets()
	get_tree().quit()

func _time(t: String) -> void:
	Game.time_of_day = TIME[t]
	Game.wetness = 0.3
	Game.rain = 0.0
	atmo.snap()

func _grab(w: int, h: int, frames := 6) -> Image:
	for i in frames:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	img.resize(w, h, Image.INTERPOLATE_LANCZOS)
	return img

func _sheets() -> void:
	atmo.env.fog_enabled = false
	var times: PackedStringArray = args.get("times", "noon,dusk,night").split(",")
	var ids: PackedStringArray = args.ids.split(",")
	var lod := int(args.get("lod", "0"))
	var cw := 480
	var ch := 540
	get_window().size = Vector2i(960, 1080)
	var sheet := Image.create_empty(cw * (times.size() + 2), ch * ids.size(), false, Image.FORMAT_RGB8)
	for r in ids.size():
		var mi := MeshInstance3D.new()
		mi.mesh = N.mesh(ids[r], lod)
		add_child(mi)
		var bb := mi.mesh.get_aabb()
		# Scale reference: a 1.8 m figure and a 100 m rod with 10 m marks.
		var ref := MeshInstance3D.new()
		var man := BoxMesh.new()
		man.size = Vector3(0.5, 1.8, 0.3)
		ref.mesh = man
		add_child(ref)
		ref.position = Vector3(bb.end.x + 2.0, 0.9, bb.end.z + 3.0)
		var rods: Array[Node] = []
		for i in 10:
			var b := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(1, 10, 1)
			b.mesh = bm
			var mt := StandardMaterial3D.new()
			mt.albedo_color = Color.WHITE if i % 2 else Color.RED
			b.material_override = mt
			b.position = Vector3(bb.end.x + 12, 5 + i * 10, bb.end.z)
			if i * 10 < bb.end.y * 1.2 + 10:
				add_child(b)
				rods.append(b)
		cam.fov = 38.0
		var yaw := deg_to_rad(float(args.get("yaw", "32")))
		var c := Vector3(bb.get_center().x, bb.end.y * 0.47, bb.get_center().z)
		var size := maxf(bb.end.y * 1.08, maxf(bb.size.x, bb.size.z) * 1.05)
		var dist := size / (2.0 * tan(deg_to_rad(19.0)))
		for i in times.size():
			_time(times[i])
			cam.look_at_from_position(c + Vector3(sin(yaw), 0.10, cos(yaw)) * dist, c)
			sheet.blit_rect(await _grab(cw, ch, 14 if i == 0 else 8), Rect2i(0, 0, cw, ch), Vector2i(i * cw, r * ch))
		_time("night")
		cam.fov = 65.0
		cam.look_at_from_position(Vector3(bb.end.x * 0.4 + 14, 1.7, bb.end.z + 26), Vector3(0, 14, bb.end.z * 0.6))
		sheet.blit_rect(await _grab(cw, ch), Rect2i(0, 0, cw, ch), Vector2i(times.size() * cw, r * ch))
		_time(args.get("crown", "dusk"))
		cam.fov = 30.0
		var top := bb.end.y
		var cr: float = float(args.get("cy", str(top * 0.84)))
		var cs: float = float(args.get("cs", str(maxf(top * 0.36, 14.0))))
		cam.look_at_from_position(Vector3(sin(yaw), 0.05, cos(yaw)) * cs / 0.5359 + Vector3(0, cr, 0), Vector3(0, cr, 0))
		sheet.blit_rect(await _grab(cw, ch), Rect2i(0, 0, cw, ch), Vector2i((times.size() + 1) * cw, r * ch))
		mi.queue_free()
		ref.queue_free()
		for b in rods:
			b.queue_free()
	sheet.save_png("%s/sheet_%s.png" % [args.dir, args.get("tag", ids[0])])

func _sky() -> void:
	# Grey boxes stand in for the generic city so that landmarks are judged among neighbours.
	var nodes := []
	for e: Dictionary in N.ENTRIES:
		var mi := MeshInstance3D.new()
		mi.transform = N.xform(e, 0.0 if N.at_water(e) else 11.0)
		add_child(mi)
		nodes.append([e, mi])
	if FileAccess.file_exists("/tmp/nyc_boxes.json"):
		var bx: Array = JSON.parse_string(FileAccess.get_file_as_string("/tmp/nyc_boxes.json"))
		var K: Script = load("res://src/landmarks/nyc/lm_mesh.gd")
		var m: RefCounted = K.new()
		m.lod = 2
		for i in bx.size():
			var b: Array = bx[i]
			m.seed = fposmod(i * 0.6180, 0.98)
			var t := fposmod(i * 0.377, 1.0)
			m.tint = Color(0.45 + 0.25 * t, 0.38 + 0.25 * t, 0.32 + 0.25 * t)
			m.xf = Transform3D(Basis(Vector3.UP, -float(b[4])), Vector3(b[0], 8, b[1]))
			m.prism(K.rect(b[2], b[3]), -4, b[5], ["office30", "ribbon", "hotel", "precast"][i % 4] if b[5] > 45.0 else "brick_apt")
		var g := MeshInstance3D.new()
		g.mesh = N.commit(m.arrays())
		add_child(g)
	var K2: Script = load("res://src/landmarks/nyc/lm_mesh.gd")
	var Br: Script = load("res://src/landmarks/nyc/bridges.gd")
	var keys := {"brooklyn_bridge": "brooklyn", "manhattan_bridge": "manhattan", "williamsburg_bridge": "williamsburg", "queensboro_bridge": "queensboro", "gw_bridge": "gwb"}
	for id: String in keys:
		var m2: RefCounted = K2.new()
		m2.tint = Color(0.2, 0.2, 0.2)
		var dk: Array = Br.DECK[keys[id]]
		for l: Vector2 in Br.LANES[keys[id]]:
			for i in dk.size() - 1:
				m2.bar(Vector3(l.x, dk[i].y - 0.4, -dk[i].x), Vector3(l.x, dk[i + 1].y - 0.4, -dk[i + 1].x), l.y * 2.0, "stone", 0.8)
		var g2 := MeshInstance3D.new()
		g2.mesh = N.commit(m2.arrays())
		g2.transform = N.xform(N.entry(id), 0.0)
		add_child(g2)
	var cache := {}
	for q: Dictionary in N.placements():
		if not cache.has(q.id):
			cache[q.id] = N.mesh(q.id, 1)
		var mi := MeshInstance3D.new()
		mi.mesh = cache[q.id]
		mi.transform = Transform3D(Basis(Vector3.UP, -deg_to_rad(q.heading)), Vector3(q.x, 8.5 + q.y, q.z))
		add_child(mi)
	for v: String in args.sky.split(","):
		var q: Array = VIEWS[v]
		var a: Vector2 = N.map_pos(q[0], q[1])
		var b: Vector2 = N.map_pos(q[3], q[4])
		cam.fov = q[6]
		cam.look_at_from_position(Vector3(a.x, q[2], a.y), Vector3(b.x, q[5], b.y))
		get_window().size = Vector2i(1728, 900)
		for q2: Array in nodes:
			var d: float = q2[1].position.distance_to(cam.position)
			if q2[0].mod == "Bridges":
				d -= 900.0
			q2[1].mesh = N.mesh(q2[0].id, 0 if d < N.LOD_NEAR else (1 if d < N.LOD_MID else 2))
		for t: String in args.get("times", "night").split(","):
			_time(t)
			var img := await _grab(1728, 900, 14)
			img.save_png("%s/sky_%s_%s.png" % [args.dir, v, t])

func _check() -> void:
	var ids: Array = N.ENTRIES.map(func(e): return e.id) + N.part_ids()
	for id: String in ids:
		var s := "%-20s" % id
		for lod in 3:
			var t0 := Time.get_ticks_usec()
			var a: Dictionary = N.build(id, lod)
			var ms := (Time.get_ticks_usec() - t0) / 1000.0
			var bad := 0
			for k in a:
				for v: Vector3 in a[k][Mesh.ARRAY_VERTEX]:
					if not v.is_finite():
						bad += 1
				for v: Vector3 in a[k][Mesh.ARRAY_NORMAL]:
					if absf(v.length() - 1.0) > 0.05:
						bad += 1
			s += " | lod%d %6d tri %5.1f ms%s" % [lod, N.triangles(a), ms, "  BAD %d" % bad if bad else ""]
		print(s)
