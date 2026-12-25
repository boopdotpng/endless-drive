extends Node
## Controller feedback: one short hit when the car really runs into something, nothing else.
## Silent while the last input came from the keyboard or the menu is open.
const HIT := 1.6          ## Speed lost within one physics tick, m/s, that counts as a crash.

var strength := 1.0       ## 0 off .. 1 full. Set from the menu.
var weak := 0.0           ## Last hit, fading. Read by tests.
var strong := 0.0
var _device := -1
var _last := Vector3.ZERO
var _rest := 0.0

func _ready() -> void:
	Game.car_reset.connect(func() -> void: _rest = 0.5)
	Game.mode_changed.connect(func(_m: String) -> void: _rest = 0.5)

func _input(e: InputEvent) -> void:
	if e is InputEventJoypadButton or (e is InputEventJoypadMotion and absf(e.axis_value) > 0.2):
		_device = e.device
	elif e is InputEventKey:
		_device = -1

func _physics_process(dt: float) -> void:
	var car := Game.car
	if car == null or car.freeze:
		_rest = 0.3
		weak = 0.0
		strong = 0.0
		return
	var v := car.linear_velocity
	var lost := Vector2(v.x - _last.x, v.z - _last.z).length()
	_last = v
	_rest = maxf(_rest - dt, 0.0)
	weak *= exp(-dt * 10.0)
	strong *= exp(-dt * 10.0)
	if _rest > 0.0 or lost < HIT:
		return
	_rest = 0.25
	var k := clampf((lost - HIT) / 9.0, 0.0, 1.0)
	weak = lerpf(0.15, 0.5, k) * strength
	strong = lerpf(0.3, 0.9, k) * strength
	if _device >= 0 and strength > 0.0:
		Input.start_joy_vibration(_device, weak, strong, lerpf(0.09, 0.2, k))
