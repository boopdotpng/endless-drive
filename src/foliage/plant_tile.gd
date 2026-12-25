extends Node3D
## One tile of plants made by Plants.place(). Lists its trunks with PlantTrunks while it is in the scene.
const CELL := 16.0
var trunks := {}                     ## Vector2i cell -> PackedFloat32Array of x, y, z, radius, relative to this node
var state := {}                      ## same cells -> PackedByteArray: 0 not looked at, 1 solid, 2 stands in a lane, stays soft
var reach := 0.0                     ## Furthest trunk from the origin, for a quick test.

func add_trunk(x: float, y: float, z: float, r: float) -> void:
	var k := Vector2i(floori(x / CELL), floori(z / CELL))
	if not trunks.has(k):
		trunks[k] = PackedFloat32Array()
		state[k] = PackedByteArray()
	trunks[k].append_array(PackedFloat32Array([x, y, z, r]))
	state[k].append(0)
	reach = maxf(reach, sqrt(x * x + z * z))

func _enter_tree() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	if not trunks.is_empty() and ResourceLoader.exists("res://src/foliage/plant_trunks.gd"):
		(load("res://src/foliage/plant_trunks.gd") as GDScript).call("join", self)

func _exit_tree() -> void:
	if not trunks.is_empty():
		(load("res://src/foliage/plant_trunks.gd") as GDScript).call("leave", self)
