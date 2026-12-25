extends Node
## Trigger resistance on a PS5 controller. The brake firms up as you press, like a pedal, and
## flutters lightly when the tires are at their limit under hard braking. The throttle has a
## light spring that eases when the driven tires let go. Does nothing on other controllers.
var strength := 0.7      ## 0 off .. 1 full. Set from the menu.
var active := false      ## True once a DualSense has accepted an effect.
var _have := false
var _sent := ["", ""]
var _t := 0.0

func _ready() -> void:
	_have = ClassDB.class_exists(&"PadTriggers")

func _physics_process(dt: float) -> void:
	_t -= dt
	if not _have or _t > 0.0:
		return
	_t = 0.05
	var car := Game.car
	if car == null or car.freeze or strength <= 0.0 or Input.get_connected_joypads().is_empty():
		_send(0, 0, 0, 0, 0)
		_send(1, 0, 0, 0, 0)
		return
	var v := absf(car.speed)
	var limit := car.brake > 0.75 and v > 6.0 and car.handbrake < 0.1 and maxf(car.wheel_slip[0], car.wheel_slip[1]) > 0.15
	if limit:
		_send(0, 2, 0.35, 0.22 * strength, 22.0)
	else:
		var firm := clampf(v / 40.0, 0.0, 1.0)
		_send(0, 1, 0.05, 0.12 * strength, snappedf(lerpf(0.5, 0.85, firm), 0.1) * strength)
	var loose := maxf(car.wheel_slip[2], car.wheel_slip[3]) > 0.35 and car.throttle > 0.3
	_send(1, 1, 0.05, 0.05 * strength, (0.12 if loose else 0.28) * strength)

func _send(side: int, mode: int, a: float, b: float, c: float) -> void:
	var key := "%d %.2f %.2f %.2f" % [mode, a, b, c]
	if _sent[side] == key:
		return
	var ok: bool = ClassDB.class_call_static(&"PadTriggers", &"set_trigger", side, mode, a, b, c)
	if mode != 0:
		active = ok
	_sent[side] = key if ok or mode == 0 else ""

func _exit_tree() -> void:
	if _have:
		for side in 2:
			ClassDB.class_call_static(&"PadTriggers", &"set_trigger", side, 0, 0.0, 0.0, 0.0)
