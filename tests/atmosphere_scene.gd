extends Node3D
## Street, towers, neon, hill and sea for judging materials, light and weather.
## tools/run.sh gpu res://tests/atmosphere_scene.tscn -- --dir=/abs --shots=night,noon:sea,dusk:air:manhattan [--quality=0..2] [--music] [--era=MODE]
##   --bench=ITEM,ITEM  prints GPU ms per configuration (see _bench)
const SHOTS := { # time, wetness, rain
	"dawn": [6.35, 0.3, 0.0], "noon": [12.5, 0.0, 0.0], "noonwet": [12.5, 0.8, 0.0], "golden": [17.9, 0.15, 0.0],
	"sundown": [18.4, 0.1, 0.0], "dusk": [18.9, 0.6, 0.0], "night": [22.5, 0.75, 0.0], "nightdry": [22.5, 0.0, 0.0], "rain": [22.5, 1.0, 0.9],
	"dayrain": [14.0, 1.0, 0.8],
}
const VIEWS := { # position, look-at
	"street": [Vector3(3.5, 1.7, 40), Vector3(1.5, 3.4, 0)],
	"low": [Vector3(1.7, 0.7, 20), Vector3(-2, 1.0, 0)],
	"wall": [Vector3(4, 1.8, 6), Vector3(-14, 6, -8)],
	"air": [Vector3(60, 120, 260), Vector3(0, 30, -60)],
	"sea": [Vector3(-150, 6, 120), Vector3(-420, 0, -150)],
	"sunset": [Vector3(-150, 6, 120), Vector3(-420, 24, 190)],
	"hill": [Vector3(120, 3, 60), Vector3(260, 22, -60)],
	"screen": [Vector3(0, 3, -40), Vector3(-13, 10, -62)],
	"top": [Vector3(0, 9, 8), Vector3(0, 0, -4)],
}
var args := {}
var cam := Camera3D.new()
var atmo: Node

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	Game.day_length_min = 0.0
	Game.mode = args.get("era", "city")
	get_window().size = Vector2i(3456, 2234) if args.has("bench") else Vector2i(1728, 1117)
	get_viewport().scaling_3d_mode = Viewport.SCALING_3D_MODE_METALFX_TEMPORAL
	get_viewport().scaling_3d_scale = 0.6
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	cam.far = 9000.0
	cam.fov = 62.0
	add_child(cam)
	_build()
	var path := "res://src/atmosphere/atmosphere.gd"
	if ResourceLoader.exists(path):
		atmo = load(path).new()
		atmo.name = "atmosphere"
		add_child(atmo)
		atmo.weather_locked = true
		atmo.set_quality(int(args.get("quality", "1")))
	else:
		var we := WorldEnvironment.new()
		we.environment = Environment.new()
		we.environment.background_mode = Environment.BG_COLOR
		we.environment.ambient_light_color = Color(0.4, 0.4, 0.5)
		we.environment.glow_enabled = true
		we.environment.ssr_enabled = true
		add_child(we)
	if args.has("music"):
		_fake_music()
	if args.has("checks"):
		_checks()
	elif args.has("drift"):
		await _drift()
	elif args.has("bench"):
		await _bench()
	else:
		await _shoot()
	get_tree().quit()

func _apply(shot: String, view: String) -> void:
	var s: Array = SHOTS[shot]
	Game.time_of_day = s[0]
	Game.wetness = s[1]
	Game.rain = s[2]
	for c in get_children():
		if c is OmniLight3D:
			c.light_energy = 5.0 * Game.night_amount()
	cam.look_at_from_position(VIEWS[view][0], VIEWS[view][1])
	if atmo:
		atmo.snap()

func _shoot() -> void:
	for item: String in args.get("shots", "night,noon").split(","):
		var kv := item.split(":")
		if kv.size() > 2:
			Game.mode = kv[2]
		_apply(kv[0], kv[1] if kv.size() > 1 else "street")
		for i in 45:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		img.resize(1728, 1117, Image.INTERPOLATE_LANCZOS)
		img.save_png("%s/%s.png" % [args.get("dir", "/tmp/atmo"), item.replace(":", "_")])

## Headless: no jumps across a day, weather moves on its own, stays in range and respects the lock.
func _checks() -> void:
	var worst := {}
	var last := {}
	for i in 24001:
		Game.time_of_day = fposmod(i * 0.001, 24.0)
		atmo._apply()
		var now := {"exposure": atmo.exposure, "ambient": atmo.env.ambient_light_energy, "light": atmo.sun.light_energy if atmo.sun.visible else 0.0,
			"zenith": atmo.sky_zenith.length(), "horizon": atmo.sky_horizon.length(), "haze": atmo.haze_color.length()}
		for k: String in now:
			if last.has(k):
				worst[k] = maxf(worst.get(k, 0.0), absf(now[k] - last[k]))
		last = now
	for k: String in worst: # One step is 3.6 s of a 24 min day.
		print("%s largest step %-9s %.4f" % ["PASS" if worst[k] < 0.02 else "FAIL", k, worst[k]])
	atmo._update_weather(1.0)
	print("%s lock holds weather" % ("PASS" if Game.rain == 0.0 else "FAIL"))
	atmo.weather_locked = false
	var lo := 1.0
	var hi := 0.0
	var rained := 0
	for i in 36000:
		atmo._update_weather(1.0)
		lo = minf(lo, Game.wetness)
		hi = maxf(hi, Game.wetness)
		rained += 1 if Game.rain > 0.05 else 0
	print("%s wetness ranges %.2f..%.2f, raining %.0f%% of 10 h" % ["PASS" if lo >= 0.0 and hi > 0.8 and hi <= 1.0 and rained > 1800 else "FAIL", lo, hi, rained / 360.0])

## A real car sliding past the camera, dry then wet, with an origin shift in between.
func _drift() -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = WorldBoundaryShape3D.new()
	body.add_child(shape)
	add_child(body)
	var car := Car.new()
	car.control_enabled = false
	car.add_child(CarVisual.new())
	add_child(car)
	Game.car = car
	for wet: String in ["noon", "nightdry", "noonwet", "rain"]:
		Game.time_of_day = SHOTS[wet][0]
		Game.wetness = SHOTS[wet][1]
		Game.rain = SHOTS[wet][2]
		atmo.snap()
		atmo.tires.clear()
		car.handbrake = 0.0
		car.steer = 0.0
		car.place(Transform3D(Basis.IDENTITY, Vector3(1.5, 0, 50)))
		for i in 20:
			await get_tree().physics_frame
		car.linear_velocity = Vector3(0, 0, -24)
		car.throttle = 1.0
		for i in 150:
			await get_tree().physics_frame
			if SHOTS[wet][1] < 0.5:
				car.steer = 0.8
				car.handbrake = 1.0 if i > 25 and i < 70 else 0.0
			cam.look_at_from_position(car.global_position + Vector3(2.5, 1.9, 7.5), car.global_position + Vector3(0, 0.8, 0))
		if wet == "noon":
			var at := car.global_position
			car.throttle = 0.0
			car.brake = 1.0
			await get_tree().create_timer(2.5).timeout
			cam.look_at_from_position(Vector3(0, 9, at.z + 6), Vector3(3, 0, at.z + 18))
			for i in 10:
				await get_tree().process_frame
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("%s/drift_marks.png" % args.get("dir", "/tmp/atmo"))
			car.brake = 0.0
			continue
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/drift_%s.png" % [args.get("dir", "/tmp/atmo"), wet])

func _fake_music() -> void:
	var rs := RenderingServer
	rs.global_shader_parameter_set(&"music_active", 1.0)
	rs.global_shader_parameter_set(&"music_bass", 0.7)
	rs.global_shader_parameter_set(&"music_level", 0.6)
	rs.global_shader_parameter_set(&"music_tint", Color(1.0, 0.55, 0.1))
	var img := Image.create_empty(16, 1, false, Image.FORMAT_RF)
	for i in 16:
		img.set_pixel(i, 0, Color(0.75 - i * 0.035 + 0.15 * sin(i * 2.1), 0, 0))
	Game.spectrum.update(img)

## GPU ms averaged over 60 frames.
func _gpu_ms() -> float:
	var vp := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	for i in 20:
		await get_tree().process_frame
	var ms := PackedFloat32Array()
	for i in 60:
		await get_tree().process_frame
		ms.append(RenderingServer.viewport_get_measured_render_time_gpu(vp))
	ms.sort()
	return ms[15]

func _bench() -> void:
	print("BENCH window ", get_window().size, " 3D scale ", get_viewport().scaling_3d_scale)
	if args.has("levels"):
		for q in 3:
			for s: String in ["night", "noon", "rain"]:
				atmo.set_quality(q)
				_apply(s, "street")
				await _gpu_ms()
				print("BENCH quality %d %-6s gpu %.2f ms  frame %.2f ms" % [q, s, await _gpu_ms(), await _frame_ms()])
		atmo.set_quality(1)
	for item: String in args.bench.split(","):
		var kv := item.split(":")
		_apply(kv[0], kv[1] if kv.size() > 1 else "street")
		var full := await _gpu_ms()
		print("BENCH %s total %.2f ms" % [item, full])
		if args.has("upscalers"):
			await _bench_upscalers()
		elif args.has("passes"):
			await _bench_passes()
		elif atmo and atmo.has_method("bench_toggles"):
			for t: Array in atmo.bench_toggles():
				t[1].call()
				var ms := await _gpu_ms()
				t[2].call()
				var again := await _gpu_ms()
				full = (full + again) * 0.5
				print("BENCH   %-22s %+.2f ms" % [t[0], full - ms if t.size() < 4 else ms - full])
				full = again

func _frame_ms() -> float:
	var t := Time.get_ticks_usec()
	for i in 90:
		await get_tree().process_frame
	return (Time.get_ticks_usec() - t) / 90000.0

func _bench_upscalers() -> void:
	var vp := get_viewport()
	for c: Array in [["metalfx temporal", Viewport.SCALING_3D_MODE_METALFX_TEMPORAL, 0.6, false], ["metalfx temporal", Viewport.SCALING_3D_MODE_METALFX_TEMPORAL, 0.5, false],
			["metalfx spatial+taa", Viewport.SCALING_3D_MODE_METALFX_SPATIAL, 0.6, true], ["metalfx spatial+taa", Viewport.SCALING_3D_MODE_METALFX_SPATIAL, 0.67, true],
			["fsr1+taa", Viewport.SCALING_3D_MODE_FSR, 0.6, true], ["fsr2", Viewport.SCALING_3D_MODE_FSR2, 0.6, false], ["bilinear+taa", Viewport.SCALING_3D_MODE_BILINEAR, 0.6, true]]:
		vp.scaling_3d_mode = c[1]
		vp.scaling_3d_scale = c[2]
		vp.use_taa = c[3]
		var ms := await _gpu_ms()
		print("BENCH   %-20s %.2f  gpu %.2f ms  frame %.2f ms" % [c[0], c[2], ms, await _frame_ms()])
		if args.has("dir"):
			vp.get_texture().get_image().get_region(Rect2i(1100, 900, 1728, 1117)).save_png("%s/up_%s_%.2f.png" % [args.dir, c[0].replace(" ", "-"), c[2]])
	vp.use_taa = false
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_METALFX_TEMPORAL
	vp.scaling_3d_scale = 0.6
	RenderingServer.environment_glow_set_use_bicubic_upscale(false)
	print("BENCH   glow bilinear          %.2f ms" % await _gpu_ms())

## Where the base cost goes: upscaler, sky, each surface shader.
func _bench_passes() -> void:
	var vp := get_viewport()
	var flat := StandardMaterial3D.new()
	var env: Environment = atmo.env
	env.glow_enabled = false
	env.ssr_enabled = false
	print("BENCH   no glow, no ssr        %.2f ms" % await _gpu_ms())
	for m: String in ["facade", "road", "sidewalk", "terrain", "water"]:
		var target: Material = {"facade": CityMaterials.facade(), "road": CityMaterials.road(), "sidewalk": CityMaterials.sidewalk(), "terrain": CityMaterials.terrain(), "water": CityMaterials.water()}[m]
		var hit: Array[MeshInstance3D] = []
		for c in get_children():
			if c is MeshInstance3D and c.mesh.surface_get_material(0) == target:
				c.material_override = flat
				hit.append(c)
		print("BENCH   flat %-18s %.2f ms" % [m, await _gpu_ms()])
		for c in hit:
			c.material_override = null
	for c in get_children():
		if c is MeshInstance3D:
			c.visible = false
	print("BENCH   sky and post only      %.2f ms" % await _gpu_ms())
	env.background_mode = Environment.BG_COLOR
	print("BENCH   post only              %.2f ms" % await _gpu_ms())
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	print("BENCH   post only, bilinear    %.2f ms" % await _gpu_ms())

# --- geometry ---

func _mesh(st: SurfaceTool, mat: Material, at := Vector3.ZERO) -> void:
	st.set_material(mat)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.position = at
	add_child(mi)

func _quad(st: SurfaceTool, p: Array, n: Vector3, uv: Array = [], col := Color.WHITE, uv2 := Vector2.ZERO) -> void:
	for i: int in [0, 1, 2, 0, 2, 3]:
		st.set_normal(n)
		st.set_color(col)
		st.set_uv(uv[i] if uv.size() else Vector2.ZERO)
		st.set_uv2(uv2)
		st.add_vertex(p[i])

func _flat(st: SurfaceTool, x0: float, x1: float, z0: float, z1: float, y := 0.0) -> void:
	_quad(st, [Vector3(x0, y, z1), Vector3(x0, y, z0), Vector3(x1, y, z0), Vector3(x1, y, z1)], Vector3.UP)

func _road(hw: float, lanes: int, z0: float, z1: float, cx := 0.0, one_way := false, plain := false) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var c := Color(1.0 if one_way else 0.0, 1.0 if plain else 0.0, 0)
	_quad(st, [Vector3(-hw, 0, z1), Vector3(-hw, 0, z0), Vector3(hw, 0, z0), Vector3(hw, 0, z1)], Vector3.UP,
		[Vector2(-hw, z0 - z1), Vector2(-hw, 0), Vector2(hw, 0), Vector2(hw, z0 - z1)], c, Vector2(hw, lanes))
	# Same winding as above, seen from above.
	_mesh(st, CityMaterials.road(), Vector3(cx, 0, 0))

func _tower(st: SurfaceTool, x: float, z: float, w: float, d: float, h: float, style: float, tint: Color) -> void:
	var c := [Vector3(x, 0, z), Vector3(x + w, 0, z), Vector3(x + w, 0, z + d), Vector3(x, 0, z + d)]
	var up := Vector3.UP * h
	for i in 4:
		var a: Vector3 = c[i]
		var b: Vector3 = c[(i + 1) % 4]
		var n := (b - a).cross(Vector3.UP).normalized() * -1.0
		var l := a.distance_to(b)
		_quad(st, [b, b + up, a + up, a], -n if n.dot((a + b) / 2 - Vector3(x + w / 2, 0, z + d / 2)) < 0 else n,
			[Vector2(l, 0), Vector2(l, h), Vector2(0, h), Vector2(0, 0)], tint, Vector2(h, style))
	_quad(st, [c[0] + up, c[3] + up, c[2] + up, c[1] + up], Vector3.UP, [], tint, Vector2(h, -1))

func _build() -> void:
	_road(8.0, 4, -400, 60)
	_road(11.0, 5, -400, 60, 60.0, true)
	var walk := SurfaceTool.new()
	walk.begin(Mesh.PRIMITIVE_TRIANGLES)
	for s: float in [-1.0, 1.0]:
		var a := minf(s * 8.0, s * 12.5)
		_flat(walk, a, a + 4.5, -400, 60, 0.15)
		_quad(walk, [Vector3(s * 8, 0.15, 60), Vector3(s * 8, 0.15, -400), Vector3(s * 8, 0, -400), Vector3(s * 8, 0, 60)] if s < 0 else [Vector3(s * 8, 0, 60), Vector3(s * 8, 0, -400), Vector3(s * 8, 0.15, -400), Vector3(s * 8, 0.15, 60)], Vector3(-s, 0, 0))
	_flat(walk, 12.5, 49, -400, 60, 0.1)
	_flat(walk, 71, 110, -400, 60, 0.1)
	_flat(walk, -60, -12.5, -400, 60, 0.1)
	_mesh(walk, CityMaterials.sidewalk())
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tints := [Color(0.55, 0.36, 0.28), Color(0.62, 0.56, 0.47), Color(0.42, 0.42, 0.45), Color(0.5, 0.3, 0.25), Color(0.7, 0.68, 0.62), Color(0.35, 0.45, 0.5)]
	for row: float in [-42.0, 12.5, 71.0]:
		var z := 40.0
		while z > -390.0:
			var w := rng.randf_range(14, 34)
			var glass := rng.randf() < 0.45
			var h := rng.randf_range(60, 190) if glass else rng.randf_range(14, 75)
			var t: Color = tints[rng.randi() % tints.size()]
			t.a = rng.randf()
			_tower(st, row, z - w, 29.5, w, h, 1.0 if glass else 0.0, t)
			z -= w + (rng.randf_range(0, 1) if rng.randf() < 0.7 else 9.0)
	_mesh(st, CityMaterials.facade())
	# Neon tubes and a billboard.
	for i in 14:
		var mi := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.18, rng.randf_range(3, 7), 0.9)
		mi.mesh = box
		var s := 1.0 if i % 2 else -1.0
		box.material = CityMaterials.neon([Color(1, 0.1, 0.55), Color(0.05, 0.8, 1), Color(0.5, 0.15, 1), Color(1, 0.45, 0.05)][i % 4], 4.0)
		mi.position = Vector3(s * 11.8, 8.0, 20.0 - i * 21.0)
		add_child(mi)
	var q := QuadMesh.new()
	q.size = Vector2(12, 7)
	q.material = CityMaterials.billboard()
	var bb := MeshInstance3D.new()
	bb.mesh = q
	bb.position = Vector3(-11.6, 11, -62)
	bb.rotation.y = PI / 2
	add_child(bb)
	# Sea to the west, hill to the east.
	var sea := SurfaceTool.new()
	sea.begin(Mesh.PRIMITIVE_TRIANGLES)
	_flat(sea, -8000, -130, -8000, 8000, -1.0)
	_mesh(sea, CityMaterials.water())
	var hill := SurfaceTool.new()
	hill.begin(Mesh.PRIMITIVE_TRIANGLES)
	var noise := FastNoiseLite.new()
	noise.frequency = 0.012
	var hy := func(x: float, z: float) -> float:
		return maxf(0.0, (x - 118.0)) * 0.22 + noise.get_noise_2d(x, z) * 26.0 * smoothstep(118, 190, x) + smoothstep(0.05, 0.2, noise.get_noise_2d(x * 0.8, z * 0.8 + 99.0)) * 16.0 * smoothstep(130, 170, x)
	for x in range(110, 700, 8):
		for z in range(-500, 200, 8):
			for k: Vector2 in [Vector2(0, 0), Vector2(1, 1), Vector2(0, 1), Vector2(0, 0), Vector2(1, 0), Vector2(1, 1)]:
				hill.set_smooth_group(0)
				hill.add_vertex(Vector3(x + k.x * 8, hy.call(x + k.x * 8, z + k.y * 8), z + k.y * 8))
	hill.index()
	hill.generate_normals()
	_mesh(hill, CityMaterials.terrain())
	var beach := SurfaceTool.new()
	beach.begin(Mesh.PRIMITIVE_TRIANGLES)
	_quad(beach, [Vector3(-140, -2, 200), Vector3(-140, -2, -400), Vector3(-60, 0.08, -400), Vector3(-60, 0.08, 200)], Vector3.UP, [], Color(1, 1, 1, 0))
	_mesh(beach, CityMaterials.terrain())
	for i in 6:
		var pole := MeshInstance3D.new()
		var head := BoxMesh.new()
		head.size = Vector3(0.3, 0.12, 0.7)
		head.material = CityMaterials.sodium_lamp() if i % 3 else CityMaterials.mercury_lamp()
		pole.mesh = head
		pole.position = Vector3(6.5 if i % 2 else -6.5, 8.5, 22 - i * 26)
		add_child(pole)
		var lamp := OmniLight3D.new()
		lamp.light_color = Color(1.0, 0.60, 0.22) if i % 3 else Color(0.70, 1.0, 0.90)
		lamp.light_energy = 5.0 * Game.night_amount()
		lamp.omni_range = 16.0
		lamp.position = pole.position - Vector3(0, 0.6, 0)
		lamp.name = "lamp%d" % i
		add_child(lamp)
	for m: Vector3 in [Vector3(-1.7, 0, 10), Vector3(5, 0, 2)]:
		var car := MeshInstance3D.new()
		var b := BoxMesh.new()
		b.size = Vector3(1.8, 1.2, 4.4)
		var sm := StandardMaterial3D.new()
		sm.albedo_color = Color(0.3, 0.02, 0.03)
		sm.metallic = 0.6
		sm.roughness = 0.2
		b.material = sm
		car.mesh = b
		car.position = m + Vector3.UP * 0.8
		add_child(car)
