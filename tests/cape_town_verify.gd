extends Node3D
## Visual showcase & landmark verifier for Cape Town.
## Captures clean scenic camera frames (no HUD overlay) of:
##   1. Chapman's Peak Drive cliffs & rock-cut half-tunnel overhangs overlooking Hout Bay & Atlantic (golden hour)
##   2. Camps Bay beachfront palm strip with Table Mountain, Tablecloth cloud veil, Twelve Apostles & Lion's Head (golden hour)
##   3. Green Point Lighthouse (red-and-white striped + rotating beam) & glowing Cape Town Stadium bowl (dusk)
##   4. Table Mountain flat summit monolith + Upper Cableway Station + drifting Tablecloth cloud veil (golden hour)

const Main := preload("res://src/core/main.gd")

var _main: Node3D
var _cam: Camera3D
var _step := 0
var _wait := 0.0
var _shots: Array[Dictionary] = []

func _ready() -> void:
	_main = Main.new()
	add_child(_main)
	# Hide menu & song HUD for clean postcard & landmark verification captures
	for nm: String in ["song_sign", "menu", "cinema"]:
		var n := _main.get_node_or_null(nm)
		if n:
			n.set_process(false)
			if n is CanvasItem or n is Node3D:
				n.visible = false
	_cam = Camera3D.new()
	_cam.fov = 52.0
	_cam.far = 26000.0
	add_child(_cam)
	_cam.make_current()
	_shots = [
		{"name": "chapmans_panorama", "place": "chapmans_peak", "time": 18.0, "cam_lat": -34.08865, "cam_lon": 18.35485, "cam_dy": 6.2, "look_lat": -34.08650, "look_lon": 18.35630, "look_dy": 2.0, "out": "/tmp/ct_lm_chapmans.png"},
		{"name": "camps_bay_table",   "place": "camps_bay",     "time": 18.0, "cam_lat": -33.95240, "cam_lon": 18.37460, "cam_dy": 14.0, "look_lat": -33.95650, "look_lon": 18.40450, "look_dy": 420.0, "out": "/tmp/ct_lm_table_mtn.png"},
		{"name": "camps_bay_strip",   "place": "camps_bay",     "time": 18.0, "cam_lat": -33.95410, "cam_lon": 18.37665, "cam_dy": 3.4, "look_lat": -33.94920, "look_lon": 18.37820, "look_dy": 26.0, "out": "/tmp/ct_lm_camps_bay.png"},
		{"name": "green_point_dusk",  "place": "sea_point",     "time": 19.2, "cam_lat": -33.90220, "cam_lon": 18.40210, "cam_dy": 12.0, "look_lat": -33.90260, "look_lon": 18.40920, "look_dy": 18.0, "out": "/tmp/ct_lm_green_point.png"},
	]
	_setup_shot(0)

func _setup_shot(idx: int) -> void:
	var s: Dictionary = _shots[idx]
	Game.time_of_day = float(s.time)
	Game.day_length_min = 0.0
	var w: Node = Game.world
	var pose: Transform3D = w.pose_of(s.place)
	Game.car.freeze = true
	Game.car.place(pose)
	var lon0 := float(w.meta.origin[0])
	var lat0 := float(w.meta.origin[1])
	var cp := CapeTownLandmarks.to_map(float(s.cam_lat), float(s.cam_lon), lat0, lon0)
	w._scan(cp.x, cp.y)
	w._models_step(cp.x, cp.y)
	_wait = 2.6

func _process(dt: float) -> void:
	if _step >= _shots.size():
		return
	var w: Node = Game.world
	var s: Dictionary = _shots[_step]
	var lon0 := float(w.meta.origin[0])
	var lat0 := float(w.meta.origin[1])
	var cp := CapeTownLandmarks.to_map(float(s.cam_lat), float(s.cam_lon), lat0, lon0)
	var lp := CapeTownLandmarks.to_map(float(s.look_lat), float(s.look_lon), lat0, lon0)
	var cy: float = maxf(w.ground_y(cp.x, cp.y), 2.0) + float(s.cam_dy)
	var ly: float = maxf(w.ground_y(lp.x, lp.y), 2.0) + float(s.look_dy)
	var cpos := Vector3(cp.x - Game.origin_x, cy, cp.y - Game.origin_z)
	var lpos := Vector3(lp.x - Game.origin_x, ly, lp.y - Game.origin_z)
	if s.name == "camps_bay_strip":
		var p: Transform3D = Game.car.global_transform
		var back := p.basis.z
		cpos = p.origin + back * 8.2 + Vector3(0.0, 2.55, 0.0)
		lpos = p.origin - back * 45.0 + Vector3(0.0, 5.5, 0.0)
	_cam.make_current()
	_cam.global_position = cpos
	_cam.look_at(lpos, Vector3.UP)
	_wait -= dt
	if _wait <= 0.0:
		var img := get_viewport().get_texture().get_image()
		img.save_png(s.out)
		print("SAVED ", s.out)
		_step += 1
		if _step >= _shots.size():
			get_tree().quit()
		else:
			_setup_shot(_step)
