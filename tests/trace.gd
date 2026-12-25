extends Node3D
## Drives realistic stick moves and writes every motion vector to CSV. -- --car=ID --out=FILE
## Then: tools/.venv/bin/python tests/trace.py FILE...
const MOVES := {
	"corner": [[0.5, 0.0], [1.6, 1.0], [2.8, 0.0]],            ## Into a bend, hold, let go.
	"lane": [[0.5, 0.0], [0.35, 0.6], [0.35, -0.6], [2.0, 0.0]],
	"esses": [[0.5, 0.0], [0.8, 1.0], [0.9, -1.0], [0.9, 1.0], [0.8, -1.0], [1.5, 0.0]],
	"jab": [[0.5, 0.0], [0.12, 1.0], [2.5, 0.0]],              ## A nervous correction.
}
func _ready() -> void:
	Game.wetness = 0.0
	var a := {}
	for s in OS.get_cmdline_user_args():
		var kv := s.trim_prefix("--").split("=", true, 1)
		a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	add_child(load("res://src/worlds/test_lot.gd").new())
	var car := Car.new()
	car.apply_spec(CarSpec.find(a.get("car", "wedge")))
	car.control_enabled = false
	add_child(car)
	Game.car = car
	var f := FileAccess.open(a.out, FileAccess.WRITE)
	f.store_line("car,move,kmh,t,stick,vx,vz,speed,ax,ay,yaw,drift,roll,steer")
	for move: String in MOVES:
		for kmh: float in [70.0, 130.0, 200.0]:
			var v := kmh / 3.6
			car.place(Transform3D.IDENTITY)
			car.steer = 0.0
			for i in 50: await get_tree().physics_frame
			car.linear_velocity = Vector3(0, 0, -v)
			for i in 30: await get_tree().physics_frame
			var t := 0.0
			var was := car.linear_velocity
			for step: Array in MOVES[move]:
				for i in int(step[0] * 120.0):
					var raw: float = step[1]
					var want := signf(raw) * pow(absf(raw), 1.35)
					car.steer = move_toward(car.steer, want, (6.0 if absf(want) > 0.01 else 8.0) / 120.0)
					car.throttle = clampf((v - car.speed) * 0.4 + 0.25, 0.0, 1.0)
					await get_tree().physics_frame
					t += 1.0 / 120.0
					var acc := (car.linear_velocity - was) * 120.0 / 9.81
					was = car.linear_velocity
					var b := car.global_basis
					f.store_line("%s,%s,%d,%.4f,%.2f,%.3f,%.3f,%.3f,%.3f,%.3f,%.4f,%.3f,%.3f,%.4f" % [car.spec.id, move, kmh, t, raw, was.x, was.z, car.speed, acc.dot(b.x), acc.dot(-b.z), -rad_to_deg(car.angular_velocity.y), rad_to_deg(car.drift_angle), rad_to_deg(asin(clampf(b.x.y, -1, 1))), car.steer_angle])
	f.close()
	get_tree().quit()
