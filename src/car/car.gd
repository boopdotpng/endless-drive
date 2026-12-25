class_name Car extends RigidBody3D
## Raycast suspension with a friction-circle tire. The car grips by default: steering
## stays within what the front tires can use. A slide starts on purpose, from the
## handbrake or a brake flick while turning, and lasts while it is fed with throttle.
## A hidden countersteer keeps it catchable. -Z is forward, steer > 0 is right.

signal spec_changed
signal impact(tier: int, intensity: float, pos: Vector3, normal: Vector3, tangent_vel: Vector3)
enum ImpactTier { GLANCE, TRAFFIC, SLAM }
const WHEEL_RADIUS := 0.34    ## Default car only; use wheel_radius.
const REST := 0.32            ## Suspension length with no load.
const SPRING := 46000.0
const DAMP_BUMP := 3600.0
const DAMP_REBOUND := 4600.0
const ANTI_ROLL := 20000.0
const PLANTED := 1.42         ## Extra tire grip while not sliding: brisk rather than realistic.
## Default car only; use wheels.
const WHEELS: Array[Vector3] = [Vector3(-0.8, 0.42, -1.32), Vector3(0.8, 0.42, -1.32),
	Vector3(-0.8, 0.42, 1.28), Vector3(0.8, 0.42, 1.28)]
const IDLE := 900.0

@export var grip_front := 1.32
@export var grip_rear := 1.25
@export var peak_torque := 520.0
@export var max_steer := 0.62
@export var countersteer := 0.75   ## 0 raw .. 1 fully self-correcting.
@export var brake_force := 17500.0
@export var assist := 1.0          ## Scales every hidden helper.

var spec: CarSpec
var wheels: Array[Vector3] = WHEELS.duplicate()
var wheel_radius := WHEEL_RADIUS
var redline := 7600.0
var _k := 1.0                 ## Mass scale for springs and helper forces.
var _shape: CollisionShape3D

## Set by input, traffic autopilot or tests.
var throttle := 0.0
var brake := 0.0
var steer := 0.0
var handbrake := 0.0
var control_enabled := true
var replay_playing := false

## Read by audio, effects, camera and UI.
var rpm := IDLE
var gear := 1                 ## -1 reverse, 1..6.
var speed := 0.0              ## Signed forward m/s.
var drift_angle := 0.0        ## Radians, velocity relative to the nose, + is right.
var steer_angle := 0.0
var slide := 0.0              ## 0 planted .. 1 drifting: how loose the rear is allowed to be.
var steer_limit := 0.62      ## Wheel angle that steer = 1 asks for right now.
var wheel_contact: Array[bool] = [false, false, false, false]
var wheel_slip: Array[float] = [0.0, 0.0, 0.0, 0.0] ## 0 gripping .. 1 fully sliding.
var wheel_points: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
var wheel_length: Array[float] = [REST, REST, REST, REST]
var wheel_spin: Array[float] = [0.0, 0.0, 0.0, 0.0] ## Radians, for visuals.
var scrape_level := 0.0       ## 0..1 active wall/guardrail scrape intensity.

var _prev_len: Array[float] = [REST, REST, REST, REST]
var _shift_timer := 0.0
var _flick := false
var _hop_wait := 0.0
var _edge := Vector3.ZERO
var _edge_at := Vector3.ZERO
var _edge_t := 0.0
var _air_time := 0.0
var _prev_vel := Vector3.ZERO
var _prev_vel2 := Vector3.ZERO
var _slam_cd := 0.0
var _glance_cd := 0.0
var _spark_cd := 0.0
var _fx_node: Node3D
var _spark_mi: MultiMeshInstance3D
var _dust_mi: MultiMeshInstance3D
var _sparks: Array = []
var _dusts: Array = []
var _spark_head := 0
var _dust_head := 0
const MAX_IMPACT_SPARKS := 96
const MAX_IMPACT_DUST := 32
static var _impact_spark_mesh: QuadMesh
static var _impact_dust_mesh: QuadMesh

func _init() -> void:
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	angular_damp = 0.05
	continuous_cd = true
	can_sleep = false
	contact_monitor = true
	max_contacts_reported = 6
	collision_layer = 2
	collision_mask = 1 | 4
	var pm := PhysicsMaterial.new()
	pm.friction = 0.15         ## Slide along walls instead of sticking.
	pm.bounce = 0.1
	physics_material_override = pm
	_shape = CollisionShape3D.new()
	add_child(_shape)
	apply_spec(CarSpec.all()[0])

func _ready() -> void:
	_init_impact_fx()
	Game.origin_shifted.connect(func(o: Vector3) -> void:
		_edge_t = 0.0
		if is_instance_valid(_fx_node):
			_fx_node.position += o)
	Game.mode_changed.connect(func(_m: String) -> void: _clear_impact_fx())

func apply_spec(s: CarSpec) -> void:
	spec = s
	mass = s.mass
	_k = s.mass / 1350.0
	center_of_mass = Vector3(0, s.com.x, s.com.y)
	inertia = Vector3(2100, 2300, 560) * _k * pow(s.length / 4.4, 2.0)
	grip_front = s.grip.x
	grip_rear = s.grip.y
	peak_torque = s.torque
	countersteer = s.countersteer
	brake_force = 13000.0 * _k * maxf(s.grip.x, s.grip.y)
	wheel_radius = s.radius
	redline = s.redline
	var x := s.track * 0.5
	var y := s.radius + 0.08
	var z := s.wheelbase * 0.5
	wheels = [Vector3(-x, y, -z), Vector3(x, y, -z), Vector3(-x, y, z), Vector3(x, y, z)]
	# A hull like a boat's: the underside slopes up towards every edge, so kerbs and
	# rubble push the car up and over instead of stopping it dead.
	var hull := ConvexPolygonShape3D.new()
	var pts := PackedVector3Array()
	var hw := s.width * 0.5
	var hl := s.length * 0.5
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			pts.append(Vector3(sx * hw * 0.62, 0.30, sz * hl * 0.52))
			pts.append(Vector3(sx * hw, 0.58, sz * hl * 0.80))
			pts.append(Vector3(sx * hw * 0.86, 0.62, sz * hl))
			pts.append(Vector3(sx * hw * 0.86, 0.80, sz * hl * 0.97))
			pts.append(Vector3(sx * hw * 0.70, s.height - 0.08, sz * hl * 0.45))
	hull.points = pts
	_shape.shape = hull
	_shape.position = Vector3.ZERO
	gear = 1
	spec_changed.emit()

func place(t: Transform3D) -> void:
	global_transform = t.translated(Vector3.UP * 0.25)
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	gear = 1
	steer_angle = 0.0
	scrape_level = 0.0
	_prev_vel = Vector3.ZERO
	_prev_vel2 = Vector3.ZERO
	_edge_t = 0.0
	_air_time = 0.0
	reset_physics_interpolation()

func _process(dt: float) -> void:
	_step_impact_fx(dt)

func _physics_process(dt: float) -> void:
	_slam_cd = maxf(_slam_cd - dt, 0.0)
	_glance_cd = maxf(_glance_cd - dt, 0.0)
	_spark_cd = maxf(_spark_cd - dt, 0.0)
	scrape_level = move_toward(scrape_level, 0.0, dt * 6.0)
	if replay_playing:
		return
	_prev_vel2 = _prev_vel
	_prev_vel = linear_velocity
	if control_enabled:
		_read_input(dt)
	_hop(dt)
	var b := global_basis
	var fwd := -b.z
	var vel := linear_velocity
	speed = vel.dot(fwd)
	var planar := Vector2(vel.dot(b.x), speed).length()
	drift_angle = atan2(vel.dot(b.x), absf(speed)) if planar > 3.0 else 0.0
	_update_slide(dt)
	_update_steering(dt)
	var drive := _update_drivetrain(dt)
	_update_wheels(dt, drive)
	apply_central_force(-vel * vel.length() * spec.drag)
	if wheel_contact.has(true):
		_air_time = 0.0
		apply_central_force(-b.y * speed * speed * spec.downforce)
		_drift_assist()
	else:
		_air_time += dt
		_air_control(dt)

## GTA V-style mid-air roll and pitch so jumps can be lined up to land flat on all four wheels.
const AIR_ROLL_RATE := 2.2
const AIR_PITCH_RATE := 1.8
func _air_control(dt: float) -> void:
	if not control_enabled or freeze or Game.menu_open or _air_time <= 0.14:
		angular_velocity = angular_velocity.lerp(Vector3.ZERO, dt * 0.6)
		return
	var roll_in := Input.get_axis("steer_left", "steer_right") if (InputMap.has_action("steer_left") and InputMap.has_action("steer_right")) else 0.0
	roll_in = signf(roll_in) * pow(absf(roll_in), 1.35)
	var pitch_in := Input.get_axis("air_pitch_down", "air_pitch_up") if (InputMap.has_action("air_pitch_down") and InputMap.has_action("air_pitch_up")) else 0.0
	if absf(pitch_in) < 0.05 and _air_time > 0.25:
		var kb_down := 1.0 if (Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP)) else 0.0
		var kb_up := 1.0 if (Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN)) else 0.0
		pitch_in = (kb_up - kb_down) * 0.65
	else:
		pitch_in = signf(pitch_in) * pow(absf(pitch_in), 1.35)
	var authority := clampf((_air_time - 0.14) / 0.12, 0.0, 1.0)
	var b := global_basis
	var fwd := -b.z
	var right := b.x
	var up := b.y
	var roll_rate := angular_velocity.dot(fwd)
	var pitch_rate := angular_velocity.dot(right)
	var yaw_rate := angular_velocity.dot(up)
	var k_roll := 7.5 if absf(roll_in) > 0.05 else 4.2
	var k_pitch := 6.5 if absf(pitch_in) > 0.05 else 4.0
	apply_torque(fwd * (roll_in * AIR_ROLL_RATE - roll_rate) * inertia.z * k_roll * authority)
	apply_torque(right * (pitch_in * AIR_PITCH_RATE - pitch_rate) * inertia.x * k_pitch * authority)
	apply_torque(-up * yaw_rate * inertia.y * 1.4 * authority)

## Lifts the car over a low wall the player really drives at, if there is ground behind it.
## Scraping along a barrier, bridge parapets and anything taller stay solid.
const HOP_MAX := 0.95
func _hop(dt: float) -> void:
	_edge_t -= dt
	if _edge_t > 0.0:
		_hold_edge(dt)
	_hop_wait -= dt
	if _hop_wait > 0.0:
		return
	var v := Vector3(linear_velocity.x, 0, linear_velocity.z)
	var slow := v.length() < 3.0
	var push := throttle if gear > 0 else -throttle
	if slow and absf(push) < 0.4:
		return
	var way := v.normalized() if not slow else (-global_basis.z * signf(push)).slide(Vector3.UP).normalized()
	var reach := absf(way.dot(global_basis.z)) * spec.length * 0.5 + absf(way.dot(global_basis.x)) * spec.width * 0.5
	var base := global_position + Vector3.UP * 0.2
	var space := get_world_3d().direct_space_state
	var low := _probe(space, base, base + way * (reach + maxf(v.length() * 0.2, 0.35)))
	if low.is_empty() or low.normal.y > 0.55 or -way.dot(low.normal) < 0.3:
		return
	var inward := Vector3(-low.normal.x, 0, -low.normal.z).normalized()
	# From the body corner nearest the wall, square to it.
	var gap: float = (low.position - base).dot(inward) - absf(inward.dot(global_basis.z)) * spec.length * 0.5 - absf(inward.dot(global_basis.x)) * spec.width * 0.5
	var into := linear_velocity.dot(inward)
	var over: Vector3 = low.position + inward * 0.12
	var top := _probe(space, Vector3(over.x, base.y + 1.6, over.z), Vector3(over.x, base.y - 0.2, over.z))
	if top.is_empty():
		return
	var rise: float = top.position.y - global_position.y
	if rise > HOP_MAX or rise < 0.1:
		return
	var sky := base + Vector3.UP * (rise + 0.25)
	if not _probe(space, sky, sky + way * (low.position.distance_to(base) + 1.6)).is_empty():
		return                 ## Something taller stands behind it.
	var far: Vector3 = low.position + inward * 1.7
	if _probe(space, Vector3(far.x, base.y + 1.6, far.z), Vector3(far.x, base.y - 2.2, far.z)).is_empty():
		# A drop behind it: a bridge or a quay. Hold the car back before its nose climbs.
		_edge = inward
		_edge_at = low.position
		_edge_t = 0.8
		_hold_edge(dt)
		return
	if not control_enabled or not wheel_contact.has(true):
		return
	if gap > into * 0.2 + 0.3:
		return
	var t := clampf(gap / maxf(into, 0.1), 0.09, 0.3)
	linear_velocity.y = maxf(linear_velocity.y, clampf((rise + 0.05) / t, 1.5, 3.2 + rise * 2.6))
	if slow:
		linear_velocity += way * 2.6
	angular_velocity = angular_velocity * 0.5
	_hop_wait = 0.45

## Keeps the body on this side of an edge it has met, however it slides along it.
func _hold_edge(dt: float) -> void:
	var b := global_basis
	var gap: float = (_edge_at - global_position).dot(_edge) - absf(_edge.dot(b.z)) * spec.length * 0.5 - absf(_edge.dot(b.x)) * spec.width * 0.5
	var into := linear_velocity.dot(_edge)
	if gap < maxf(into, 0.0) * dt * 2.0 + 0.10:
		if into > 0.0:
			linear_velocity -= _edge * into * 1.05
		linear_velocity.y = minf(linear_velocity.y, 0.3)
		if gap < 0.0:
			linear_velocity -= _edge * minf(-gap * 4.0, 2.0)
		# Refresh while leaning on it, following a curved parapet.
		var from := global_position + Vector3.UP * 0.3
		var hit := _probe(get_world_3d().direct_space_state, from, from + _edge * (spec.length + 1.0))
		if not hit.is_empty() and hit.normal.y < 0.5:
			_edge = Vector3(-hit.normal.x, 0, -hit.normal.z).normalized()
			_edge_at = hit.position
			_edge_t = 0.8

func _probe(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(from, to, 1)
	q.exclude = [get_rid()]
	return space.intersect_ray(q)

func _read_input(dt: float) -> void:
	var up := Input.get_action_strength("throttle")
	var down := Input.get_action_strength("brake")
	if gear == -1:
		throttle = down
		brake = up
	else:
		throttle = move_toward(throttle, up, dt * 6.0)
		brake = move_toward(brake, down, dt * 8.0)
	handbrake = Input.get_action_strength("handbrake")
	var s := Input.get_axis("steer_left", "steer_right")
	s = signf(s) * pow(absf(s), 1.35)   ## Fine control around the centre of the stick.
	var rate := 6.0 if absf(s) > 0.01 else 8.0
	steer = move_toward(steer, s, dt * rate)

func _update_slide(dt: float) -> void:
	# Firm brake with real steering, not everyday trail braking.
	_flick = brake > 0.55 and absf(steer) > 0.6 and speed > 12.0 and gear > 0 and absf(drift_angle) < 0.45
	if (handbrake > 0.3 and speed > 4.0) or _flick:
		slide = move_toward(slide, 1.0, dt * 7.0)
	elif not (absf(drift_angle) > 0.14 and throttle > 0.12 and speed > 5.0):
		slide = move_toward(slide, 0.0, dt * 2.5)

func _update_steering(dt: float) -> void:
	var v := absf(speed)
	var loose := max_steer * lerpf(1.0, 0.2, clampf((v - 8.0) / 50.0, 0.0, 1.0))
	# Planted: the angle the corner needs at full grip, plus the tires' best slip angle.
	var grip := minf(atan(spec.wheelbase * grip_front * PLANTED * 9.81 / maxf(v * v, 1.0)) + lerpf(0.11, 0.075, clampf(v / 55.0, 0.0, 1.0)), max_steer)
	var limit := lerpf(grip, maxf(loose, grip), slide)
	# Sliding opens the steering range so the slide can be held or caught.
	limit = maxf(limit, minf(absf(drift_angle) * 0.9 + 0.08, max_steer))
	steer_limit = limit
	var target := steer * limit
	if speed > 4.0:
		# Only a slide needs the full catch; on the straight it would feed a wobble.
		target += drift_angle * countersteer * lerpf(0.15, 1.0, slide) * assist
	target = clampf(target, -max_steer, max_steer)
	steer_angle = lerpf(steer_angle, target, 1.0 - exp(-dt * lerpf(lerpf(16.0, 7.0, clampf(speed / 55.0, 0.0, 1.0)), 14.0, slide)))

func _torque(r: float) -> float:
	var x := r / redline
	return peak_torque * clampf(0.55 + 1.5 * x - 1.25 * x * x, 0.0, 1.0)

func _update_drivetrain(dt: float) -> float:
	_shift_timer = maxf(_shift_timer - dt, 0.0)
	if gear != -1 and speed < 0.6 and brake > 0.1 and throttle < 0.05:
		gear = -1
	elif gear == -1 and (brake > 0.1 and speed > -0.6):
		gear = 1
	var ratio: float = (spec.gears[gear - 1] if gear > 0 else 3.2) * spec.final_drive
	var spin := maxf(wheel_slip[2], wheel_slip[3]) * throttle
	var wheel_rpm := absf(speed) / wheel_radius * 60.0 / TAU * ratio
	var target := clampf(maxf(wheel_rpm * (1.0 + spin * 0.35), IDLE + throttle * 2200.0), IDLE, redline)
	rpm = lerpf(rpm, target, 1.0 - exp(-dt * 16.0))
	if gear > 0 and _shift_timer <= 0.0:
		var sliding := absf(drift_angle) > 0.2
		if wheel_rpm > redline * 0.93 and gear < spec.gears.size():
			gear += 1
			_shift_timer = 0.3
		elif gear > 1 and not sliding:
			var lower := wheel_rpm / spec.gears[gear - 1] * spec.gears[gear - 2]
			if lower < redline * lerpf(0.42, 0.72, throttle):
				gear -= 1
				_shift_timer = 0.3
	var cut := 0.25 if _shift_timer > 0.18 else 1.0
	if wheel_rpm > redline * 1.02:
		cut = 0.0
	var force := _torque(rpm) * ratio / wheel_radius * 0.88 * throttle * cut
	if gear == -1:
		return -force * 0.6 if speed > -14.0 else 0.0
	if throttle < 0.05 and speed > 1.0:
		force -= 900.0         ## Engine braking.
	return force

## Lateral grip against slip angle: linear to a peak near 8 degrees, then a slow fade.
func _tire_curve(a: float, fade: float) -> float:
	var x := absf(a) / 0.14
	if x < 1.0:
		return x * (1.5 - 0.5 * x * x)
	return lerpf(1.0, fade, clampf((x - 1.0) / 5.0, 0.0, 1.0))

func _update_wheels(dt: float, drive: float) -> void:
	var space := get_world_3d().direct_space_state
	var b := global_basis
	var up := b.y
	var com := global_transform * center_of_mass
	var comp: Array[float] = [0.0, 0.0, 0.0, 0.0]
	var normals: Array[Vector3] = [up, up, up, up]
	for i in 4:
		var top := global_transform * wheels[i] + up * 0.25
		var q := PhysicsRayQueryParameters3D.create(top, top - up * (0.25 + REST + wheel_radius), 1)
		q.exclude = [get_rid()]
		var hit := space.intersect_ray(q)
		wheel_contact[i] = not hit.is_empty()
		_prev_len[i] = wheel_length[i]
		if hit.is_empty():
			wheel_length[i] = move_toward(wheel_length[i], REST, dt * 3.0)
			continue
		wheel_points[i] = hit.position
		normals[i] = hit.normal
		wheel_length[i] = clampf(top.distance_to(hit.position) - 0.25 - wheel_radius, 0.0, REST)
		comp[i] = REST - wheel_length[i]
	var wet := lerpf(1.0, 0.86, Game.wetness)
	for i in 4:
		var front := i < 2
		if not wheel_contact[i]:
			wheel_slip[i] = 0.0
			wheel_spin[i] += drive * 0.0004 * dt if not front else 0.0
			continue
		var vs := (_prev_len[i] - wheel_length[i]) / dt
		var load := (comp[i] * SPRING + vs * (DAMP_BUMP if vs > 0.0 else DAMP_REBOUND)) * _k
		load += (comp[i] - comp[i ^ 1]) * ANTI_ROLL * _k
		if comp[i] > REST * 0.92:
			load += (comp[i] - REST * 0.92) * 220000.0
		load = clampf(load, 0.0, 26000.0)
		var n := normals[i]
		var p := wheel_points[i]
		apply_force(n * load, p - global_position)

		var wf := (-b.z).rotated(up, -steer_angle) if front else -b.z
		wf = (wf - n * wf.dot(n)).normalized()
		var wr := wf.cross(n).normalized()
		var v := linear_velocity + angular_velocity.cross(p - com)
		var vf := v.dot(wf)
		var vr := v.dot(wr)

		# Load sensitivity: heavily loaded tires gain a little less.
		var rear := lerpf(maxf(grip_rear, grip_front * 1.1), grip_rear, slide)
		var mu := (grip_front if front else rear) * wet * lerpf(PLANTED, 1.0, slide)
		mu *= clampf(1.08 - load / 60000.0, 0.7, 1.08)
		var fmax := mu * load
		# All-wheel drive sends torque rearwards while sliding, so it can still be drifted.
		var fs := spec.front_drive * (1.0 - clampf(maxf(absf(drift_angle) / 0.22, handbrake), 0.0, 1.0))
		var share := fs if front else 1.0 - fs
		var want := drive * share * 0.5
		if want > 0.0:
			# Planted: hold back power that would break the tires loose in a corner.
			want = minf(want, fmax * lerpf(lerpf(0.95, 0.5, clampf(absf(steer), 0.0, 1.0)), 9.0, slide))
		var brk := brake * brake_force * (0.31 if front else 0.19)
		if not front:
			brk += handbrake * 5200.0 * _k
		var stop := absf(vf) * mass * 0.25 / dt
		want -= signf(vf) * minf(brk + 45.0, stop)
		# Leave some side grip under power or braking so inputs never kill control.
		var fx := clampf(want, -fmax * 0.96, fmax * 0.96)
		var over := clampf(absf(want) / maxf(fmax, 1.0) - 0.96, 0.0, 1.0)
		var circle := maxf(sqrt(maxf(1.0 - pow(fx / maxf(fmax, 1.0), 2.0), 0.0)), 0.55 if front else lerpf(0.86, 0.5, slide))
		var ang := atan2(vr, maxf(absf(vf), 1.5))
		var side := _tire_curve(ang, 0.92 if front else lerpf(0.97, 0.84, slide)) * circle * fmax
		var kick := maxf(handbrake, 0.85 if _flick else 0.0)
		if not front and kick > 0.1:
			side *= lerpf(1.0, 0.42, kick)
		side = minf(side, absf(vr) * mass * 0.25 / dt)
		var force := wf * fx - wr * signf(vr) * side
		# Raise the application point towards the centre of mass to limit body roll.
		var at := p + up * 0.2
		apply_force(force, at - global_position)

		var slide := clampf((absf(ang) - 0.14) / 0.35, 0.0, 1.0) * clampf(absf(vr) / 3.0, 0.0, 1.0)
		wheel_slip[i] = clampf(maxf(slide, over if absf(speed) > 0.5 or throttle > 0.5 else 0.0), 0.0, 1.0)
		if not front and handbrake > 0.5:
			wheel_slip[i] = maxf(wheel_slip[i], clampf(absf(vf) / 8.0, 0.0, 1.0))
		else:
			wheel_spin[i] += (vf / wheel_radius + over * 30.0 * signf(want)) * dt

func _drift_assist() -> void:
	var a := absf(drift_angle)
	var planted := 1.0 - slide
	if speed > 6.0 and planted > 0.0:
		# Stability control: steer the nose back to the direction of travel.
		# Fades out completely in a deliberate slide.
		var yaw_rate := angular_velocity.dot(global_basis.y)
		var push := drift_angle * 42000.0 * clampf((a - 0.03) / 0.08, 0.0, 1.0)
		if yaw_rate * drift_angle > 0.0:
			push += yaw_rate * 9000.0 * clampf((a - 0.03) / 0.08, 0.0, 1.0)
		apply_torque(-global_basis.y * push * _k * planted * assist)
		# Turn at the rate the stick asks for: quick to bite, and nothing left to swing.
		var most := minf(grip_front * PLANTED * 8.5 / speed, speed * tan(max_steer) / spec.wheelbase)
		apply_torque(global_basis.y * (-steer * most - yaw_rate) * inertia.y * (9.0 + speed * 0.32) * planted * assist)
	if a < 0.15 or speed < 5.0:
		return
	var up := global_basis.y
	var yaw := angular_velocity.dot(up)
	# Damp yaw only when it is carrying the car towards a spin.
	# Yaw > 0 turns left, which pushes drift_angle to the right (positive).
	if yaw * drift_angle > 0.0:
		var k := clampf((a - 0.3) / 0.45, 0.0, 1.0)
		apply_torque(-up * yaw * 14000.0 * _k * k * assist)
	# Keep speed through a powered slide.
	apply_central_force(linear_velocity.normalized() * 2600.0 * _k * throttle * clampf(a / 0.6, 0.0, 1.0) * slide * assist)

# ------------------------------------------------------------- tiered impact feel & sparks/dust FX
func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	if replay_playing or freeze:
		return
	var count := state.get_contact_count()
	if count <= 0:
		return
	var best_into := -INF
	var best_imp_dv := 0.0
	var best_tang := 0.0
	var best_pos := Vector3.ZERO
	var best_n := Vector3.ZERO
	var best_tang_vec := Vector3.ZERO
	var has_wall := false
	for i in count:
		var obj := state.get_contact_collider_object(i)
		if obj == null or not (obj is CollisionObject3D):
			continue
		if ((obj as CollisionObject3D).collision_layer & 1) == 0:
			continue
		var n := state.get_contact_local_normal(i)
		if absf(n.y) >= 0.55:
			continue
		var p := state.get_contact_collider_position(i)
		if n.dot(global_position - p) < 0.0:
			n = -n
		n = Vector3(n.x, 0.0, n.z).normalized()
		if n.length_squared() < 0.1:
			continue
		var v_into := maxf(-_prev_vel.dot(n), -_prev_vel2.dot(n))
		var imp_dv := state.get_contact_impulse(i).length() / maxf(mass, 1.0)
		var v_ref := _prev_vel2 if -_prev_vel2.dot(n) > -_prev_vel.dot(n) else _prev_vel
		var v_tvec := v_ref - n * v_ref.dot(n)
		var v_t := v_tvec.length()
		var score := maxf(v_into, imp_dv)
		var best_score := maxf(best_into, best_imp_dv)
		if not has_wall or score > best_score or (absf(score - best_score) < 0.5 and v_t > best_tang):
			has_wall = true
			best_into = v_into
			best_imp_dv = imp_dv
			best_tang = v_t
			best_pos = p
			best_n = n
			best_tang_vec = v_tvec
	if not has_wall:
		return
	var dv_mag := maxf((_prev_vel - state.linear_velocity).length(), (_prev_vel2 - state.linear_velocity).length())
	if best_into >= 5.5 or best_imp_dv >= 6.5 or (dv_mag >= 6.0 and best_into >= 3.2):
		# Tier 3: Hard wall slam — burst of sparks & dust, muted low-passed thud, brief camera punch.
		if _slam_cd <= 0.0:
			_slam_cd = 0.25
			var intensity := clampf((maxf(maxf(best_into, best_imp_dv), dv_mag) - 4.2) / 14.0, 0.28, 1.0)
			if best_tang > 4.0 and best_into < 12.0:
				state.angular_velocity.y *= 0.72
			_spawn_impact_sparks(best_pos, best_n, best_tang_vec, int(lerpf(16.0, 26.0, intensity)), 1.15)
			_spawn_impact_dust(best_pos, best_n, best_tang_vec, int(lerpf(5.0, 9.0, intensity)), intensity)
			impact.emit(ImpactTier.SLAM, intensity, best_pos, best_n, best_tang_vec)
	elif best_tang > 3.2 and best_into < 5.5:
		# Tier 1: Guardrail / wall glance — preserve momentum, glide smoothly off wall, ribbon of golden sparks.
		var t_flat := Vector3(best_tang_vec.x, 0.0, best_tang_vec.z)
		if t_flat.length_squared() > 0.04:
			var t_dir := t_flat.normalized()
			var prev_tang := _prev_vel.dot(t_dir)
			var cur_tang := state.linear_velocity.dot(t_dir)
			var want_tang := prev_tang * 0.985
			if cur_tang < want_tang and best_into < 4.5:
				state.linear_velocity += t_dir * minf(want_tang - cur_tang, 2.2)
			if state.linear_velocity.dot(best_n) < 0.75:
				state.linear_velocity += best_n * clampf(0.30 + maxf(best_into, 0.0) * 0.14, 0.2, 1.2)
			state.angular_velocity.y *= 0.86
		var k := clampf((best_tang - 2.5) / 18.0, 0.20, 1.0)
		scrape_level = maxf(scrape_level, k)
		if _spark_cd <= 0.0:
			_spark_cd = 0.025
			_spawn_impact_sparks(best_pos, best_n, best_tang_vec, 3 if k > 0.5 else 2, 0.85)
		if _glance_cd <= 0.0:
			_glance_cd = 0.06
			impact.emit(ImpactTier.GLANCE, k, best_pos, best_n, best_tang_vec)

## Called by traffic shunt (and external impact sources) for unified sparks, dust, camera punch & muted audio.
func report_impact(tier: int, intensity: float, pos: Vector3, normal: Vector3, tangent_vel := Vector3.ZERO) -> void:
	var k := clampf(intensity, 0.0, 1.0)
	if tier == ImpactTier.TRAFFIC:
		_spawn_impact_sparks(pos, normal, tangent_vel, int(lerpf(7.0, 14.0, k)), 0.95)
		_spawn_impact_dust(pos, normal, tangent_vel, int(lerpf(3.0, 5.0, k)), k * 0.75)
	elif tier == ImpactTier.SLAM:
		_spawn_impact_sparks(pos, normal, tangent_vel, int(lerpf(16.0, 26.0, k)), 1.15)
		_spawn_impact_dust(pos, normal, tangent_vel, int(lerpf(5.0, 9.0, k)), k)
	impact.emit(tier, k, pos, normal, tangent_vel)

func _init_impact_fx() -> void:
	if _impact_spark_mesh == null:
		_impact_spark_mesh = QuadMesh.new()
		_impact_spark_mesh.size = Vector2(0.05, 0.34)
		var sm := StandardMaterial3D.new()
		sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		sm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		sm.cull_mode = BaseMaterial3D.CULL_DISABLED
		sm.vertex_color_use_as_albedo = true
		sm.albedo_color = Color(1.0, 1.0, 1.0, 1.0)
		_impact_spark_mesh.material = sm
	if _impact_dust_mesh == null:
		_impact_dust_mesh = QuadMesh.new()
		_impact_dust_mesh.size = Vector2(1.0, 1.0)
		var dm := ShaderMaterial.new()
		var sh := Shader.new()
		sh.code = """shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;
void vertex() {
	mat4 mv = VIEW_MATRIX * MODEL_MATRIX;
	float sx = length(vec3(MODEL_MATRIX[0].xyz));
	float sy = length(vec3(MODEL_MATRIX[1].xyz));
	MODELVIEW_MATRIX = mat4(vec4(sx, 0.0, 0.0, 0.0), vec4(0.0, sy, 0.0, 0.0), vec4(0.0, 0.0, 1.0, 0.0), mv[3]);
}
void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float r2 = dot(q, q);
	float a = exp(-r2 * 3.8) * smoothstep(1.0, 0.25, r2);
	ALBEDO = COLOR.rgb;
	ALPHA = a * COLOR.a;
}"""
		dm.shader = sh
		_impact_dust_mesh.material = dm
	_fx_node = Node3D.new()
	_fx_node.name = "ImpactFX"
	_fx_node.top_level = true
	_fx_node.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_fx_node)

	var smm := MultiMesh.new()
	smm.transform_format = MultiMesh.TRANSFORM_3D
	smm.use_colors = true
	smm.mesh = _impact_spark_mesh
	smm.instance_count = MAX_IMPACT_SPARKS
	_spark_mi = MultiMeshInstance3D.new()
	_spark_mi.multimesh = smm
	_spark_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_spark_mi.custom_aabb = AABB(Vector3(-5000, -500, -5000), Vector3(10000, 1000, 10000))
	_spark_mi.visible = false
	_fx_node.add_child(_spark_mi)

	var dmm := MultiMesh.new()
	dmm.transform_format = MultiMesh.TRANSFORM_3D
	dmm.use_colors = true
	dmm.mesh = _impact_dust_mesh
	dmm.instance_count = MAX_IMPACT_DUST
	_dust_mi = MultiMeshInstance3D.new()
	_dust_mi.multimesh = dmm
	_dust_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_dust_mi.custom_aabb = AABB(Vector3(-5000, -500, -5000), Vector3(10000, 1000, 10000))
	_dust_mi.visible = false
	_fx_node.add_child(_dust_mi)

	_sparks.resize(MAX_IMPACT_SPARKS)
	for i in MAX_IMPACT_SPARKS:
		_sparks[i] = [Vector3.ZERO, Vector3.ZERO, 0.0, 0.0, 0.0] # pos, vel, age, life, floor_y
		smm.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO), Vector3.ZERO))
		smm.set_instance_color(i, Color(0, 0, 0, 0))
	_dusts.resize(MAX_IMPACT_DUST)
	for i in MAX_IMPACT_DUST:
		_dusts[i] = [Vector3.ZERO, Vector3.ZERO, 0.0, 0.0, 0.4, 0.3] # pos, vel, age, life, base_size, alpha
		dmm.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO), Vector3.ZERO))
		dmm.set_instance_color(i, Color(0, 0, 0, 0))

func _clear_impact_fx() -> void:
	if not is_instance_valid(_fx_node):
		return
	_fx_node.position = Vector3.ZERO
	var zero_xf := Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO), Vector3.ZERO)
	for i in MAX_IMPACT_SPARKS:
		_sparks[i][2] = 0.0
		_sparks[i][3] = 0.0
		_spark_mi.multimesh.set_instance_transform(i, zero_xf)
	for i in MAX_IMPACT_DUST:
		_dusts[i][2] = 0.0
		_dusts[i][3] = 0.0
		_dust_mi.multimesh.set_instance_transform(i, zero_xf)
	_spark_mi.visible = false
	_dust_mi.visible = false

func _spawn_impact_sparks(world_pos: Vector3, normal: Vector3, tang_vel: Vector3, count: int, spread := 1.0) -> void:
	if not is_instance_valid(_fx_node):
		return
	var local_p := world_pos - _fx_node.position
	var n := normal.normalized() if normal.length_squared() > 0.01 else Vector3.UP
	var floor_y := global_position.y - _fx_node.position.y + 0.04
	var base_v := tang_vel * 0.42
	for _k in count:
		var idx := _spark_head
		_spark_head = (_spark_head + 1) % MAX_IMPACT_SPARKS
		var spray := Vector3(randf_range(-1.0, 1.0), randf_range(0.25, 1.35), randf_range(-1.0, 1.0)) * (3.6 * spread)
		var out := n * randf_range(1.2, 4.6) * spread
		var v := base_v * randf_range(0.55, 1.1) + out + spray
		var p := local_p + n * 0.08 + Vector3(randf_range(-0.12, 0.12), randf_range(-0.08, 0.16), randf_range(-0.12, 0.12))
		_sparks[idx] = [p, v, 0.0, randf_range(0.26, 0.46), floor_y]
	_spark_mi.visible = true

func _spawn_impact_dust(world_pos: Vector3, normal: Vector3, tang_vel: Vector3, count: int, intensity: float) -> void:
	if not is_instance_valid(_fx_node):
		return
	var local_p := world_pos - _fx_node.position
	var n := normal.normalized() if normal.length_squared() > 0.01 else Vector3.UP
	for _k in count:
		var idx := _dust_head
		_dust_head = (_dust_head + 1) % MAX_IMPACT_DUST
		var v := tang_vel * 0.18 + n * randf_range(0.8, 2.8) + Vector3(randf_range(-1.4, 1.4), randf_range(0.4, 1.6), randf_range(-1.4, 1.4))
		var p := local_p + n * 0.16 + Vector3(randf_range(-0.25, 0.25), randf_range(-0.1, 0.25), randf_range(-0.25, 0.25))
		_dusts[idx] = [p, v, 0.0, randf_range(0.38, 0.58), randf_range(0.45, 0.85), clampf(0.18 + intensity * 0.18, 0.16, 0.34)]
	_dust_mi.visible = true

func _step_impact_fx(dt: float) -> void:
	if not is_instance_valid(_fx_node) or dt <= 0.0:
		return
	var zero_xf := Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO), Vector3.ZERO)
	if _spark_mi.visible:
		var smm := _spark_mi.multimesh
		var any_s := false
		for i in MAX_IMPACT_SPARKS:
			var s: Array = _sparks[i]
			var life: float = s[3]
			if life <= 0.0:
				continue
			var age: float = s[2] + dt
			if age >= life:
				s[3] = 0.0
				smm.set_instance_transform(i, zero_xf)
				continue
			any_s = true
			s[2] = age
			var vel: Vector3 = s[1]
			vel.y -= 11.5 * dt
			vel *= maxf(1.0 - dt * 1.4, 0.7)
			var pos: Vector3 = s[0] + vel * dt
			var fy: float = s[4]
			if pos.y < fy:
				pos.y = fy
				vel.y = absf(vel.y) * 0.35
				vel.x *= 0.72
				vel.z *= 0.72
			s[0] = pos
			s[1] = vel
			var u := age / life
			var fade := 1.0 - u
			var spd := vel.length()
			var y_ax := vel / maxf(spd, 0.01) if spd > 0.2 else Vector3.UP
			var ref := Vector3.RIGHT if absf(y_ax.y) > 0.9 else Vector3.UP
			var x_ax := y_ax.cross(ref).normalized()
			var z_ax := x_ax.cross(y_ax).normalized()
			var w := lerpf(1.1, 0.35, u)
			var h := clampf(spd * 0.11, 0.35, 2.2) * (0.45 + 0.55 * fade)
			smm.set_instance_transform(i, Transform3D(Basis(x_ax * w, y_ax * h, z_ax * w), pos))
			# Bright white-gold core cooling to warm golden-orange ember.
			var col := Color(5.8 * fade, lerpf(3.4, 1.1, u) * fade, lerpf(1.2, 0.15, u) * fade, 1.0)
			smm.set_instance_color(i, col)
		if not any_s:
			_spark_mi.visible = false
	if _dust_mi.visible:
		var dmm := _dust_mi.multimesh
		var any_d := false
		for i in MAX_IMPACT_DUST:
			var d: Array = _dusts[i]
			var life: float = d[3]
			if life <= 0.0:
				continue
			var age: float = d[2] + dt
			if age >= life:
				d[3] = 0.0
				dmm.set_instance_transform(i, zero_xf)
				continue
			any_d = true
			d[2] = age
			var vel: Vector3 = d[1] * maxf(1.0 - dt * 3.8, 0.5)
			vel.y += 0.45 * dt
			var pos: Vector3 = d[0] + vel * dt
			d[0] = pos
			d[1] = vel
			var u := age / life
			var sc: float = d[4] * lerpf(0.75, 2.35, 1.0 - (1.0 - u) * (1.0 - u))
			dmm.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3(sc, sc, 1.0)), pos))
			var alpha: float = d[5] * smoothstep(0.0, 0.12, u) * (1.0 - u) * (1.0 - u)
			dmm.set_instance_color(i, Color(0.62, 0.57, 0.50, alpha))
		if not any_d:
			_dust_mi.visible = false
