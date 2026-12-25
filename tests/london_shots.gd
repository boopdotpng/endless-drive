extends Node3D
## Multi-view visual verification harness for Central London covering every former slab-intrusion zone
## (Westminster, South Bank/residential bus street, City of London, Mayfair/Buckingham, Tower Bridge,
## Piccadilly, Soho/Regent St, Bloomsbury, plus a daylight pass).
## Usage: tools/run.sh gpu res://tests/london_shots.tscn -- --mode=london --dir=/tmp/london_shots
func _ready() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var out_dir: String = args.get("dir", "/tmp/london_shots")
	DirAccess.make_dir_recursive_absolute(out_dir)
	var main: Node = load("res://main.tscn").instantiate()
	add_child(main)
	Game.day_length_min = 0.0
	var t0 := Time.get_ticks_msec()
	while not main.released and Time.get_ticks_msec() - t0 < 25000:
		await get_tree().process_frame
	var world: Node = Game.world

	# Shots: [filename, place_or_map_pose, time_of_day, wetness]
	# place_or_map_pose is either a named place String or [lon, lat, heading_deg] snapped to nearest lane.
	var shot_list: Array = [
		["01_westminster_night",  "westminster",                  20.5, 0.75],
		["02_south_bank_street",  [-0.1145, 51.4985, 250.0],      20.5, 0.75],  # South of z=+300 (old south carpet +2.9m slab!)
		["03_city_night",         "city",                         20.5, 0.75],  # North of z=-700 (old north carpet +9.8m slab!)
		["04_soho_oxford_street", [-0.1365, 51.5152, 80.0],       20.5, 0.75],  # Oxford St / Soho (old north carpet slab!)
		["05_mayfair_park_lane",  [-0.1535, 51.5085, 340.0],      20.5, 0.75],  # West of x=-1550 (old west carpet +8m slab!)
		["06_buckingham_mall",    "buckingham",                   20.5, 0.75],  # The Mall -> Buckingham Palace
		["07_tower_bridge_night", "tower_bridge",                 20.5, 0.75],  # East of x=+1550 (old east carpet over Thames!)
		["08_piccadilly_night",   "piccadilly",                   20.5, 0.75],  # Piccadilly Circus + double-decker bus
		["09_embankment_bus",     [-0.1225, 51.5042, 195.0],      20.5, 0.75],  # Victoria Embankment tree-lined street + bus
		["10_bloomsbury_day",     [-0.1260, 51.5185, 250.0],      14.0, 0.15],  # Daytime check north of z=-700
		["11_whitehall_bus_box",  [-0.1265, 51.5043, 352.0],      20.5, 0.75],  # Whitehall kerbside double-decker bus + red phone box
		["12_edge_south_lambeth", [-0.1150, 51.4910, 180.0],      20.5, 0.75],  # Extreme south edge (z~+1720, near south carpet border)
		["13_edge_north_euston",  [-0.1300, 51.5225,   0.0],      20.5, 0.75],  # Extreme north edge (z~-1780, near north carpet border)
		["14_edge_east_wapping",  [-0.0710, 51.5085,  90.0],      20.5, 0.75],  # Extreme east edge (x~+3050, near east carpet border)
	]
	if args.has("only"):
		var want := str(args.only).split(",")
		shot_list = shot_list.filter(func(x: Array) -> bool: return want.has(x[0]))

	for child in main.get_children():
		if child is CanvasLayer:
			child.visible = false

	var lat0: float = world.meta.origin[1]
	var lon0: float = world.meta.origin[0]

	for spec: Array in shot_list:
		var fname: String = spec[0]
		Game.time_of_day = float(spec[2])
		Game.wetness = float(spec[3])
		var pose: Transform3D
		if spec[1] is String:
			pose = world.pose_of(spec[1])
		else:
			var ll: Array = spec[1]
			var p: Vector2 = LondonLandmarks.to_map(float(ll[1]), float(ll[0]), lat0, lon0)
			var h := deg_to_rad(float(ll[2]))
			var at: Dictionary = world.lanes.nearest(p.x, world.ground_y(p.x, p.y), p.y, Vector2(sin(h), -cos(h)))
			pose = world._pose(at)
			world.ensure_ground(pose.origin)
		Game.car.global_transform = pose
		Game.car.linear_velocity = Vector3.ZERO
		Game.car.angular_velocity = Vector3.ZERO
		Game.car.freeze = true
		for _f in 3:
			await get_tree().process_frame
		main.camera.make_current()
		main.camera.snap()
		var s0 := Time.get_ticks_msec()
		# Wait until world tiles + distant city horizon have finished building and faded in!
		while Time.get_ticks_msec() - s0 < 2800 or (not world.is_loaded() and Time.get_ticks_msec() - s0 < 12000):
			await get_tree().process_frame
		for _i in 6:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		var path := "%s/%s.png" % [out_dir, fname]
		img.save_png(path)
		print("SHOT %s saved (%d ms, pos=%s, draws=%d, prims=%dk)" % [
			fname, Time.get_ticks_msec() - s0,
			str(Vector3(Game.car.global_position.x + Game.origin_x, Game.car.global_position.y, Game.car.global_position.z + Game.origin_z).round()),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME) / 1000
		])
	get_tree().quit()
