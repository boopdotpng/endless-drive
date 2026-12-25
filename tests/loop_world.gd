extends DriveWorld
## Flat closed circuit: fast sweepers, right angles, a hairpin. Two lanes, same direction.
var lanes: Array[Lane] = []
func _ready() -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = WorldBoundaryShape3D.new()
	body.add_child(shape)
	add_child(body)
	# (straight, radius, degrees); + turns right. Closed by a final straight run home.
	var p := Vector3.ZERO
	var h := 0.0
	var mid := PackedVector3Array([p])
	for s: Array in [[120, 24, 90], [90, 30, 90], [60, 22, -90], [70, 26, 90], [110, 200, 40], [60, 200, -40], [80, 16, 90], [150, 60, 60], [40, 45, -60]]:
		for i in int(s[0] / 2.0):
			p += Vector3(sin(h), 0, -cos(h)) * 2.0
			mid.append(p)
		var arc := deg_to_rad(absf(s[2]))
		var n := int(s[1] * arc / 2.0)
		for i in n:
			h += signf(s[2]) * arc / n
			p += Vector3(sin(h), 0, -cos(h)) * s[1] * arc / n
			mid.append(p)
	var home := Curve3D.new()
	home.add_point(p, Vector3.ZERO, Vector3(sin(h), 0, -cos(h)) * 220.0)
	home.add_point(Vector3.ZERO, Vector3(0, 0, 220.0))
	home.bake_interval = 2.0
	mid.append_array(home.get_baked_points().slice(1))
	for side in 2:
		var l := Lane.new()
		l.id = side
		l.speed = 19.0
		l.next = [side]
		l.left = 0 if side == 1 else -1
		l.right = 1 if side == 0 else -1
		for i in mid.size():
			var d := (mid[(i + 1) % mid.size()] - mid[i - 1]).normalized()
			l.points.append(mid[i] + d.cross(Vector3.UP).normalized() * (side * 3.6 - 1.8))
		lanes.append(l)
func get_lanes(_near: Vector3, _radius: float) -> Array[Lane]:
	return lanes
func get_spawn() -> Transform3D:
	return Transform3D(Basis.IDENTITY, Vector3(-1.8, 0, -10))
