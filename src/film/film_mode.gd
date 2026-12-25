extends Node
## Film mode: one more summer night in 1986. main.gd adds this as "film_mode".
## Tap "film" to toggle it, hold it for the next look. CLI: --film or --film=N (N = 0..3), --letterbox, --stamp.
## The picture pass is a canvas layer below the UI (layer 10), so it runs after temporal upscaling and tonemapping.

signal changed(on: bool)

const LOOKS: Array[String] = ["Summer '86", "Night Drive", "Home Video", "Magic Hour"]
const HOME_VIDEO := 2
const DISSOLVE := 1.5
const TITLE_TIME := 5.5
const Looks := preload("res://src/film/film_looks.gd")
const FilmWorld := preload("res://src/film/film_world.gd")
const FilmLight := preload("res://src/film/film_light.gd")
enum Stamp { AUTO, OFF, ON } ## AUTO shows the date on Home Video only.

var enabled := false
var look := 0:
	set(v):
		v = posmod(v, LOOKS.size())
		if v == look:
			return
		look = v
		_from = _now.duplicate()
		_blend = 0.0
		if enabled:
			_title_t = 0.0
var letterbox := false          ## 2.39:1.
var date_stamp := Stamp.AUTO
var title_card := true

var _looks := Looks.all()
var _now := _looks[0].duplicate()
var _from := _looks[0].duplicate()
var _blend := 1.0
var _amount := 0.0
var _bar := 0.0
var _clock := 0.0
var _frame := -1
var _held := 0.0
var _title_t := INF
var _track_t := -20.0
var _day := 0                  ## Nights since 23 August 1986.
var _last_hour := 0.0
var _world := FilmWorld.new()
var _light: CompositorEffect
var _lit := false              ## Its first pictures exist.
var _host: WorldEnvironment    ## Carries _light while the mode is on.
var _mat := ShaderMaterial.new()
var _under := CanvasLayer.new() ## Title and date go through the film pass.
var _pass := CanvasLayer.new()
var _title := VBoxContainer.new()
var _title_name := Label.new()
var _stamp := Label.new()

func _ready() -> void:
	process_priority = 1000   ## After the atmosphere has written its values.
	_build()
	_last_hour = Game.time_of_day
	for a in OS.get_cmdline_user_args():
		if a == "--film" or a.begins_with("--film="):
			look = int(a.get_slice("=", 1)) if "=" in a else 0
			_blend = 1.0
			_now = _looks[look].duplicate()
			set_enabled(true)
		elif a == "--letterbox":
			letterbox = true
		elif a == "--stamp":
			date_stamp = Stamp.ON

func set_enabled(on: bool) -> void:
	if on == enabled:
		return
	enabled = on
	_title_t = 0.0 if on else INF
	changed.emit(on)

func next_look() -> void:
	look += 1

## Finish every fade now (screenshots, tests).
func snap() -> void:
	_amount = 1.0 if enabled else 0.0
	_blend = 1.0
	_title_t = INF
	_bar = 1.0 if letterbox else 0.0
	_process(0.0)

func _exit_tree() -> void:
	_detach_light()
	_world.release()

func _attach_light() -> void:
	if _light == null:
		_light = FilmLight.new()
	var found := get_tree().root.find_children("*", "WorldEnvironment", true, false)
	if found.is_empty():
		return
	_host = found[0]
	if _host.compositor == null:
		_host.compositor = Compositor.new()
	_host.compositor.compositor_effects = _host.compositor.compositor_effects + [_light]

func _detach_light() -> void:
	if is_instance_valid(_host) and _host.compositor:
		var left := _host.compositor.compositor_effects
		left.erase(_light)
		_host.compositor.compositor_effects = left
		if left.is_empty():
			_host.compositor = null
	_host = null

func _process(dt: float) -> void:
	_input_film(dt)
	dt = minf(dt, 0.05)   ## A hitch must not skip a dissolve.
	if Game.time_of_day < _last_hour - 12.0:
		_day += 1
	_last_hour = Game.time_of_day
	_amount = move_toward(_amount, 1.0 if enabled else 0.0, dt / DISSOLVE)
	var on := _amount > 0.0
	var air := get_parent().get_node_or_null("atmosphere")
	if air and "film_k" in air:
		air.film_k = smoothstep(0.0, 1.0, _amount)   ## The normal print fades out as this one fades in.
	if on != _pass.visible:
		_pass.visible = on
		_under.visible = on
		if on:
			_attach_light()
		else:
			_detach_light()
			_world.release()
	if not on:
		return
	_blend = move_toward(_blend, 1.0, dt / DISSOLVE)
	var b := smoothstep(0.0, 1.0, _blend)
	for key: String in _now:
		_now[key] = lerp(_from[key], _looks[look][key], b)
	var k := smoothstep(0.0, 1.0, _amount)
	_world.update(get_parent().get_node_or_null("atmosphere"), _now, k)
	_update_pass(dt, k)
	_update_words(dt)

func _input_film(dt: float) -> void:
	if not InputMap.has_action("film"):
		return
	if (not Game.menu_open and Input.is_action_pressed("film")):
		if _held >= 0.0:
			_held += dt
		if _held > 0.45:
			_held = -1.0
			if enabled:
				next_look()
			else:
				set_enabled(true)
	elif not Game.menu_open and Input.is_action_just_released("film") and _held > 0.0:
		set_enabled(not enabled)
	else:
		_held = 0.0

func _update_pass(dt: float, k: float) -> void:
	_clock = fmod(_clock + dt, 3600.0)
	for key in ["exposure", "contrast", "saturation", "lift", "shadow_tint", "light_tint", "sodium", "mist", "halation", "grain", "fringe", "vignette", "soft", "tape"]:
		_mat.set_shader_parameter(key, _now[key])
	_mat.set_shader_parameter("amount", k)
	_mat.set_shader_parameter("dark", Game.night_amount())
	if is_instance_valid(_host) and _host.environment:
		if not _lit and _light.far.texture_rd_rid.is_valid():
			_lit = true
			_mat.set_shader_parameter("near_tex", _light.near)
			_mat.set_shader_parameter("far_tex", _light.far)
			_mat.set_shader_parameter("glow_tex", _light.glow)
			_mat.set_shader_parameter("haze_tex", _light.haze)
		_light.exposure = _host.environment.tonemap_exposure
	_mat.set_shader_parameter("clock", _clock)
	_bar = move_toward(_bar, 1.0 if letterbox else 0.0, dt / DISSOLVE)
	var size := get_viewport().get_visible_rect().size
	var bar := maxf(0.0, 0.5 - 0.5 * size.x / size.y / 2.39) * smoothstep(0.0, 1.0, _bar) * k
	_mat.set_shader_parameter("bar", bar)
	_stamp.offset_bottom = -64.0 - bar * size.y

	# The frame wanders by about a third of a line, slowly.
	var c := _clock
	var weave := Vector2(sin(c * 1.9) + 0.6 * sin(c * 4.3 + 1.0), sin(c * 1.3 + 2.0) + 0.5 * sin(c * 3.7)) * 0.22
	_mat.set_shader_parameter("weave", weave)
	var f := int(_clock * 24.0)
	if f != _frame:
		_frame = f
		_mat.set_shader_parameter("grain_shift", Vector4(randf(), randf(), randf(), randf()))
		var speck := Vector4.ZERO
		if randf() < 0.006:   ## One frame of dust every seven seconds or so.
			speck = Vector4(randf_range(-0.8, 0.8), randf_range(-0.45, 0.45), randf_range(0.0015, 0.004), [0.10, -0.12][randi() % 2])
		_mat.set_shader_parameter("dust", speck)

	# Tape slips now and then: one soft band drifts up over two seconds.
	_track_t += dt
	if _track_t > 2.2:
		_track_t = -randf_range(25.0, 55.0)
	var p := clampf(_track_t / 2.2, 0.0, 1.0)
	_mat.set_shader_parameter("track", Vector2(1.1 - 1.2 * p, sin(p * PI)))

func _update_words(dt: float) -> void:
	if not Game.menu_open:
		_title_t += dt
	var a := smoothstep(0.7, 1.9, _title_t) * (1.0 - smoothstep(TITLE_TIME - 1.4, TITLE_TIME, _title_t)) if title_card and not Game.menu_open else 0.0
	_title.visible = a > 0.0
	if _title.visible:
		_title.modulate.a = a
		_title_name.text = LOOKS[look]
	_stamp.visible = date_stamp == Stamp.ON or (date_stamp == Stamp.AUTO and look == HOME_VIDEO)
	if _stamp.visible:
		var t := Game.time_of_day
		var h := int(t)
		var d := Time.get_date_dict_from_unix_time(525139200 + _day * 86400)  ## 23 August 1986.
		var text := "%s %2d:%02d\n%s %d 1986" % ["AM" if h < 12 else "PM", (h + 11) % 12 + 1, int((t - h) * 60.0), ["JAN.", "FEB.", "MAR.", "APR.", "MAY", "JUNE", "JULY", "AUG.", "SEP.", "OCT.", "NOV.", "DEC."][d.month - 1], d.day]
		if _stamp.text != text:
			_stamp.text = text

func _build() -> void:
	_mat.shader = load("res://src/film/film.gdshader")
	var bytes := PackedByteArray()
	bytes.resize(256 * 256 * 3)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1986
	for i in range(0, bytes.size(), 3):
		var r := rng.randi()
		bytes[i] = r & 255
		bytes[i + 1] = (r >> 8) & 255
		bytes[i + 2] = (r >> 16) & 255
	_mat.set_shader_parameter("grain_tex", ImageTexture.create_from_image(Image.create_from_data(256, 256, false, Image.FORMAT_RGB8, bytes)))

	_under.layer = 4
	_under.visible = false
	add_child(_under)
	_pass.layer = 5
	_pass.visible = false
	add_child(_pass)
	var rect := ColorRect.new()
	rect.material = _mat
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pass.add_child(rect)

	_title.set_anchors_preset(Control.PRESET_FULL_RECT)
	_title.anchor_bottom = 0.62   ## Sky, not car.
	_title.alignment = BoxContainer.ALIGNMENT_CENTER
	_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title.add_theme_constant_override("separation", 44)
	_under.add_child(_title)
	_style(_title_name, ["SignPainter", "Snell Roundhand", "Brush Script MT", "cursive"], 150, Color(1.0, 0.90, 0.74), 0)
	_title_name.add_theme_color_override("font_shadow_color", Color(0.93, 0.20, 0.24))
	_title_name.add_theme_constant_override("shadow_offset_x", 5)
	_title_name.add_theme_constant_override("shadow_offset_y", 5)
	_title.add_child(_title_name)
	var small := Label.new()
	small.text = "AN ENDLESS DRIVE"
	_style(small, ["Futura", "Avenir Next", "sans-serif"], 24, Color(1.0, 0.86, 0.70), 12)
	small.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.60))
	_title.add_child(small)

	_style(_stamp, ["Andale Mono", "Menlo", "monospace"], 34, Color(1.0, 0.93, 0.80), 2)
	_stamp.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_stamp.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_stamp.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_stamp.grow_horizontal = Control.GROW_DIRECTION_BEGIN   ## The song card has the other corner.
	_stamp.offset_right = -84
	_stamp.offset_bottom = -64
	_under.add_child(_stamp)

func _style(l: Label, fonts: Array[String], size: int, color: Color, spacing: int) -> void:
	var base := SystemFont.new()
	base.font_names = PackedStringArray(fonts)
	var f := FontVariation.new()
	f.base_font = base
	f.spacing_glyph = spacing
	l.add_theme_font_override("font", f)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.45))
	l.add_theme_constant_override("shadow_offset_x", 2)
	l.add_theme_constant_override("shadow_offset_y", 2)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
