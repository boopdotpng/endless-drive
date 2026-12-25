extends Node3D
## Contact sheet. After "--": --view=rear|front|side|top|low|chase --cars=a,b --night=0..1 --shot=FILE --lights
var args := {}
var cars: Array[Car] = []
var cam := Camera3D.new()

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	Game.day_length_min = 0.0
	Game.wetness = float(args.get("wet", "0.3"))
	get_viewport().msaa_3d = Viewport.MSAA_4X
	_stage()
	var ids: PackedStringArray = args.cars.split(",") if args.has("cars") else PackedStringArray()
	for s in CarSpec.all():
		if not ids.is_empty() and not s.id in ids:
			continue
		var c := Car.new()
		c.freeze = true
		c.apply_spec(s)
		c.wheel_length = [0.248, 0.248, 0.248, 0.248]
		var v := CarVisual.new()
		if args.has("style"):
			v.wheel_style = int(args.style)
		c.add_child(v)
		add_child(c)
		c.set_physics_process(false)
		c.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		cars.append(c)
	add_child(cam)
	cam.make_current()
	await get_tree().create_timer(2.0).timeout
	var all := cars.duplicate()
	var per := int(args.get("per", "99"))
	for v: String in args.get("views", "rear,front,side").split(","):
		for g in ceili(float(all.size()) / per):
			cars.assign(all.slice(g * per, (g + 1) * per))
			for c: Car in all:
				c.visible = c in cars
			_view(v)
			await get_tree().create_timer(1.2 if v.begins_with("n") and g == 0 else 0.1).timeout
			for q in 3:
				await get_tree().process_frame
				RenderingServer.force_draw(true)
			get_viewport().get_texture().get_image().save_png("%s_%s%d.png" % [args.get("out", "/tmp/cars"), v, g])
	print("shots done")
	get_tree().quit()

var env := Environment.new()
var sm := ProceduralSkyMaterial.new()
var sun := DirectionalLight3D.new()
var fm := StandardMaterial3D.new()

func _stage() -> void:
	var sky := Sky.new()
	sky.sky_material = sm
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.glow_enabled = true
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ssao_enabled = true
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	sun.shadow_enabled = true
	add_child(sun)
	var floor := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(200, 200)
	fm.albedo_color = Color(0.3, 0.3, 0.3)
	pm.material = fm
	floor.mesh = pm
	add_child(floor)

## rear, front, side, top, chase, face; prefix n for night with lamps and brakes on.
func _view(name_: String) -> void:
	var night := name_.begins_with("n")
	var view := name_.trim_prefix("n")
	Game.time_of_day = 23.0 if night else 13.0
	sm.sky_top_color = Color(0.02, 0.015, 0.05) if night else Color(0.25, 0.4, 0.7)
	sm.sky_horizon_color = Color(0.25, 0.06, 0.28) if night else Color(0.75, 0.78, 0.82)
	sm.ground_horizon_color = sm.sky_horizon_color * 0.6
	sm.ground_bottom_color = Color(0.01, 0.01, 0.02) if night else Color(0.1, 0.1, 0.1)
	fm.roughness = 0.25 if night else 0.6
	sun.rotation_degrees = Vector3(-42, 35, 0)
	sun.light_energy = 0.1 if night else 1.8
	env.background_energy_multiplier = 1.0 if night else 1.7
	var n := cars.size()
	var cols := mini(4 if n > 6 else (3 if n > 4 else 2), n)
	var rows := ceili(float(n) / cols)
	var gap := Vector2(5.0, 4.6)
	if view in ["chase", "face"]:
		gap = Vector2(2.6, 6.0)
	var rot: float = {"rear": -0.7, "front": PI - 0.7, "side": PI / 2, "top": PI / 2, "chase": 0.0, "face": PI}[view]
	for i in n:
		cars[i].position = Vector3((i % cols - (cols - 1) * 0.5) * gap.x, 0.168, (i / cols - (rows - 1) * 0.5) * gap.y)
		cars[i].rotation.y = rot
		cars[i].brake = 1.0 if night else 0.0
	var pitch := deg_to_rad({"side": 24.0, "top": 80.0, "chase": 24.0, "face": 24.0}.get(view, 30.0) as float)
	if rows == 1:
		pitch = deg_to_rad({"side": 5.0, "top": 80.0, "chase": 14.0, "face": 8.0}.get(view, 14.0) as float)
	cam.fov = 14.0
	var wide := cols * gap.x + (0.6 if rows > 1 else -0.4)
	var tall := (rows - 1) * gap.y * sin(pitch) + (3.4 if rows > 1 else 1.6)
	var d := maxf(tall, wide / 1.6) / (2.0 * tan(deg_to_rad(7.0)))
	var focus := Vector3(0, 0.5, 0)
	cam.position = focus + Vector3(0, sin(pitch), cos(pitch)) * d
	cam.look_at(focus)
