extends Node3D
## Cities that keep appearing along an endless road. Made by DistantCity.endless(); see distant_city.gd.
## opts: range (36000 m), water_y, dome, and styles (names to draw from; default seeded downtowns with a few towns).

var map_seed := 1
var locate: Callable
var opts := {}
var _live := {}       ## n -> DistantCity
var _spots := {}      ## n -> Vector2
var _near := 0
var _t := 1.0

func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF

func _spot(n: int) -> Vector2:
	if not _spots.has(n):
		_spots[n] = locate.call(n)
	return _spots[n]

func _process(dt: float) -> void:
	_t += dt
	if _t < 0.5 or not Game.car or not Game.car.is_inside_tree():
		return
	_t = 0.0
	var p := Game.car.global_position
	var here := Vector2(p.x + Game.origin_x, p.z + Game.origin_z)
	while _spot(_near + 1).distance_squared_to(here) < _spot(_near).distance_squared_to(here):
		_near += 1
	while _spot(_near - 1).distance_squared_to(here) < _spot(_near).distance_squared_to(here):
		_near -= 1
	var reach: float = opts.get("range", 46000.0)
	for n in range(_near - 1, _near + 2):
		if not _live.has(n) and _spot(n).distance_to(here) < reach:
			_live[n] = _make(n)
			add_child(_live[n])
			return # One at a time.
	for n: int in _live.keys():
		if _spot(n).distance_to(here) > reach * 1.15:
			_live[n].queue_free()
			_live.erase(n)
			return

func _make(n: int) -> DistantCity:
	var r := RandomNumberGenerator.new()
	r.seed = hash([map_seed, n])
	var c := _spot(n)
	var styles: Array = opts.get("styles", ["downtown", "downtown", "downtown", "town"])
	var style: String = styles[r.randi() % styles.size()] if n != 0 else styles[0]
	var list := [[style, c.x, c.y, {seed = r.randi(), scale = r.randf_range(0.8, 1.25), height = r.randf_range(150, 330)}]]
	# Something lit on the way in, off to the sides.
	var out := func(near: float, far: float) -> Vector2: return c + Vector2.from_angle(r.randf() * TAU) * r.randf_range(near, far)
	for kind: String in ["mast", "refinery", "airport", "water_tower", "town"]:
		if r.randf() < 0.6:
			var q: Vector2 = out.call(3500.0, 9500.0)
			if _clear(q, n):
				list.append([kind, q.x, q.y, {seed = r.randi(), heading = r.randf() * TAU}])
	return DistantCity.many(list, opts)

## Keeps things off the line the road takes between neighbouring cities. Worlds pass opts.clear(map: Vector2) -> bool to be exact.
func _clear(q: Vector2, _n: int) -> bool:
	return opts.clear.call(q) if opts.has("clear") else true
