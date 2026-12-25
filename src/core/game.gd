extends Node
## Shared state (autoload "Game"). Systems talk through this, not to each other.

signal origin_shifted(offset: Vector3) ## Add offset to every cached world position.
signal mode_changed(mode: String)
signal car_reset

var time_of_day := 21.5      ## Hours, 0..24.
var day_length_min := 24.0   ## Real minutes per game day. 0 freezes time.
var wetness := 0.25          ## 0 dry .. 1 soaked. Drives road shader and grip.
var rain := 0.0              ## 0 none .. 1 downpour.
var traffic_density := 0.5   ## 0 none .. 1 busy.
var mode := ""
var menu_open := false      ## Gameplay buttons are ignored while true.
var car: Car
var world: DriveWorld
## Exact position of the scene origin in world-local map space (doubles).
var origin_x := 0.0
var origin_z := 0.0
var spectrum: ImageTexture   ## 16x1 float, written by music.gd.

func _ready() -> void:
	RenderingServer.global_shader_parameter_add(&"wetness", RenderingServer.GLOBAL_VAR_TYPE_FLOAT, wetness)
	RenderingServer.global_shader_parameter_add(&"night", RenderingServer.GLOBAL_VAR_TYPE_FLOAT, 1.0)
	for n: StringName in [&"music_active", &"music_bass", &"music_mid", &"music_treble", &"music_level", &"music_beat"]:
		RenderingServer.global_shader_parameter_add(n, RenderingServer.GLOBAL_VAR_TYPE_FLOAT, 0.0)
	RenderingServer.global_shader_parameter_add(&"music_tint", RenderingServer.GLOBAL_VAR_TYPE_COLOR, Color(1.0, 0.15, 0.6))
	spectrum = ImageTexture.create_from_image(Image.create_empty(16, 1, false, Image.FORMAT_RF))
	RenderingServer.global_shader_parameter_add(&"music_spectrum", RenderingServer.GLOBAL_VAR_TYPE_SAMPLER2D, spectrum)

func _process(delta: float) -> void:
	if day_length_min > 0.0:
		time_of_day = fposmod(time_of_day + delta * 24.0 / (day_length_min * 60.0), 24.0)
	RenderingServer.global_shader_parameter_set(&"wetness", wetness)
	RenderingServer.global_shader_parameter_set(&"night", night_amount())

## 0 in full day, 1 at night, smooth through dawn (5.5-7) and dusk (18-19.5).
func night_amount() -> float:
	if time_of_day < 12.0:
		return 1.0 - smoothstep(5.5, 7.0, time_of_day)
	return smoothstep(18.0, 19.5, time_of_day)
