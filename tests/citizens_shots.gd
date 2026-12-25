extends Node3D
## GPU screenshot verification suite for Citizens, Rain Umbrellas, Dogs & Regional Wildlife.
## Usage: tools/run.sh gpu res://tests/citizens_shots.tscn -- --out=/abs/dir

var out_dir := "/tmp"

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out_dir = a.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(out_dir)

	Game.day_length_min = 0.0
	CityMaterials.ensure_globals()

	var air: Node = load("res://src/atmosphere/atmosphere.gd").new()
	air.name = "atmosphere"
	add_child(air)

	var cam := Camera3D.new()
	cam.fov = 46.0
	cam.near = 0.1
	cam.far = 2000.0
	add_child(cam)
	cam.make_current()

	# ------------------------------------------------------------------
	# Shot 1: Close-up studio lineup of ALL 6 stylized PS2 models (day + rain umbrellas!)
	# ------------------------------------------------------------------
	Game.time_of_day = 16.5
	Game.rain = 0.85
	Game.wetness = 0.65
	RenderingServer.global_shader_parameter_set(&"rain_amount", 0.85)
	RenderingServer.global_shader_parameter_set(&"wetness", 0.65)
	RenderingServer.global_shader_parameter_set(&"night", 0.15)
	air.snap()

	var stage := Node3D.new()
	add_child(stage)
	var floor_mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(40.0, 40.0)
	floor_mi.mesh = pm
	floor_mi.material_override = CityMaterials.sidewalk()
	stage.add_child(floor_mi)

	var cit_stage := Citizens.new()
	stage.add_child(cit_stage)
	cit_stage.set_process(false)
	await get_tree().process_frame

	# Place curated lineup across X = -4.2 .. +4.2 facing the camera (+Z)
	var face_cam := Basis.looking_at(Vector3(0.12, 0.0, 1.0).normalized(), Vector3.UP)
	var face_angle := Basis.looking_at(Vector3(-0.38, 0.0, 0.92).normalized(), Vector3.UP)
	var face_right := Basis.looking_at(Vector3(0.45, 0.0, 0.89).normalized(), Vector3.UP)

	# 3 walkers (2 with umbrellas, 1 without)
	var wmm := cit_stage._walkers_mm.multimesh
	wmm.instance_count = 3
	cit_stage._walkers_mm.visible = true
	wmm.set_instance_transform(0, Transform3D(face_cam, Vector3(-3.0, 0.0, 0.0)))
	wmm.set_instance_custom_data(0, Color(0.68, 0.54, 0.36, 2.25)) # camel trench + rain umbrella
	wmm.set_instance_transform(1, Transform3D(face_angle, Vector3(-1.6, 0.0, 0.2)))
	wmm.set_instance_custom_data(1, Color(0.82, 0.24, 0.22, 2.62)) # vermilion jacket + clear Tokyo umbrella
	wmm.set_instance_transform(2, Transform3D(face_right, Vector3(-0.2, 0.0, 0.1)))
	wmm.set_instance_custom_data(2, Color(0.18, 0.28, 0.44, 1.92)) # navy coat, no umbrella

	var umm := cit_stage._umbrellas_mm.multimesh
	umm.instance_count = 2
	cit_stage._umbrellas_mm.visible = true
	umm.set_instance_transform(0, Transform3D(face_cam, Vector3(-3.0, 0.0, 0.0)))
	umm.set_instance_custom_data(0, Color(0.16, 0.24, 0.38, 2.25)) # navy umbrella
	umm.set_instance_transform(1, Transform3D(face_angle, Vector3(-1.6, 0.0, 0.2)))
	umm.set_instance_custom_data(1, Color(0.94, 0.96, 0.99, 2.62)) # frosted Tokyo clear vinyl

	# Seated figure
	var smm := cit_stage._seated_mm.multimesh
	smm.instance_count = 1
	cit_stage._seated_mm.visible = true
	smm.set_instance_transform(0, Transform3D(face_cam, Vector3(0.95, 0.0, 0.25)))
	smm.set_instance_custom_data(0, Color(0.88, 0.44, 0.36, 0.35)) # coral linen

	# Dog beside walker
	var dmm := cit_stage._dogs_mm.multimesh
	dmm.instance_count = 1
	cit_stage._dogs_mm.visible = true
	dmm.set_instance_transform(0, Transform3D(face_right, Vector3(-0.78, 0.0, 0.65)))
	dmm.set_instance_custom_data(0, Color(0.82, 0.58, 0.30, 1.42)) # golden retriever

	# Seagull soaring above + 2 perched pigeons
	var bmm := cit_stage._birds_mm.multimesh
	bmm.instance_count = 3
	cit_stage._birds_mm.visible = true
	bmm.set_instance_transform(0, Transform3D(face_angle.scaled_local(Vector3(1.1, 1.1, 1.1)), Vector3(0.4, 2.55, -0.4)))
	bmm.set_instance_custom_data(0, Color(0.95, 0.96, 0.98, 1.18)) # gull flapping
	bmm.set_instance_transform(1, Transform3D(face_right.scaled_local(Vector3(0.40, 0.40, 0.40)), Vector3(0.42, 0.0, 1.25)))
	bmm.set_instance_custom_data(1, Color(0.56, 0.60, 0.68, 2.30)) # perched pigeon
	bmm.set_instance_transform(2, Transform3D(face_angle.scaled_local(Vector3(0.38, 0.38, 0.38)), Vector3(0.88, 0.0, 1.40)))
	bmm.set_instance_custom_data(2, Color(0.66, 0.62, 0.58, 2.75)) # perched pigeon

	# Stag (with antlers) & Doe (without antlers) on right side
	var rmm := cit_stage._deer_mm.multimesh
	rmm.instance_count = 2
	cit_stage._deer_mm.visible = true
	rmm.set_instance_transform(0, Transform3D(face_angle, Vector3(2.45, 0.0, -0.25)))
	rmm.set_instance_custom_data(0, Color(0.64, 0.46, 0.31, 1.72)) # stag (seed >= 0.48 -> antlers!)
	rmm.set_instance_transform(1, Transform3D(face_cam, Vector3(3.65, 0.0, 0.15)))
	rmm.set_instance_custom_data(1, Color(0.70, 0.52, 0.36, 1.22)) # doe (seed < 0.48 -> no antlers!)

	cam.position = Vector3(0.25, 1.95, 6.9)
	cam.look_at(Vector3(0.25, 1.15, 0.0), Vector3.UP)
	await _wait_frames(10)
	await _save(out_dir + "/shot_models_closeup.png")
	stage.free()
	await get_tree().process_frame

	# ------------------------------------------------------------------
	# Shot 2 & 3: Live City Sidewalk (Day dry + Rainy Neon Night with glowing umbrellas!)
	# ------------------------------------------------------------------
	var rc_script: GDScript = load("res://src/worlds/real_city/real_city.gd")
	var use_real := rc_script != null and rc_script.can_instantiate() and rc_script.get_script_method_list().size() > 0
	var city_mode := "manhattan" if use_real else "city"
	var city_path := "res://src/worlds/manhattan/manhattan.gd" if use_real else "res://src/worlds/city/endless_city.gd"

	var world: DriveWorld = load(city_path).new()
	add_child(world)
	Game.world = world

	var car := Car.new()
	car.control_enabled = false
	car.add_child(CarVisual.new())
	add_child(car)
	Game.car = car
	car.place(world.get_spawn())
	car.freeze = true

	var lw: Node3D = load("res://src/living/living_world.gd").new()
	lw.name = "living_world"
	add_child(lw)
	var cit: Citizens = lw.get_node("Citizens") as Citizens

	Game.mode = city_mode
	Game.mode_changed.emit(city_mode)
	Game.time_of_day = 16.8
	Game.rain = 0.0
	Game.wetness = 0.15
	air.snap()

	var t0 := Time.get_ticks_msec()
	while not world.is_ready_to_drive() and Time.get_ticks_msec() - t0 < 10000:
		await get_tree().process_frame
	# Let visual chunks finish attaching around spawn!
	await _wait_frames(90)
	for _r in 6:
		cit.force_populate()
		if cit.walker_count() >= 20:
			break
		await _wait_frames(10)
	await _wait_frames(8)

	# Frame camera right on the road looking slightly diagonally across the populated sidewalk!
	var cpos := car.global_position
	var cfwd := -car.global_basis.z
	cfwd.y = 0.0
	cfwd = cfwd.normalized() if cfwd.length_squared() > 0.01 else Vector3(0, 0, -1)
	var focus := _find_best_sidewalk_focus(cit, cpos, cfwd)
	var f_pos: Vector3 = focus.pos
	var f_fwd: Vector3 = focus.fwd
	var f_out: Vector3 = focus.outward
	# Stand cleanly in the roadway 4.5 m out from the sidewalk and 9 m along the street!
	var cam_pos := f_pos - f_out * 4.8 - f_fwd * 8.5 + Vector3(0.0, 2.05, 0.0)
	cam.position = cam_pos
	cam.look_at(f_pos + Vector3(0.0, 1.05, 0.0), Vector3.UP)
	await _wait_frames(12)
	await _save(out_dir + "/shot_city_day.png")
	print("SHOT city_day mode=%s walkers=%d dogs=%d seated=%d pigeons=%d" % [city_mode, cit.walker_count(), cit.dog_count(), cit.seated_count(), cit.pigeon_count()])

	# Rainy neon night shot (switch palette to tokyo neon_east style & turn on heavy rain!)
	Game.time_of_day = 21.5
	Game.rain = 0.85
	Game.wetness = 0.92
	RenderingServer.global_shader_parameter_set(&"rain_amount", 0.85)
	RenderingServer.global_shader_parameter_set(&"wetness", 0.92)
	RenderingServer.global_shader_parameter_set(&"night", 1.0)
	air.snap()
	cit._mode = "tokyo"
	for w: Dictionary in cit._walkers:
		var upal := cit._umbrella_palette()
		w.umb_tint = upal[randi() % upal.size()]
	cit._umbrella_scale = 1.0
	cit._sync_all_multimeshes()
	await _wait_frames(18)
	await _save(out_dir + "/shot_rain_umbrellas_night.png")
	print("SHOT rain_night umbrellas=%d" % cit.umbrella_count())

	# ------------------------------------------------------------------
	# Shot 4: Blue Ridge Twilight Deer standing peacefully at misty tree-line!
	# ------------------------------------------------------------------
	world.queue_free()
	await _wait_frames(4)
	var br: DriveWorld = load("res://src/worlds/blue_ridge/blue_ridge.gd").new()
	add_child(br)
	Game.world = br
	car.place(br.get_spawn())
	Game.mode = "blue_ridge"
	Game.mode_changed.emit("blue_ridge")
	Game.time_of_day = 18.75  # Golden/violet Blue Ridge twilight!
	Game.rain = 0.0
	Game.wetness = 0.20
	RenderingServer.global_shader_parameter_set(&"rain_amount", 0.0)
	RenderingServer.global_shader_parameter_set(&"wetness", 0.20)
	air.snap()

	var t_br := Time.get_ticks_msec()
	while not br.is_ready_to_drive() and Time.get_ticks_msec() - t_br < 10000:
		await get_tree().process_frame
	await _wait_frames(60)
	for _r in 10:
		cit.force_populate()
		if cit.deer_count() >= 2:
			break
		await _wait_frames(6)

	if cit.deer_count() > 0:
		# Place camera cleanly on the open Parkway road looking at the deer at the misty tree-line!
		var dr: Dictionary = cit._deer[0]
		var dpos: Vector3 = dr.pos
		var rw := br as RouteWorld
		var st := rw.data.nearest(dpos.x + Game.origin_x, dpos.z + Game.origin_z, rw.station)
		var road_pt := Vector3(rw.data.x(st) - Game.origin_x, rw.data.y(st), rw.data.z(st) - Game.origin_z)
		var rtan := rw.data.tangent(st)
		rtan.y = 0.0
		rtan = rtan.normalized()
		cam.position = road_pt - rtan * 7.5 + Vector3(0.0, 1.9, 0.0)
		cam.look_at(dpos + Vector3(0.0, 0.95, 0.0), Vector3.UP)
	else:
		cam.position = car.global_position + Vector3(0, 3.0, 8.0)
		cam.look_at(car.global_position, Vector3.UP)
	await _wait_frames(14)
	await _save(out_dir + "/shot_blueridge_deer.png")
	print("SHOT blueridge_deer count=%d" % cit.deer_count())

	br.queue_free()
	lw.queue_free()
	await _wait_frames(2)
	get_tree().quit(0)

func _find_best_sidewalk_focus(cit: Citizens, car_pos: Vector3, car_fwd: Vector3) -> Dictionary:
	# Prefer a walker (especially with a dog) close and ahead of the car!
	var best: Dictionary = {}
	var best_score := INF
	for i in cit._walkers.size():
		var w: Dictionary = cit._walkers[i]
		var wp: Vector3 = w.pos
		var dv := wp - car_pos
		var d := Vector2(dv.x, dv.z).length()
		if d < 6.0 or d > 45.0:
			continue
		var ahead := dv.normalized().dot(car_fwd)
		var has_dog := false
		for dg: Dictionary in cit._dogs:
			if int(dg.owner_idx) == i:
				has_dog = true
				break
		var score := d - (12.0 if ahead > 0.2 else 0.0) - (14.0 if has_dog else 0.0)
		if score < best_score:
			best_score = score
			best = w
	if not best.is_empty():
		return best
	return {"pos": car_pos + car_fwd * 18.0 + Vector3(4.0, 0.0, 0.0), "fwd": car_fwd, "outward": Vector3(1, 0, 0)}

func _wait_frames(n: int) -> void:
	for _i in n:
		await get_tree().process_frame

func _save(path: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(path)
	print("SAVED ", path)
