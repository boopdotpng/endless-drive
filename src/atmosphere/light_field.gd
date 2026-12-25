extends RefCounted
## Collects every street lamp within 220 m for look_pass.gd, four times a second. Worlds that already keep lamp lists get this free:
## - StreamWorld (city, highway): chunk.lamps, chunk.lamp_colors
## - RealCity (manhattan, miami, charlotte, valley, vegas, dubai, tokyo): _lamps, tile key -> PackedVector4Array (map x, y, z, kind)
## - RouteWorld (pch, keys, blue_ridge): _chunks, chunk.lamps, chunk.lamp_colors
## Anything else calls add() with map positions.

const REACH := 220.0
const EVERY := 0.25
const SODIUM := Color(1.0, 0.56, 0.20)
const MERCURY := Color(0.62, 1.0, 0.90)

static var extra := {}           ## id -> [PackedVector3Array map positions, PackedColorArray]
var count := 0
var _clock := 0.0
var _points := PackedVector3Array()
var _colors := PackedColorArray()
var _origin := Vector2.ZERO

## Lamps from a sign, a shop, a filling station. Positions in map space (scene + Game.origin). Remove with drop().
static func add(id: Variant, points: PackedVector3Array, colors: PackedColorArray) -> void:
	extra[id] = [points, colors]

static func drop(id: Variant) -> void:
	extra.erase(id)

func reset() -> void:
	_clock = 0.0
	extra.clear()

func shift(offset: Vector3, look: CompositorEffect) -> void:
	for i in _points.size():
		_points[i] += offset
	_origin += Vector2(offset.x, offset.z)
	look.set_lamps(_origin, _points, _colors)

func update(dt: float, look: CompositorEffect, force := false) -> void:
	_clock -= dt
	if (_clock > 0.0 and not force) or Game.world == null or Game.car == null:
		return
	_clock = EVERY
	var cam := Game.car.get_viewport().get_camera_3d()
	var eye := cam.global_position if cam else Game.car.global_position
	var focus := eye - cam.global_basis.z * 90.0 if cam else eye
	_points = PackedVector3Array()
	_colors = PackedColorArray()
	_collect(focus)
	count = _points.size()
	var half: float = look.FIELD_M * 0.5
	_origin = Vector2(snappedf(focus.x - half, 2.0), snappedf(focus.z - half, 2.0))
	look.set_lamps(_origin, _points, _colors)

func _put(p: Vector3, c: Color, f: Vector3) -> void:
	if absf(p.x - f.x) < REACH and absf(p.z - f.z) < REACH and _points.size() < 384:
		_points.append(p)
		_colors.append(c)

func _collect(f: Vector3) -> void:
	var w := Game.world
	var o := Vector3(Game.origin_x, 0, Game.origin_z)
	for id: Variant in extra:
		for i: int in extra[id][0].size():
			_put(extra[id][0][i] - o, extra[id][1][i], f)
	var real: Variant = w.get("_lamps")
	if real is Dictionary:
		for key: Variant in real:
			var list: Variant = real[key]
			if not list is PackedVector4Array or list.is_empty():
				continue
			var a: Vector4 = list[0]
			if absf(a.x - o.x - f.x) > REACH + 370.0 or absf(a.z - o.z - f.z) > REACH + 370.0:
				continue
			for l: Vector4 in list:
				_put(Vector3(l.x - o.x, l.y, l.z - o.z), SODIUM if l.w < 0.5 else MERCURY, f)
		return
	var chunks: Variant = w.get("chunks")
	if not chunks is Dictionary:
		chunks = w.get("_chunks")
	if not chunks is Dictionary:
		return
	for key: Variant in chunks:
		var c: Variant = chunks[key]
		if c == null or not c is Object or not "lamps" in c or c.lamps.is_empty() or c.node == null:
			continue
		var base: Vector3 = c.node.global_position
		var moved: bool = c.lamps is Array        ## Routes keep transforms.
		for i: int in c.lamps.size():
			_put((c.lamps[i].origin if moved else c.lamps[i]) + base, c.lamp_colors[i], f)
