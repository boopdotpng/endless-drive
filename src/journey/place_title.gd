extends Control
## The name of the place you have just reached, in the same hand as the song card, in the opposite corner.

const HOLD := 5.8
var _t := -1.0
var _name: Label
var _sub: Label
var _line: ColorRect
var _tint := Color("ff6b9d")

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_line = ColorRect.new()
	_line.size = Vector2(2.5, 96.0)
	add_child(_line)
	_name = _text(SongCard.make_font(["Snell Roundhand", "SignPainter", "Bodoni 72", "Georgia"], 700, false), 62, Color(1.0, 0.97, 0.93))
	_sub = _text(SongCard.make_font(["Avenir Next", "Helvetica Neue"], 400, false), 20, Color(0.98, 0.95, 0.93, 0.86))
	modulate.a = 0.0

func _text(font: Font, px: int, color: Color) -> Label:
	var l := Label.new()
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_shadow_color", Color(0.04, 0.03, 0.08, 0.55))
	l.add_theme_constant_override("shadow_offset_x", 0)
	l.add_theme_constant_override("shadow_offset_y", 2)
	l.add_theme_constant_override("shadow_outline_size", 10)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	l.size.x = 760
	add_child(l)
	return l

func show_place(title: String, sub: String, tint := Color("ff6b9d")) -> void:
	_name.text = title
	_sub.text = sub
	_tint = tint
	_line.color = Color(tint.lerp(Color.WHITE, 0.15), 0.92)
	_t = 0.0

func hide_now() -> void:
	_t = -1.0
	modulate.a = 0.0

func _process(dt: float) -> void:
	if _t < 0.0:
		return
	_t += dt
	var fade := smoothstep(0.0, 1.5, _t) * (1.0 - smoothstep(HOLD, HOLD + 2.2, _t))
	modulate.a = 0.0 if Game.menu_open else fade
	var vp := size if size.x > 10.0 else get_viewport_rect().size
	var slide := (1.0 - smoothstep(0.0, 1.8, _t)) * 26.0
	var bar_h := 96.0 * smoothstep(0.0, 1.1, _t)
	_line.size = Vector2(2.5, bar_h)
	_line.position = Vector2(vp.x - 42.0, vp.y - 166.0 + (96.0 - bar_h) * 0.5)
	_name.position = Vector2(vp.x - 822.0 - slide, vp.y - 176.0)
	_sub.position = Vector2(vp.x - 822.0 - slide * 1.55, vp.y - 98.0)
	_sub.modulate.a = smoothstep(0.25, 1.5, _t)
	if _t > HOLD + 2.4:
		_t = -1.0
		modulate.a = 0.0
