extends Node3D
## Watch-mode camera on a circuit with walls, blocks and a covered stretch.
## Headless check:  tools/run.sh cpu res://tests/cinema.tscn [-- --minutes=4 --car=ID --trace --nomusic --seed=N]
## Contact sheet:   tools/run.sh gpu --fixed-fps 30 res://tests/cinema.tscn -- --sheet=/abs/dir --shots=lead,dolly [--time=21 --wet=0.7]
## Cost:            tools/run.sh cpu res://tests/cinema.tscn -- --cost
class Music extends Node:
	var playing := true
	var connected := true
	var bands := PackedFloat32Array()
	var beat := 0.0
	var gap := 60.0 / 118.0
	var t := 0.0
	var n := 0
	var last := -9.0
	func _init() -> void:
		bands.resize(16)
	func _process(dt: float) -> void:
		t += dt
		beat *= exp(-dt * 6.0)
		if t >= gap * (n + 1):
			n += 1
			beat = 1.0
			last = t
		for i in 16:
			bands[i] = 0.35 + (0.5 * beat * (1.0 if n % 4 == 1 else 0.6) if i < 4 else 0.0)

## Runs after the camera each frame, so checks see what is drawn.
class After extends Node:
	signal tick
	func _init() -> void:
		process_priority = 1000
	func _process(_dt: float) -> void:
		tick.emit()

## Stands in for the song sign: wants to be seen for 6 s of every 30.
class Sign extends Node:
	var t := 0.0
	func _process(dt: float) -> void:
		t += dt
	func wants_view() -> bool:
		return fmod(t, 30.0) > 24.0

var args := {}
var after := After.new()
var camera: ChaseCamera
var cinema: Node
var music: Music
var ap: Autopilot
var resets := 0

func reset_car() -> void:
	resets += 1
	Game.car.place(Game.world.get_spawn())
	Game.car_reset.emit()

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	seed(int(args.get("seed", "1")))
	Game.day_length_min = 0.0
	Game.time_of_day = float(args.get("time", "21"))
	Game.wetness = float(args.get("wet", "0.5"))
	for a in ["auto", "throttle", "brake", "steer_left", "steer_right", "handbrake", "camera", "look_left", "look_right", "look_up", "look_down"]:
		InputMap.add_action(a)
	Game.world = load("res://tests/loop_world.gd").new()
	add_child(Game.world)
	_dress()
	var car := Car.new()
	car.apply_spec(CarSpec.find(args.get("car", "supra")))
	car.add_child(CarVisual.new())
	add_child(car)
	Game.car = car
	car.place(Game.world.get_spawn())
	camera = ChaseCamera.new()
	camera.car = car
	add_child(camera)
	camera.make_current()
	if args.has("sheet") and ResourceLoader.exists("res://src/atmosphere/atmosphere.gd"):
		var at: Node = load("res://src/atmosphere/atmosphere.gd").new()
		at.name = "atmosphere"
		add_child(at)
	music = Music.new()
	music.name = "music"
	music.playing = not args.has("nomusic")
	add_child(music)
	if args.has("sign"):
		var sg := Sign.new()
		sg.name = "song_sign"
		add_child(sg)
	ap = Autopilot.new()
	ap.name = "autopilot"
	add_child(ap)
	cinema = load("res://src/car/cinema/cinema.gd").new()
	cinema.name = "cinema"
	cinema.keep_log = true
	add_child(cinema)
	cinema._rng.seed = int(args.get("seed", "1"))
	add_child(after)
	ap.set_active(true)
	if args.has("sheet"):
		await _sheet()
	elif args.has("cost"):
		await _cost()
	else:
		await _check()
	get_tree().quit()

# --- a street around the circuit ---

func _dress() -> void:
	var lanes: Array = Game.world.lanes
	var a: PackedVector3Array = lanes[0].points
	var b: PackedVector3Array = lanes[1].points
	var n := a.size()
	var mid := PackedVector3Array()
	for i: int in n:
		mid.append((a[i] + b[i]) * 0.5)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i: int in n:
		var i2 := (i + 1) % n
		var e: Array[Vector3] = []
		for j: int in [i, i2]:
			var r := (mid[(j + 1) % n] - mid[j - 1]).normalized().cross(Vector3.UP)
			e.append(mid[j] - r * 5.0 + Vector3.UP * 0.02)
			e.append(mid[j] + r * 5.0 + Vector3.UP * 0.02)
		for k: Array in [[0, -5.0, 0], [2, -5.0, 2], [1, 5.0, 0], [1, 5.0, 0], [2, -5.0, 2], [3, 5.0, 2]]:
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(k[1], i * 2.0 + k[2]))
			st.set_uv2(Vector2(5.0, 2))
			st.set_color(Color(1, 0, 0))
			st.add_vertex(e[k[0]])
	st.set_material(CityMaterials.road())
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	add_child(mi)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	var walk := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(1600, 1600)
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.05, 0.05, 0.055)
	gm.roughness = 0.5
	pm.material = gm
	walk.mesh = pm
	add_child(walk)
	var hues := [Color(1, 0.1, 0.55), Color(0.05, 0.8, 1), Color(1, 0.45, 0.05), Color(0.5, 0.15, 1)]
	for i in range(0, n, 11):
		for s: float in [-1.0, 1.0]:
			if rng.randf() < 0.3:
				continue
			var r := (mid[(i + 1) % n] - mid[i - 1]).normalized().cross(Vector3.UP)
			var w := rng.randf_range(8, 16)
			var c := mid[i] + r * s * (rng.randf_range(9, 20) + w * 0.5)
			var clear := true
			for p in mid:
				clear = clear and Vector2(p.x - c.x, p.z - c.z).length() > w * 0.5 + 8.0
			if clear:
				_block(c, Vector3(w, rng.randf_range(6, 60), w * 0.9), atan2(r.x, r.z) + PI * 0.5, hues[rng.randi() % 4])
	# A covered stretch on the first long straight: walls and a lid.
	for i in range(26, 48, 2):
		var f := (mid[i + 1] - mid[i - 1]).normalized()
		var r := f.cross(Vector3.UP)
		var yaw := atan2(r.x, r.z) + PI * 0.5
		_block(mid[i] + r * 6.4, Vector3(0.6, 6.4, 4.2), yaw, Color(1, 0.6, 0.2), false)
		_block(mid[i] - r * 6.4, Vector3(0.6, 6.4, 4.2), yaw, Color(1, 0.6, 0.2), false)
		_block(mid[i] + Vector3.UP * 6.4, Vector3(13.4, 0.6, 4.2), yaw, Color(1, 0.6, 0.2), i % 4 == 0)

func _block(c: Vector3, size: Vector3, yaw: float, hue: Color, sign := true) -> void:
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	body.add_child(cs)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.16, 0.16, 0.19)
	m.roughness = 0.6
	bm.material = m
	mi.mesh = bm
	body.add_child(mi)
	if sign:
		var g := MeshInstance3D.new()
		var gb := BoxMesh.new()
		gb.size = Vector3(size.x * 0.7, 0.35, size.z + 0.3) if size.y > 1.0 else Vector3(7, 0.12, 0.3)
		gb.material = CityMaterials.neon(hue, 4.0)
		g.mesh = gb
		g.position.y = -size.y * 0.5 + 4.0 if size.y > 1.0 else -0.4
		body.add_child(g)
	body.position = c + Vector3.UP * size.y * 0.5
	body.rotation.y = yaw
	add_child(body)

# --- checks ---

func _seen(cam: Camera3D, p: Vector3) -> bool:
	var q := cam.global_transform.affine_inverse() * p
	var h := tan(deg_to_rad(cam.fov) * 0.5)
	return q.z < 0.0 and absf(q.y / q.z) < h and absf(q.x / q.z) < h * 1.6

func _check() -> void:
	var minutes := float(args.get("minutes", "4"))
	var n := int(minutes * 7200)
	var cam: Camera3D = cinema.cam
	var space := get_world_3d().direct_space_state
	var sign_n := 0
	var sign_ok := 0
	var out := 0
	var hid := 0
	var both := 0
	var counted := 0
	var worst_hide := 0
	var run := 0
	var low := 0
	var jumps := 0
	var spins := 0
	var cuts := 0
	var prev := cam.global_transform
	var prev_car := Game.car.global_position
	var prev_v := Vector3.ZERO
	var by := {}
	var late := PackedFloat32Array()
	var beats_ok := 0
	var why := {}
	for i: int in n:
		await after.tick
		if i == n / 2:
			# Recentre the scene as main.gd does.
			await get_tree().physics_frame
			var o := Vector3(37, 0, -21)
			for c in get_children():
				if c is Node3D and c != cinema and c != camera:
					c.position += o
			Game.car.reset_physics_interpolation()
			camera.global_position += o
			for l in Game.world.lanes:
				for j in l.points.size():
					l.points[j] += o
			Game.origin_shifted.emit(o)
			prev.origin += o
			prev_car += o
			await after.tick
		var id: String = cinema.shot
		if args.has("sign") and get_node("song_sign").wants_view() and ap.state == 0:
			sign_n += 1
			sign_ok += 1 if Cine.FORWARD.has(id) else 0
		var car := Game.car.get_global_transform_interpolated().origin
		var eye := cam.global_position
		var is_cut: bool = cinema.log_cuts.size() != cuts
		if is_cut:
			cuts = cinema.log_cuts.size()
			var c: Dictionary = cinema.log_cuts[-1]
			why[c.why] = why.get(c.why, 0) + 1
			if c.why == "beat":
				var err := music.t - music.last
				late.append(err)
				beats_ok += 1 if err < 0.06 else 0
			if args.has("trace"):
				print("%6.1f %-10s %4.1fs -> %-10s %-8s side %+.0f v%.0f" % [i / 120.0, c.from, c.held, c.to, c.why, c.s, Game.car.speed])
		var v := (eye - car) - (prev.origin - prev_car)
		if cinema.age > 0.04 and i > 2:
			# Camera moves relative to the car must be continuous in speed.
			var fixed: bool = cinema._def.get("fixed", false)
			var dv := ((eye - prev.origin) if fixed else v - prev_v).length()
			if dv > (0.001 if fixed else 0.03) and cinema.shot != "safe":
				jumps += 1
				if args.has("trace") or jumps < 5:
					print("  JUMP %.1f %s age %.2f %.3f m" % [i / 120.0, id, cinema.age, dv])
			if prev.basis.get_rotation_quaternion().angle_to(cam.global_basis.get_rotation_quaternion()) > 0.09:
				spins += 1
		prev_v = Vector3.ZERO if is_cut else v
		prev = cam.global_transform
		prev_car = car
		var under := space.intersect_ray(PhysicsRayQueryParameters3D.create(eye + Vector3.UP * 0.5, eye + Vector3.DOWN * 0.08, 1))
		if eye.y < 0.1 or not under.is_empty():
			low += 1
		if cinema._def.get("free", false):
			continue
		var k: Array = by.get(id, [0, 0, 0])
		k[0] += 1
		var a := _seen(cam, car + Vector3.UP * 0.6)
		var q := PhysicsRayQueryParameters3D.create(eye, car + Vector3.UP * 0.8, 1)
		var b := space.intersect_ray(q).is_empty()
		if b:
			run = 0
		else:
			run += 1
			worst_hide = maxi(worst_hide, run)
			hid += 1
			k[2] += 1
		if id != "whoosh":        ## The car leaving frame is the point there.
			counted += 1
			out += 0 if a else 1
			both += 1 if a and b else 0
		k[1] += 0 if a else 1
		by[id] = k
	var in_frame := 100.0 * both / counted
	print("per shot: seconds, out of frame %, hidden %")
	for id in by:
		print("  %-10s %5.1f  %4.1f  %4.1f" % [id, by[id][0] / 120.0, 100.0 * by[id][1] / by[id][0], 100.0 * by[id][2] / by[id][0]])
	var held := 0.0
	var short := 0
	for c in cinema.log_cuts.slice(1):
		held += c.held
		short += 1 if c.held < 4.0 else 0
	late.sort()
	var rep := 0
	var crossed := 0
	var ids: Array = cinema.log_cuts.map(func(c: Dictionary) -> String: return c.to)
	for i in ids.size():
		for j in range(maxi(i - 4, 0), i):
			rep += 1 if ids[i] == ids[j] and ids[i] != "safe" else 0
		var c: Dictionary = cinema.log_cuts[i]
		if c.line != 0.0 and Cine.S[c.to].get("sided", false) and c.s != c.line and i > 0:
			crossed += 1
	var variety := {}
	for x: String in ids:
		variety[x] = true
	print("cuts %s  mean hold %.1fs  under 4s: %d  distinct shots %d  repeats within 4: %d" % [why, held / maxf(cuts - 1, 1), short, variety.size(), rep])
	if late.size():
		print("beat error median %.0f ms, worst %.0f ms, %d of %d within 60 ms" % [late[late.size() / 2] * 1000.0, late[-1] * 1000.0, beats_ok, late.size()])
	if sign_n:
		print("sign wanted %.0fs, forward view for %.0f%% of it" % [sign_n / 120.0, 100.0 * sign_ok / sign_n])
	# Hand the car back and watch the glide.
	var glide := 0.0
	ap.set_active(false)
	var t0 := 0.0
	while get_viewport().get_camera_3d() != camera and t0 < 3.0:
		await get_tree().process_frame
		t0 += 1.0 / 120.0
	glide = t0
	var ok := in_frame >= 95.0 and low == 0 and jumps == 0 and worst_hide <= 36 and rep == 0 and variety.size() >= 10 and beats_ok >= late.size() * 0.95 and glide < 0.7 and resets == 0
	print("CINEMA %s visible=%.1f%% out=%.1f%% hidden=%.1f%% longest_hide=%.2fs below_ground=%d jumps=%d whips=%d glide=%.2fs drifts=%d resets=%d" % ["OK" if ok else "FAILED", in_frame, 100.0 * out / counted, 100.0 * hid / counted, worst_hide / 120.0, low, jumps, spins, glide, ap.drifts, resets])

const Cine := preload("res://src/car/cinema/shots.gd")

func _cost() -> void:
	var worst := 0.0
	var sum := 0.0
	cinema.set_process(false)
	for i in 7200:
		await get_tree().process_frame
		var t := Time.get_ticks_usec()
		cinema._process(1.0 / 120.0)
		var us := float(Time.get_ticks_usec() - t)
		sum += us
		worst = maxf(worst, us)
	print("COST mean %.0f us, worst %.0f us per frame" % [sum / 7200.0, worst])

## Force each shot in turn and save three frames of it.
func _sheet() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	get_viewport().scaling_3d_mode = Viewport.SCALING_3D_MODE_METALFX_TEMPORAL
	get_viewport().scaling_3d_scale = 0.6
	if has_node("atmosphere"):
		get_node("atmosphere").set("lock_weather", true)
	for i in 100:
		await get_tree().process_frame
	for id: String in args.shots.split(","):
		cinema.only = PackedStringArray([id])
		cinema.locked = false
		var tries := 0
		while cinema.shot != id and tries < 700:
			tries += 1
			await get_tree().process_frame
			cinema.age = 3.0
			if id.begins_with("drift") and ap.state != 1:
				continue
			cinema._recent.clear()
			cinema._line = 0.0
			cinema._scene_at = -9.0
			cinema._read_scene()
			for q: Dictionary in cinema._rank(false):
				if cinema._vet(q):
					cinema._take(q, "time")
					break
		cinema.locked = true
		print("%s: found after %d frames, k %.2f side %+.0f" % [id, tries, cinema._c.k, cinema._c.s])
		for j in 3:
			for i in ([12, 45, 50] if not id.begins_with("drift") else [10, 18, 22])[j]:
				await get_tree().process_frame
			await RenderingServer.frame_post_draw
			var img := get_viewport().get_texture().get_image()
			img.resize(864, 540, Image.INTERPOLATE_LANCZOS)
			img.save_png("%s/%s_%d.png" % [args.sheet, id, j])
