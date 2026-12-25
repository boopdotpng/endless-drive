extends "res://src/worlds/real_city/real_city.gd"
## Miami around 1986: South Beach, the causeways and islands, the port and downtown. The shared engine streams the map;
## dressing.gd adds everything made by hand. Defaults to just after sunset on damp streets.
## --place= ocean deco beach collins washington espanola lincoln macarthur macarthur_east high_bridge drawbridge venetian star downtown port

const Dressing := preload("res://src/worlds/miami/dressing.gd")
var dressing: Dressing

func _init() -> void:
	data_dir = "res://data/miami"

func _extras() -> void:
	var args := OS.get_cmdline_user_args()
	if not Array(args).any(func(a: String) -> bool: return a.begins_with("--time=")): Game.time_of_day = 19.35
	if not Array(args).any(func(a: String) -> bool: return a.begins_with("--wet=")): Game.wetness = 0.78
	dressing = Dressing.new()
	dressing.name = "dressing"
	add_child(dressing)
	dressing.setup()

func is_ready_to_drive() -> bool:
	return super() and dressing.has_ground(_spawn.origin - dressing.position)

func shift_origin(offset: Vector3) -> void:
	super(offset)
	dressing.moved()
