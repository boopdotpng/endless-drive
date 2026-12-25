extends "res://tests/atmosphere_scene.gd"
## Film looks on the material test street. tools/run.sh gpu res://src/film/check/atmo_check.tscn -- --dir=/abs
##   --shots=golden,dusk,night,noon[:view] --looks=-1,0,1,2,3
func _shoot() -> void:
	var film: Node = load("res://src/film/film_mode.gd").new()
	film.title_card = false
	add_child(film)
	if args.has("flicker"):
		for l in [-1, 0, 1, 2, 3]:
			await _flicker(film, l)
		return
	for item: String in args.get("shots", "golden,dusk,night,noon").split(","):
		var kv := item.split(":")
		for l: String in args.get("looks", "-1,0,1,2,3").split(","):
			film.set_enabled(int(l) >= 0)
			if int(l) >= 0:
				film.look = int(l)
			film.snap()
			_apply(kv[0], kv[1] if kv.size() > 1 else "street")
			for i in 40:
				await get_tree().process_frame
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("%s/atmo_%s_%s.png" % [args.dir, item.replace(":", "-"), l])

## --flicker: how much the still picture moves over 40 frames, in 1/255: whole frame, and the worst of 24x15 blocks.
func _flicker(film: Node, l: int) -> void:
	film.set_enabled(l >= 0)
	film.look = maxi(l, 0)
	film.snap()
	_apply("night", "street")
	for i in 40:
		await get_tree().process_frame
	var lo := PackedFloat32Array()
	var hi := PackedFloat32Array()
	lo.resize(361)
	hi.resize(361)
	lo.fill(999.0)
	for f in 40:
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		img.convert(Image.FORMAT_RGBF)
		img.resize(768, 480, Image.INTERPOLATE_BILINEAR)
		for i in 5:
			img.shrink_x2()
		var sum := 0.0
		for i in 360:
			var v := img.get_pixel(i % 24, i / 24).get_luminance() * 255.0
			lo[i] = minf(lo[i], v)
			hi[i] = maxf(hi[i], v)
			sum += v / 360.0
		lo[360] = minf(lo[360], sum)
		hi[360] = maxf(hi[360], sum)
	var worst := 0.0
	for i in 360:
		worst = maxf(worst, hi[i] - lo[i])
	print("FLICKER look %2d  frame %.2f  worst block %.2f" % [l, hi[360] - lo[360], worst])

## --bench: extra GPU ms at 3456x2234 over the same view without film mode.
func _bench() -> void:
	get_window().size = Vector2i(3456, 2234)
	var film: Node = load("res://src/film/film_mode.gd").new()
	film.title_card = false
	add_child(film)
	_apply("dusk" if args.bench == "1" else args.bench, "street")
	await get_tree().process_frame
	print("COST image ", get_viewport().get_texture().get_image().get_size())
	var full: Shader = film._mat.shader
	for l: int in ([] if args.has("parts") else [0, 1, 2, 3]):
		var d := await _delta(func(on: bool) -> void: film.set_enabled(on); film.look = l; film.snap())
		print("COST %-12s %+.2f ms" % [film.LOOKS[l], d])
	print("COST env glow         %+.2f ms" % await _delta(func(on: bool) -> void: film.set_enabled(false); film.snap(); atmo.env.glow_enabled = on))
	atmo.env.glow_enabled = true
	film.set_enabled(true)
	film.look = 0
	film.snap()
	film.set_process(false)
	print("COST world, no beams %+.2f ms" % await _delta(func(on: bool) -> void:
		if on:
			film._world.update(atmo, film._now, 1.0)
		else:
			film._world.release()))
	print("COST picture pass    %+.2f ms" % await _delta(func(on: bool) -> void: film._pass.visible = on))
	var frag := {
		"no screen read": "void fragment() { COLOR = vec4(SCREEN_UV, 0.5, 1.0); }",
		"copy": "uniform sampler2D screen : hint_screen_texture, filter_linear; void fragment() { COLOR = vec4(textureLod(screen, SCREEN_UV, 0.0).rgb, 1.0); }",
		"copy + mips": "uniform sampler2D screen : hint_screen_texture, filter_linear_mipmap; void fragment() { COLOR = vec4(textureLod(screen, SCREEN_UV, 0.0).rgb, 1.0); }",
	}
	for f: String in frag:
		var sh := Shader.new()
		sh.code = "shader_type canvas_item; " + frag[f]
		film._mat.shader = sh
		print("COST bare %-22s %+.2f ms" % [f, await _delta(func(on: bool) -> void: film._pass.visible = on)])
	film._mat.shader = full

## Lower-quartile cost of a switch, flipped back and forth so that other load on the GPU cancels out.
func _delta(flip: Callable) -> float:
	var vp := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	var ms := [PackedFloat32Array(), PackedFloat32Array()]
	for i in 30:
		flip.call(i % 2 == 1)
		for j in 14:
			await get_tree().process_frame
			if j > 5:
				ms[i % 2].append(RenderingServer.viewport_get_measured_render_time_gpu(vp))
	ms[0].sort()
	ms[1].sort()
	return ms[1][ms[1].size() / 4] - ms[0][ms[0].size() / 4]
