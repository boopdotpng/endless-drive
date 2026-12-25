extends "res://src/worlds/real_city/real_city.gd"
## Uptown Charlotte inside its freeway ring, with South End, Dilworth and Elizabeth around it.
## Roads, ground and ordinary buildings stream through real_city.gd; extras.gd holds the skyline and the venues.
## Places for --place= are in data/charlotte/meta.json; "roof" starts on top of the parking deck.
const Homes := preload("res://src/worlds/charlotte/homes.gd")

var extras: CharlotteExtras
var homes: Homes
var _on_roof := false

func _init() -> void:
	data_dir = "res://data/charlotte"

func _extras() -> void:
	_water.visible = false      # No river in the map, and the whole city lies well above y = 0.
	extras = CharlotteExtras.new()
	add_child(extras)
	var lawn := ShaderMaterial.new()
	lawn.shader = load("res://src/worlds/charlotte/lawn.gdshader")
	lawn.set_shader_parameter("noise_tex", load("res://src/atmosphere/textures/noise.res"))
	lawn.set_shader_parameter("asphalt_tex", load("res://src/atmosphere/textures/asphalt.res"))
	kit.mats.terrain = lawn
	_start_at(_place(), true)
	extras.position = Vector3(-Game.origin_x, 0, -Game.origin_z)
	homes = Homes.new()
	homes.position = extras.position
	homes.meta = extras.meta
	add_child(homes)

func _place() -> String:
	var place := start_place
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--place="):
			place = a.trim_prefix("--place=")
	return place if meta.places.has(place) else str(meta.spawn)

## The shared start looks for lanes near sea level; Charlotte's freeways cross over streets, so say which height is meant.
func _start_at(place: String, recentre: bool) -> void:
	var p: Array = extras.meta.place_y[place]
	var h := deg_to_rad(float(meta.places[place][2]))
	if place == "roof":
		_on_roof = true
		var r: Array = extras.meta.deck.roof
		_spawn = Transform3D(Basis.looking_at(Vector3(sin(h), 0, -cos(h))), Vector3(r[0] - Game.origin_x, r[1], r[2] - Game.origin_z))
		return
	var at := lanes.nearest(p[0], p[1], p[2], Vector2(sin(h), -cos(h)))
	if recentre:
		Game.origin_x = roundf(at.pos.x)
		Game.origin_z = roundf(at.pos.z)
	_spawn = _pose(at)

## Move the car to a named place while driving.
func go(place: String) -> void:
	_start_at(place, false)
	Game.car.place(_spawn)

func is_ready_to_drive() -> bool:
	return super() and (extras.ready_to_drive or not _on_roof)
