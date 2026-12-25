extends Node3D
## The song sign from the driver's seat, with a stand-in music node.
## tools/run.sh cpu res://tests/signs_song.tscn -- --world=loop --speed=60        checks timing for every title
## tools/run.sh gpu res://tests/signs_song.tscn -- --world=highway --speed=150 --time=22 --dir=/abs --songs=0,3   also takes pictures
## Worlds: loop (tests/loop_world.gd), highway (long, three lanes a side), street (kerb, walls), none (no lanes), parked.
class FakeMusic extends Node:
	signal song_changed(title: String, artist: String)
	var tint := Color(1.0, 0.15, 0.6)
class Highway extends DriveWorld:
	var lanes: Array[Lane] = []
	var each := 3
	var wide := 3.7
	var straight := false
	func _ready() -> void:
		var body := StaticBody3D.new()
		var shape := CollisionShape3D.new()
		shape.shape = WorldBoundaryShape3D.new()
		body.add_child(shape)
		add_child(body)
		var mid := PackedVector3Array()
		for i in 1400:
			mid.append(Vector3(0.0 if straight else 90.0 * (1.0 - cos(i * 5.0 / 900.0)), 0, 40.0 - i * 5.0))
		var id := 0
		for side: float in [1.0, -1.0]:
			for k in each:
				var l := Lane.new()
				l.id = id
				l.width = wide
				l.left = id - 1 if k > 0 else -1
				l.right = id + 1 if k < each - 1 else -1
				var off := (3.0 if each > 1 else 0.0) + (k + 0.5) * wide
				for i in range(0, 1400, 4):
					var d := (mid[mini(i + 1, 1399)] - mid[maxi(i - 1, 0)]).normalized()
					l.points.append(mid[i] + d.cross(Vector3.UP) * off * side)
				if side < 0.0:
					l.points.reverse()
				lanes.append(l)
				id += 1
	func get_lanes(_n: Vector3, _r: float) -> Array[Lane]: return lanes
	func get_spawn() -> Transform3D: return Transform3D(Basis.IDENTITY, lanes[mini(1, each - 1)].points[2])

const SONGS := [["Lose It", "Nobody Special", Color("ff2a7f")], ["Visages - Idéal Mental", "Lorien Testard", Color("ff8a2a")], ["夜に駆ける", "よるのひと", Color("2ab8ff")],
	["The Long Way Home Through Someone Else's Summer (feat. The Night Swimmers) [2011 Remaster]", "The Very Long Named Orchestra of Lower Saxony", Color("9a4aff")],
	["Señorita del Mar Café", "Björk Ångström", Color("30ff9a")], ["Interstate Love Affair", "Coastal Drive", Color("ff3030")]]
var args := {}
var lost := []
var kept := []

func reset_car() -> void: pass

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	for a in ["auto", "throttle", "brake", "steer_left", "steer_right", "handbrake", "camera", "look_left", "look_right", "look_up", "look_down"]:
		if not InputMap.has_action(a):
			InputMap.add_action(a)
	var shots: bool = DisplayServer.get_name() != "headless"
	Game.day_length_min = 0.0
	Game.wetness = 0.6
	Game.time_of_day = float(args.get("time", "22"))
	var speed := float(args.get("speed", "60")) / 3.6
	var kind: String = args.get("world", "loop")
	match kind:
		"loop": Game.world = load("res://tests/loop_world.gd").new()
		"none": Game.world = load("res://src/worlds/drive_world.gd").new()
		_:
			Game.world = Highway.new()
			if kind != "highway":
				Game.world.each = 1
				Game.world.wide = 3.5
				Game.world.straight = true
	add_child(Game.world)
	if kind == "street":
		Game.mode = "city"
	for l in Game.world.get_lanes(Vector3.ZERO, 1e6):
		l.speed = speed / Autopilot.EASE
	if shots:
		_scenery(kind)
	elif kind == "street":
		_walls(null)
	var car := Car.new()
	if shots:
		car.add_child(CarVisual.new())
	add_child(car)
	Game.car = car
	car.place(Game.world.get_spawn())
	var ap := Autopilot.new()
	ap.name = "autopilot"
	add_child(ap)
	if kind != "parked" and kind != "none":
		ap.set_active(true)
		car.linear_velocity = -car.global_basis.z * speed
	var music := FakeMusic.new()
	music.name = "music"
	add_child(music)
	var sign: Node = load("res://src/signs/song_sign.gd").new()
	sign.name = "song_sign"
	sign.inline = not shots
	add_child(sign)
	sign.unplaced.connect(func(t: String, _a: String) -> void: lost.append(t))
	if shots:
		var cam := ChaseCamera.new()
		cam.car = car
		add_child(cam)
		cam.make_current()
	for i in 240 if kind != "none" else 60:
		await get_tree().physics_frame
	var pick := []
	for s: String in args.get("songs", "0,1,2,3,4,5").split(","):
		pick.append(int(s))
	for n: int in pick:
		var song: Array = SONGS[n]
		music.tint = song[2]
		lost.clear()
		if kind != "loop" and kind != "none":
			car.place(Game.world.get_spawn())
			ap._forget()
			if kind != "parked":
				car.linear_velocity = -car.global_basis.z * speed
			for i in 40:
				await get_tree().physics_frame
		var t0 := Time.get_ticks_usec()
		music.song_changed.emit(song[0], song[1])
		var t := 0.0
		var lit := -1.0
		var most := 0.0
		var near := 0
		var info := ""
		while t < 30.0:
			await get_tree().process_frame
			t += get_process_delta_time()
			most = maxf(most, sign.read)
			if sign._root:
				var d: float = sign._root.global_position.distance_to(car.global_position)
				if info == "":
					info = "form %d, em %.1f, board %s, up after %.1fs at %.0f m, " % [sign.form, sign.em, str((sign._half * 2.0).snapped(Vector2(0.1, 0.1))), t, d]
				if lit < 0.0 and sign._power > 0.8:
					lit = d
				var marks: Array = [sign.em * 50.0, sign.em * 30.0, sign.em * 15.0]
				if shots and near < 3 and sign._power > 0.95 and d < marks[near] and sign._behind == 0.0 and (sign._root.global_position - car.global_position).normalized().dot(-car.global_basis.z) > 0.88:
					RenderingServer.force_draw()   # An occluded window never emits frame_post_draw.
					kept.append([get_viewport().get_texture().get_image(), "%s/song_%s%d_t%s_%d_%d.png" % [args.get("dir", "/tmp"), kind, int(speed * 3.6), args.get("time", "22"), n, near]])
					near += 1
			elif t > 6.0 or lost.size():
				break
			if sign._behind > 0.5:
				break
		var state := "told %s root %s age %.1f" % [sign._told, sign._root != null, sign._age]
		print("SONG %-28s v %3.0f km/h: %slit at %.0f m, readable %.1f s, card %s, %s" % [song[0].left(28), car.speed * 3.6, info, lit, most, lost.size(), state])
		sign._clear()
		for i in 30:
			await get_tree().process_frame
	print("SEARCH worst %.2f ms on the main thread" % (sign.stat_us / 1000.0))
	for k: Array in kept:
		k[0].save_png(k[1])
	get_tree().quit()

func _scenery(kind: String) -> void:
	var atmo: Node = load("res://src/atmosphere/atmosphere.gd").new()
	add_child(atmo)
	atmo.set("lock_weather", true)
	atmo.snap()
	get_window().size = Vector2i(1728, 1117)
	get_viewport().scaling_3d_mode = Viewport.SCALING_3D_MODE_METALFX_TEMPORAL
	get_viewport().scaling_3d_scale = 0.6
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(9000, 9000)
	pm.material = CityMaterials.terrain()
	ground.mesh = pm
	ground.position.y = -0.12
	Game.world.add_child(ground)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_material(CityMaterials.road())
	var ribbons := []
	for l in Game.world.get_lanes(Vector3.ZERO, 1e6):
		ribbons.append(l)
	for l: Lane in ribbons:
		var run := 0.0
		for i in l.points.size() - 1:
			var a := l.points[i]
			var b := l.points[i + 1]
			var r := (b - a).cross(Vector3.UP).normalized() * (l.width * 0.5 + 0.02)
			var s := a.distance_to(b)
			for q: Array in [[a - r, -1, 0], [b + r, 1, 1], [a + r, 1, 0], [a - r, -1, 0], [b - r, -1, 1], [b + r, 1, 1]]:
				st.set_normal(Vector3.UP)
				st.set_color(Color(1, 0, 0))
				st.set_uv(Vector2(q[1] * l.width * 0.5, run + q[2] * s))
				st.set_uv2(Vector2(l.width * 0.5, 1))
				st.add_vertex(q[0])
			run += s
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	Game.world.add_child(mi)
	if kind == "street":
		_walls(CityMaterials.facade())

func _walls(mat: Material) -> void:
	for side: float in [-1.0, 1.0]:
		var b := StaticBody3D.new()
		var s := CollisionShape3D.new()
		s.shape = BoxShape3D.new()
		s.shape.size = Vector3(12, 26, 4000)
		b.position = Vector3(side * (3.5 + 4.5 + 6.0), 13, -1900)
		b.add_child(s)
		Game.world.add_child(b)
		if mat:
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			st.set_material(mat)
			for i in 160:
				var x := side * 8.0
				var z0 := 60.0 - i * 24.0
				var h := 14.0 + 11.0 * fposmod(i * 0.618, 1.0)
				var q := [[Vector3(x, 0, z0), Vector2(0, 0)], [Vector3(x, 0, z0 - 24), Vector2(24, 0)], [Vector3(x, h, z0 - 24), Vector2(24, h)], [Vector3(x, h, z0), Vector2(0, h)]]
				for k: int in ([0, 2, 1, 0, 3, 2] if side < 0.0 else [0, 1, 2, 0, 2, 3]):
					st.set_normal(Vector3(-side, 0, 0))
					st.set_color(Color(0.5, 0.36, 0.3, fposmod(i * 0.37, 1.0)))
					st.set_uv(q[k][1])
					st.set_uv2(Vector2(h, 0))
					st.add_vertex(q[k][0])
			var mi := MeshInstance3D.new()
			mi.mesh = st.commit()
			Game.world.add_child(mi)
