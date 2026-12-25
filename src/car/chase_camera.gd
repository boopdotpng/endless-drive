class_name ChaseCamera extends Camera3D
## Follows the direction of travel, not the nose, so drifts read well.
var car: Car
## Distance and height behind the car; the last two ride on it: bonnet, driver.
var views: Array[Vector2] = [Vector2(5.6, 1.75), Vector2(8.0, 2.5), Vector2(-0.55, 0.0), Vector2.ZERO]
var view := 0
var _dir := Vector3.FORWARD
var _was_back := false
var _head := 0.0
var look := Vector2.ZERO   ## Smoothed right stick: yaw and pitch, radians.
var _impact_car: Car
var _jolt_t := 0.0
var _jolt_dur := 0.25
var _jolt_amp := 0.0
var _jolt_dir := Vector3.ZERO
var _jolt_seed := 0.0

func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	near = 0.05
	far = 16000.0
	fov = 62.0

func snap() -> void:
	look = Vector2.ZERO
	_jolt_amp = 0.0
	_jolt_t = 0.0
	_dir = -car.global_basis.z

func _on_impact(tier: int, intensity: float, _pos: Vector3, normal: Vector3, _tang: Vector3) -> void:
	if tier == Car.ImpactTier.SLAM:
		_jolt_t = 0.0
		_jolt_dur = 0.26
		_jolt_amp = maxf(_jolt_amp * 0.45, clampf(intensity, 0.30, 1.0))
		_jolt_dir = normal.normalized() if normal.length_squared() > 0.01 else Vector3.UP
		_jolt_seed = randf() * TAU
	elif tier == Car.ImpactTier.TRAFFIC:
		_jolt_t = 0.0
		_jolt_dur = 0.20
		_jolt_amp = maxf(_jolt_amp * 0.45, clampf(intensity * 0.42, 0.14, 0.42))
		_jolt_dir = normal.normalized() if normal.length_squared() > 0.01 else Vector3.UP
		_jolt_seed = randf() * TAU

func _process(dt: float) -> void:
	if car == null:
		return
	if _impact_car != car:
		if is_instance_valid(_impact_car) and _impact_car.has_signal("impact") and _impact_car.impact.is_connected(_on_impact):
			_impact_car.impact.disconnect(_on_impact)
		_impact_car = car
		if car.has_signal("impact") and not car.impact.is_connected(_on_impact):
			car.impact.connect(_on_impact)
	var jolt_punch := 0.0
	var jolt_vib := 0.0
	if _jolt_amp > 0.001:
		_jolt_t += dt
		if _jolt_t >= _jolt_dur:
			_jolt_amp = 0.0
		else:
			var env := exp(-_jolt_t * 14.0) * (1.0 - smoothstep(_jolt_dur * 0.6, _jolt_dur, _jolt_t))
			jolt_punch = sin(minf(_jolt_t / 0.045, 1.0) * PI * 0.5) * env * _jolt_amp
			jolt_vib = sin(_jolt_t * 34.0 + _jolt_seed) * env * 0.35 * _jolt_amp
	if InputMap.has_action("camera") and (not Game.menu_open and Input.is_action_just_pressed("camera")):
		view = (view + 1) % views.size()
	var t := car.get_global_transform_interpolated()
	var nose := -t.basis.z
	var v := car.linear_velocity
	var want := nose
	if car.speed > 4.0:
		want = nose.slerp(v.normalized(), 0.55) if nose.dot(v.normalized()) > -0.9 else nose
	want.y *= 0.6
	_dir = _dir.lerp(want.normalized(), 1.0 - exp(-dt * 6.0)).normalized()
	var o := views[view]
	# Pushing the stick right looks right; straight down looks behind.
	var stick := Vector2.ZERO if Game.menu_open else Input.get_vector("look_left", "look_right", "look_up", "look_down", 0.18)
	var mag := stick.length()
	var curved := stick * pow(mag, 1.1) if mag > 0.0 else Vector2.ZERO
	var aim := Vector2(curved.x * 1.45, -minf(curved.y, 0.0) * 0.32)
	if curved.y > 0.2:
		var side := signf(stick.x) if absf(stick.x) > 0.1 else signf(look.x + 0.001)
		var rear_yaw := (PI - absf(Vector2(stick.y, stick.x).angle())) * side
		aim.x = lerpf(aim.x, rear_yaw, smoothstep(0.2, 0.75, curved.y))
	var back := not Game.menu_open and InputMap.has_action("look_back") and Input.is_action_pressed("look_back")
	if back or _was_back:          ## Snap both ways: a glance, not a pan.
		look = Vector2(PI, 0.0) if back else Vector2.ZERO
	_was_back = back
	look = look.lerp(Vector2(PI, 0.0) if back else aim, 1.0 - exp(-dt * (4.8 if stick != Vector2.ZERO else 4.2)))
	var want_fov := 70.0 + clampf(absf(car.speed) * 0.18, 0.0, 12.0) if view == 3 else 62.0 + clampf(absf(car.speed) * 0.32, 0.0, 22.0)
	fov = lerpf(fov, want_fov, 1.0 - exp(-dt * (6.0 if view == 3 else 3.0))) - (1.4 * jolt_punch if view < 2 else 0.5 * jolt_punch)
	if view >= 2:
		var seat := Vector3(0.0, car.spec.height * 0.5 + 0.33, -car.spec.wheelbase * 0.36)
		var pitch := -0.03
		if view == 3:
			for n in car.get_children():
				if n is CarVisual:
					seat = n.eye
			pitch = -0.045
			# The head looks a little into the turn and leans against it.
			var into := clampf(-car.angular_velocity.y * 0.16, -0.22, 0.22)
			_head = lerpf(_head, into, 1.0 - exp(-dt * 5.0))
		else:
			_head = 0.0
		var j_pitch := 0.0
		var j_roll := 0.0
		if _jolt_amp > 0.001:
			var local_d := t.basis.inverse() * _jolt_dir
			seat += Vector3(clampf(local_d.x, -1.0, 1.0) * 0.024 * jolt_punch, -0.014 * jolt_punch + 0.007 * jolt_vib, clampf(local_d.z, -1.0, 1.0) * 0.030 * jolt_punch)
			j_pitch = -0.026 * jolt_punch + 0.008 * jolt_vib
			j_roll = clampf(local_d.x, -1.0, 1.0) * 0.022 * jolt_punch
		global_transform = t * Transform3D(Basis(Vector3.UP, -look.x - _head) * Basis(Vector3.RIGHT, look.y + pitch + j_pitch) * Basis(Vector3.BACK, _head * 0.12 + j_roll), seat)
		return
	var focus := t.origin + Vector3.UP * 1.0
	var dir := _dir.rotated(Vector3.UP, -look.x)
	# Looking up drops the camera, but never through the road.
	var pos := focus - dir * o.x + Vector3.UP * maxf(o.y - 1.0 - look.y * 1.4, -0.5)
	if _jolt_amp > 0.001:
		pos += _jolt_dir * (0.16 * jolt_punch) + Vector3(cos(_jolt_seed), 0.7, sin(_jolt_seed)) * (0.055 * jolt_vib)
	var q := PhysicsRayQueryParameters3D.create(focus, pos, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		pos = hit.position + hit.normal * 0.2
	var look_target := focus + dir * 4.0 + Vector3.UP * (look.y * 5.0 - 0.12 * jolt_punch)
	look_at_from_position(pos, look_target, Vector3.UP)
