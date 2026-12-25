class_name SongCard extends Control
## The song that just came on: cover, title, artist. Drifts in, lingers, leaves.
## Fonts come from the system, with fallbacks for titles in any script.

const HOLD := 8.0
var title_font := make_font(["Snell Roundhand", "SignPainter", "Bodoni 72", "Georgia"], 700, false)
var artist_font := make_font(["Avenir Next", "Helvetica Neue"], 400, false)

var music: Node
var _t := -1.0
var _title: Label
var _artist: Label
var _art: TextureRect
var _line: ColorRect

static func make_font(names: Array, weight: int, italic: bool) -> SystemFont:
	var f := SystemFont.new()
	f.font_names = PackedStringArray(names)
	f.font_weight = weight
	f.font_italic = italic
	f.allow_system_fallback = true
	f.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
	f.generate_mipmaps = true
	return f

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(900, 104)
	_art = TextureRect.new()
	_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_art.size = Vector2(92, 92)
	_art.position = Vector2(0, 4)
	add_child(_art)
	_line = ColorRect.new()
	_line.size = Vector2(2, 92)
	add_child(_line)
	_title = _text(title_font, 46, Color(1, 0.98, 0.95))
	_artist = _text(artist_font, 20, Color(1, 1, 1, 0.78))
	modulate.a = 0.0

func _text(font: Font, px: int, color: Color) -> Label:
	var l := Label.new()
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.28))
	l.add_theme_constant_override("shadow_offset_x", 0)
	l.add_theme_constant_override("shadow_offset_y", 1)
	l.add_theme_constant_override("shadow_outline_size", 6)
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	l.size.x = 780
	add_child(l)
	return l

func show_song(title: String, artist: String) -> void:
	_title.text = title
	_artist.text = artist
	_t = 0.0

func _process(dt: float) -> void:
	if _t < 0.0:
		return
	_t += dt
	var a := smoothstep(0.0, 1.4, _t) * (1.0 - smoothstep(HOLD, HOLD + 1.8, _t))
	modulate.a = a
	var cover: Texture2D = music.cover if music else null
	_art.texture = cover
	var x := 0.0 if cover == null else 110.0
	var tint: Color = music.tint if music else Color("ff3d9a")
	_line.color = Color(tint, 0.9)
	_line.position = Vector2(x, 4)
	var slide := (1.0 - smoothstep(0.0, 1.6, _t)) * 26.0
	_title.position = Vector2(x + 18 + slide, 2)
	_artist.position = Vector2(x + 20 + slide * 1.6, 65)
	if _t > HOLD + 2.0:
		_t = -1.0
