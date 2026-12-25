extends "res://src/worlds/miami/miami.gd"
## Miami proper: Brickell skyscraper canyon, Downtown Miami, Bayside, Wynwood, Little Havana & Rickenbacker Causeway.
## Shares data/miami so you can drive seamlessly across MacArthur or Venetian Causeway to South Beach.
## --place= brickell bayside downtown wynwood little_havana rickenbacker edgewater ocean deco macarthur venetian

func _init() -> void:
	super()
	start_place = "brickell"

func _extras() -> void:
	super()
	var args := OS.get_cmdline_user_args()
	if not Array(args).any(func(a: String) -> bool: return a.begins_with("--time=")):
		Game.time_of_day = 19.3
	if not Array(args).any(func(a: String) -> bool: return a.begins_with("--wet=")):
		Game.wetness = 0.45
