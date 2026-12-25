extends Node
## Landmarks inside the real Manhattan world.
## tools/run.sh gpu res://tests/landmarks_nyc_game.tscn -- --mode=manhattan --dir=/abs --views=square@22,el@22
const VIEWS := { # eye lat, lon, metres above ground; look-at lat, lon, metres above ground; fov
	"square": [40.75855, -73.98500, 2.2, 40.7562, -73.98655, 22.0, 70.0],
	"duffy": [40.75735, -73.98605, 2.2, 40.75968, -73.98465, 24.0, 65.0],
	"deuce": [40.75615, -73.98690, 2.2, 40.75735, -73.98985, 12.0, 65.0],
	"el": [40.8143, -73.9594, 2.0, 40.8160, -73.9582, 8.0, 65.0],
	"el10": [40.8640, -73.9190, 2.0, 40.8655, -73.9180, 6.0, 65.0],
	"bb": [40.70395, -73.99405, 36.0, 40.7066, -73.9977, 52.0, 65.0],
	"bridge": [40.70470, -73.99505, 40.0, 40.7075, -73.99885, 56.0, 65.0],
	"mbridge": [40.7045, -73.9893, 28.0, 40.7072, -73.9906, 60.0, 70.0],
	"qbridge": [40.7552, -73.9500, 42.0, 40.7568, -73.9544, 62.0, 65.0],
	"gwb": [40.8501, -73.9470, 57.0, 40.8517, -73.9530, 90.0, 65.0],
	"wbridge": [40.7122, -73.9675, 36.0, 40.7135, -73.9720, 60.0, 65.0],
	"esb": [40.7468, -73.9845, 2.0, 40.7484, -73.98565, 170.0, 95.0],
	"chry": [40.7530, -73.9738, 2.0, 40.75164, -73.97537, 130.0, 95.0],
	"gridx": [40.7440, -73.9855, 160.0, 40.7520, -73.9790, 170.0, 60.0],
	"park": [40.7490, -73.9797, 2.0, 40.7530, -73.9770, 55.0, 60.0],
	"gct": [40.7517, -73.9779, 2.0, 40.7528, -73.9772, 22.0, 70.0],
	"wtc": [40.7100, -74.0150, 3.0, 40.7117, -74.0130, 150.0, 85.0],
	"flat": [40.7420, -73.9891, 2.0, 40.7411, -73.9896, 44.0, 60.0],
	"met": [40.77895, -73.96235, 2.0, 40.77935, -73.96300, 9.0, 75.0],
	"plaza": [40.7638, -73.9733, 2.5, 40.7644, -73.9743, 26.0, 75.0],
	"arch": [40.7322, -73.9965, 2.0, 40.7312, -73.9971, 10.0, 50.0],
	"cpw": [40.7800, -73.9705, 14.0, 40.7785, -73.9752, 45.0, 60.0],
	"theatre": [40.80955, -73.94995, 2.0, 40.80995, -73.95015, 9.0, 80.0],
}
func _ready() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	Game.day_length_min = 0.0
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	if main.has_node("menu"):
		main.get_node("menu").process_mode = Node.PROCESS_MODE_DISABLED
	var w: DriveWorld = Game.world
	for item: String in args.views.split(","):
		var f := item.split("@")
		var q: Array = VIEWS[f[0]]
		Game.time_of_day = float(f[1])
		var a := NycLandmarks.map_pos(q[0], q[1])
		var b := NycLandmarks.map_pos(q[3], q[4])
		Game.car.freeze = true
		var t := 0.0
		main.camera.set_process(false)
		main.camera.set_physics_process(false)
		while t < 12.0 and (t < float(args.get("wait", "3")) or not w.is_loaded()):
			var ya: float = maxf(w.ground_y(a.x, a.y), 0.0)
			var yb: float = maxf(w.ground_y(b.x, b.y), 0.0)
			Game.car.global_position = Vector3(a.x - Game.origin_x, ya - 30.0, a.y - Game.origin_z)
			main.camera.fov = q[6]
			main.camera.look_at_from_position(Vector3(a.x - Game.origin_x, ya + q[2], a.y - Game.origin_z), Vector3(b.x - Game.origin_x, yb + q[5], b.y - Game.origin_z))
			await get_tree().process_frame
			t += get_process_delta_time()
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		img.resize(1200, roundi(1200.0 * img.get_height() / img.get_width()), Image.INTERPOLATE_LANCZOS)
		img.save_png("%s/game_%s_%s.png" % [args.dir, f[0], f[1]])
		print("shot ", item, " draws ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), " prims ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
	get_tree().quit()
