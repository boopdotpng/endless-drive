class_name RoadControls extends Node3D
## Traffic lights, stop lines and road signs of one world: hands RoadControl objects to traffic and the autopilot, and draws
## everything around the car in at most eight draw calls and their shadows. No collision: the player can drive straight through all of it.
##
## A world adopts it like this:
##   var controls := RoadControls.new()                          # with the other members
##   add_child(controls); controls.load("miami")                 # at the end of _ready (cities: in _extras), in this order
##   func get_controls(near: Vector3, radius: float) -> Array[RoadControl]:
##       return controls.get_controls(near, radius)
## real_city.gd should also drop "signal" from PROPS, or the old plain signal heads stand beside these.
## Names: manhattan charlotte miami valley dubai tokyo vegas (OSM data), city highway (generated), pch blue_ridge keys (routes).
## Origin shifts need nothing: the node moves with the world and follows Game.origin_shifted for the rest.

const MapStore := preload("res://src/core/map_store.gd")
const REBUILD := 36.0         ## Metres driven between refreshes of the instance buffers.
const LIGHTS_FAR := 950.0
const SIGNS_FAR := 760.0
const GEN_FAR := {"city": 370.0, "highway": 620.0}   ## How far lanes are asked for in generated worlds; routes 520.
const CELL := 128.0
const MATCH := 48.0
const MAX_KNOCKED := 8
const KNOCKED_LIFE := 6.0
const SPARK_LIFE := 0.32
const SPARK_COUNT := 10

static var _post_mat: StandardMaterial3D
static var _board_mat: StandardMaterial3D
static var _back_mat: StandardMaterial3D
static var _spark_mesh: QuadMesh

var city := ""
var header := {}              ## Counts, legends and attribution of the data file.
var stats := {"signals": 0, "signs": 0, "instances": 0, "build_ms": 0.0, "attach_us": 0, "scan_us": 0}
var _legends: Array = []
var _signs := {}              ## Vector2i cell -> Array of rows, map space
var _lights := {}
var _approach := {}           ## Vector2i cell of MATCH metres -> Array of rows
var _by_lane := {}            ## lane id -> SignalControl, or null if nothing stands at its end
var _done := {}               ## MATCH cell -> its SignalControls, once matched
var _region := {}
var _gen := {}                ## lane or node key -> [signs, controls] made from lanes
var _todo: Array[Lane] = []
var _nodes := {}
var _scan_at := Vector2(INF, INF)
var _gen_dirty := false
var _again := 0
var _again_at := 0
var _kinds := {}              ## kind -> MultiMeshInstance3D
var _mats := {}
var _at := Vector2(INF, INF)
var _task := -1
var _batch: SignKit.Batch
var _power := 0.0
var _late := false
var _visual: Node
var _seed := 1
var _legend_tex: ImageTexture
var _knocked_keys := {}       ## Post key (Vector2i) -> true for knocked single-post signs.
var _knock_entries: Array = [] ## Nearby active knockable sign posts in current batch.
var _knocked_bodies: Array = [] ## Active tumbling signs: {body, age, sparks, spark_age, spark_vel}

func load(name: String) -> void:
	city = name
	SignKit.prepare()
	var generated := name in ["city", "highway"]
	var path := MapStore.resolve(SignKit.DATA + ("endless" if generated else name) + ".bin")
	if FileAccess.file_exists(path):
		_read(path)
	if generated or name in ["pch", "blue_ridge", "keys"]:
		_region = SignKit.region(name, get_parent())
	var u: Dictionary = {"pw": SignKit.face("pw_us"), "pd": SignKit.face("pd_us")}
	if name in ["dubai", "vegas"]:
		u = {"pw": SignKit.face("pw_led"), "pd": SignKit.face("pd_led")}
	elif name == "tokyo":
		u = {"pw": SignKit.face("pw_jp"), "pd": SignKit.face("pd_jp")}
	for k in SignKit.Batch.KINDS:
		_mats[k] = SignKit.material(k)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.use_custom_data = true
		mm.mesh = SignKit.meshes[k]
		mm.custom_aabb = AABB(Vector3(-1100, -400, -1100), Vector3(2200, 1200, 2200))
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = _mats[k]
		mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if k in ["post", "head", "bar"] else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visible = false
		add_child(mi)
		_kinds[k] = mi
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var cell := func(i: int) -> Vector4:
		var c: Array = SignKit.cells[i]
		return Vector4(c[0], c[1], c[2], c[3])
	_mats.ped.set_shader_parameter("walk", cell.call(u.pw))
	_mats.ped.set_shader_parameter("dont", cell.call(u.pd))
	if not _legends.is_empty():
		_legend_tex = SignKit.texture(path.trim_suffix(".bin") + "_text.dat")
		_mats.text.set_shader_parameter("legend", _legend_tex)
	if not Game.origin_shifted.is_connected(_shifted):
		Game.origin_shifted.connect(_shifted)

func _exit_tree() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
	for e: Dictionary in _knocked_bodies:
		if is_instance_valid(e.body):
			e.body.queue_free()
		if is_instance_valid(e.sparks):
			e.sparks.queue_free()
	_knocked_bodies.clear()
	_knock_entries.clear()

# --- Data -------------------------------------------------------------------------------
func _read(path: String) -> void:
	var b := FileAccess.get_file_as_bytes(path)
	var n := b.decode_u32(0)
	header = JSON.parse_string(b.slice(4, 4 + n).get_string_from_utf8())
	_legends = header.texts
	# Faces are stored by the order they had when the city was baked.
	var ids := PackedInt32Array()
	for k: String in header.faces:
		ids.append(SignKit.face(k))
	var at := 4 + n
	var nc := int(header.controls)
	var ns := int(header.signs)
	var c := b.slice(at, at + nc * 88).to_float32_array()
	var s := b.slice(at + nc * 88, at + nc * 88 + ns * 32).to_float32_array()
	for i in nc:
		_add_light(PackedFloat64Array(Array(c.slice(i * 22, i * 22 + 22))))
	for i in ns:
		var row := PackedFloat64Array(Array(s.slice(i * 8, i * 8 + 8)))
		if row[5] >= 0.0:
			row[5] = ids[int(row[5])]
			if row[5] < 0.0:
				continue
		_put(_signs, CELL, row)

static func _key(x: float, z: float, size: float) -> Vector2i:
	return Vector2i(floori(x / size), floori(z / size))

func _put(into: Dictionary, size: float, row: PackedFloat64Array) -> void:
	var k := _key(row[0], row[2], size)
	if not into.has(k):
		into[k] = []
	into[k].append(row)

func _add_light(row: PackedFloat64Array) -> void:
	if row[19] < 0.5:
		_put(_lights, CELL, row)
		stats.signals += 1
	if not int(row[20]) & 16:
		_put(_approach, MATCH, row)

func _drop(from: Dictionary, size: float, row: PackedFloat64Array) -> void:
	var k := _key(row[0], row[2], size)
	if from.has(k):
		from[k].erase(row)
		if from[k].is_empty():
			from.erase(k)

# --- For traffic and the autopilot --------------------------------------------------------
## Lights and stop lines within radius. Each is matched to the world's lanes once, then kept.
## Pass `lanes` to look only at those; otherwise the world is asked for the few lanes round each new junction.
func get_controls(near: Vector3, radius: float, lanes: Array[Lane] = []) -> Array[RoadControl]:
	var out: Array[RoadControl] = []
	if _approach.is_empty():
		return out
	if not lanes.is_empty():
		for l in lanes:
			var c := _control_of(l)
			if c and c.position.distance_squared_to(near) < radius * radius:
				out.append(c)
		return out
	var x := near.x + Game.origin_x
	var z := near.z + Game.origin_z
	var world := get_parent()
	var fresh := 0
	var n := ceili(radius / MATCH)
	var mid := _key(x, z, MATCH)
	for i in range(mid.x - n, mid.x + n + 1):
		for j in range(mid.y - n, mid.y + n + 1):
			var k := Vector2i(i, j)
			if not _approach.has(k):
				continue
			var d := Vector2((i + 0.5) * MATCH - x, (j + 0.5) * MATCH - z).length()
			if d > radius + MATCH:
				continue
			if not _done.has(k):
				if city == "city": # Filled in as crossings are found.
					continue
				# A few new places per call, so a poll never costs a hitch; the rest follow in the next ones.
				fresh += 1
				if fresh > (10 if d < 170.0 else 3):
					continue
				var found: Array[SignalControl] = []
				var c0 := Vector3((i + 0.5) * MATCH - Game.origin_x, _approach[k][0][1], (j + 0.5) * MATCH - Game.origin_z)
				for l: Lane in world.get_lanes(c0, MATCH):
					if l.points.is_empty():
						continue
					var e := l.points[-1]
					if _key(e.x + Game.origin_x, e.z + Game.origin_z, MATCH) == k or not _by_lane.has(l.id):
						var c := _control_of(l)
						if c and not c in found:
							found.append(c)
				_done[k] = found
			for c: SignalControl in _done[k]:
				if c.position.distance_squared_to(near) < radius * radius and not c in out:
					out.append(c)
	return out

func _control_of(l: Lane) -> SignalControl:
	if l.points.is_empty():
		return null
	if not _by_lane.has(l.id):
		var c := _match(l)
		# In a generated world the junction may simply not be known yet.
		if c == null and not _region.is_empty():
			return null
		if _by_lane.size() > 12000:
			_by_lane.clear()
			_done.clear()
		_by_lane[l.id] = c
	return _by_lane[l.id]

func _match(l: Lane) -> SignalControl:
	var n := l.points.size()
	var e := l.points[n - 1]
	var from := l.points[maxi(n - 3, 0)]
	var d := Vector2(e.x - from.x, e.z - from.z).normalized()
	var x := e.x + Game.origin_x
	var z := e.z + Game.origin_z
	var k := _key(x, z, MATCH)
	var best: Variant = null
	var bd := 9.0
	for a in 9:
		for r: PackedFloat64Array in _approach.get(k + Vector2i(a % 3 - 1, a / 3 - 1), []):
			if r[3] * d.x + r[4] * d.y < 0.8 or absf(r[1] - e.y) > 3.5 and header.get("source", "") != "osm":
				continue
			var v := Vector2(x - r[0], z - r[2])
			var along := absf(v.x * r[3] + v.y * r[4])
			var side := maxf(absf(-v.x * r[4] + v.y * r[3]) - r[13], 0.0)
			if along + side * 3.0 < bd:
				bd = along + side * 3.0
				best = r
	return null if best == null else _make(best, l)

func _make(r: PackedFloat64Array, l: Lane) -> SignalControl:
	var e := l.points[-1]
	var d := (e - l.points[maxi(l.points.size() - 3, 0)]).normalized()
	var c := SignalControl.new()
	c.id = int(r[21])
	c.lane = l.id
	c.given_kind = int(r[19]) as RoadControl.Kind
	c.kind = c.given_kind
	c.position = e
	c.direction = Vector3(d.x, 0, d.z).normalized()
	c.phase = int(r[17])
	c.start = r[14]
	c.green = r[15]
	c.cycle = r[16]
	c.main_road = int(r[20]) & 2 != 0
	c.blinks = int(r[20]) & 4 != 0
	c.asleep = _late
	return c

func _shifted(offset: Vector3) -> void:
	for c: Variant in _by_lane.values():
		if c:
			c.position += offset
	for e: Dictionary in _knocked_bodies:
		if is_instance_valid(e.body):
			e.body.global_position += offset
			e.body.reset_physics_interpolation()
		if is_instance_valid(e.sparks):
			e.sparks.global_position += offset

# --- Per frame ------------------------------------------------------------------------------
func _process(dt: float) -> void:
	if city == "":
		return
	var car := Game.car
	var eye := car.global_position if car else Vector3.ZERO
	var cam := get_viewport().get_camera_3d()
	if car == null and cam:
		eye = cam.global_position
	var mx := eye.x + Game.origin_x
	var mz := eye.z + Game.origin_z
	_uniforms(dt, car)
	_knocked_step(dt)
	if not _region.is_empty():
		var t := Time.get_ticks_usec()
		_scan(eye, mx, mz)
		stats.scan_us = maxi(stats.scan_us, Time.get_ticks_usec() - t)
	if _task >= 0:
		if WorkerThreadPool.is_task_completed(_task):
			WorkerThreadPool.wait_for_task_completion(_task)
			_task = -1
			_attach()
	elif _gen_dirty or Vector2(mx, mz).distance_to(_at) > REBUILD:
		_gen_dirty = false
		_at = Vector2(mx, mz)
		var near_lights := _around(_lights, mx, mz, LIGHTS_FAR)
		var near_signs := _around(_signs, mx, mz, SIGNS_FAR)
		_batch = SignKit.Batch.new(roundf(mx), roundf(mz), _legends)
		_batch.knocked = _knocked_keys.duplicate()
		_task = WorkerThreadPool.add_task(_fill.bind(_batch, near_lights, near_signs))

func _physics_process(_dt: float) -> void:
	if city == "" or _knock_entries.is_empty():
		return
	var car := Game.car
	if car == null or car.freeze or car.linear_velocity.length_squared() < 4.0:
		return
	var p := car.global_position
	var mx := p.x + Game.origin_x
	var my := p.y
	var mz := p.z + Game.origin_z
	for e: Dictionary in _knock_entries:
		if e.knocked:
			continue
		var dx: float = float(e.x) - mx
		if absf(dx) >= 1.2:
			continue
		var dz: float = float(e.z) - mz
		if absf(dz) >= 1.2:
			continue
		if dx * dx + dz * dz < 1.44 and absf(my - float(e.y)) < 3.0:
			_knock_sign(e)

func _uniforms(dt: float, car: Node3D) -> void:
	var now := RoadControl.now()
	var late := SignalControl.is_late(Game.time_of_day)
	if late != _late:
		_late = late
		for c: Variant in _by_lane.values():
			if c:
				c.asleep = late
	for k: String in ["head", "head_far", "bar", "bar_far", "ped", "halo", "halo_bar"]:
		if _kinds[k].visible:
			_mats[k].set_shader_parameter("clock", now)
			_mats[k].set_shader_parameter("late", 1.0 if late else 0.0)
	var on := Game.night_amount() > 0.12 or Game.rain > 0.5
	if car:
		if not is_instance_valid(_visual):
			for c in car.get_children():
				if "headlights" in c:
					_visual = c
		if is_instance_valid(_visual) and _visual.headlights >= 0:
			on = _visual.headlights == 1
	_power = move_toward(_power, 1.0 if on and car else 0.0, dt * 2.5)
	var t := car.get_global_transform_interpolated() if car else Transform3D.IDENTITY
	for k: String in ["board", "text"]:
		_mats[k].set_shader_parameter("beam_power", _power * lerpf(0.5, 1.0, Game.night_amount()))
		_mats[k].set_shader_parameter("beam_from", t.origin - t.basis.z * 1.8 + Vector3(0, 0.6, 0))
		_mats[k].set_shader_parameter("beam_dir", -t.basis.z.normalized())

func _around(from: Dictionary, x: float, z: float, r: float) -> Array:
	var out := []
	for i in range(floori((x - r) / CELL), floori((x + r) / CELL) + 1):
		for j in range(floori((z - r) / CELL), floori((z + r) / CELL) + 1):
			if from.has(Vector2i(i, j)) and Vector2((i + 0.5) * CELL - x, (j + 0.5) * CELL - z).length() < r + CELL * 0.7:
				out.append_array(from[Vector2i(i, j)])
	return out

func _fill(b: SignKit.Batch, lights: Array, signs: Array) -> void:
	var t := Time.get_ticks_usec()
	for r: PackedFloat64Array in lights:
		b.control_row(r)
	for r: PackedFloat64Array in signs:
		b.sign_row(r)
	stats.build_ms = (Time.get_ticks_usec() - t) / 1000.0

func _attach() -> void:
	var t := Time.get_ticks_usec()
	position = Vector3(_batch.ox - Game.origin_x, 0, _batch.oz - Game.origin_z)
	stats.instances = 0
	for k in SignKit.Batch.KINDS:
		var f: PackedFloat32Array = _batch.buf[k]
		var mi: MultiMeshInstance3D = _kinds[k]
		mi.visible = not f.is_empty()
		if mi.visible:
			mi.multimesh.instance_count = f.size() / 20
			mi.multimesh.buffer = f
			stats.instances += f.size() / 20
	_knock_entries = _batch.knock_map.values()
	for e: Dictionary in _knock_entries:
		if _knocked_keys.has(e.key):
			e.knocked = true
			_hide_sign_insts(e)
	_batch = null
	stats.attach_us = maxi(stats.attach_us, Time.get_ticks_usec() - t)

# --- Knockable road sign posts --------------------------------------------------------------
func _hide_sign_insts(e: Dictionary) -> void:
	var zero := Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO), Vector3(0.0, -500.0, 0.0))
	for pair: Array in e.insts:
		var mi: MultiMeshInstance3D = _kinds.get(pair[0])
		if is_instance_valid(mi) and mi.multimesh != null and int(pair[1]) < mi.multimesh.instance_count:
			mi.multimesh.set_instance_transform(int(pair[1]), zero)

func _knock_sign(e: Dictionary) -> void:
	e.knocked = true
	_knocked_keys[e.key] = true
	_hide_sign_insts(e)
	while _knocked_bodies.size() >= MAX_KNOCKED:
		_free_knocked(0)
	if _post_mat == null:
		_post_mat = StandardMaterial3D.new()
		_post_mat.albedo_color = Color(0.45, 0.47, 0.49)
		_post_mat.metallic = 0.6
		_post_mat.roughness = 0.42
	if _board_mat == null:
		_board_mat = StandardMaterial3D.new()
		_board_mat.albedo_texture = SignKit.faces_tex
		_board_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		_board_mat.alpha_scissor_threshold = 0.45
		_board_mat.roughness = 0.35
	if _back_mat == null:
		_back_mat = StandardMaterial3D.new()
		_back_mat.albedo_color = Color(0.32, 0.33, 0.35)
		_back_mat.metallic = 0.65
		_back_mat.roughness = 0.46

	var post_top: float = float(e.post_top)
	var post_w: float = float(e.post_w)
	var sign_origin := Vector3(float(e.x) - Game.origin_x, float(e.y) + 0.08, float(e.z) - Game.origin_z)
	var body := RigidBody3D.new()
	body.name = "KnockedSign"
	body.top_level = true
	body.mass = 26.0
	body.collision_layer = 0
	body.collision_mask = 1
	body.linear_damp = 0.25
	body.angular_damp = 0.32
	body.center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	body.center_of_mass = Vector3(0.0, post_top * 0.55, 0.0)
	var pm := PhysicsMaterial.new()
	pm.bounce = 0.30
	pm.friction = 0.52
	body.physics_material_override = pm

	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.14
	cap.height = clampf(post_top, 1.8, 4.2)
	cs.shape = cap
	cs.position = Vector3(0.0, cap.height * 0.5, 0.0)
	body.add_child(cs)

	var post_mi := MeshInstance3D.new()
	post_mi.mesh = SignKit.meshes["post"]
	post_mi.material_override = _post_mat
	post_mi.scale = Vector3(post_w, post_top, post_w)
	post_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	body.add_child(post_mi)

	for binfo: Array in e.boards:
		var bid: int = binfo[0]
		var bw: float = binfo[1]
		var bh: float = binfo[2]
		var by: float = binfo[3]
		var btint: Color = binfo[4]
		var bu: float = binfo[5]
		var bv: float = binfo[6]
		var bdu: float = binfo[7]
		var bdv: float = binfo[8]
		var bm := _make_board_mesh(bw, bh, bu, bv, bdu, bdv, bid >= 0, btint)
		var bmi := MeshInstance3D.new()
		bmi.mesh = bm
		bmi.position = Vector3(0.0, by, 0.05)
		bmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		body.add_child(bmi)

	body.transform = Transform3D(e.basis, sign_origin)
	add_child(body)

	var car := Game.car
	var v := car.linear_velocity
	var fwd := Vector3(v.x, 0.0, v.z)
	var spd := fwd.length()
	var dir := fwd / maxf(spd, 0.001)
	var side := Vector3(-dir.z, 0.0, dir.x)
	var rel := sign_origin - car.global_position
	var lat := clampf(rel.dot(side), -1.0, 1.0)
	body.linear_velocity = v * 1.18 + Vector3.UP * (3.2 + clampf(spd * 0.06, 0.0, 2.5)) + side * (lat * 1.8)
	body.angular_velocity = side * clampf(3.6 + spd * 0.17, 3.6, 11.0) + Vector3.UP * (lat * 3.0) + dir * (lat * 1.6)
	# Subtle 3.5% speed shave: tactile crunch without breaking flow.
	car.linear_velocity *= 0.965
	var root_main := get_parent().get_parent() if get_parent() else null
	if root_main:
		var audio := root_main.get_node_or_null("car_audio")
		if audio and audio.has_method("play_clank"):
			audio.call("play_clank", spd)
		var rumble := root_main.get_node_or_null("rumble")
		if rumble and int(rumble.get("_device")) >= 0 and float(rumble.get("strength")) > 0.0:
			var st := float(rumble.get("strength"))
			Input.start_joy_vibration(int(rumble.get("_device")), 0.22 * st, 0.26 * st, 0.08)
	var sparks_pack := _spawn_sparks(sign_origin + Vector3(0.0, 0.35, 0.0), dir, spd)
	_knocked_bodies.append({"body": body, "age": 0.0, "sparks": sparks_pack[0], "spark_age": 0.0, "spark_vel": sparks_pack[1]})

func _make_board_mesh(w: float, h: float, u: float, v: float, du: float, dv: float, is_atlas: bool, tint: Color) -> ArrayMesh:
	var hw := w * 0.5
	var hh := h * 0.5
	var fv := PackedVector3Array([
		Vector3(-hw, hh, 0), Vector3(hw, hh, 0), Vector3(hw, -hh, 0),
		Vector3(-hw, hh, 0), Vector3(hw, -hh, 0), Vector3(-hw, -hh, 0),
	])
	var fn := PackedVector3Array([Vector3.BACK, Vector3.BACK, Vector3.BACK, Vector3.BACK, Vector3.BACK, Vector3.BACK])
	var ft := PackedVector2Array([
		Vector2(u, v), Vector2(u + du, v), Vector2(u + du, v + dv),
		Vector2(u, v), Vector2(u + du, v + dv), Vector2(u, v + dv),
	])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = fv
	arr[Mesh.ARRAY_NORMAL] = fn
	arr[Mesh.ARRAY_TEX_UV] = ft
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	if is_atlas:
		am.surface_set_material(0, _board_mat)
	else:
		var lm := StandardMaterial3D.new()
		lm.albedo_color = Color(tint.r, tint.g, tint.b, 1.0)
		lm.roughness = 0.38
		am.surface_set_material(0, lm)
	var bv := PackedVector3Array([
		Vector3(-hw, hh, -0.008), Vector3(hw, -hh, -0.008), Vector3(hw, hh, -0.008),
		Vector3(-hw, hh, -0.008), Vector3(-hw, -hh, -0.008), Vector3(hw, -hh, -0.008),
	])
	var bn := PackedVector3Array([Vector3.FORWARD, Vector3.FORWARD, Vector3.FORWARD, Vector3.FORWARD, Vector3.FORWARD, Vector3.FORWARD])
	var barr := []
	barr.resize(Mesh.ARRAY_MAX)
	barr[Mesh.ARRAY_VERTEX] = bv
	barr[Mesh.ARRAY_NORMAL] = bn
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, barr)
	am.surface_set_material(1, _back_mat)
	return am

func _spawn_sparks(at: Vector3, dir: Vector3, spd: float) -> Array:
	if _spark_mesh == null:
		_spark_mesh = QuadMesh.new()
		_spark_mesh.size = Vector2(0.09, 0.09)
		var sm := StandardMaterial3D.new()
		sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		sm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		sm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		sm.albedo_color = Color(4.8, 3.0, 1.0, 1.0)
		sm.cull_mode = BaseMaterial3D.CULL_DISABLED
		_spark_mesh.material = sm
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _spark_mesh
	mm.instance_count = SPARK_COUNT
	var vels := PackedVector3Array()
	for i in SPARK_COUNT:
		mm.set_instance_transform(i, Transform3D.IDENTITY)
		var a := randf() * TAU
		var r := randf_range(1.4, 4.4)
		vels.append(dir * (spd * 0.25) + Vector3(cos(a) * r, randf_range(1.8, 5.2), sin(a) * r))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.top_level = true
	mi.position = at
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(mi)
	return [mi, vels]

func _knocked_step(dt: float) -> void:
	for i in range(_knocked_bodies.size() - 1, -1, -1):
		var e: Dictionary = _knocked_bodies[i]
		e.age += dt
		if is_instance_valid(e.sparks):
			e.spark_age += dt
			if e.spark_age >= SPARK_LIFE:
				e.sparks.queue_free()
				e.sparks = null
			else:
				var t: float = e.spark_age
				var sc := maxf(1.0 - t / SPARK_LIFE, 0.01)
				var b := Basis.IDENTITY.scaled(Vector3.ONE * sc)
				var mm: MultiMesh = e.sparks.multimesh
				var vels: PackedVector3Array = e.spark_vel
				for j in vels.size():
					var vel := vels[j]
					var pos := vel * t + Vector3(0.0, -7.2 * t * t, 0.0)
					mm.set_instance_transform(j, Transform3D(b, pos))
		if e.age >= KNOCKED_LIFE:
			_free_knocked(i)

func _free_knocked(i: int) -> void:
	var e: Dictionary = _knocked_bodies[i]
	if is_instance_valid(e.body):
		e.body.queue_free()
	if is_instance_valid(e.sparks):
		e.sparks.queue_free()
	_knocked_bodies.remove_at(i)

# --- Generated worlds and routes: signs and lights from the lanes themselves -----------------------
func _scan(eye: Vector3, mx: float, mz: float) -> void:
	if _todo.is_empty():
		if not _nodes.is_empty():
			_lattice()
			return
		# Look again after a while even when parked: the world may still have been streaming in.
		if Vector2(mx, mz).distance_to(_scan_at) < 45.0:
			if _again == 0 or Time.get_ticks_msec() < _again_at:
				return
			_again -= 1
		else:
			_again = 5
		_again_at = Time.get_ticks_msec() + 2500
		_scan_at = Vector2(mx, mz)
		_forget(mx, mz)
		_todo = get_parent().get_lanes(eye, GEN_FAR.get(city, 520.0))
		if _todo.is_empty():
			_scan_at = Vector2(INF, INF)
		return
	var until := Time.get_ticks_usec() + 350
	while not _todo.is_empty() and Time.get_ticks_usec() < until:
		var l: Lane = _todo.pop_back()
		if city == "city":
			_collect(l)
		if _gen.has(l.id):
			continue
		if city == "city" and l.id & 0xff >= 32:
			continue
		var one: Array[Lane] = [l]
		_keep(l.id, SignKit.scatter(one, _seed, _region), [])

## Stores rows given in scene space under a key, so they can be forgotten again.
func _keep(key: int, signs: Array, controls: Array) -> void:
	for r: PackedFloat64Array in signs:
		r[0] += Game.origin_x
		r[2] += Game.origin_z
		_put(_signs, CELL, r)
	for r: PackedFloat64Array in controls:
		for q in [0, 5, 9]:
			r[q] += Game.origin_x
			r[q + 2] += Game.origin_z
		_add_light(r)
	_gen[key] = [signs, controls]
	_gen_dirty = _gen_dirty or not signs.is_empty() or not controls.is_empty()

func _forget(mx: float, mz: float) -> void:
	if _gen.size() < 2500:
		return
	for key: int in _gen.keys():
		var e: Array = _gen[key]
		var any: Variant = e[0][0] if not e[0].is_empty() else (e[1][0] if not e[1].is_empty() else null)
		if any != null and Vector2(any[0] - mx, any[2] - mz).length() < 1300.0:
			continue
		for r: PackedFloat64Array in e[0]:
			_drop(_signs, CELL, r)
		for r: PackedFloat64Array in e[1]:
			_drop(_lights, CELL, r)
			_drop(_approach, MATCH, r)
			for c: SignalControl in _done.get(_key(r[0], r[2], MATCH), []):
				_by_lane.erase(c.lane)
			_done.erase(_key(r[0], r[2], MATCH))
		_gen.erase(key)

## The endless city numbers its lanes by street and crossing (city_map.gd), so crossings can be read off the ids.
func _collect(l: Lane) -> void:
	if l.id & 0xff >= 32:
		_node(l.id >> 8).links[l.id] = l.next[0]
	else:
		var i: int = (l.id >> 29) - (1 << 20)
		var j: int = ((l.id >> 8) & 0x1fffff) - (1 << 20)
		_node(l.id >> 8).lanes[l.id] = l
		# The far end of a street belongs to the next crossing.
		var ax := (l.id & 0xff) >> 4
		var far := (((i + (1 - ax) + (1 << 20)) << 21) | (j + ax + (1 << 20)))
		_node(far).lanes[l.id] = l

func _node(k: int) -> Dictionary:
	if not _nodes.has(k):
		_nodes[k] = {"links": {}, "lanes": {}}
	return _nodes[k]

func _lattice() -> void:
	var until := Time.get_ticks_usec() + 350
	while not _nodes.is_empty() and Time.get_ticks_usec() < until:
		var k: int = _nodes.keys()[-1]
		var e: Dictionary = _nodes[k]
		_nodes.erase(k)
		if not _gen.has(-k - 1) and not e.links.is_empty():
			_crossing(k, e)

func _crossing(k: int, e: Dictionary) -> void:
	var arms := {}            # approach key -> lanes; exit key -> lanes
	var exits := {}
	for id: int in e.links:
		if not e.lanes.has(e.links[id]):
			return
	var leaving := {}
	for t: int in e.links.values():
		leaving[t] = true
	for id: int in e.lanes:
		var l: Lane = e.lanes[id]
		for t in l.next:
			if e.links.has(t):
				arms.get_or_add(id >> 3, {})[id & 7] = l
		if leaving.has(id):
			exits.get_or_add(id >> 3, {})[id & 7] = l
	if arms.size() < 3:
		return
	var weight := [0.0, 0.0]
	for a: int in arms:
		for l: Lane in arms[a].values():
			weight[(a >> 1) & 1] += l.width * (2.0 if absf(l.width - 3.75) < 0.01 else 1.0)
	var u := SignKit.Batch.rnd(k & 0xfffff, k >> 21, 5)
	var main := 0 if weight[0] >= weight[1] else 1
	var big := maxf(weight[0], weight[1]) >= 28.0
	var both := minf(weight[0], weight[1]) >= 28.0
	var lit := both or (big and u < 0.45)
	if not lit and u > 0.86:
		return
	# One moment for the whole crossing, a little later the further along the main road it lies.
	var mid := Vector3.ZERO
	for id: int in e.links:
		mid += (e.lanes[e.links[id]] as Lane).points[0] / float(e.links.size())
	var wave := ((mid.x + Game.origin_x) if main == 0 else (mid.z + Game.origin_z)) / 18.0
	var rows := []
	var owners := []
	var signs := []
	var blades: Array = header.names.blades
	for a: int in arms:
		var ax := (a >> 1) & 1
		if not lit and ax == main:
			continue
		var ks: Array = arms[a].keys()
		ks.sort()
		var inner: Lane = arms[a][ks[0]]
		owners.append(arms[a].values())
		var outer: Lane = arms[a][ks[-1]]
		var p := (inner.points[-1] + outer.points[-1]) * 0.5
		var d := outer.points[-1] - outer.points[-3]
		d.y = 0.0
		d = d.normalized()
		var r := Vector3(-d.z, 0, d.x)
		var half := inner.points[-1].distance_to(outer.points[-1]) * 0.5 + outer.width * 0.5
		var name := SignKit.Batch.rnd(k & 0xfffff if ax == 0 else 7, 7 if ax == 0 else k >> 21, 3)
		var legend: float = -1.0 - blades[int(name * blades.size()) % blades.size()]
		if not lit:
			var f := p + r * (half + 0.75) - d * 0.8
			rows.append(PackedFloat64Array([p.x, p.y, p.z, d.x, d.z, f.x, f.y, f.z, 0, p.x, p.y, p.z, 0, half, 0, 0, 72, 1, 2, 1, 1, k & 0xffffff]))
			signs.append(PackedFloat64Array([f.x, f.y, f.z, d.x, d.z, SignKit.face("stop"), 2.3, 0]))
			signs.append(PackedFloat64Array([f.x, f.y, f.z, d.x, d.z, legend, 2.96, 2]))
			continue
		var far := p + d * 26.0 + r * (half + 0.9)
		var left := far
		for x: int in exits:
			var o: Lane = exits[x][exits[x].keys().max()]
			var od := o.points[1] - o.points[0]
			if Vector3(od.x, 0, od.z).normalized().dot(d) > 0.75:
				far = o.points[0] + r * (o.width * 0.5 + 0.9) + d * 0.8
		var arm := clampf((far - p).dot(r) - half * 0.1, 3.0, 11.0)
		var green := 45.0 if ax == main else 18.0
		var start := fposmod(wave + (0.0 if ax == main else 49.5), 72.0)
		var style := SignKit.Style.NEW_YORK if weight[ax] < 28.0 else SignKit.Style.MAST
		if style == SignKit.Style.NEW_YORK:
			arm = minf(arm, 4.6)
		rows.append(PackedFloat64Array([p.x, p.y, p.z, d.x, d.z, far.x, far.y, far.z, arm, left.x, left.y, left.z, 0, half, start, green, 72, 0 if ax == main else 1, style, 0, (0 if both else 5) | (2 if ax == main else 0), k & 0xffffff]))
		var hang := far - r * minf(arm * 0.5, 2.2) - d * 0.12
		if style == SignKit.Style.NEW_YORK:
			hang = far - r * 0.1 - d * 0.12
		signs.append(PackedFloat64Array([hang.x, hang.y, hang.z, d.x, d.z, legend, 3.3 if style == SignKit.Style.NEW_YORK else 5.5, 2]))
	_keep(-k - 1, signs, rows)
	for i in rows.size():
		var cell := _key(rows[i][0], rows[i][2], MATCH)
		for l: Lane in owners[i]:
			var c := _make(rows[i], l)
			_by_lane[l.id] = c
			_done.get_or_add(cell, []).append(c)
