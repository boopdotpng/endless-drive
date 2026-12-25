extends Control
## Draws the menu and the live in-game Map Overlay. One script, no widgets:
## World Atlas, local road map, photographs, script lettering and light.

const WorldMap := preload("res://src/ui/world_map.gd")
const PAPER := Color("fbf3e4")
const INK := Color("120a1c")
const ROSE := Color("ff6f9c")
const AMBER := Color("ffb35c")
const CYAN := Color("5ee6ff")

var menu: Node
var script_font := SongCard.make_font(["Snell Roundhand", "Bodoni 72", "Georgia"], 700, false)
var body := SongCard.make_font(["Avenir Next", "Helvetica Neue"], 500, false)
var bold := SongCard.make_font(["Avenir Next", "Helvetica Neue"], 600, false)

var _show := 0.0            ## Menu opacity.
var _title_show := 0.0      ## Main Menu (title screen) opacity.
var _title_y := 0.0         ## Smooth vertical selection bar on Main Menu.
var _map_show := 0.0        ## In-game Map Overlay opacity.
var _map_mark := 0.0        ## Map Overlay tab underline position.
var _load := 0.0            ## Loading postcard opacity.
var _last := ""
var _pages: Array[float] = [1.0, 0.0, 0.0, 0.0]
var _mark := 0.0            ## Tab underline position.
var _row_y := 0.0
var _hits: Array[Array] = []
var _bars: Array[Array] = []    ## Sliders on screen: rect, row, index.
var _drag := {}
var _mouse_pos := Vector2(-9999.0, -9999.0)
var _local_rect := Rect2()
var _local_clip: Control
var _load_overlay: Control
var _shade: GradientTexture2D
var _side: GradientTexture2D     ## Darkens the left, behind settings.

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_shade = GradientTexture2D.new()
	_shade.fill_from = Vector2(0, 0)
	_shade.fill_to = Vector2(0, 1)
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.24, 0.5, 1.0])
	g.colors = PackedColorArray([Color(INK, 0.72), Color(INK, 0.0), Color(INK, 0.0), Color(INK, 0.9)])
	_shade.gradient = g
	_side = GradientTexture2D.new()
	var h := Gradient.new()
	h.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	h.colors = PackedColorArray([Color(INK, 0.86), Color(INK, 0.66), Color(INK, 0.0)])
	_side.gradient = h

	# Hardware-clipped child Control for zero-loop GPU-transformed local road map rendering
	_local_clip = Control.new()
	_local_clip.clip_contents = true
	_local_clip.mouse_filter = MOUSE_FILTER_IGNORE
	_local_clip.visible = false
	_local_clip.draw.connect(_draw_local_clip)
	add_child(_local_clip)

	# Full-screen loading postcard overlay drawn strictly above everything
	_load_overlay = Control.new()
	_load_overlay.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_load_overlay.mouse_filter = MOUSE_FILTER_IGNORE
	_load_overlay.visible = false
	_load_overlay.draw.connect(_draw_load_overlay)
	add_child(_load_overlay)

func _fonts() -> Dictionary:
	return {"script": script_font, "body": body, "bold": bold}

func _compute_map_rect() -> Rect2:
	var margin_x := clampf(size.x * 0.035, 44.0, 76.0)
	return Rect2(margin_x, 102.0, size.x - margin_x * 2.0, size.y - 182.0)

func _process(dt: float) -> void:
	var on: bool = menu._root.visible
	var title_on: bool = menu.title_open
	var map_on: bool = menu.map_open
	var k := 1.0 - exp(-dt * 9.0)
	_show = move_toward(_show, 1.0 if on else 0.0, dt * 3.4)
	_title_show = move_toward(_title_show, 1.0 if title_on else 0.0, dt * 3.4)
	_title_y = lerpf(_title_y, float(menu.title_row), k)
	_map_show = move_toward(_map_show, 1.0 if map_on else 0.0, dt * 4.2)
	_map_mark = lerpf(_map_mark, float(menu.map_tab), k)
	if menu.loading != "":
		_last = menu.loading
		_load = 1.0
	else:
		_load = move_toward(_load, 0.0, dt / 0.45)
	for i in 4:
		_pages[i] = lerpf(_pages[i], 1.0 if i == menu.page else 0.0, k)
	_mark = lerpf(_mark, menu.page, k)
	_row_y = lerpf(_row_y, menu.row[menu.page], k)
	mouse_filter = MOUSE_FILTER_STOP if (on or title_on or map_on or _load > 0.01) else MOUSE_FILTER_IGNORE

	_local_rect = _compute_map_rect()
	var show_local: bool = _map_show > 0.0 and menu.map_tab == 0
	_local_clip.visible = show_local
	if show_local:
		_local_clip.position = _local_rect.position
		_local_clip.size = _local_rect.size
		_local_clip.queue_redraw()

	_load_overlay.visible = _load > 0.0
	if _load > 0.0:
		_load_overlay.queue_redraw()
	queue_redraw()

func _gui_input(e: InputEvent) -> void:
	if menu.loading != "":
		return
	if e is InputEventMouseMotion:
		_mouse_pos = e.position
		if (menu._root.visible and menu.page == 0) or (menu.map_open and menu.map_tab == 1):
			menu.world_map.set_hover(_hits, e.position)
	if menu.map_open and menu.map_tab == 0:
		if menu.world_map.handle_local_mouse(e, _local_rect, _hits, menu):
			return
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		_drag = {}
		if e.pressed:
			for b: Array in _bars:
				if (b[0] as Rect2).grow_individual(14, 0, 14, 0).has_point(e.position):
					_drag = {"row": b[1], "x": b[0].position.x, "w": b[0].size.x}
					menu.row[menu.page] = b[2]
					_drag.row.put.call((e.position.x - _drag.x) / _drag.w)
					return
	elif e is InputEventMouseMotion and not _drag.is_empty():
		_drag.row.put.call((e.position.x - _drag.x) / _drag.w)
		return
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		for i in range(_hits.size() - 1, -1, -1):
			if (_hits[i][0] as Rect2).has_point(e.position):
				_hits[i][1].call()
				return

func _draw() -> void:
	_hits.clear()
	_bars.clear()
	if _title_show > 0.0:
		_title_screen(smoothstep(0.0, 1.0, _title_show))
	if _show > 0.0:
		var a := smoothstep(0.0, 1.0, _show)
		draw_texture_rect(_shade, Rect2(Vector2.ZERO, size), false, Color(1, 1, 1, a))
		var side := a * maxf(_pages[1] * 0.75, _pages[2])
		if side > 0.01:
			draw_texture_rect(_side, Rect2(0, 0, size.x * 0.62, size.y), false, Color(1, 1, 1, side))
		if _pages[0] > 0.01:
			draw_rect(Rect2(Vector2.ZERO, size), Color(INK, 0.42 * a * _pages[0]))
		if _pages[3] > 0.01:
			draw_rect(Rect2(Vector2.ZERO, size), Color(INK, 0.72 * a * _pages[3]))
		_header(a)
		if _pages[0] > 0.01:
			_places(a * _pages[0])
		if _pages[1] > 0.01:
			_garage(a * _pages[1])
		if _pages[2] > 0.01:
			_mood(a * _pages[2])
		if _pages[3] > 0.01:
			_controls(a * _pages[3])
		_hints(a)
	if _map_show > 0.0:
		_draw_map_overlay(smoothstep(0.0, 1.0, _map_show))

func _title_screen(a: float) -> void:
	# Soft cinematic editorial vignette on the left, keeping the live 3D car & world open on the right.
	draw_texture_rect(_shade, Rect2(Vector2.ZERO, size), false, Color(1, 1, 1, a * 0.78))
	draw_texture_rect(_side, Rect2(0, 0, size.x * 0.56, size.y), false, Color(1, 1, 1, a * 0.90))

	# Top-left hero title lockup
	var left_x := clampf(size.x * 0.048, 56.0, 88.0)
	var top_y := clampf(size.y * 0.145, 118.0, 172.0)
	_text(body, Vector2(left_x + 4.0, top_y - 68.0), "AN OPEN ROAD  ·  %d PLACES" % menu.places.size(), 14, Color(PAPER, 0.60 * a))
	_text(script_font, Vector2(left_x + 2.0, top_y + 2.0), "Endless Drive", 86, Color(INK, 0.58 * a))
	_text(script_font, Vector2(left_x, top_y), "Endless Drive", 86, Color(PAPER, a))
	draw_rect(Rect2(left_x + 4.0, top_y + 20.0, 74.0, 2.5), Color(ROSE, 0.92 * a))
	var car_title: String = Game.car.spec.title if (Game.car and Game.car.spec) else ""
	var meta_line: String = str(menu.current_place_title()) + (("  ·  " + car_title) if car_title != "" else "")
	_text(body, Vector2(left_x + 92.0, top_y + 27.0), meta_line, 16, Color(PAPER, 0.78 * a))

	# Top-right Spotify Now Playing (when connected)
	var m: Node = menu.music()
	if m and m.connected and m.title != "":
		var right := size.x - 64.0
		if m.cover:
			draw_texture_rect(m.cover, Rect2(right - 58, 54, 58, 58), false, Color(1, 1, 1, a))
			right -= 76.0
		_text(script_font, Vector2(right, 82), m.title, 28, Color(PAPER, a), 1.0, 420.0)
		_text(body, Vector2(right, 107), m.artist, 16, Color(PAPER, a * 0.75), 1.0, 420.0)

	# Left vertical Main Menu list
	var items: Array = menu.TITLE_ITEMS
	var row_h := clampf((size.y - top_y - 190.0) / float(items.size() + 1), 50.0, 62.0)
	var list_y := top_y + clampf(size.y * 0.085, 64.0, 96.0)
	var col_w := clampf(size.x * 0.30, 410.0, 500.0)

	# Smoothly gliding rose vertical indicator beside active item
	var ind_y := list_y + _title_y * row_h + (14.0 if _title_y > 5.2 else 0.0)
	draw_rect(Rect2(left_x - 14.0, ind_y + 8.0, 3.5, row_h - 16.0), Color(ROSE, a))

	for i in items.size():
		var item: Dictionary = items[i]
		var is_quit: bool = item.get("action", false)
		var y := list_y + float(i) * row_h + (14.0 if is_quit else 0.0)
		if is_quit:
			draw_line(Vector2(left_x, y - 8.0), Vector2(left_x + col_w, y - 8.0), Color(PAPER, 0.16 * a), 1.0)
		var r := Rect2(left_x - 6.0, y + 2.0, col_w + 12.0, row_h - 4.0)
		var hov: bool = bool(menu.title_open) and r.has_point(_mouse_pos)
		if hov and not menu.pad and menu.title_row != i:
			menu.title_row = i
		var on: bool = (menu.title_row == i)
		if is_quit:
			if on:
				draw_rect(r, Color(ROSE, 0.90 * a))
				draw_rect(r, Color(PAPER, 0.50 * a), false, 1.4)
			else:
				draw_rect(r, Color(ROSE, (0.18 if hov else 0.06) * a))
				draw_rect(r, Color(ROSE, (0.65 if hov else 0.28) * a), false, 1.0)
		elif on:
			draw_rect(r, Color(ROSE, 0.18 * a))
			draw_rect(r, Color(ROSE, 0.62 * a), false, 1.2)

		var baseline := y + row_h * 0.5 + 8.0
		var lbl_col := Color(INK, a) if (is_quit and on) else (Color(ROSE, 0.92 * a) if is_quit else Color(PAPER, (1.0 if on else 0.74) * a))
		var lbl_px := 25 if (on and not is_quit) else 22
		_text(bold if on else body, Vector2(left_x + 12.0, baseline), str(item.label), lbl_px, lbl_col)

		var sub: String = menu.title_item_sub(str(item.id))
		if sub != "":
			var sub_col := Color(INK, 0.88 * a) if (is_quit and on) else Color(PAPER, (0.80 if on else 0.44) * a)
			_text(body, Vector2(left_x + col_w - 8.0, baseline - 1.0), sub, 15, sub_col, 1.0, col_w * 0.50)

		var idx := i
		if menu.title_open:
			_hits.append([r, func() -> void: menu.run_title_item(idx)])

	# Bottom-left subtle input hints
	var sony := _is_sony()
	var hints: Array[Array] = []
	if menu.pad:
		hints = [
			["cross" if sony else "A", "Select"],
			["D-Pad / L Stick", "Move"],
			["R Stick", "Orbit car"],
		]
	else:
		hints = [
			["Enter / Click", "Select"],
			["↑ ↓", "Move"],
			["P", "World Atlas"],
		]
	var hx := left_x
	for h: Array in hints:
		hx += _key(Vector2(hx, size.y - 40.0), h[0], a) + 10.0
		hx += _text(body, Vector2(hx, size.y - 34.0), h[1], 16, Color(PAPER, a * 0.78)) + 28.0

func _draw_local_clip() -> void:
	if _map_show <= 0.0 or menu.map_tab != 0:
		return
	var a := smoothstep(0.0, 1.0, _map_show)
	menu.world_map.draw_local_map(_local_clip, Rect2(Vector2.ZERO, _local_clip.size), menu, _fonts(), a, _hits, _local_clip.position)

func _draw_load_overlay() -> void:
	if _load <= 0.0:
		return
	_loading(_load_overlay, smoothstep(0.0, 1.0, _load))

func _text(font: Font, at: Vector2, s: String, px: int, c: Color, align := 0.0, max_w := -1.0) -> float:
	var w := font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	if max_w > 0.0 and w > max_w:
		px = int(px * max_w / w)
		w = max_w
	draw_string(font, at - Vector2(w * align, 0), s, HORIZONTAL_ALIGNMENT_LEFT, -1, px, c)
	return w

func _header(a: float) -> void:
	_text(script_font, Vector2(64, 104), "Endless Drive", 62, Color(PAPER, a))
	var x := size.x * 0.5 - 235.0
	var xs: Array[float] = []
	var ws: Array[float] = []
	for i in 4:
		var name: String = menu.PAGES[i]
		var w := _text(bold, Vector2(x, 92), name, 24, Color(PAPER, a * lerpf(0.62, 1.0, _pages[i])))
		_hits.append([Rect2(x - 16, 56, w + 32, 56), func() -> void: menu.page = i])
		xs.append(x)
		ws.append(w)
		x += w + 64.0
	var lo := int(_mark)
	var hi := mini(lo + 1, 3)
	var f := _mark - lo
	draw_rect(Rect2(lerpf(xs[lo], xs[hi], f), 104, lerpf(ws[lo], ws[hi], f), 3), Color(ROSE, a))
	if menu.pad:
		_text(body, Vector2(xs[0] - 34, 91), "L1", 17, Color(PAPER, a * 0.6), 1.0)
		_text(body, Vector2(xs[3] + ws[3] + 34, 91), "R1", 17, Color(PAPER, a * 0.6))
	var m: Node = menu.music()
	if m and m.connected and m.title != "":
		var right := size.x - 64.0
		if m.cover:
			draw_texture_rect(m.cover, Rect2(right - 58, 54, 58, 58), false, Color(1, 1, 1, a))
			right -= 76.0
		_text(script_font, Vector2(right, 82), m.title, 28, Color(PAPER, a), 1.0, 420.0)
		_text(body, Vector2(right, 107), m.artist, 16, Color(PAPER, a * 0.75), 1.0, 420.0)

func _places(a: float) -> void:
	if menu.places.is_empty():
		return
	var margin_x := clampf(size.x * 0.035, 44.0, 76.0)
	var atlas_r := Rect2(margin_x, 134.0, size.x - margin_x * 2.0, size.y - 216.0)
	menu.world_map.draw_world_atlas(self, atlas_r, menu, _fonts(), a, _hits, false)

func _draw_map_overlay(a: float) -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(INK, 0.56 * a))
	# Top header bar with centered pill tabs: "This Area" | "World Map"
	var tabs := ["This Area", "World Map"]
	var total_w := 0.0
	var ws: Array[float] = []
	for t: String in tabs:
		var w := bold.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x + 40.0
		ws.append(w)
		total_w += w
	total_w += 16.0
	var x := (size.x - total_w) * 0.5
	var y := 42.0
	var xs: Array[float] = []
	for i in 2:
		var on: bool = (menu.map_tab == i)
		var r := Rect2(x, y, ws[i], 42.0)
		var hov := r.has_point(_mouse_pos)
		draw_rect(r, Color(ROSE, 0.22 * a) if on else Color(INK, (0.86 if hov else 0.72) * a))
		draw_rect(r, Color(ROSE, 0.90 * a) if on else Color(PAPER, (0.50 if hov else 0.22) * a), false, 1.4 if on else 1.0)
		_text(bold if on else body, Vector2(x + ws[i] * 0.5, y + 28.0), tabs[i], 20, Color(PAPER, (1.0 if on or hov else 0.72) * a), 0.5)
		var idx := i
		_hits.append([r, func() -> void:
			menu.map_tab = idx
			if idx == 0:
				menu.world_map.prepare_local(Game.world, Game.mode, false)])
		xs.append(x)
		x += ws[i] + 16.0
	var tab_l_hint := "L1" if menu.pad else "Q"
	var tab_r_hint := "R1" if menu.pad else "E"
	_text(body, Vector2(xs[0] - 20.0, y + 27.0), tab_l_hint, 16, Color(PAPER, 0.58 * a), 1.0)
	_text(body, Vector2(xs[1] + ws[1] + 20.0, y + 27.0), tab_r_hint, 16, Color(PAPER, 0.58 * a))

	# Top-right close pill
	var close_w := 104.0
	var close_r := Rect2(size.x - 56.0 - close_w, y, close_w, 42.0)
	var close_hov := close_r.has_point(_mouse_pos)
	draw_rect(close_r, Color(INK, (0.90 if close_hov else 0.72) * a))
	draw_rect(close_r, Color(ROSE if close_hov else PAPER, (0.85 if close_hov else 0.25) * a), false, 1.2)
	_text(body, Vector2(close_r.get_center().x, y + 27.0), "Close", 17, Color(PAPER, (1.0 if close_hov else 0.85) * a), 0.5)
	_hits.append([close_r, menu.close_map])

	# Main map viewport (tab 0 draws inside hardware-clipped _local_clip child!)
	var map_r := _compute_map_rect()
	_local_rect = map_r
	if menu.map_tab == 1:
		menu.world_map.draw_world_atlas(self, map_r, menu, _fonts(), a, _hits, true)

	# Bottom hints for Map Overlay
	_map_hints(a)

func _map_hints(a: float) -> void:
	var sony := _is_sony()
	var list: Array[Array] = []
	if menu.map_tab == 0:
		if menu.pad:
			list = [
				["cross" if sony else "A", "Drop here"],
				["L Stick", "Move cursor"],
				["R Stick", "Pan"],
				["L2 / R2", "Zoom"],
				["D-Pad", "Landmarks"],
				["R3", "Car"],
				["circle" if sony else "B", "Back"],
			]
		else:
			list = [
				["Click / Enter", "Drop here"],
				["Drag", "Pan"],
				["Scroll", "Zoom"],
				["C", "Car"],
				["P / Esc", "Back"],
			]
	else:
		if menu.pad:
			list = [
				["cross" if sony else "A", "Drive"],
				["square" if sony else "X", "Sit back and watch"],
				["triangle" if sony else "Y", "Seamless Journey"],
				["circle" if sony else "B", "Back to road"],
			]
		else:
			list = [
				["Enter", "Drive"],
				["Tab", "Sit back and watch"],
				["J", "Seamless Journey"],
				["P / Esc", "Back to road"],
			]
	var x := 64.0
	for h: Array in list:
		x += _key(Vector2(x, size.y - 38), h[0], a) + 10.0
		x += _text(body, Vector2(x, size.y - 32), h[1], 16, Color(PAPER, a * 0.82)) + 26.0

func _garage(a: float) -> void:
	var spec := Game.car.spec
	var y := size.y - 356.0
	_text(script_font, Vector2(64, y), spec.title, 92, Color(PAPER, a))
	_text(body, Vector2(68, y + 60), spec.blurb, 21, Color(PAPER, a * 0.85))
	_list(1, Vector2(68, y + 106), 46.0, a)

func _mood(a: float) -> void:
	var list: Array = menu.rows[2]
	var h := minf(48.0, (size.y - 260.0) / maxf(list.size(), 1))
	_list(2, Vector2(68, (size.y - h * list.size()) * 0.5 + 24.0), h, a)

func _list(p: int, at: Vector2, h: float, a: float) -> void:
	var list: Array = menu.rows[p]
	if p == menu.page:
		var y := at.y + _row_y * h
		draw_rect(Rect2(at.x - 24, y + 6, 3, h - 12), Color(ROSE, a))
	for i in list.size():
		var r: Dictionary = list[i]
		var on: bool = p == menu.page and i == menu.row[p]
		var base := at + Vector2(0, i * h + h * 0.5 + 7.0)
		if r.get("action", false):
			# Prominent rose action row (e.g. Quit Game) unmistakably selectable on controller & mouse
			draw_line(Vector2(at.x - 16, at.y + i * h + 1.0), Vector2(at.x + 480.0, at.y + i * h + 1.0), Color(PAPER, 0.16 * a), 1.0)
			var row_r := Rect2(at.x - 20.0, at.y + i * h + 4.0, 496.0, h - 6.0)
			var hov := row_r.has_point(_mouse_pos)
			if on:
				draw_rect(row_r, Color(ROSE, 0.90 * a))
				draw_rect(row_r, Color(PAPER, 0.45 * a), false, 1.5)
			elif hov:
				draw_rect(row_r, Color(ROSE, 0.22 * a))
				draw_rect(row_r, Color(ROSE, 0.72 * a), false, 1.3)
			else:
				draw_rect(row_r, Color(ROSE, 0.08 * a))
				draw_rect(row_r, Color(ROSE, 0.32 * a), false, 1.0)
			_text(bold, base, r.label, 21, Color(INK if on else (PAPER if hov else ROSE), a * (1.0 if (on or hov) else 0.92)))
			var sony := _is_sony()
			var hint_txt: String = ("Press %s to Quit" % ("×" if sony else "A")) if (on and menu.pad) else ("Press Enter to Quit" if on else str(r.text.call()))
			_text(bold if on else body, Vector2(at.x + 210.0, base.y), hint_txt, 18, Color(INK if on else PAPER, a * (0.95 if on else (0.90 if hov else 0.62))))
			_hits.append([row_r, func() -> void:
				menu.row[p] = i
				r.run.call()])
			continue

		var c := Color(PAPER, a * (1.0 if on else 0.75))
		_text(bold if on else body, base, r.label, 21, c)
		_hits.append([Rect2(at.x - 24, at.y + i * h, 200, h), func() -> void: menu.row[p] = i])
		var x := at.x + 210.0
		var cy := base.y - 7.0
		if r.has("frac"):
			var f: float = r.frac.call()
			draw_rect(Rect2(x, cy - 1.5, 260, 3), Color(PAPER, a * 0.25))
			draw_rect(Rect2(x, cy - 1.5, 260 * f, 3), Color(ROSE if on else PAPER, a * (1.0 if on else 0.6)))
			draw_circle(Vector2(x + 260 * f, cy), 9.0 if on else 6.0, Color(PAPER, a), true, -1.0, true)
			_text(body, Vector2(x + 290, base.y), r.text.call(), 20, c)
			if p == menu.page:
				_bars.append([Rect2(x, at.y + i * h, 260, h), r, i])
		elif r.has("dots") and not r.dots.is_empty():
			var chosen: int = r.at.call()
			for j in r.dots.size():
				var q := Vector2(x + 13 + j * 33.0, cy)
				var col: Color = r.dots[j]
				if col.a == 0.0:
					draw_arc(q, 10.0, 0, TAU, 32, Color(PAPER, a * 0.6), 2.0, true)
				else:
					draw_circle(q, 11.0, Color(col, a), true, -1.0, true)
					draw_arc(q, 11.0, 0, TAU, 32, Color(PAPER, a * 0.35), 1.0, true)
				if j == chosen:
					draw_arc(q, 15.5, 0, TAU, 40, Color(ROSE if on else PAPER, a), 2.5, true)
				_hits.append([Rect2(q - Vector2(16, 16), Vector2(32, 32)), func() -> void:
					menu.row[p] = i
					r.set.call(j)])
			var t: String = r.text.call()
			if t != "":
				_text(body, Vector2(x + 20 + r.dots.size() * 33.0, base.y), t, 18, Color(PAPER, a * 0.6))
		else:
			var w := body.get_string_size(r.text.call(), HORIZONTAL_ALIGNMENT_LEFT, -1, 21).x
			if on:
				_chevron(Vector2(x + 4, cy), -1.0, a)
				_chevron(Vector2(x + 44 + w, cy), 1.0, a)
			_text(body, Vector2(x + 24, base.y), r.text.call(), 21, c)
			_arrows(p, i, Rect2(x, at.y + i * h, w + 60, h))

## A drawn controller with every button explained; the keyboard key follows each name.
func _controls(a: float) -> void:
	var k := minf(size.y / 1080.0, size.x / 1728.0)
	var o := Vector2(size.x * 0.5, size.y * 0.54)
	var line := Color(PAPER, a * 0.9)
	var at := func(x: float, y: float) -> Vector2: return o + Vector2(x, y) * k
	var shell := Curve2D.new()
	for p: Array in [[0, -128, -150, 0, 150, 0], [205, -138, -40, -6, 60, 10], [312, -20, -26, -62, 26, 70], [352, 170, 0, -50, 0, 52], [282, 214, 40, 6, -44, -8], [196, 92, 34, 46, -26, -30], [0, 76, 110, 0, -110, 0],
			[-196, 92, 26, -30, -34, 46], [-282, 214, 44, -8, -40, 6], [-352, 170, 0, 52, 0, -50], [-312, -20, -26, 70, 26, -62], [-205, -138, -60, 10, 40, -6], [0, -128, -150, 0, 150, 0]]:
		shell.add_point(at.call(p[0], p[1]), Vector2(p[2], p[3]) * k, Vector2(p[4], p[5]) * k)
	var edge := shell.tessellate(5, 2.0)
	draw_colored_polygon(edge.slice(0, edge.size() - 1), Color(PAPER, a * 0.10))
	draw_polyline(edge, line, 2.5, true)
	var pad_box := PackedVector2Array([at.call(-112, -118), at.call(112, -118), at.call(98, -4), at.call(-98, -4), at.call(-112, -118)])
	draw_colored_polygon(pad_box.slice(0, 4), Color(ROSE, a * 0.08))
	draw_polyline(pad_box, Color(PAPER, a * 0.65), 1.7, true)
	for side: float in [-1.0, 1.0]:
		draw_arc(at.call(side * 104, 46), 44 * k, 0, TAU, 48, line, 2.5, true)
		draw_arc(at.call(side * 104, 46), 30 * k, 0, TAU, 40, Color(PAPER, a * 0.4), 1.5, true)
		draw_polyline(PackedVector2Array([at.call(side * 140, -146), at.call(side * 160, -162), at.call(side * 238, -152), at.call(side * 252, -132)]), line, 3.0, true)
		draw_polyline(PackedVector2Array([at.call(side * 152, -172), at.call(side * 168, -214), at.call(side * 226, -206), at.call(side * 240, -162)]), line, 3.0, true)
	for d: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		var c: Vector2 = at.call(-212, -54) + d * 30 * k
		var n := d.orthogonal() * 12 * k
		draw_polyline(PackedVector2Array([c + d * 17 * k + n, c + d * 17 * k - n, c - d * 6 * k - n, c - d * 15 * k, c - d * 6 * k + n, c + d * 17 * k + n]), line, 2.0, true)
	var face: Vector2 = at.call(212, -54)
	for b: Array in [["cross", Vector2.DOWN], ["circle", Vector2.RIGHT], ["square", Vector2.LEFT], ["triangle", Vector2.UP]]:
		var c: Vector2 = face + b[1] * 38 * k
		draw_arc(c, 17 * k, 0, TAU, 32, Color(PAPER, a * 0.6), 1.5, true)
		_glyph(c, b[0], a)
	# Create (left) and Options (right) buttons flanking the touchpad
	draw_line(at.call(-136, -122), at.call(-136, -100), line, 4.0, true)
	draw_line(at.call(136, -122), at.call(136, -100), line, 4.0, true)

	var notes: Array[Array] = [
		[-1, -196, -190, -300, "Brake, then reverse", "S"], [-1, -196, -154, -206, "Hold for music", "", "With the D-pad: back, next, up to pause  (B  N  M)"],
		[-1, -212, -22, -84, "Film mode", "F"], [-1, -148, 46, 60, "Steer; press for high beams", "A D  ·  H"],
		[1, 196, -190, -300, "Accelerate", "W"], [1, 196, -154, -222, "Change view", "C"], [1, 212, -92, -144, "Back on the road", "R"],
		[1, 250, -54, -66, "Close the menu", "Esc"], [1, 212, -16, 12, "Handbrake, to drift", "Space"], [1, 174, -54, 90, "Drives itself", "T"], [1, 148, 46, 168, "Look around; press to look behind", "V"]]
	for n: Array in notes:
		var from: Vector2 = at.call(n[1], n[2])
		var to: Vector2 = at.call(n[0] * 430, n[3])
		draw_polyline(PackedVector2Array([from, Vector2(lerpf(from.x, to.x, 0.72), to.y), to]), Color(ROSE, a * 0.75), 1.5, true)
		draw_circle(from, 3.5, Color(ROSE, a), true, -1.0, true)
		var x: float = to.x + n[0] * 14
		var w := _text(bold, Vector2(x, to.y + 7), n[4], 21, Color(PAPER, a), 0.0 if n[0] > 0 else 1.0)
		if n[5] != "":
			_text(body, Vector2(x + n[0] * (w + 14), to.y + 7), n[5], 19, Color(ROSE, a), 0.0 if n[0] > 0 else 1.0)
		if n.size() > 6:
			_text(body, Vector2(x, to.y + 32), n[6], 16, Color(PAPER, a * 0.75), 0.0 if n[0] > 0 else 1.0)

	# Top center triad: Create (Next place), Touchpad (Map), Options (Menu)
	var share_from: Vector2 = at.call(-136, -122)
	var share_to: Vector2 = at.call(-168, -264)
	draw_polyline(PackedVector2Array([share_from, share_to]), Color(ROSE, a * 0.75), 1.5, true)
	draw_circle(share_from, 3.5, Color(ROSE, a), true, -1.0, true)
	_text(bold, share_to + Vector2(-6, -12), "Next place", 20, Color(PAPER, a), 1.0)
	_text(body, share_to + Vector2(6, -12), "J", 18, Color(ROSE, a))

	var pad_from: Vector2 = at.call(0, -64)
	var pad_to: Vector2 = at.call(0, -322)
	draw_polyline(PackedVector2Array([pad_from, pad_to]), Color(ROSE, a * 0.85), 1.7, true)
	draw_circle(pad_from, 4.0, Color(ROSE, a), true, -1.0, true)
	var map_w := bold.get_string_size("Map", HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x
	var p_w := body.get_string_size("P", HORIZONTAL_ALIGNMENT_LEFT, -1, 19).x
	var map_x := pad_to.x - (map_w + 12.0 + p_w) * 0.5
	_text(bold, Vector2(map_x, pad_to.y - 12), "Map", 22, Color(PAPER, a))
	_text(body, Vector2(map_x + map_w + 12.0, pad_to.y - 12), "P", 19, Color(ROSE, a))

	var opt_from: Vector2 = at.call(136, -122)
	var opt_to: Vector2 = at.call(168, -264)
	draw_polyline(PackedVector2Array([opt_from, opt_to]), Color(ROSE, a * 0.75), 1.5, true)
	draw_circle(opt_from, 3.5, Color(ROSE, a), true, -1.0, true)
	_text(bold, opt_to + Vector2(-6, -12), "Menu", 20, Color(PAPER, a), 1.0)
	_text(body, opt_to + Vector2(6, -12), "Esc", 18, Color(ROSE, a))

	_text(body, Vector2(size.x * 0.5, size.y - 110 * k), "To drift: tap the handbrake in a corner, or brake hard while turning, then stay on the throttle.", 20, Color(PAPER, a * 0.85), 0.5)

func _glyph(c: Vector2, kind: String, a: float) -> void:
	if kind == "triangle":
		draw_polyline(PackedVector2Array([c + Vector2(0, -8), c + Vector2(7.5, 5), c + Vector2(-7.5, 5), c + Vector2(0, -8)]), Color(PAPER, a), 2.0, true)
	else:
		_key(c - Vector2(11, 0), kind, a)

func _chevron(at: Vector2, dir: float, a: float) -> void:
	draw_polyline(PackedVector2Array([at + Vector2(-4 * dir, -7), at + Vector2(4 * dir, 0), at + Vector2(-4 * dir, 7)]), Color(ROSE, a), 2.5, true)

func _arrows(p: int, i: int, r: Rect2) -> void:
	for d: int in [-1, 1]:
		_hits.append([Rect2(r.position + Vector2(r.size.x * 0.5 if d > 0 else 0.0, 0), r.size * Vector2(0.5, 1)), func() -> void:
			menu.row[p] = i
			menu.step(d)])

func _is_sony() -> bool:
	var n := Input.get_joy_name(0).to_lower()
	return n.contains("sense") or n.contains("sony") or n == ""

func _hints(a: float) -> void:
	var list: Array[Array] = []
	var sony := _is_sony()
	var keys: Array[String] = ["Enter", "Esc", "Tab", "J"]
	if menu.pad:
		keys.assign(["cross", "circle", "square", "triangle"] if sony else ["A", "B", "X", "Y"])
	var back_lbl := "Back to Main Menu" if menu.from_title else "Back to the road"
	if menu.page == 0:
		list = [[keys[0], "Drive"], [keys[2], "Sit back and watch"], [keys[3], "Seamless Journey"], [keys[1], back_lbl]]
	else:
		list = [[keys[1], back_lbl]]
	var x := 68.0
	for h: Array in list:
		x += _key(Vector2(x, size.y - 40), h[0], a) + 10.0
		x += _text(body, Vector2(x, size.y - 34), h[1], 17, Color(PAPER, a * 0.8)) + 30.0

	# Always-reachable clickable & controller-focusable Quit Game button in bottom-right corner
	var qf: bool = menu.quit_focus
	var q_lbl := ("Press %s to Quit" % ("×" if sony else "A")) if (qf and menu.pad) else ("Press Enter to Quit" if qf else "Quit Game")
	var qw := bold.get_string_size(q_lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x + 36.0
	var qr := Rect2(size.x - 64.0 - qw, size.y - 58.0, qw, 36.0)
	var qhov := qr.has_point(_mouse_pos)
	if qf:
		var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.006)
		draw_rect(qr.grow(3.0 + pulse * 2.0), Color(ROSE, 0.35 * a), false, 1.8)
		draw_rect(qr, Color(ROSE, 0.94 * a))
		draw_rect(qr, Color(PAPER, 0.65 * a), false, 1.5)
	else:
		draw_rect(qr, Color(ROSE, (0.28 if qhov else 0.10) * a))
		draw_rect(qr, Color(ROSE, (0.95 if qhov else 0.52) * a), false, 1.3)
	_text(bold, Vector2(qr.get_center().x, qr.position.y + 24.0), q_lbl, 16, Color(INK if qf else (PAPER if qhov else ROSE), (1.0 if (qf or qhov) else 0.90) * a), 0.5)
	_hits.append([qr, menu.quit_game])

	# Clean clickable "Main Menu" pill beside Quit Game when opened from in-game pause
	var mm_lbl := "Main Menu"
	var mmw := bold.get_string_size(mm_lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x + 32.0
	var mmr := Rect2(qr.position.x - 14.0 - mmw, size.y - 58.0, mmw, 36.0)
	var mmhov := mmr.has_point(_mouse_pos)
	draw_rect(mmr, Color(INK, (0.86 if mmhov else 0.62) * a))
	draw_rect(mmr, Color(PAPER, (0.75 if mmhov else 0.28) * a), false, 1.2)
	_text(bold if mmhov else body, Vector2(mmr.get_center().x, mmr.position.y + 24.0), mm_lbl, 16, Color(PAPER, (1.0 if mmhov else 0.84) * a), 0.5)
	_hits.append([mmr, menu.open_title])

func _key(at: Vector2, k: String, a: float) -> float:
	var c := Color(PAPER, a * 0.9)
	var q := at + Vector2(11, 0)
	match k:
		"cross":
			draw_line(q + Vector2(-6, -6), q + Vector2(6, 6), c, 2.0, true)
			draw_line(q + Vector2(-6, 6), q + Vector2(6, -6), c, 2.0, true)
		"circle":
			draw_arc(q, 7.5, 0, TAU, 28, c, 2.0, true)
		"square":
			draw_rect(Rect2(q - Vector2(6.5, 6.5), Vector2(13, 13)), c, false, 2.0)
		"triangle":
			draw_polyline(PackedVector2Array([q + Vector2(0, -7.5), q + Vector2(7, 5.5), q + Vector2(-7, 5.5), q + Vector2(0, -7.5)]), c, 2.0, true)
		_:
			return _text(bold, at + Vector2(0, 6), k, 17, Color(ROSE, a))
	return 22.0

func _loading(ci: Control, a: float) -> void:
	var title := _last.capitalize()
	var sub := "Preparing the road ahead"
	var pic: Texture2D = null
	var mode_key := _last
	for p: Array in menu.places:
		if p[0] == _last:
			title = p[1]
			sub = p[2]
			pic = p[3]
			break
	var s_sz := ci.size
	var t := Time.get_ticks_msec() * 0.001
	ci.draw_rect(Rect2(Vector2.ZERO, s_sz), Color(INK, a))
	if pic != null:
		var ps := pic.get_size()
		var kb_zoom: float = 1.03 + 0.045 * clampf(float(menu._load_t) / 5.5, 0.0, 1.0) + 0.012 * sin(t * 0.35)
		var k: float = maxf(s_sz.x / ps.x, s_sz.y / ps.y) * kb_zoom
		var drift := Vector2(sin(t * 0.25) * 14.0, cos(t * 0.20) * 6.0)
		ci.draw_texture_rect(pic, Rect2((s_sz - ps * k) * 0.5 + drift, ps * k), false, Color(0.84, 0.80, 0.86, a))
	else:
		WorldMap.draw_fallback_postcard(ci, Rect2(Vector2.ZERO, s_sz), mode_key, title, script_font, a)
	ci.draw_texture_rect(_shade, Rect2(Vector2.ZERO, s_sz), false, Color(1, 1, 1, a))

	# Editorial top-left stamp
	ci.draw_string(body, Vector2(68.0, 66.0), "ENDLESS DRIVE  ·  1986", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(PAPER, 0.56 * a))

	# Bottom-left Snell Roundhand title + subtitle
	var title_px := 96
	var tw := script_font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, title_px).x
	var max_tw := s_sz.x - 140.0
	if tw > max_tw and tw > 1.0:
		title_px = int(title_px * max_tw / tw)
	ci.draw_string(script_font, Vector2(64.0, s_sz.y - 108.0), title, HORIZONTAL_ALIGNMENT_LEFT, -1, title_px, Color(PAPER, a))
	ci.draw_string(body, Vector2(70.0, s_sz.y - 62.0), sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(PAPER, a * 0.84))

	# Bottom-right subtle loading status + pulsing indicator dot
	var status: String = menu.loading_status()
	var st_w := body.get_string_size(status, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x
	var st_x := s_sz.x - 68.0 - st_w
	var st_y := s_sz.y - 62.0
	var pulse := 0.5 + 0.5 * sin(t * 5.0)
	var dot_col := Color(CYAN if status == "Ready" else ROSE, (0.60 + 0.40 * pulse) * a)
	ci.draw_circle(Vector2(st_x - 16.0, st_y - 5.5), 4.2, dot_col, true, -1.0, true)
	ci.draw_string(body, Vector2(st_x, st_y), status, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color(PAPER, 0.82 * a))

	# Crisp animated thin rose progress + shimmer bar along bottom
	var bar_x := 64.0
	var bar_w := s_sz.x - 128.0
	var bar_y := s_sz.y - 28.0
	var bar_h := 3.0
	var prog: float = menu.loading_progress()
	ci.draw_rect(Rect2(bar_x, bar_y, bar_w, bar_h), Color(PAPER, 0.16 * a))
	var fill_w := bar_w * prog
	ci.draw_rect(Rect2(bar_x, bar_y, fill_w, bar_h), Color(ROSE, 0.92 * a))
	if fill_w > 40.0:
		var shimmer_w := minf(120.0, fill_w * 0.35)
		var phase := fposmod(t * 0.85, 1.35) - 0.15
		var sx0 := clampf(bar_x + phase * fill_w - shimmer_w * 0.5, bar_x, bar_x + fill_w)
		var sx1 := clampf(bar_x + phase * fill_w + shimmer_w * 0.5, bar_x, bar_x + fill_w)
		if sx1 > sx0 + 2.0:
			ci.draw_rect(Rect2(sx0, bar_y - 0.5, sx1 - sx0, bar_h + 1.0), Color(PAPER, 0.72 * a))
