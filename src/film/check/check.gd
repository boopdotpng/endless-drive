extends Node
## Before/after pictures and cost of film mode in a real mode, one launch.
## tools/run.sh gpu res://src/film/check/check.tscn -- --mode=lot --dir=/abs --hours=17.9,19.1,22.5,12.5 --looks=-1,0,1,2,3
##   --bench-film [--parts]  GPU ms at 3456x2234 instead of pictures.   --speed=M/S  hold the car at a speed.
var main: Node

func _ready() -> void:
	main = load("res://main.tscn").instantiate()
	add_child(main)
	if main.has_node("film_mode") and Game.world:
		_run()
	else:
		push_error("main did not start")
		get_tree().quit(1)

func _wait(n: int) -> void:
	for i in n:
		await get_tree().process_frame

func _run() -> void:
	var a: Dictionary = main.args
	var film: Node = main.get_node("film_mode")
	film.title_card = a.has("title")
	Game.day_length_min = 0.0
	get_window().size = Vector2i(3456, 2234) if a.has("bench-film") else Vector2i(1728, 1117)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	while not main.released:
		await get_tree().process_frame
	if a.has("speed"):
		Game.car.control_enabled = false
		Game.car.linear_velocity = -Game.car.global_basis.z * float(a.speed)
	if a.has("steps"):
		await _steps(film, a.dir)
	elif a.has("bench-film"):
		await _cost(film)
	else:
		for h: String in a.get("hours", "17.9,19.1,22.5,12.5").split(","):
			Game.time_of_day = float(h)
			for l: String in a.get("looks", "-1,0,1,2,3").split(","):
				film.set_enabled(int(l) >= 0)
				if int(l) >= 0:
					film.look = int(l)
				film.snap()
				var atmo := main.get_node_or_null("atmosphere")
				if atmo:
					atmo.snap()
				await _wait(int(a.get("frames", "40")))
				await RenderingServer.frame_post_draw
				get_viewport().get_texture().get_image().save_png("%s/%s_%s_%s.png" % [a.dir, a.get("mode", "lot"), h, l])
	get_tree().quit()

## Dissolve, title card, letterbox, menu on top, and an exact restore. --steps
func _steps(film: Node, dir: String) -> void:
	var atmo: Node = main.get_node("atmosphere")
	film.title_card = true
	await _wait(30)
	var before := _state(atmo)
	film.set_enabled(true)
	for i in 4:
		await get_tree().create_timer([0.4, 0.4, 0.9, 1.3][i]).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/step_%d.png" % [dir, i])
	print("STEP touched while on: ", before != _state(atmo))
	film.letterbox = true
	film.look = 2
	await get_tree().create_timer(3.0).timeout
	main.get_node("menu").open()
	await _wait(20)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(dir + "/step_menu.png")
	film.set_enabled(false)
	await get_tree().create_timer(2.0).timeout
	var after := _state(atmo)
	print("STEP restore: ", range(before.size()).all(func(i: int) -> bool: return before[i] == after[i] or (before[i] is Basis and before[i].is_equal_approx(after[i]))), " layer hidden: ", not film._pass.visible)
	for i in before.size():
		if before[i] != after[i]:
			print("  ", before[i], " -> ", after[i])

func _state(atmo: Node) -> Array:
	var e: Environment = atmo.env
	var out := [e.glow_enabled, e.glow_intensity, e.fog_density, e.fog_light_color, e.fog_sun_scatter, e.volumetric_fog_density, atmo.sun.light_color, atmo.sun.light_energy, atmo.sun.basis]
	for p in ["horizon", "zenith", "glow", "cloud_lit", "sun_dir"]:
		out.append(e.sky.sky_material.get_shader_parameter(p))
	for w in get_tree().root.find_children("*", "WorldEnvironment", true, false):
		out.append(w.compositor)
	return out

func _ms() -> float:
	var vp := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	await _wait(30)
	var ms := PackedFloat32Array()
	for i in 90:
		await get_tree().process_frame
		ms.append(RenderingServer.viewport_get_measured_render_time_gpu(vp))
	ms.sort()
	return ms[45]

func _cost(film: Node) -> void:
	print("COST window ", get_window().size, " view ", get_viewport().get_texture().get_size())
	for l in [-1, 0, -1, 1, 2, 3, -1]:
		film.set_enabled(l >= 0)
		if l >= 0:
			film.look = l
		film.snap()
		print("COST look %2d  %.2f ms" % [l, await _ms()])
	if not main.args.has("parts"):
		return
	print("COST real image ", get_viewport().get_texture().get_image().get_size())
	film.set_enabled(true)
	film.look = 0
	film.snap()
	var beams: Node3D = film._world._beams
	print("COST all %.2f" % await _ms())
	if beams:
		beams.scale = Vector3.ONE * 0.001
		print("COST no beams %.2f" % await _ms())
	var full: Shader = film._mat.shader
	for code: String in ["COLOR = vec4(textureLod(screen, SCREEN_UV, 0.0).rgb, 1.0);", "COLOR = vec4(textureLod(screen, SCREEN_UV, 5.0).rgb, 1.0);"]:
		for f in ["filter_linear", "filter_linear_mipmap"]:
			var sh := Shader.new()
			sh.code = "shader_type canvas_item; uniform sampler2D screen : hint_screen_texture, %s; void fragment() { %s }" % [f, code]
			film._mat.shader = sh
			print("COST trivial %s %.2f" % [f, await _ms()])
	film._mat.shader = full
	print("COST full, no beams %.2f" % await _ms())
