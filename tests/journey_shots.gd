extends Node
## Captures 6 real in-engine GPU screenshots of the Journey passage visuals:
## 1) Tunnel mouth approach (destination sign emerging through dusk mist)
## 2) Inside tunnel (wet puddle reflections, sodium strips, glowing dado stripe, ribs & curbs)
## 3) Open-air bridge passage (cable-stayed pylon, water, sodium lamp reflections)
## 4) Open-air rain passage (pouring rain, mirror-wet asphalt, sodium pools)
## 5) Open-air forest passage (misty pines, ferns, guardrail cat's-eyes)
## 6) Arrival title reveal in Tokyo (place_title.gd + parting mist)
## CLI: --out=/abs/dir
const Passage := preload("res://src/journey/passage.gd")
const Kit := preload("res://src/journey/passage_kit.gd")
const Road := preload("res://src/journey/road_ahead.gd")

var main: Node
var out_dir := "/tmp"

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out_dir = a.get_slice("=", 1)
	main = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	var j: Node = main.get_node("journey")
	j.every = 0
	# Hide menu & toasts cleanly.
	var menu := main.get_node_or_null("menu")
	if menu:
		menu.visible = false

	# --- Shot 1: Tunnel mouth approach on PCH at golden dusk ---
	Game.day_length_min = 0.0
	Game.time_of_day = 18.25
	Game.wetness = 0.45
	Game.rain = 0.0
	main.start_mode("pch")
	await _wait_ready()
	var atmo := main.get_node_or_null("atmosphere")
	if atmo and atmo.has_method("snap"):
		atmo.snap()
	var lanes := Game.world.get_lanes(Game.car.global_position, 900.0)
	var road := Road.chain(lanes, Game.car.global_position, -Game.car.global_basis.z, 900.0)
	var plan := Road.fit(road, lanes, 48.0, 500.0, 172.0)
	if plan.ok:
		var p1 := Passage.new()
		p1.scene = "tunnel"
		p1.title = "San Francisco"
		p1.tint = Color("ff6b3d")
		p1.berm = true
		Kit.dress("tunnel", 0, p1.tint)
		p1.lay(plan, Vector3.ZERO)
		for k in 40:
			p1.grow(0.0, false, 0.0)
		p1.tail_end = p1.pts.size() - 1
		Kit.home(Vector3.ZERO)
		main.add_child(p1)
		p1.build_all()
		# Place car 46 m before the mouth, facing directly into it.
		var fwd := Road.flat(p1.pts[1] - p1.pts[0])
		var right := p1.right(0)
		var pos := p1.pts[0] - fwd * 46.0 + right * p1.lane[0] + Vector3.UP * 0.25
		Game.car.place(Transform3D(Basis.looking_at(fwd, Vector3.UP), pos))
		Game.car.linear_velocity = fwd * 22.0
		main.camera.snap()
		if atmo and "env" in atmo:
			atmo.env.fog_density = 0.0045
		await _settle_and_snap("shot_1_approach.png")
		p1.queue_free()
		await get_tree().process_frame

	# --- Shots 2-5: Passage scenes (tunnel, bridge, rain, forest) ---
	var shots := [
		["shot_2_tunnel.png", "tunnel", "London", Color("ff4a5e"), 0, 22.0, 0.85, 0.0, false, 0.0065],
		["shot_3_bridge.png", "bridge", "San Francisco", Color("ff6b3d"), 0, 19.3, 0.70, 0.0, true, 0.0050],
		["shot_4_rain.png", "rain", "Tokyo", Color("ff3d7a"), 0, 22.2, 0.98, 0.85, true, 0.0072],
		["shot_5_forest.png", "forest", "Blue Ridge Parkway", Color("9fe08a"), 0, 7.1, 0.35, 0.0, true, 0.0082],
	]
	for s: Array in shots:
		var fname: String = s[0]
		var scene_name: String = s[1]
		var title: String = s[2]
		var tint: Color = s[3]
		var lamps: int = s[4]
		Game.time_of_day = s[5]
		Game.wetness = s[6]
		Game.rain = s[7]
		var open_air: bool = s[8]
		var fog_d: float = s[9]
		if atmo and atmo.has_method("snap"):
			atmo.snap()
		var p := _make_demo_passage(scene_name, title, tint, lamps, open_air)
		main.add_child(p)
		p.build_all()
		var old_w := Game.world
		if is_instance_valid(old_w):
			old_w.visible = false
		Game.world = p
		var idx := 48 if not open_air else 95
		p.at = idx
		var pose := p.pose(idx)
		Game.car.place(pose)
		Game.car.linear_velocity = -pose.basis.z * 26.0
		main.camera.snap()
		if atmo and "env" in atmo:
			atmo.env.fog_density = fog_d
			Kit.daylight(atmo.env.fog_light_color)
		await _settle_and_snap(fname)
		Game.world = old_w
		if is_instance_valid(old_w):
			old_w.visible = true
		p.queue_free()
		await get_tree().process_frame

	# --- Shot 6: Arrival & place_title.gd reveal in Tokyo ---
	Game.time_of_day = 22.5
	Game.wetness = 0.90
	Game.rain = 0.0
	main.start_mode("tokyo")
	await _wait_ready()
	if atmo and atmo.has_method("snap"):
		atmo.snap()
	if atmo and "env" in atmo:
		atmo.env.fog_density = 0.0022
	j._title.show_place("Tokyo", "Shuto Expressway", Color("ff3d7a"))
	j._title._t = 2.4
	main.camera.snap()
	await _settle_and_snap("shot_6_arrival.png")

	print("SHOTS OK")
	get_tree().quit(0)

func _make_demo_passage(scene_name: String, title: String, tint: Color, lamps: int, open_air: bool) -> Passage:
	var p := Passage.new()
	p.scene = scene_name
	p.title = title
	p.tint = tint
	Kit.dress(scene_name, lamps, tint)
	p.root.position = Vector3(0.0, 3000.0, 0.0)
	Kit.home(p.root.position)
	# Seed a clean straight start, then curve gently through tunnel and open air.
	var pl := Road.Plan.new()
	pl.ok = true
	pl.lo = -4.2
	pl.hi = 4.2
	for i in 24:
		pl.line.append(Vector3(0.0, 0.0, -i * Road.STEP))
		pl.tilt.append(0.0)
	p.lay(pl, Vector3.ZERO)
	p.tail_end = p.pts.size() - 1
	p.lane_to = 1.8
	for i in 190:
		var k := sin(i * 0.032) * 0.0016
		var is_open := open_air and i >= 32 and i <= 155
		p.grow(k, is_open, 0.0)
	p.finish()
	return p

func _wait_ready() -> void:
	var t0 := Time.get_ticks_msec()
	while not main.released and Time.get_ticks_msec() - t0 < 25000:
		await get_tree().process_frame
	for i in 30:
		await get_tree().process_frame

func _settle_and_snap(fname: String) -> void:
	for i in 12:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var path := out_dir.path_join(fname)
	get_viewport().get_texture().get_image().save_png(path)
	print("SAVED ", path)
