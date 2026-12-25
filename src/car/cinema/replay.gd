extends RefCounted
## Lightweight 15-second rolling ring buffer for cinematic replay (~60 Hz, zero per-frame allocations).

const CAPACITY := 900
const SAMPLE_DT := 1.0 / 60.0

var count := 0
var _head := 0
var _accum := 0.0
var _clock := 0.0

var _t := PackedFloat64Array()
var _xf: Array[Transform3D] = []
var _vel := PackedVector3Array()
var _ang := PackedVector3Array()
var _steer := PackedFloat32Array()
var _wspin: Array[Vector4] = []
var _wlen: Array[Vector4] = []
var _brake := PackedFloat32Array()
var _hbrake := PackedFloat32Array()
var _slide := PackedFloat32Array()
var _rpm := PackedFloat32Array()
var _gear := PackedInt32Array()
var _speed := PackedFloat32Array()
var _drift := PackedFloat32Array()
var _hb := PackedFloat32Array()

func _init() -> void:
	_t.resize(CAPACITY)
	_xf.resize(CAPACITY)
	_vel.resize(CAPACITY)
	_ang.resize(CAPACITY)
	_steer.resize(CAPACITY)
	_wspin.resize(CAPACITY)
	_wlen.resize(CAPACITY)
	_brake.resize(CAPACITY)
	_hbrake.resize(CAPACITY)
	_slide.resize(CAPACITY)
	_rpm.resize(CAPACITY)
	_gear.resize(CAPACITY)
	_speed.resize(CAPACITY)
	_drift.resize(CAPACITY)
	_hb.resize(CAPACITY)
	for i in CAPACITY:
		_xf[i] = Transform3D.IDENTITY
		_wspin[i] = Vector4.ZERO
		_wlen[i] = Vector4(Car.REST, Car.REST, Car.REST, Car.REST)

func clear() -> void:
	count = 0
	_head = 0
	_accum = 0.0

func _slot(i: int) -> int:
	var oldest := (_head - count + CAPACITY) % CAPACITY
	return (oldest + clampi(i, 0, maxi(count - 1, 0))) % CAPACITY

func start_time() -> float:
	return _t[_slot(0)] if count > 0 else 0.0

func end_time() -> float:
	return _t[_slot(count - 1)] if count > 0 else 0.0

func duration() -> float:
	return end_time() - start_time() if count >= 2 else 0.0

func shift(offset: Vector3) -> void:
	for i in count:
		var idx := _slot(i)
		_xf[idx].origin += offset

func record(dt: float, car: Car, vis: CarVisual) -> void:
	_clock += dt
	_accum += dt
	if count > 0 and _accum < SAMPLE_DT:
		return
	_accum = fmod(_accum, SAMPLE_DT)
	var i := _head
	_t[i] = _clock
	_xf[i] = car.global_transform
	_vel[i] = car.linear_velocity
	_ang[i] = car.angular_velocity
	_steer[i] = car.steer_angle
	_wspin[i] = Vector4(car.wheel_spin[0], car.wheel_spin[1], car.wheel_spin[2], car.wheel_spin[3])
	_wlen[i] = Vector4(car.wheel_length[0], car.wheel_length[1], car.wheel_length[2], car.wheel_length[3])
	_brake[i] = car.brake
	_hbrake[i] = car.handbrake
	_slide[i] = car.slide
	_rpm[i] = car.rpm
	_gear[i] = car.gear
	_speed[i] = car.speed
	_drift[i] = car.drift_angle
	_hb[i] = vis.highbeam_flash if vis else 0.0
	_head = (_head + 1) % CAPACITY
	count = mini(count + 1, CAPACITY)

func _bracket(t: float) -> Vector3:
	if count <= 1:
		return Vector3(0.0, 0.0, 0.0)
	var lo := 0
	var hi := count - 1
	if t <= _t[_slot(lo)]:
		return Vector3(float(lo), float(lo), 0.0)
	if t >= _t[_slot(hi)]:
		return Vector3(float(hi), float(hi), 0.0)
	while lo + 1 < hi:
		var mid := (lo + hi) >> 1
		if _t[_slot(mid)] <= t:
			lo = mid
		else:
			hi = mid
	var t0 := _t[_slot(lo)]
	var t1 := _t[_slot(hi)]
	var f := clampf((t - t0) / maxf(t1 - t0, 1e-6), 0.0, 1.0)
	return Vector3(float(lo), float(hi), f)

func sample_pose(t: float) -> Dictionary:
	var b := _bracket(t)
	var i0 := _slot(int(b.x))
	var i1 := _slot(int(b.y))
	var f := b.z
	var q0 := _xf[i0].basis.get_rotation_quaternion()
	var q1 := _xf[i1].basis.get_rotation_quaternion()
	var xf := Transform3D(Basis(q0.slerp(q1, f)), _xf[i0].origin.lerp(_xf[i1].origin, f))
	return {
		"xf": xf,
		"vel": _vel[i0].lerp(_vel[i1], f),
		"ang": _ang[i0].lerp(_ang[i1], f),
		"steer": lerpf(_steer[i0], _steer[i1], f),
		"wspin": _wspin[i0].lerp(_wspin[i1], f),
		"wlen": _wlen[i0].lerp(_wlen[i1], f),
		"brake": lerpf(_brake[i0], _brake[i1], f),
		"hbrake": lerpf(_hbrake[i0], _hbrake[i1], f),
		"slide": lerpf(_slide[i0], _slide[i1], f),
		"rpm": lerpf(_rpm[i0], _rpm[i1], f),
		"gear": _gear[i0 if f < 0.5 else i1],
		"speed": lerpf(_speed[i0], _speed[i1], f),
		"drift": lerpf(_drift[i0], _drift[i1], f),
		"hb": lerpf(_hb[i0], _hb[i1], f),
	}

func apply_to(car: Car, vis: CarVisual, t: float) -> Dictionary:
	var s := sample_pose(t)
	car.global_transform = s.xf
	car.linear_velocity = s.vel
	car.angular_velocity = s.ang
	car.steer_angle = s.steer
	var ws: Vector4 = s.wspin
	var wl: Vector4 = s.wlen
	for i in 4:
		car.wheel_spin[i] = ws[i]
		car.wheel_length[i] = wl[i]
		car.wheel_contact[i] = true
	car.brake = s.brake
	car.handbrake = s.hbrake
	car.slide = s.slide
	car.rpm = s.rpm
	car.gear = s.gear
	car.speed = s.speed
	car.drift_angle = s.drift
	car.reset_physics_interpolation()
	if vis:
		vis.replay_highbeam = s.hb
	return s

func pos_at(t: float) -> Vector3:
	if count == 0:
		return Vector3.ZERO
	var b := _bracket(t)
	return _xf[_slot(int(b.x))].origin.lerp(_xf[_slot(int(b.y))].origin, b.z)

func dir_at(t: float) -> Vector3:
	if count == 0:
		return Vector3.FORWARD
	var s := sample_pose(t)
	var v: Vector3 = s.vel
	var nose := -(s.xf as Transform3D).basis.z
	if v.length_squared() > 4.0:
		var k := smoothstep(2.0, 6.0, v.length())
		return nose.lerp(v.normalized(), k).normalized()
	return nose

func bend_at(t: float) -> float:
	if count < 4:
		return 0.0
	var a := dir_at(t - 0.35)
	var b := dir_at(t + 0.35)
	var dist := maxf(pos_at(t - 0.35).distance_to(pos_at(t + 0.35)), 4.0)
	return -atan2(a.cross(b).y, a.dot(b)) / dist

func sliding_at(t: float) -> bool:
	if count == 0:
		return false
	var s := sample_pose(t)
	return s.slide > 0.45 or absf(s.drift) > 0.20
