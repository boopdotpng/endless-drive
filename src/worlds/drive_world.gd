class_name DriveWorld extends Node3D
## Base class for every mode. Subclasses build geometry and stream around Game.car.
## Collision: static bodies on layer 1. Never block the main thread over 2 ms per frame.

const SIGNED := ["manhattan", "charlotte", "miami", "miami_city", "valley", "dubai", "tokyo", "vegas", "sf", "london", "paris", "hong_kong", "riviera", "alps", "cape_town", "rio", "sydney", "city", "highway", "pch", "blue_ridge", "keys"]
var own_space := false       ## True for a passage between worlds: moving it must not touch the map origin.
var signs: Node3D            ## RoadControls: traffic lights, stop lines and road signs.

## Called by main.gd once the world is in the tree. Worlds that attach their own keep them.
func add_signs(mode: String) -> void:
	const PATH := "res://src/roadsigns/road_controls.gd"
	if not mode in SIGNED or not ResourceLoader.exists(PATH):
		return
	var script: GDScript = load(PATH)
	for c in get_children():
		if c.get_script() == script:
			return
	if script.can_instantiate():
		signs = script.new()
		add_child(signs)
		signs.load(mode)

## Where the car starts (on the road surface, -Z is forward). Must be valid after _ready.
func get_spawn() -> Transform3D:
	return Transform3D.IDENTITY

## Where a passage from another world should come out: a lane with about 200 m of fairly straight road ahead.
## Override it when the spawn is not the best first sight. See src/journey/journey.gd.
func get_arrival() -> Transform3D:
	return get_spawn()

## Nearest sensible reset pose on a road, facing travel direction.
func get_reset(_near: Vector3) -> Transform3D:
	return get_spawn()

## Lanes with any point within radius. Ids must be stable while a lane is loaded.
func get_lanes(_near: Vector3, _radius: float) -> Array[Lane]:
	return []

## Traffic lights and stop lines within radius. Optional.
func get_controls(near: Vector3, radius: float) -> Array[RoadControl]:
	if signs == null:
		return []
	return signs.get_controls(near, radius)

## True once ground exists under the spawn, so the car may be released.
func is_ready_to_drive() -> bool:
	return true

## Called when the scene is recentred: move cached positions. Direct Node3D
## children of the world are moved by main.gd already.
func shift_origin(_offset: Vector3) -> void:
	pass
