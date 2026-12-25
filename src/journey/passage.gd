extends DriveWorld
## The road between two places: a tube that starts on the old world's lane, perhaps a stretch in the open, and a tube
## that ends on the new world's lane. It grows ahead of the car for as long as it has to. One way, two lanes wide.
## Everything hangs under `root`, so the whole passage can be moved in one step (see journey.gd).
## Samples are STEP metres apart; `s` along the passage is index * STEP.

const Road := preload("res://src/journey/road_ahead.gd")
const Kit := preload("res://src/journey/passage_kit.gd")
const STEP := Road.STEP
const PER := 12                 ## Samples per chunk (48 m, one lamp post).
const GROW := 440.0             ## Known ahead of the car, metres.
const SHOW := 380.0             ## Built ahead of the car.
const KEEP := 220.0             ## Kept behind it.
const LANE_ID := -1000          ## Lane ids count down from here; no world uses negative ids.
const HALF := 4.5               ## Half width in the middle of a passage.
const SCENES := ["tunnel", "bridge", "forest", "desert", "rain"]

var root := Node3D.new()
var scene := "tunnel"
var title := ""                 ## Where it leads, for the sign over the mouth.
var tint := Color("ff4f8f")     ## Colour of that sign.
var berm := false               ## The mouth sits in a hillside instead of a concrete box.
var pts := PackedVector3Array() ## Centre line, under root.
var half := PackedFloat32Array()
var tube := PackedByteArray()
var lane := PackedFloat32Array()    ## Lane centre, metres right of the centre line.
var lane_to := NAN              ## Where the lane should end up, once the way out is known.
var tilt := PackedFloat32Array()
var heading := 0.0
var bend := 0.0
var at := 0                     ## Sample nearest the car.
var side := 0.0                 ## Car's distance right of the centre line.
var speed := 24.0
var done := false               ## Both ends are fixed; nothing more is added.
var tail_end := 0               ## Last sample laid over the old world's road.
var open_from := -1             ## First and last open-air sample, -1 when there is none.
var open_to := -1
var exit_lane: Lane             ## The new world's lane past the far mouth, cut to start there.
var exit_world: DriveWorld
var exit_hidden := {}           ## Lanes traffic must not use while the tube stands on them.
var chunks := {}
var _lanes := {}
var _grounds: MeshInstance3D
var _floor: StaticBody3D
var _lamps: Array[OmniLight3D] = []
var _signs: Array[Node3D] = []

func _init() -> void:
	own_space = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(root)

func _ready() -> void:
	for i in 5:
		var l := OmniLight3D.new()
		l.omni_range = 15.0
		l.omni_attenuation = 1.2
		l.shadow_enabled = false
		l.light_cull_mask = 1      # The tube lights itself; these are for the cars.
		l.light_specular = 0.7
		l.visible = false
		root.add_child(l)
		_lamps.append(l)

# --- laying it out ---

## Lay road along a plan. to_local turns the plan's scene positions into positions under root.
func lay(p: Road.Plan, to_local: Vector3, blend := 0) -> void:
	var mid := (p.lo + p.hi) * 0.5
	var wide := (p.hi - p.lo) * 0.5 + 0.8
	var n := p.line.size()
	var h0: float = half[-1] if blend > 0 else wide
	var l0: float = lane[-1] if blend > 0 else -mid
	for i in range(1 if blend > 0 else 0, n):
		var dir := Road.flat(p.line[mini(i + 1, n - 1)] - p.line[maxi(i - 1, 0)])
		var r := dir.cross(Vector3.UP)
		var k := smoothstep(0.0, 1.0, float(i) / blend) if blend > 0 else 1.0
		var off := lerpf(l0, -mid, k)
		pts.append(p.line[i] + to_local - (r + Vector3.UP * p.tilt[i]) * off)
		half.append(lerpf(h0, wide, k))
		lane.append(off)
		tilt.append(p.tilt[i] * k)
		tube.append(1)
		heading = atan2(-dir.x, -dir.z)

## Add samples until `metres` ahead of the car are known. kappa: curvature wanted, + left. Returns false when nothing was needed.
func grow(kappa: float, open: bool, slope := 0.0) -> void:
	bend = move_toward(bend, kappa, 0.00035)
	heading += bend * STEP
	pts.append(pts[-1] + Vector3(-sin(heading), slope, -cos(heading)) * STEP)
	half.append(move_toward(half[-1], HALF, 0.05))
	lane.append(move_toward(lane[-1], lane_to, 0.09) if not is_nan(lane_to) else lane[-1])
	tilt.append(move_toward(tilt[-1], 0.0, 0.006))
	tube.append(0 if open else 1)
	if open:
		if open_from < 0:
			open_from = pts.size() - 1
		open_to = pts.size() - 1

func length() -> float:
	return (pts.size() - 1) * STEP

func ahead() -> float:
	return (pts.size() - 1 - at) * STEP

func right(i: int) -> Vector3:
	var d := Road.flat(pts[mini(i + 1, pts.size() - 1)] - pts[maxi(i - 1, 0)])
	return d.cross(Vector3.UP)

func pose(i: int) -> Transform3D:
	i = clampi(i, 0, pts.size() - 2)
	var d := (pts[i + 1] - pts[i]).normalized()
	return Transform3D(Basis.looking_at(d, Vector3.UP), root.position + pts[i] + right(i) * lane[i] + Vector3.UP * (0.05 + tilt[i] * lane[i]))

## Follow a scene position along the passage. When approaching the mouth, never jump to far samples.
func locate(p: Vector3, approaching := false) -> void:
	if pts.size() < 2:
		at = 0
		side = 0.0
		return
	var q := p - root.position
	var best := INF
	var from := 0
	var to := pts.size()
	if approaching and at <= 1:
		from = 0
		to = mini(14, pts.size())
	elif at > 0:
		from = maxi(at - 8, 0)
		to = mini(at + 32, pts.size())
	for i in range(from, to):
		var d := pts[i].distance_squared_to(q)
		if d < best:
			best = d
			at = i
	side = (q - pts[at]).dot(right(at))

## Metres past the first sample, negative before the mouth.
func entered(p: Vector3) -> float:
	if pts.size() < 2:
		return -999.0
	var q := p - root.position - pts[0]
	if at > 1:
		return at * STEP
	return q.dot(Road.flat(pts[1] - pts[0]))

func in_tube(i: int) -> bool:
	return tube[clampi(i, 0, tube.size() - 1)] == 1

## Metres from sample i to open air, up to 60. Before the first and past the last sample is open air too.
func to_daylight(i: int) -> float:
	for d in 16:
		if i - d < 0 or i + d >= tube.size():
			return d * STEP if i - d < 0 or done else 60.0
		if tube[i - d] == 0 or tube[i + d] == 0:
			return d * STEP
	return 60.0

# --- building ---

## Build and drop pieces round the car. At most one piece a frame.
func stream() -> void:
	var here := at / PER
	var last := pts.size() - 1
	for c in range(maxi(here - 1, 0), here + int(SHOW / STEP / PER) + 1):
		if chunks.has(c):
			continue
		var a := c * PER
		var b := a + PER
		if a >= last or (b + 16 > last and not done):
			break
		_make(c, a, mini(b, last))
		break
	for c: int in chunks.keys():
		if c < here - int(KEEP / STEP / PER) and c * PER > 0:
			chunks[c].queue_free()
			chunks.erase(c)
			_lanes.erase(c)
			break

## Build everything known at once, before the car may touch it.
func build_all() -> void:
	var last := pts.size() - 1
	for c in range(0, last / PER + 1):
		if not chunks.has(c) and c * PER < last and (c + 1) * PER + 16 <= last + (99 if done else 0):
			_make(c, c * PER, mini((c + 1) * PER, last))

func _make(c: int, a: int, b: int) -> void:
	var n := Kit.build(self, a, b)
	n.position = pts[a]
	n.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	root.add_child(n)
	chunks[c] = n
	if open_from >= 0 and _grounds == null:
		_make_ground()

func _make_ground() -> void:
	_grounds = MeshInstance3D.new()
	var m := PlaneMesh.new()
	m.size = Vector2(5000, 5000)
	m.subdivide_width = 24
	m.subdivide_depth = 24
	_grounds.mesh = m
	_grounds.material_override = CityMaterials.water() if scene in ["bridge", "rain"] else Kit.ground_material()
	_grounds.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(_grounds)

func _process(_dt: float) -> void:
	if pts.size() < 2 or Game.car == null:
		return
	if _grounds:
		var car := Game.car.global_position - root.position
		_grounds.visible = open_from >= 0 and at > open_from - 90 and at < open_to + 90
		_grounds.position = Vector3(snappedf(car.x, 100.0), pts[open_from].y - (9.0 if scene in ["bridge", "rain"] else 0.55), snappedf(car.z, 100.0))
	var s := at * STEP
	for i in _lamps.size():
		var l := _lamps[i]
		var gap := 12.0 if in_tube(at) else 48.0
		var k := int(floorf(s / gap)) + i - 1
		var z := (k + (0.5 if in_tube(at) else 0.0)) * gap
		var j := int(z / STEP)
		l.visible = at > 0 and j > 0 and j < pts.size() - 1 and in_tube(j) == in_tube(at)
		if not l.visible:
			continue
		if in_tube(j):
			l.position = pts[j].lerp(pts[j + 1], z / STEP - j) + Vector3.UP * 4.75
			l.light_color = Kit.lamp_color.lerp(tint, 0.14)
			l.light_energy = 2.15
			l.omni_range = 15.0
		else:
			l.position = pts[j] + right(j) * (half[j] - 1.2) * (1.0 if k % 2 == 0 else -1.0) + Vector3.UP * 7.6
			l.light_color = Color(1.0, 0.58, 0.24)
			l.light_energy = 5.6 * Game.night_amount() * (1.0 if scene in ["bridge", "rain"] else 0.0)
			l.omni_range = 24.0

# --- DriveWorld ---

func get_spawn() -> Transform3D:
	return pose(at)

func get_reset(near: Vector3) -> Transform3D:
	locate(near)
	return pose(maxi(at, 2))

func get_lanes(near: Vector3, radius: float) -> Array[Lane]:
	var out: Array[Lane] = []
	# Only traffic asks this far out. It gets the new world's lanes, bar those under the tube, so that cars are
	# already on the road, unseen, when the car comes out.
	if radius > 490.0:
		if exit_world:
			for l in exit_world.get_lanes(near, radius):
				if not exit_hidden.has(l.id):
					out.append(l)
		return out
	var last := (pts.size() - 2) / PER
	for c in range(maxi(at / PER - 2, 0), mini(at / PER + int(radius / STEP / PER) + 2, last + 1)):
		if not done and (c + 1) * PER >= pts.size():
			break
		out.append(_lane(c, last))
	if exit_lane:
		out.append(exit_lane)
	if exit_world:
		for l in exit_world.get_lanes(near, radius):
			if exit_lane == null or l.id != exit_lane.id:
				out.append(l)
	return out

func _lane(c: int, last: int) -> Lane:
	if _lanes.has(c):
		return _lanes[c]
	var l := Lane.new()
	l.id = LANE_ID - c
	l.speed = speed
	for i in range(c * PER, mini((c + 1) * PER, pts.size() - 1) + 1):
		l.points.append(root.position + pts[i] + right(i) * lane[i] + Vector3.UP * tilt[i] * lane[i])
	if done and c >= last:
		if exit_lane:
			l.next.append(exit_lane.id)
	else:
		l.next.append(LANE_ID - c - 1)
	_lanes[c] = l
	return l

func get_controls(near: Vector3, radius: float) -> Array[RoadControl]:
	return exit_world.get_controls(near, radius) if exit_world else ([] as Array[RoadControl])

func shift_origin(_o: Vector3) -> void:
	_lanes.clear()
	Kit.home(root.position)

## Close the far end and hang the last lane on the new world's.
func finish() -> void:
	done = true
	_lanes.clear()
