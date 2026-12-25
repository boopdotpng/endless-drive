extends CanvasLayer
## The menu: World Atlas places, the garage, the mood, and the live in-game Map Overlay.
## Built for a controller first (bumpers turn pages, touchpad opens map, D-pad or stick
## moves, Cross picks, Circle goes back); keyboard and mouse work too.

const WorldMap := preload("res://src/ui/world_map.gd")
const MapStore := preload("res://src/core/map_store.gd")
const SAVE := "user://settings.cfg"
const WORLDS: Array[Array] = [
	["highway", "Night Highway", "Endless lanes, easy traffic"],
	["pch", "Pacific Coast Highway", "Big Sur, California"],
	["sf", "San Francisco", "Over the hills to the Golden Gate"],
	["miami", "South Beach", "Ocean Drive, 1986"],
	["miami_city", "Miami", "Brickell & Downtown Miami"],
	["keys", "Overseas Highway", "Key Largo to Key West"],
	["city", "Neon Downtown", "Somewhere after midnight"],
	["manhattan", "Manhattan", "The Battery to the Bronx"],
	["london", "London", "Westminster to Tower Bridge"],
	["paris", "Paris", "Champs-Élysées to the Eiffel Tower"],
	["riviera", "French Riviera", "Nice to Monaco along the Corniche"],
	["alps", "Swiss Alps", "Furka Pass, 2,429 m"],
	["dubai", "Dubai", "Sheikh Zayed Road"],
	["hong_kong", "Hong Kong", "Victoria Peak to the Harbour"],
	["tokyo", "Tokyo", "Shuto Expressway"],
	["sydney", "Sydney", "Harbour Bridge to the Opera House"],
	["cape_town", "Cape Town", "Chapman's Peak & Table Mountain"],
	["rio", "Rio de Janeiro", "Copacabana to Sugarloaf"],
	["vegas", "Las Vegas", "Out of the desert, into the lights"],
	["valley", "The Valley", "California, late summer 1988"],
	["blue_ridge", "Blue Ridge Parkway", "Shenandoah to the Smokies"],
	["charlotte", "Uptown Charlotte", "The Queen City"],
]
const PAINTS: Array[Color] = [Color("1a1030"), Color("060608"), Color("ecebe4"), Color("aab2ba"), Color("cdbb95"), Color("8c1414"), Color("d3222a"), Color("ff8a00"), Color("f2c811"), Color("7fbfa6"), Color("0f7a4a"), Color("0b3b46"), Color("18c8c8"), Color("1f4fd8"), Color("7a2bd6"), Color("ff4fa3")]
const GLOWS: Array[Color] = [Color(0, 0, 0, 0), Color("ff2bd6"), Color("7a5cff"), Color("2b6bff"), Color("19f0e0"), Color("5affc0"), Color("ffb347"), Color("ff5a2b")]
const PAGES: Array[String] = ["Places", "Garage", "Mood", "Controls"]
const TITLE_ITEMS: Array[Dictionary] = [
	{"id": "drive", "label": "Drive"},
	{"id": "places", "label": "Choose a Place"},
	{"id": "garage", "label": "Garage"},
	{"id": "watch", "label": "Sit Back & Watch"},
	{"id": "mood", "label": "Mood & Settings"},
	{"id": "controls", "label": "Controls"},
	{"id": "quit", "label": "Quit Game", "action": true},
]

var main: Node
var cfg := ConfigFile.new()
var places: Array[Array] = []        ## WORLDS that can be driven, plus their picture (or null).
var place := 0
var page := 0
var rows: Array[Array] = [[], [], [], []] ## Per page: {label, text, step, frac, dots, action, run}
var row: Array[int] = [0, 0, 0, 0]
var pad := false                     ## Last input came from a controller.
var loading := ""                    ## World on its way, shown as a full postcard.
var title_open := false              ## Game Main Menu (shown on every fresh launch).
var title_row := 0                   ## Highlighted item on the Main Menu.
var from_title := false              ## True when Places/Garage/Mood/Controls was entered from Main Menu.
var map_open := false                ## Quick in-game Map Overlay (Touchpad / P).
var map_tab := 0                     ## 0 = This Area, 1 = World Map.
var quit_focus := false              ## Controller focus on bottom-right Quit Game button.
var world_map: WorldMap = WorldMap.new()

var _root: Control
var _view: Control
var _cam: Camera3D
var _angle := 0.0
var _sway := 0.0
var _orbit := Vector2.ZERO
var _card: SongCard
var _toast: Label
var _toast_t := 0.0
var _velocity: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _repeat := 0.0
var _held := Vector2i.ZERO
var _started := false
var _mouse_t := 0.0
var _paint := -1
var _load_t := 0.0
var _load_watch := false
var _load_status := "Loading roads & skyline..."
var _load_hold := false
var _drop_hold_key: Variant = null
var _drop_hold_pose := Transform3D.IDENTITY
var _drop_hold_t := 0.0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 10
	main = get_parent()
	cfg.load(SAVE)
	for w in WORLDS:
		if not main.MODES.has(w[0]) or not ResourceLoader.exists(main.MODES[w[0]]):
			continue
		var pic := "res://assets/postcards/%s.jpg" % w[0]
		var tex: Texture2D = load(pic) if ResourceLoader.exists(pic) else null
		places.append([w[0], w[1], w[2], tex])
	_cam = Camera3D.new()
	_cam.fov = 34.0
	_cam.far = 9000.0
	_cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	main.add_child.call_deferred(_cam)
	_rows()
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.visible = false
	add_child(_root)
	_view = load("res://src/ui/menu_view.gd").new()
	_view.menu = self
	add_child(_view)
	_toast = Label.new()
	_toast.add_theme_font_override("font", SongCard.make_font(["Avenir Next", "Helvetica Neue"], 500, false))
	_toast.add_theme_font_size_override("font_size", 20)
	_toast.anchor_top = 1.0
	_toast.anchor_bottom = 1.0
	_toast.offset_left = 40.0
	_toast.offset_top = -190.0
	_toast.modulate.a = 0.0
	add_child(_toast)
	visible = not main.args.has("clean")   ## For postcards.
	_restore.call_deferred()

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_MOUSE_EXIT:
		if Input.mouse_mode != Input.MOUSE_MODE_VISIBLE:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func music() -> Node:
	return main.get_node_or_null("music")

func loading_status() -> String:
	return _load_status

func loading_progress() -> float:
	if loading == "" or _load_status == "Ready":
		return 1.0
	return clampf(0.12 + 0.78 * (1.0 - exp(-_load_t * 0.9)), 0.12, 0.90)

func is_overlay_open() -> bool:
	return _root.visible or title_open or map_open or loading != ""

func current_place_title() -> String:
	for p: Array in places:
		if p[0] == Game.mode:
			return str(p[1])
	return Game.mode.capitalize()

func title_item_sub(id: String) -> String:
	match id:
		"drive": return current_place_title()
		"places":
			var missing := MapStore.missing_packs().size()
			if MapStore.is_downloading():
				return MapStore.download_status()
			if missing > 0:
				var have := places.size() - missing
				return "World Atlas  ·  %d/%d installed" % [maxi(have, 0), places.size()]
			return "World Atlas  ·  %d drives" % places.size()
		"garage": return Game.car.spec.title if Game.car and Game.car.spec else "12 cars"
		"watch": return "Autopilot  ·  Cinema"
		"mood": return "Time, weather, film & graphics"
		"controls": return "DualSense & keyboard"
		"quit": return "Exit to desktop"
	return ""

func _restore() -> void:
	var scripted: bool = main.args.has("shot") or main.args.has("bench") or main.args.has("mode")
	if music():
		music().hint.connect(func(t: String) -> void:
			toast(t)
			_toast_t = 2.2)
		main.get_node("recovery").hint.connect(func(_t: String) -> void: toast("%s puts you back on the road" % ("Triangle" if pad else "R")))
		_card = SongCard.new()
		_card.music = music()
		_card.anchor_top = 1.0
		_card.anchor_bottom = 1.0
		_card.offset_left = 40.0
		_card.offset_top = -140.0
		_card.offset_bottom = -36.0
		add_child(_card)
		move_child(_card, 0)
		# The roadside neon sign announces songs; the card steps in when it cannot.
		var sign_node: Node = main.get_node_or_null("song_sign")
		if sign_node and sign_node.has_signal("unplaced"):
			sign_node.connect("unplaced", _card.show_song)
		else:
			music().song_changed.connect(_card.show_song)
	_set_on("rumble", "strength", cfg.get_value("input", "rumble", 1.0))
	_set_on("triggers", "strength", cfg.get_value("input", "triggers", 0.7))
	_set_on("car_audio", "volume", cfg.get_value("sound", "road", 1.0))
	if not scripted:
		Game.car.apply_spec(CarSpec.find(cfg.get_value("car", "id", "wedge")))
		_dress()
		Game.traffic_density = cfg.get_value("world", "traffic", 0.5)
		var boot_mode: String = cfg.get_value("world", "mode", "highway")
		if not main.MODES.has(boot_mode) or not ResourceLoader.exists(main.MODES[boot_mode]) or not MapStore.is_installed(boot_mode):
			boot_mode = "highway"
		if Game.mode != boot_mode:
			loading = boot_mode
			_load_t = 0.0
			_load_status = "Loading roads & skyline..."
			main.start_mode(boot_mode)
		elif not (main.released and Game.world != null and (bool(Game.world.is_scene_ready()) if Game.world.has_method("is_scene_ready") else Game.world.is_ready_to_drive())):
			loading = boot_mode
			_load_t = 0.0
			_load_status = "Loading roads & skyline..."
		_quality(cfg.get_value("video", "quality", 2))
		_film(cfg.get_value("video", "film", -1))
		_set_on("film_mode", "letterbox", cfg.get_value("video", "letterbox", false))
	_sync_place()
	if main.args.has("loading"):
		loading = Game.mode
		_load_t = 0.85
		_load_hold = true
		_load_status = "Loading roads & skyline..."
	elif main.args.has("map"):
		var tab := int(main.args.get("map-tab", main.args.get("map_tab", "0")))
		open_map(tab)
		if main.args.has("map-cursor"):
			var parts := str(main.args.get("map-cursor", "0,0")).split(",")
			if parts.size() >= 2:
				world_map.cursor_map += Vector2(float(parts[0]), float(parts[1]))
				world_map.cursor_active = true
				world_map.update_snap(Game.world, true)
	elif main.args.has("title"):
		open_title()
	elif main.args.has("menu"):
		if main.args.has("page"):
			page = int(main.args.page)
		open()
	elif not scripted:
		open_title()

func _sync_place() -> void:
	for i in places.size():
		if places[i][0] == Game.mode:
			place = i
			return

func toast(text: String) -> void:
	_toast.text = text
	_toast_t = 7.0

func open_title() -> void:
	if not title_open and not _root.visible and not map_open:
		_velocity = [Game.car.linear_velocity, Game.car.angular_velocity]
	_root.visible = false
	map_open = false
	quit_focus = false
	from_title = false
	title_open = true
	main.get_node("autopilot").set_active(false)
	Game.menu_open = true
	Game.car.control_enabled = false
	Game.car.throttle = 0.0
	Game.car.steer = 0.0
	Game.car.freeze = true
	_sync_place()
	_orbit = Vector2.ZERO
	_angle = 0.0
	_cam.make_current()
	_view.queue_redraw()

func run_title_item(idx: int) -> void:
	title_row = clampi(idx, 0, TITLE_ITEMS.size() - 1)
	var id: String = TITLE_ITEMS[title_row].id
	match id:
		"drive":
			from_title = false
			title_open = false
			close()
		"places":
			open(0, true)
		"garage":
			open(1, true)
		"watch":
			from_title = false
			title_open = false
			close()
			main.get_node("autopilot").set_active(true)
		"mood":
			open(2, true)
		"controls":
			open(3, true)
		"quit":
			quit_game()

func open(target_page := -1, came_from_title := false) -> void:
	if map_open:
		map_open = false
	quit_focus = false
	if not _root.visible and not title_open:
		_velocity = [Game.car.linear_velocity, Game.car.angular_velocity]
	title_open = false
	from_title = came_from_title
	if target_page >= 0:
		page = clampi(target_page, 0, PAGES.size() - 1)
	main.get_node("autopilot").set_active(false)
	_root.visible = true
	Game.menu_open = true
	Game.car.control_enabled = false
	Game.car.throttle = 0.0
	Game.car.steer = 0.0
	Game.car.freeze = true
	_orbit = Vector2.ZERO
	_angle = 0.0
	_cam.make_current()

func close() -> void:
	_root.visible = false
	title_open = false
	from_title = false
	map_open = false
	quit_focus = false
	Game.menu_open = false
	Game.car.control_enabled = true
	if main.released and loading == "" and _drop_hold_key == null:
		Game.car.freeze = false
		Game.car.linear_velocity = _velocity[0]
		Game.car.angular_velocity = _velocity[1]
	main.camera.make_current()
	main.camera.snap()
	if not _started:
		_started = true
		toast("Handbrake, or brake hard into a turn, to drift. %s for the menu, %s for the map." % ["Options" if pad else "Esc", "Touchpad" if pad else "P"])
	cfg.save(SAVE)

func open_map(tab := 0) -> void:
	if not map_open and not _root.visible and not title_open:
		_velocity = [Game.car.linear_velocity, Game.car.angular_velocity]
	_root.visible = false
	title_open = false
	from_title = false
	quit_focus = false
	map_open = true
	map_tab = clampi(tab, 0, 1)
	Game.menu_open = true
	Game.car.control_enabled = false
	Game.car.throttle = 0.0
	Game.car.steer = 0.0
	Game.car.freeze = true
	_sync_place()
	world_map.prepare_local(Game.world, Game.mode, true)
	_view.queue_redraw()

func close_map() -> void:
	if not map_open:
		return
	map_open = false
	Game.menu_open = false
	if loading == "" and _drop_hold_key == null:
		Game.car.control_enabled = true
		if main.released:
			Game.car.freeze = false
			Game.car.linear_velocity = _velocity[0]
			Game.car.angular_velocity = _velocity[1]
	_view.queue_redraw()

func quit_game() -> void:
	cfg.save(SAVE)
	get_tree().quit()

func download_map(mode: String) -> void:
	if MapStore.is_installed(mode):
		return
	if MapStore.is_downloading():
		toast(MapStore.download_status())
		return
	MapStore.start_download(self, mode, func(_pack_id: String, _ok: bool, msg: String) -> void:
		toast(msg)
		_view.queue_redraw())
	_view.queue_redraw()

func download_all_maps() -> void:
	if MapStore.is_downloading():
		MapStore.cancel_download()
		toast("Map download cancelled")
		_view.queue_redraw()
		return
	if MapStore.missing_packs().is_empty():
		toast("All maps are already installed")
		return
	MapStore.start_download_all(self, func(_pack_id: String, _ok: bool, msg: String) -> void:
		toast(msg)
		_view.queue_redraw())
	_view.queue_redraw()

func cancel_map_download() -> void:
	MapStore.cancel_download()
	toast("Map download cancelled")
	_view.queue_redraw()

func go(watch := false) -> void:
	var mode: String = places[place][0]
	if not MapStore.is_installed(mode):
		download_map(mode)
		return
	map_open = false
	title_open = false
	from_title = false
	quit_focus = false
	if mode != Game.mode:
		_velocity = [Vector3.ZERO, Vector3.ZERO]
		_drop_hold_key = null
		loading = mode
		_load_t = 0.0
		_load_watch = watch
		_load_hold = false
		_load_status = "Loading roads & terrain..."
		_root.visible = false
		Game.menu_open = true
		Game.car.control_enabled = false
		Game.car.throttle = 0.0
		Game.car.steer = 0.0
		Game.car.freeze = true
		_view.queue_redraw()
		await get_tree().process_frame    ## Show the postcard before the work starts.
		await get_tree().process_frame
		main.start_mode(mode)
		cfg.set_value("world", "mode", mode)
		cfg.save(SAVE)
		main.camera.make_current()
		main.camera.snap()
		return
	close()
	if watch:
		main.get_node("autopilot").set_active(true)

func _finish_loading() -> void:
	var watch := _load_watch
	_load_watch = false
	_load_status = "Ready"
	loading = ""
	if _root.visible or title_open or map_open:
		return
	Game.menu_open = false
	Game.car.control_enabled = true
	if main.released:
		Game.car.freeze = false
		Game.car.linear_velocity = Vector3.ZERO
		Game.car.angular_velocity = Vector3.ZERO
	main.camera.make_current()
	main.camera.snap()
	if watch:
		main.get_node("autopilot").set_active(true)
	if not _started:
		_started = true
		toast("Handbrake, or brake hard into a turn, to drift. %s for the menu, %s for the map." % ["Options" if pad else "Esc", "Touchpad" if pad else "P"])

func journey_to(mode: String) -> void:
	var trip: Node = main.get_node_or_null("journey")
	if trip == null or mode == Game.mode or mode == "lot" or Game.mode == "lot":
		return
	if not MapStore.is_installed(mode):
		download_map(mode)
		return
	if map_open:
		close_map()
	else:
		close()
	if not trip.begin(mode, true):
		toast("Already on a journey")

func jump_to_landmark(lp: Dictionary) -> void:
	if lp.is_empty() or Game.world == null:
		return
	if Game.world.has_method("pose_of") and lp.has("id"):
		var pose: Transform3D = Game.world.pose_of(lp.id)
		_velocity = [Vector3.ZERO, Vector3.ZERO]
		Game.car.place(pose)
		main.camera.snap()
		close_map()
		toast("Jumped to %s" % lp.name)
	elif Game.world.has_method("teleport") and lp.get("station", -1) >= 0:
		_velocity = [Vector3.ZERO, Vector3.ZERO]
		close_map()
		Game.world.teleport(lp.station)
		main.camera.snap()
		toast("Jumped to %s" % lp.name)

func teleport_to_map(map_pos: Vector2) -> void:
	if Game.world == null:
		return
	world_map.cursor_map = map_pos
	world_map.cursor_active = true
	world_map.update_snap(Game.world, true)
	var info := world_map.snap_info()
	if not info.get("valid", false):
		toast("No drivable road near cursor")
		return
	var label: String = info.get("label", "Open Road")
	_velocity = [Vector3.ZERO, Vector3.ZERO]

	# 1. RealCity (all 17 real-world cities)
	if "lanes" in Game.world and Game.world.lanes != null and Game.world.has_method("_pose"):
		var gy: float = Game.world.ground_y(map_pos.x, map_pos.y) if Game.world.has_method("ground_y") else 0.0
		var at: Dictionary = Game.world.lanes.nearest(map_pos.x, gy, map_pos.y)
		if at.is_empty():
			toast("No road nearby")
			return
		var pose: Transform3D = Game.world._pose(at)
		if Game.world.has_method("ensure_ground"):
			Game.world.ensure_ground(pose.origin)
		Game.car.place(pose)
		main.camera.snap()
		close_map()
		toast("Dropped at %s" % label)
		return

	# 2. RouteWorld (PCH, Keys, Blue Ridge, Alps)
	if Game.world is RouteWorld and Game.world.data != null and Game.world.data.count > 0:
		var st: int = info.get("station", -1)
		if st < 0:
			st = clampi(Game.world.data.nearest(map_pos.x, map_pos.y), 4, Game.world.data.count - 5)
		close_map()
		Game.world.teleport(st)
		main.camera.snap()
		toast("Dropped at %s" % label)
		return

	# 3. Procedural StreamWorld (Endless City / Endless Highway)
	var snap_pos: Vector2 = info.pos
	var snap_dir: Vector2 = info.dir
	var dir3 := Vector3(snap_dir.x, 0.0, snap_dir.y).normalized()
	if dir3.length_squared() < 0.01:
		dir3 = -Game.car.global_basis.z
		dir3.y = 0.0
		dir3 = dir3.normalized() if dir3.length_squared() > 0.01 else Vector3.FORWARD
	var scene_pos := Vector3(snap_pos.x - Game.origin_x, float(info.y) + 0.15, snap_pos.y - Game.origin_z)
	var pose := Transform3D(Basis.looking_at(dir3, Vector3.UP), scene_pos)
	var chunk_key: Variant = info.get("chunk_key", null)
	if chunk_key != null and "chunks" in Game.world:
		var ready_now := false
		if Game.world.chunks.has(chunk_key):
			var c: Variant = Game.world.chunks[chunk_key]
			ready_now = c.next_shape >= c.shapes.size()
		if not ready_now:
			_drop_hold_key = chunk_key
			_drop_hold_pose = pose
			_drop_hold_t = 0.0
			Game.car.freeze = true
			Game.car.control_enabled = false
			Game.car.place(pose)
			main.camera.snap()
			close_map()
			toast("Dropped at %s" % label)
			return
	Game.car.place(pose)
	main.camera.snap()
	close_map()
	toast("Dropped at %s" % label)

# --- input ---

func _input(e: InputEvent) -> void:
	if e is InputEventJoypadButton or (e is InputEventJoypadMotion and absf(e.axis_value) > 0.4):
		pad = true
	elif e is InputEventMouseMotion and e.relative.length() > 1.0:
		_mouse_t = 3.5
	elif e is InputEventMouseButton:
		pad = false
		_mouse_t = 3.5
	elif e is InputEventKey:
		pad = false

func _process(dt: float) -> void:
	world_map.tick(dt)

	# Keep the car frozen while loading, map is open, or waiting briefly for a procedural drop chunk.
	if loading != "":
		if Game.car:
			Game.car.freeze = true
			Game.car.control_enabled = false
		_load_t += dt
		var world_ready: bool = main.released and Game.world != null and (
			bool(Game.world.is_scene_ready()) if Game.world.has_method("is_scene_ready") else Game.world.is_ready_to_drive()
		)
		if not main.released:
			_load_status = "Loading roads & terrain..."
		elif not world_ready:
			_load_status = "Loading roads & skyline..."
		else:
			_load_status = "Ready"
		var min_t := 0.0 if DisplayServer.get_name() == "headless" else 0.35
		if not _load_hold and ((world_ready and _load_t >= min_t) or _load_t >= 5.5):
			_finish_loading()
	elif _drop_hold_key != null:
		_drop_hold_t += dt
		var done: bool = _drop_hold_t >= 2.5 or Game.world == null or not ("chunks" in Game.world)
		if not done and Game.world.chunks.has(_drop_hold_key):
			var c: Variant = Game.world.chunks[_drop_hold_key]
			done = c.next_shape >= c.shapes.size()
		if done:
			_drop_hold_key = null
			if not _root.visible and not title_open and not map_open and loading == "":
				Game.car.place(_drop_hold_pose)
				Game.car.freeze = false
				Game.car.control_enabled = true
				main.camera.snap()
		elif Game.car:
			Game.car.freeze = true
			Game.car.control_enabled = false

	# Keep the car frozen if title screen or map overlay opened before main.released became true.
	if (map_open or title_open) and Game.car and not Game.car.freeze:
		Game.car.freeze = true
		Game.car.control_enabled = false

	# Mouse cursor visibility: never hide when unfocused, in menu/map/loading, in tests,
	# or when no controller is present; only hide after 3.5 s stillness while actively driving.
	_mouse_t = maxf(_mouse_t - dt, 0.0)
	var win := get_window()
	var focused := win != null and win.has_focus()
	var always_visible := (not focused) or _root.visible or title_open or map_open or loading != "" or OS.has_environment("ENDLESS_DRIVE_TEST")
	var pad_absent := (not pad) and Input.get_connected_joypads().is_empty()
	var show_mouse := always_visible or _mouse_t > 0.0 or pad_absent
	var want := Input.MOUSE_MODE_VISIBLE if show_mouse else Input.MOUSE_MODE_HIDDEN
	if Input.mouse_mode != want:
		Input.mouse_mode = want

	if Input.is_action_just_pressed("map") and loading == "":
		if map_open:
			close_map()
		elif title_open:
			open(0, true)
		elif _root.visible:
			if page != 0:
				page = 0
				quit_focus = false
			elif from_title:
				open_title()
			else:
				close()
		else:
			open_map(0)
	elif map_open and (Input.is_action_just_pressed("back") or Input.is_action_just_pressed("menu")):
		close_map()
	elif title_open and loading == "":
		_navigate_title(dt)
	elif Input.is_action_just_pressed("menu") or (_root.visible and Input.is_action_just_pressed("back")):
		if _root.visible:
			if from_title:
				open_title()
			else:
				close()
		elif loading == "":
			open()
	elif map_open and loading == "":
		_navigate_map(dt)
	elif _root.visible and loading == "":
		_navigate(dt)

	if _card:
		_card.visible = not _root.visible and not title_open and not map_open and loading == ""
	_toast_t = maxf(_toast_t - dt, 0.0)
	_toast.modulate.a = 0.0 if _root.visible or title_open or map_open or loading != "" else minf(minf(_toast_t, 1.0), 7.0 - _toast_t) * 0.9
	if _root.visible or title_open:
		_film_camera(dt)

func _navigate_title(dt: float) -> void:
	if Input.is_action_just_pressed("pick"):
		run_title_item(title_row)
		return
	var d := _dpad_step(dt)
	if d.y != 0:
		title_row = posmod(title_row + d.y, TITLE_ITEMS.size())

func _navigate(dt: float) -> void:
	if Input.is_action_just_pressed("tab_next"):
		turn(1)
		return
	elif Input.is_action_just_pressed("tab_prev"):
		turn(-1)
		return
	if quit_focus:
		if Input.is_action_just_pressed("pick"):
			quit_game()
			return
		var dq := _dpad_step(dt)
		if dq.y < 0 or dq.x != 0:
			quit_focus = false
		return
	if Input.is_action_just_pressed("pick"):
		if page == 0:
			go()
		else:
			var r: Dictionary = rows[page][row[page]] if not rows[page].is_empty() else {}
			if r.has("run"):
				r.run.call()
			else:
				step(1)
	elif page == 0 and Input.is_action_just_pressed("watch"):
		go(true)
	elif page == 0 and (Input.is_action_just_pressed("next_place") or (pad and Input.is_action_just_pressed("reset"))):
		journey_to(places[place][0])
	var d := _dpad_step(dt)
	if d.x != 0:
		if page == 0:
			place = posmod(place + d.x, places.size())
		else:
			step(d.x)
	elif d.y != 0:
		if page == 0:
			if world_map.step_vertical(self, d.y):
				quit_focus = true
		elif page == 3 and d.y > 0:
			quit_focus = true
		elif not rows[page].is_empty():
			row[page] = posmod(row[page] + d.y, rows[page].size())

func _navigate_map(dt: float) -> void:
	if Input.is_action_just_pressed("tab_next") or Input.is_action_just_pressed("tab_prev"):
		map_tab = 1 - map_tab
		if map_tab == 0:
			world_map.prepare_local(Game.world, Game.mode, false)
	if map_tab == 0:
		# Left Stick (controller) or WASD (keyboard) moves the freehand cursor across the map
		var lstick := Vector2(Input.get_joy_axis(0, JOY_AXIS_LEFT_X), Input.get_joy_axis(0, JOY_AXIS_LEFT_Y))
		if lstick.length() < 0.18:
			lstick = Vector2.ZERO
		else:
			lstick = lstick.normalized() * pow((lstick.length() - 0.18) / 0.82, 1.4)
		if not pad:
			var kb := Vector2(
				(1.0 if Input.is_key_pressed(KEY_D) else 0.0) - (1.0 if Input.is_key_pressed(KEY_A) else 0.0),
				(1.0 if Input.is_key_pressed(KEY_S) else 0.0) - (1.0 if Input.is_key_pressed(KEY_W) else 0.0)
			)
			if kb.length_squared() > 0.0:
				lstick = kb.normalized()
		if lstick.length_squared() > 0.0:
			world_map.move_cursor_screen(lstick * dt * 540.0)

		# Right Stick pans the camera directly
		var stick := Input.get_vector("look_left", "look_right", "look_up", "look_down", 0.18)
		if stick.length_squared() > 0.0:
			world_map.pan_local(-stick * dt * 520.0)

		# Triggers (L2 / R2) or keyboard +/- zoom smoothly
		var zoom_in := maxf(Input.get_joy_axis(0, JOY_AXIS_TRIGGER_RIGHT), 1.0 if (Input.is_key_pressed(KEY_EQUAL) or Input.is_key_pressed(KEY_KP_ADD)) else 0.0)
		var zoom_out := maxf(Input.get_joy_axis(0, JOY_AXIS_TRIGGER_LEFT), 1.0 if (Input.is_key_pressed(KEY_MINUS) or Input.is_key_pressed(KEY_KP_SUBTRACT)) else 0.0)
		if zoom_in > 0.15:
			world_map.zoom_local(1.0 + zoom_in * dt * 1.4)
		elif zoom_out > 0.15:
			world_map.zoom_local(1.0 / (1.0 + zoom_out * dt * 1.4))

		if Input.is_action_just_pressed("look_back") or Input.is_action_just_pressed("camera"):
			world_map.center_on_car(false)

		var d := _dpad_step(dt)
		if d != Vector2i.ZERO:
			if world_map.has_landmarks():
				world_map.step_landmark(d.x if d.x != 0 else d.y)
			else:
				world_map.move_cursor_screen(Vector2(d) * 56.0)

		if Input.is_action_just_pressed("pick"):
			var lp := world_map.selected_landmark()
			if not lp.is_empty():
				jump_to_landmark(lp)
			else:
				teleport_to_map(world_map.cursor_map)
	else:
		# World Atlas tab inside Map Overlay
		if Input.is_action_just_pressed("pick"):
			if places[place][0] == Game.mode:
				close_map()
			else:
				go()
		elif Input.is_action_just_pressed("watch"):
			go(true)
		elif Input.is_action_just_pressed("next_place") or (pad and Input.is_action_just_pressed("reset")):
			journey_to(places[place][0])
		var d := _dpad_step(dt)
		if d.x != 0:
			place = posmod(place + d.x, places.size())
		elif d.y != 0:
			world_map.step_vertical(self, d.y)

func _dpad_step(dt: float) -> Vector2i:
	var d := Vector2i.ZERO
	if Input.is_action_pressed("ui_left"): d.x = -1
	elif Input.is_action_pressed("ui_right"): d.x = 1
	elif Input.is_action_pressed("ui_up"): d.y = -1
	elif Input.is_action_pressed("ui_down"): d.y = 1
	_repeat -= dt
	if d == _held and (d == Vector2i.ZERO or _repeat > 0.0):
		return Vector2i.ZERO
	_repeat = 0.13 if d == _held else 0.42
	_held = d
	return d

func turn(by: int) -> void:
	quit_focus = false
	page = posmod(page + by, PAGES.size())

func step(dir: int) -> void:
	if rows[page].is_empty():
		return
	rows[page][row[page]].step.call(dir)

func _film_camera(dt: float) -> void:
	var stick := Input.get_vector("look_left", "look_right", "look_up", "look_down", 0.18)
	# Gentle squared curve so orbiting in Main Menu/Garage/Places feels silky and controlled.
	_angle += stick.x * absf(stick.x) * dt * 1.15
	_sway += dt
	var yaw := Game.car.global_rotation.y + PI + (0.58 if title_open else 0.42) + sin(_sway * (0.12 if title_open else 0.16)) * 0.18 + _angle
	_orbit.y = clampf(_orbit.y + stick.y * absf(stick.y) * dt * 0.55, -0.35, 0.7)
	var want: Vector3 = Vector3(7.4, 1.15, 1.45) if title_open else [Vector3(8.6, 1.5, -0.55), Vector3(7.4, 0.95, -0.1), Vector3(9.4, 1.9, 1.5), Vector3(11.0, 2.4, 0.0)][page]
	_orbit.x = lerpf(_orbit.x if _orbit.x > 0.0 else want.x, want.x, 1.0 - exp(-dt * 4.0))
	var c: Vector3 = Game.car.global_position + Vector3.UP * 0.55
	var eye := c + Vector3(sin(yaw) * _orbit.x, want.y + _orbit.y * 3.0 - 0.55, cos(yaw) * _orbit.x)
	if _cam.is_inside_tree():
		var side := (c - eye).cross(Vector3.UP).normalized()
		var drop := 0.25 if title_open else (0.75 if page < 2 else 0.1)
		_cam.look_at_from_position(eye, c - side * want.z + Vector3.DOWN * drop, Vector3.UP)

# --- settings ---

func _set_on(node: String, property: String, value: Variant) -> void:
	var n: Node = main.get_node_or_null(node)
	if n and property in n:
		n.set(property, value)

func visual() -> CarVisual:
	for c in Game.car.get_children():
		if c is CarVisual:
			return c
	return null

## Paint, wheels and glow the player chose for this car.
func _dress() -> void:
	var v := visual()
	var id: String = Game.car.spec.id
	_paint = cfg.get_value("paint", id, -1)
	v.paint = PAINTS[_paint] if _paint >= 0 else Game.car.spec.paint
	v.wheel_style = cfg.get_value("wheels", id, -1)
	var g: int = cfg.get_value("glow", id, -1)
	if g == GLOWS.size():
		v.underglow_music = true
		v.underglow_strength = 0.40
	elif g >= 0 and g < GLOWS.size():
		v.underglow_music = false
		v.underglow = GLOWS[g]
		v.underglow_strength = 0.0 if g == 0 else 0.35
	else:
		v.underglow_music = false

func _pick_car(dir: int) -> void:
	var all := CarSpec.all()
	var i := posmod(all.find(Game.car.spec) + dir, all.size())
	Game.car.apply_spec(all[i])
	cfg.set_value("car", "id", all[i].id)
	_dress()

func _quality(level: int) -> void:
	var a: Node = main.get_node_or_null("atmosphere")
	if a and a.has_method("set_quality"):
		a.set_quality(level)
	cfg.set_value("video", "quality", level)

func _film(look: int) -> void:
	var f: Node = main.get_node_or_null("film_mode")
	if f:
		if look >= 0:
			f.look = look
		f.set_enabled(look >= 0)
	cfg.set_value("video", "film", look)

func _dial(p: int, label: String, lo: float, hi: float, by: float, read: Callable, write: Callable, show: Callable, wrap := false) -> void:
	rows[p].append({"label": label, "text": func() -> String: return show.call(read.call()),
		"frac": func() -> float: return clampf((read.call() - lo) / (hi - lo), 0.0, 1.0),
		"put": func(f: float) -> void: write.call(snappedf(lo + clampf(f, 0.0, 1.0) * (hi - lo) * (0.9999 if wrap else 1.0), by)),
		"step": func(d: int) -> void: write.call(snappedf(fposmod(read.call() + d * by - lo, hi - lo) + lo if wrap else clampf(read.call() + d * by, lo, hi), by))})

func _choice(p: int, label: String, count: int, read: Callable, write: Callable, show: Callable, dots: Array = []) -> void:
	rows[p].append({"label": label, "dots": dots, "at": read, "text": func() -> String: return show.call(read.call()),
		"step": func(d: int) -> void: write.call(posmod(read.call() + d, count)),
		"set": write})

func _rows() -> void:
	var percent := func(v: float) -> String: return "Off" if v < 0.01 else "%d%%" % roundi(v * 100)
	var id := func() -> String: return Game.car.spec.id
	rows[1].append({"label": "Car", "text": func() -> String: return "%d of %d" % [CarSpec.all().find(Game.car.spec) + 1, CarSpec.all().size()], "step": _pick_car})
	_choice(1, "Paint", PAINTS.size(), func() -> int: return _paint, func(i: int) -> void:
		cfg.set_value("paint", id.call(), i)
		_dress(), func(i: int) -> String: return "Factory" if i < 0 else "", PAINTS)
	_choice(1, "Wheels", CarVisual.WHEEL_STYLES.size() + 1, func() -> int: return visual().wheel_style + 1, func(i: int) -> void:
		cfg.set_value("wheels", id.call(), i - 1)
		_dress(), func(i: int) -> String: return "Factory" if i == 0 else CarVisual.WHEEL_STYLES[i - 1].capitalize())
	var glow_dots: Array[Color] = GLOWS.duplicate()
	glow_dots.append(Color("38f6ff"))
	_choice(1, "Underglow", GLOWS.size() + 1, func() -> int: return clampi(cfg.get_value("glow", id.call(), 1), 0, GLOWS.size()), func(i: int) -> void:
		cfg.set_value("glow", id.call(), i)
		_dress(), func(i: int) -> String: return "Off" if i == 0 else ("Sync to music" if i == GLOWS.size() else ""), glow_dots)

	_dial(2, "Time", 0, 24, 0.25, func() -> float: return Game.time_of_day, func(v: float) -> void: Game.time_of_day = v,
		func(v: float) -> String: return "%d:%02d" % [int(v), int(fmod(v, 1.0) * 60)], true)
	_dial(2, "A day lasts", 0, 60, 4, func() -> float: return Game.day_length_min, func(v: float) -> void: Game.day_length_min = v,
		func(v: float) -> String: return "Forever" if v == 0.0 else "%d minutes" % v)
	_dial(2, "Rain", 0, 1, 0.1, func() -> float: return Game.rain, func(v: float) -> void:
		_set_on("atmosphere", "weather_locked", true)
		Game.rain = v
		Game.wetness = 0.0 if v == 0.0 else maxf(v, 0.6), percent)
	_dial(2, "Traffic", 0, 1, 0.1, func() -> float: return Game.traffic_density, func(v: float) -> void:
		Game.traffic_density = v
		cfg.set_value("world", "traffic", v), percent)
	_dial(2, "Wet roads", 0, 1, 0.1, func() -> float: return Game.wetness, func(v: float) -> void:
		_set_on("atmosphere", "weather_locked", true)
		Game.wetness = v, func(v: float) -> String: return "Dry" if v < 0.01 else "%d%%" % roundi(v * 100))
	var trip: Node = main.get_node_or_null("journey")
	if trip:
		if trip.every == 0:         ## Unless the command line chose.
			trip.every = clampi(cfg.get_value("journey", "every", 0), 0, trip.EVERY.size() - 1)
		trip.shuffle = cfg.get_value("journey", "shuffle", false)
		_choice(2, "Next place", trip.EVERY.size(), func() -> int: return trip.every, func(i: int) -> void:
			trip.every = i
			cfg.set_value("journey", "every", i), func(i: int) -> String: return "Off" if i == 0 else "Every %d minutes" % trip.EVERY[i])
		_choice(2, "Order", 2, func() -> int: return int(trip.shuffle), func(i: int) -> void:
			trip.shuffle = i == 1
			cfg.set_value("journey", "shuffle", i == 1), func(i: int) -> String: return ["Journey", "Shuffle"][i])
	_choice(2, "Film", 5, func() -> int:
		var f: Node = main.get_node_or_null("film_mode")
		return f.look + 1 if f and f.enabled else 0, func(i: int) -> void: _film(i - 1),
		func(i: int) -> String: return "Off" if i == 0 else main.get_node("film_mode").LOOKS[i - 1])
	_choice(2, "Widescreen bars", 2, func() -> int: return int(cfg.get_value("video", "letterbox", false)), func(i: int) -> void:
		cfg.set_value("video", "letterbox", i == 1)
		_set_on("film_mode", "letterbox", i == 1), func(i: int) -> String: return ["Off", "On, with film"][i])
	_choice(2, "Graphics", 3, func() -> int: return cfg.get_value("video", "quality", 2), _quality, func(i: int) -> String: return ["Fast", "Balanced", "Beautiful"][i])
	_dial(2, "Road sounds", 0, 1, 0.1, func() -> float: return cfg.get_value("sound", "road", 1.0), func(v: float) -> void:
		cfg.set_value("sound", "road", v)
		_set_on("car_audio", "volume", v), percent)
	_dial(2, "Trigger feel", 0, 1, 0.1, func() -> float: return cfg.get_value("input", "triggers", 0.7), func(v: float) -> void:
		cfg.set_value("input", "triggers", v)
		_set_on("triggers", "strength", v), percent)
	_dial(2, "Crash rumble", 0, 1, 0.1, func() -> float: return cfg.get_value("input", "rumble", 1.0), func(v: float) -> void:
		cfg.set_value("input", "rumble", v)
		_set_on("rumble", "strength", v), percent)
	rows[2].append({
		"label": "Maps",
		"text": func() -> String:
			if MapStore.is_downloading():
				return MapStore.download_status() + "  (Cancel)"
			var miss := MapStore.missing_packs()
			if miss.is_empty():
				return "All %d places installed" % places.size()
			return "Download all (%d · %s)" % [miss.size(), MapStore.format_size(MapStore.missing_size_mb())],
		"step": func(_d: int) -> void: pass,
		"run": download_all_maps,
	})
	rows[2].append({
		"label": "Main Menu",
		"text": func() -> String: return "Return to title screen",
		"step": func(_d: int) -> void: pass,
		"run": open_title,
	})
	rows[2].append({
		"label": "Quit Game",
		"action": true,
		"text": func() -> String: return "Exit to desktop",
		"step": func(_d: int) -> void: pass,
		"run": quit_game,
	})
