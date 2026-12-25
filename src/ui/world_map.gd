extends RefCounted
## Stylized 1986 editorial World Atlas Map & Local Area Map renderer.
## Pure procedural 2D drawing matching menu_view.gd (PAPER / INK / ROSE).

const PAPER := Color("fbf3e4")
const INK := Color("120a1c")
const MapStore := preload("res://src/core/map_store.gd")
const ROSE := Color("ff6f9c")
const AMBER := Color("ffb35c")
const CYAN := Color("5ee6ff")
const LAND_FILL := Color(0.15, 0.11, 0.23, 0.90)
const LAND_EDGE := Color(0.98, 0.95, 0.89, 0.42)
const LAND_GLOW := Color(1.0, 0.44, 0.61, 0.09)

const CityMap := preload("res://src/worlds/city/city_map.gd")

## Real-world pins: mode -> {lat, lon, short, off (callout offset in px at 1080p), region}
const REAL_PINS := {
	"sf": {"lat": 37.77, "lon": -122.42, "short": "San Francisco", "off": Vector2(-56.0, -34.0)},
	"pch": {"lat": 36.27, "lon": -121.81, "short": "Big Sur · PCH", "off": Vector2(-78.0, 2.0)},
	"valley": {"lat": 34.18, "lon": -118.45, "short": "The Valley", "off": Vector2(-56.0, 34.0)},
	"vegas": {"lat": 36.11, "lon": -115.17, "short": "Las Vegas", "off": Vector2(20.0, 22.0)},
	"manhattan": {"lat": 40.75, "lon": -73.98, "short": "Manhattan", "off": Vector2(44.0, -30.0)},
	"blue_ridge": {"lat": 37.90, "lon": -79.00, "short": "Blue Ridge", "off": Vector2(-32.0, -34.0)},
	"charlotte": {"lat": 35.23, "lon": -80.84, "short": "Charlotte", "off": Vector2(54.0, 4.0)},
	"miami": {"lat": 25.78, "lon": -80.13, "short": "South Beach", "off": Vector2(54.0, -4.0)},
	"miami_city": {"lat": 25.766, "lon": -80.193, "short": "Miami", "off": Vector2(-68.0, 14.0)},
	"keys": {"lat": 24.71, "lon": -81.09, "short": "Florida Keys", "off": Vector2(-44.0, 36.0)},
	"london": {"lat": 51.51, "lon": -0.12, "short": "London", "off": Vector2(-48.0, -38.0)},
	"paris": {"lat": 48.866, "lon": 2.312, "short": "Paris", "off": Vector2(-60.0, 8.0)},
	"alps": {"lat": 46.572, "lon": 8.415, "short": "Swiss Alps", "off": Vector2(48.0, -32.0)},
	"riviera": {"lat": 43.738, "lon": 7.424, "short": "French Riviera", "off": Vector2(44.0, 34.0)},
	"dubai": {"lat": 25.20, "lon": 55.27, "short": "Dubai", "off": Vector2(36.0, -18.0)},
	"hong_kong": {"lat": 22.281, "lon": 114.158, "short": "Hong Kong", "off": Vector2(-48.0, 22.0)},
	"tokyo": {"lat": 35.67, "lon": 139.75, "short": "Tokyo", "off": Vector2(34.0, -18.0)},
	"rio": {"lat": -22.971, "lon": -43.182, "short": "Rio de Janeiro", "off": Vector2(46.0, -14.0)},
	"cape_town": {"lat": -33.960, "lon": 18.377, "short": "Cape Town", "off": Vector2(44.0, -12.0)},
	"sydney": {"lat": -33.857, "lon": 151.215, "short": "Sydney", "off": Vector2(-46.0, -24.0)},
}

const DREAMSCAPES := ["highway", "city"]

## Journey arc route across the globe (real-world stops in scenic order).
const GLOBE_ROUTE := ["sf", "pch", "valley", "vegas", "blue_ridge", "charlotte", "miami_city", "miami", "keys", "rio", "manhattan", "london", "paris", "alps", "riviera", "cape_town", "dubai", "hong_kong", "tokyo", "sydney"]

## Stylised fallback tints when a world does not have a postcard jpg yet.
const FALLBACK_TINTS := {
	"sf": [Color("1a1432"), Color("ff7a4a"), Color("ff6f9c")],
	"london": [Color("121a2d"), Color("6fa8ff"), Color("ffb35c")],
	"paris": [Color("1c1228"), Color("ffb35c"), Color("ff6f9c")],
	"riviera": [Color("121c30"), Color("5ee6ff"), Color("ff8a5c")],
	"alps": [Color("10182a"), Color("8fd4ff"), Color("ffb35c")],
	"hong_kong": [Color("140c24"), Color("ff3d8b"), Color("5ee6ff")],
	"manhattan": [Color("191028"), Color("ff5a4a"), Color("ffb35c")],
	"tokyo": [Color("120c24"), Color("ff3d7a"), Color("5ee6ff")],
	"dubai": [Color("1a1428"), Color("5ee6ff"), Color("ffb35c")],
	"pch": [Color("1c1228"), Color("ffb35c"), Color("ff6f9c")],
	"miami": [Color("190e2b"), Color("ff6fb4"), Color("5ee6ff")],
	"miami_city": [Color("140d28"), Color("ff4fa3"), Color("4fe6ff")],
	"keys": [Color("101c2a"), Color("4fe6d2"), Color("ffb35c")],
	"vegas": [Color("1c0d26"), Color("ff3d6a"), Color("ffb35c")],
	"valley": [Color("1e1429"), Color("ffc04a"), Color("ff6f9c")],
	"blue_ridge": [Color("141c24"), Color("9fe08a"), Color("ffb35c")],
	"charlotte": [Color("14172a"), Color("6ab8ff"), Color("ff6f9c")],
	"rio": [Color("19122a"), Color("ff7a5c"), Color("4fe6d2")],
	"cape_town": [Color("16152c"), Color("ffb05c"), Color("5ea8ff")],
	"sydney": [Color("101b30"), Color("5ee6ff"), Color("ffb35c")],
}

## Crisp, stylized continent & major island polygons in [lon, lat] degrees.
const CONTINENTS: Array = [
	# North America
	[[-166, 65], [-160, 70], [-140, 70], [-125, 70], [-110, 68], [-95, 68], [-90, 63], [-94, 59], [-85, 55], [-79, 52],
	 [-78, 59], [-72, 62], [-64, 60], [-56, 52], [-60, 46], [-66, 45], [-70, 42], [-74, 40], [-76, 35], [-81, 31],
	 [-80, 25], [-82, 25], [-83, 29], [-89, 30], [-94, 29], [-97, 26], [-96, 19], [-91, 18], [-88, 21], [-87, 19],
	 [-88, 16], [-83, 15], [-83, 10], [-78, 8], [-80, 7], [-85, 10], [-92, 15], [-100, 17], [-105, 20], [-109, 25],
	 [-112, 31], [-114.5, 31.5], [-111.5, 25], [-110.2, 23], [-112.5, 25], [-115.5, 29], [-117.2, 33], [-121, 35], [-123, 38], [-124, 42],
	 [-124, 48], [-130, 54], [-138, 59], [-148, 60], [-156, 57], [-162, 55], [-166, 60]],
	# Greenland
	[[-52, 60], [-43, 60], [-36, 66], [-22, 70], [-18, 72], [-46, 72], [-56, 70], [-54, 65]],
	# Cuba
	[[-84.5, 22], [-79, 23], [-74.5, 20.3], [-77, 19.8], [-82.5, 21.5]],
	# South America
	[[-78, 9], [-72, 12], [-62, 10], [-51, 2], [-42, -3], [-35, -6], [-35, -10], [-39, -18], [-42, -23], [-49, -28],
	 [-53, -34], [-58, -38], [-64, -42], [-66, -48], [-68, -55], [-73, -53], [-74, -44], [-72, -35], [-71, -24],
	 [-71, -18], [-77, -12], [-81, -5], [-79, 2]],
	# Great Britain
	[[-5.5, 50.2], [-1.5, 50.8], [1.7, 52.5], [-0.2, 54.0], [-2.0, 55.8], [-1.8, 57.6], [-4.5, 58.6], [-5.8, 57.2],
	 [-4.8, 54.8], [-3.2, 53.3], [-5.1, 51.8]],
	# Ireland
	[[-10.0, 51.6], [-6.2, 52.2], [-5.8, 54.8], [-8.4, 55.2], [-9.8, 53.5]],
	# Iceland
	[[-24, 64], [-14, 64.5], [-15, 66.2], [-23, 66]],
	# Europe + Asia (Eurasia)
	[[-9, 37], [-9, 43], [-2, 43.5], [-4.5, 48.2], [2, 51], [8, 54], [9, 57], [12, 55], [15, 54], [21, 55],
	 [24, 59], [28, 60], [21, 61], [24, 65], [18, 64], [12, 58], [5, 60], [11, 65], [18, 69], [30, 70],
	 [42, 67], [58, 69], [74, 72], [105, 72], [138, 72], [168, 68], [174, 64], [163, 60], [160, 52], [156, 51],
	 [155, 59], [142, 59], [136, 53], [140, 48], [134, 43], [129, 39], [129, 35], [126, 35], [125, 39], [121, 40],
	 [118, 39], [122, 37], [120, 34], [122, 31], [120, 26], [114, 22], [108, 21], [109, 13], [105, 9], [100, 13],
	 [103, 1.5], [100, 5], [98, 13], [94, 16], [91, 22], [87, 21], [80, 13], [77, 8], [73, 18], [70, 22],
	 [66, 25], [57, 25.5], [56, 27], [51, 29.5], [48.5, 30], [49.5, 26.5], [51.5, 25], [55.5, 25.2], [56.5, 26], [59, 22.5], [54, 17], [44, 13],
	 [40, 20], [35, 29], [32.5, 31], [35, 34], [36, 36.5], [27, 37], [26, 40], [29, 41], [40, 42], [38, 45],
	 [32, 46], [28, 42], [24, 40], [23, 37], [20, 39], [14, 45], [13.5, 43.5], [18.2, 40.2], [15.5, 38], [12.5, 41.8], [9, 44.3],
	 [5, 43], [3, 42], [-1, 37.5], [-5.5, 36]],
	# Japan (Honshu + Kyushu + Hokkaido simplified crisp silhouette)
	[[130, 31.5], [131.5, 33], [135.5, 33.8], [139.8, 35.2], [141, 37], [141.8, 40.5], [140.2, 41.2], [139.5, 38],
	 [136.8, 36.8], [133, 35.5], [130.5, 33.8]],
	[[140.2, 41.8], [144.8, 43.2], [145.2, 44.5], [141.8, 45.4], [140.2, 43.2]],
	# Taiwan
	[[120.2, 22.0], [121.8, 25.1], [121.0, 25.2], [120.0, 23.0]],
	# Philippines (Luzon + Mindanao)
	[[120.0, 14.0], [122.4, 18.2], [122.6, 14.2], [121.0, 13.5]],
	[[122.5, 7.0], [126.2, 9.5], [126.0, 6.2], [123.5, 6.5]],
	# Sumatra + Java + Borneo
	[[95.5, 5.5], [105.5, -5.8], [104.0, -6.0], [95.2, 4.0]],
	[[106.0, -6.2], [114.5, -8.2], [114.2, -8.8], [106.0, -7.2]],
	[[109.5, 1.5], [117.5, 6.8], [119.0, 1.0], [116.0, -3.8], [111.0, -3.0]],
	# New Guinea
	[[132.0, -2.0], [141.0, -2.5], [150.5, -10.2], [146.0, -9.5], [138.0, -7.5], [133.5, -4.2]],
	# Africa
	[[-17, 15], [-16, 21], [-10, 31], [-6, 35.8], [10, 37], [11, 33], [20, 32], [25, 31.5], [32.5, 31], [35, 25],
	 [41, 15], [43, 12], [51, 11.5], [49, 6], [41, -1], [40, -11], [35, -20], [32, -26], [28, -33], [20, -35],
	 [17, -30], [14, -22], [12, -14], [12, -5], [9, 4], [2, 6], [-8, 4.5], [-13, 9]],
	# Madagascar
	[[44.2, -25.2], [47.2, -25.0], [50.2, -15.5], [49.2, -12.0], [44.0, -19.5]],
	# Australia
	[[114, -22], [122, -17], [131, -12], [136, -12], [136, -15], [141, -16], [142.5, -11], [146, -18], [153, -26],
	 [153, -30], [150, -37], [145, -39], [140, -38], [135, -35], [131, -31.5], [124, -33], [115, -34], [113.5, -26]],
	# Tasmania
	[[144.8, -40.8], [148.2, -41.0], [147.2, -43.5], [145.2, -42.6]],
	# New Zealand (North + South)
	[[172.8, -34.6], [178.4, -37.8], [175.4, -41.4], [174.0, -39.2]],
	[[173.8, -41.2], [170.5, -45.8], [167.2, -46.2], [171.2, -42.0]],
]

const PLACE_PRETTY := {
	"fidi": "Financial District",
	"gwb": "George Washington Bridge",
	"fdr": "FDR Drive",
	"sf": "San Francisco",
	"pch": "Pacific Coast Highway",
	"bixby": "Bixby Creek Bridge",
	"bigsur": "Big Sur",
	"bigcreek": "Big Creek Bridge",
	"mcway": "McWay Falls",
	"lobos": "Point Lobos",
	"sur": "Point Sur",
	"ragged": "Ragged Point",
	"piedras": "Piedras Blancas",
	"alamo": "Alamo Square",
	"park": "Golden Gate Park",
	"marina": "Marina District",
	"bernal": "Bernal Heights",
	"twenty_second": "22nd Street",
	"macombs": "Macombs Dam Bridge",
	"queensboro": "Queensboro Bridge",
	"williamsburg": "Williamsburg Bridge",
	"shibuya": "Shibuya",
	"ginza": "Ginza",
	"shinjuku": "Shinjuku",
	"rainbow_bridge": "Rainbow Bridge",
	"tokyo_tower": "Tokyo Tower",
	"akihabara": "Akihabara",
	"roppongi": "Roppongi",
	"odaiba": "Odaiba",
}

var _pulse := 0.0
var _hover_mode := ""

# --- Local Area Map cached state ---
const TILE_M := 1024.0
const HighwayPath := preload("res://src/worlds/highway/highway_path.gd")

var _local_world_id := 0
var _local_mode := ""
var _local_kind := ""             ## "real_city" | "route" | "city" | "highway" | "lot"
var _major_tiles := {}            ## Vector2i -> PackedVector2Array (pairs in map metres)
var _minor_tiles := {}            ## Vector2i -> PackedVector2Array
var _accent_tiles := {}           ## Vector2i -> PackedVector2Array
var _local_bounds := Rect2(-1000, -1000, 2000, 2000)
var _local_places: Array[Dictionary] = []  ## {id, name, pos: Vector2, station: int}
var _local_city_center := Vector2i(999999, 999999)
var _local_hw_chunk := -999999

var local_selected := -1          ## Index into _local_places (-1 = freehand)
var local_hover := -1
var local_center := Vector2.ZERO  ## View centre in map metres
var local_zoom := 1.0             ## 1.0 = default framing; higher = zoomed in
var _target_center := Vector2.ZERO
var _target_zoom := 1.0
var _dragging := false
var _press_on_map := false
var _drag_last := Vector2.ZERO
var _drag_dist := 0.0
var _last_local_rect := Rect2()

# --- Freehand Local Map Cursor & Live Road Snap Preview ---
var cursor_map := Vector2.ZERO
var cursor_active := false
var _snap_valid := false
var _snap_pos := Vector2.ZERO
var _snap_dir := Vector2(0, -1)
var _snap_label := "Open Road"
var _snap_landmark := -1
var _snap_station := -1
var _snap_chunk_key: Variant = null
var _snap_y := 0.0
var _snap_last_query := Vector2(INF, INF)
var _snap_cooldown := 0.0

func tick(dt: float) -> void:
	_pulse += dt
	_snap_cooldown = maxf(_snap_cooldown - dt, 0.0)
	var k := 1.0 - exp(-dt * 10.0)
	local_center = local_center.lerp(_target_center, k)
	local_zoom = lerpf(local_zoom, _target_zoom, k)

# ==============================================================================
# WORLD ATLAS MAP
# ==============================================================================

## Kavrayskiy VII projection into `rect`, cropped to lat [-56, +72], lon [-168, +176].
func _project(lon_deg: float, lat_deg: float, rect: Rect2) -> Vector2:
	var lon := deg_to_rad(lon_deg)
	var lat := deg_to_rad(clampf(lat_deg, -58.0, 74.0))
	var px := 1.5 * lon * sqrt(maxf(1.0 / 3.0 - (lat / PI) * (lat / PI), 0.01))
	var py := -lat
	# Extents: px in [-2.54, +2.66], py in [-1.26, +0.98]
	var u := (px + 2.58) / 5.28
	var v := (py + 1.28) / 2.26
	return Vector2(rect.position.x + u * rect.size.x, rect.position.y + v * rect.size.y)

func _fmt_coords(lat: float, lon: float) -> String:
	var ns := "N" if lat >= 0.0 else "S"
	var ew := "E" if lon >= 0.0 else "W"
	return "%.2f° %s   %.2f° %s" % [absf(lat), ns, absf(lon), ew]

func draw_world_atlas(ci: CanvasItem, rect: Rect2, menu: Node, fonts: Dictionary, a: float, hits: Array, in_overlay := false) -> void:
	if a <= 0.005 or menu.places.is_empty():
		return
	var script_font: Font = fonts.script
	var body: Font = fonts.body
	var bold: Font = fonts.bold
	var scale_k := clampf(rect.size.y / 820.0, 0.72, 1.35)

	# Translucent atlas plate
	ci.draw_rect(rect, Color(INK, 0.80 * a))
	# Subtle radial warm horizon tint inside the map
	ci.draw_rect(Rect2(rect.position, Vector2(rect.size.x, rect.size.y * 0.42)), Color(ROSE, 0.035 * a))
	ci.draw_rect(Rect2(rect.position + Vector2(0, rect.size.y * 0.58), Vector2(rect.size.x, rect.size.y * 0.42)), Color(CYAN, 0.025 * a))

	# Map projection area on the left so all 6 continents (including Sydney/Australia) stay 100% clear of the right preview column.
	var card_w := clampf(rect.size.x * 0.235, 320.0 * scale_k, 410.0 * scale_k)
	var pad := Vector2(26.0, 28.0) * scale_k
	var map_r := Rect2(rect.position + pad, Vector2(rect.size.x - card_w - 56.0 * scale_k, rect.size.y - pad.y * 2.0))

	# 1. Curved graticule lines
	for lat: int in [-45, -30, -15, 0, 15, 30, 45, 60]:
		var pts := PackedVector2Array()
		for step in 37:
			var lon := lerpf(-168.0, 174.0, step / 36.0)
			pts.append(_project(lon, float(lat), map_r))
		var col := Color(PAPER, (0.13 if lat == 0 else 0.065) * a)
		ci.draw_polyline(pts, col, 1.0, true)
		if lat in [-30, 0, 30, 60]:
			var lbl := "EQ" if lat == 0 else ("%d°%s" % [absi(lat), "N" if lat > 0 else "S"])
			ci.draw_string(body, Vector2(rect.position.x + 14.0 * scale_k, pts[0].y - 4.0), lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, maxi(11, int(11 * scale_k)), Color(PAPER, 0.30 * a))
	for lon: int in [-150, -120, -90, -60, -30, 0, 30, 60, 90, 120, 150]:
		var pts := PackedVector2Array()
		for step in 21:
			var lat := lerpf(-54.0, 70.0, step / 20.0)
			pts.append(_project(float(lon), lat, map_r))
		var col := Color(PAPER, (0.11 if lon == 0 else 0.055) * a)
		ci.draw_polyline(pts, col, 1.0, true)

	# 2. Vector continents with soft coastal glow + crisp paper edge
	for poly_deg: Array in CONTINENTS:
		var poly := PackedVector2Array()
		for pt: Array in poly_deg:
			poly.append(_project(float(pt[0]), float(pt[1]), map_r))
		var closed := poly.duplicate()
		closed.append(poly[0])
		ci.draw_polyline(closed, Color(LAND_GLOW.r, LAND_GLOW.g, LAND_GLOW.b, LAND_GLOW.a * a), 7.0 * scale_k, true)
		ci.draw_colored_polygon(poly, Color(LAND_FILL.r, LAND_FILL.g, LAND_FILL.b, LAND_FILL.a * a))
		ci.draw_polyline(closed, Color(LAND_EDGE.r, LAND_EDGE.g, LAND_EDGE.b, LAND_EDGE.a * a), 1.35 * scale_k, true)

	# Build index map of available worlds in menu.places
	var by_mode := {}
	for i in menu.places.size():
		by_mode[menu.places[i][0]] = i
	var sel_mode: String = menu.places[menu.place][0]

	# 3. Curved Journey arcs between real-world destinations
	var route_pts: Array[Array] = []
	for m: String in GLOBE_ROUTE:
		if by_mode.has(m) and REAL_PINS.has(m):
			var info: Dictionary = REAL_PINS[m]
			route_pts.append([m, _project(info.lon, info.lat, map_r)])
	for idx in route_pts.size():
		var a_item: Array = route_pts[idx]
		var b_item: Array = route_pts[(idx + 1) % route_pts.size()]
		var p0: Vector2 = a_item[1]
		var p1: Vector2 = b_item[1]
		# Skip wrap-around arc across the Pacific (tokyo -> sf) so it doesn't slash across the whole map
		if absf(p1.x - p0.x) > map_r.size.x * 0.62:
			continue
		var active_arc: bool = a_item[0] == sel_mode or b_item[0] == sel_mode
		_draw_dashed_arc(ci, p0, p1, Color(ROSE, (0.55 if active_arc else 0.22) * a), (2.0 if active_arc else 1.2) * scale_k)

	# 4. Real-world destination pins + decluttered callout tags
	var sel_pin_pos := Vector2.ZERO
	var sel_is_real := false
	for m: String in REAL_PINS:
		if not by_mode.has(m):
			continue
		var idx: int = by_mode[m]
		var info: Dictionary = REAL_PINS[m]
		var pos := _project(info.lon, info.lat, map_r)
		var is_sel: bool = (idx == menu.place)
		var is_here: bool = (m == Game.mode)
		var is_hov: bool = (m == _hover_mode)
		if is_sel:
			sel_pin_pos = pos
			sel_is_real = true

		var off: Vector2 = info.off * scale_k
		var tag_anchor := pos + off

		# Leader stem from dot to label
		var stem_col := Color(ROSE if is_sel else (AMBER if is_here else PAPER), (0.85 if is_sel else (0.55 if is_here or is_hov else 0.28)) * a)
		ci.draw_line(pos, tag_anchor, stem_col, (1.6 if is_sel else 1.0) * scale_k, true)

		# Pin beacon rings
		var pin_inst: bool = MapStore.is_installed(m)
		if is_sel:
			var r_pulse := (14.0 + 7.0 * (0.5 + 0.5 * sin(_pulse * 4.0))) * scale_k
			ci.draw_arc(pos, r_pulse, 0, TAU, 36, Color(ROSE if pin_inst else CYAN, 0.45 * a), 1.8 * scale_k, true)
			ci.draw_arc(pos, 9.5 * scale_k, 0, TAU, 32, Color(ROSE if pin_inst else CYAN, 0.92 * a), 2.0 * scale_k, true)
			ci.draw_circle(pos, 5.2 * scale_k, Color(AMBER if is_here else (PAPER if pin_inst else CYAN), a), true, -1.0, true)
		elif is_here:
			var r_here := (11.0 + 4.0 * (0.5 + 0.5 * sin(_pulse * 2.8))) * scale_k
			ci.draw_arc(pos, r_here, 0, TAU, 32, Color(AMBER, 0.55 * a), 1.6 * scale_k, true)
			ci.draw_circle(pos, 4.6 * scale_k, Color(AMBER, a), true, -1.0, true)
		elif not pin_inst:
			ci.draw_arc(pos, (5.2 if is_hov else 4.2) * scale_k, 0, TAU, 24, Color(CYAN, (0.95 if is_hov else 0.72) * a), 1.6 * scale_k, true)
			ci.draw_circle(pos, 2.0 * scale_k, Color(CYAN, 0.55 * a), true, -1.0, true)
		else:
			ci.draw_circle(pos, (4.8 if is_hov else 3.6) * scale_k, Color(ROSE if is_hov else PAPER, (0.95 if is_hov else 0.80) * a), true, -1.0, true)
			ci.draw_arc(pos, (7.0 if is_hov else 5.5) * scale_k, 0, TAU, 24, Color(INK, 0.7 * a), 1.2, true)

		# Label pill at tag_anchor
		var px_sz := maxi(13, int((15.0 if is_sel else 13.0) * scale_k))
		var lbl: String = info.short
		var fnt := bold if (is_sel or is_here) else body
		var tw := fnt.get_string_size(lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, px_sz).x
		var pill_h := (24.0 if is_sel else 21.0) * scale_k
		var pill_w := tw + 16.0 * scale_k
		var align_right := off.x < -8.0
		var pill_x := tag_anchor.x - pill_w if align_right else tag_anchor.x
		var pill_r := Rect2(pill_x, tag_anchor.y - pill_h * 0.5, pill_w, pill_h)

		var bg_col := Color(ROSE, 0.24 * a) if is_sel else (Color(AMBER, 0.16 * a) if is_here else Color(INK, (0.78 if is_hov else 0.62) * a))
		var bd_col := Color(ROSE, 0.90 * a) if is_sel else (Color(AMBER, 0.75 * a) if is_here else Color(PAPER, (0.55 if is_hov else 0.20) * a))
		ci.draw_rect(pill_r, bg_col)
		ci.draw_rect(pill_r, bd_col, false, (1.5 if is_sel else 1.0))
		var txt_col := Color(PAPER, (1.0 if is_sel or is_hov else 0.86) * a)
		ci.draw_string(fnt, Vector2(pill_r.position.x + 8.0 * scale_k, pill_r.position.y + pill_h * 0.71), lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, px_sz, txt_col)

		# Hitbox on BOTH the pin dot and its label pill
		var click_fn := func() -> void:
			if menu.place == idx:
				menu.go()
			else:
				menu.place = idx
		hits.append([Rect2(pos - Vector2(14, 14) * scale_k, Vector2(28, 28) * scale_k), click_fn, m])
		hits.append([pill_r.grow(3.0), click_fn, m])

	# 5. Dreamscapes Strip (bottom-left over the South Pacific ocean)
	_draw_dreamscapes(ci, rect, menu, fonts, by_mode, a, scale_k, hits)

	# 6. Tilted Polaroid Postcard Preview Card (bottom-right)
	_draw_polaroid_card(ci, rect, menu, fonts, a, scale_k, hits, in_overlay)

	# 7. Crisp vintage atlas double frame + corner ticks + title stamp
	ci.draw_rect(rect, Color(PAPER, 0.24 * a), false, 1.5)
	ci.draw_rect(rect.grow(-6.0), Color(PAPER, 0.09 * a), false, 1.0)
	_draw_atlas_legend(ci, rect, body, a, scale_k, sel_is_real, sel_pin_pos)

func _draw_dashed_arc(ci: CanvasItem, p0: Vector2, p1: Vector2, col: Color, width: float) -> void:
	var mid := (p0 + p1) * 0.5
	var d := p0.distance_to(p1)
	var ctrl := mid + Vector2(0.0, -minf(d * 0.20, 75.0))
	var segs := maxi(10, int(d / 14.0))
	for i in range(0, segs, 2):
		var t0 := float(i) / segs
		var t1 := minf(float(i + 1) / segs, 1.0)
		var q0 := p0.lerp(ctrl, t0).lerp(ctrl.lerp(p1, t0), t0)
		var q1 := p0.lerp(ctrl, t1).lerp(ctrl.lerp(p1, t1), t1)
		ci.draw_line(q0, q1, col, width, true)

func _draw_atlas_legend(ci: CanvasItem, rect: Rect2, body: Font, a: float, k: float, _sel_real: bool, _sel_pos: Vector2) -> void:
	# Subtle editorial header inside top-left of atlas
	var at := rect.position + Vector2(22.0, 28.0) * k
	ci.draw_string(body, at, "WORLD ATLAS  ·  1986", HORIZONTAL_ALIGNMENT_LEFT, -1, maxi(11, int(12 * k)), Color(PAPER, 0.45 * a))
	# Key legend top-right
	var r := rect.position + Vector2(rect.size.x - 22.0 * k, 24.0 * k)
	var fs := maxi(11, int(12 * k))
	var t_here := "YOU ARE HERE"
	var w_here := body.get_string_size(t_here, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	ci.draw_string(body, Vector2(r.x - w_here, r.y + 4.0 * k), t_here, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(AMBER, 0.80 * a))
	ci.draw_circle(Vector2(r.x - w_here - 10.0 * k, r.y), 3.8 * k, Color(AMBER, 0.90 * a), true, -1.0, true)

	var t_sel := "SELECTED"
	var w_sel := body.get_string_size(t_sel, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var x2 := r.x - w_here - 32.0 * k
	ci.draw_string(body, Vector2(x2 - w_sel, r.y + 4.0 * k), t_sel, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(ROSE, 0.90 * a))
	ci.draw_arc(Vector2(x2 - w_sel - 10.0 * k, r.y), 4.8 * k, 0, TAU, 20, Color(ROSE, 0.95 * a), 1.6, true)

func _draw_dreamscapes(ci: CanvasItem, rect: Rect2, menu: Node, fonts: Dictionary, by_mode: Dictionary, a: float, k: float, hits: Array) -> void:
	var body: Font = fonts.body
	var bold: Font = fonts.bold
	var avail: Array[String] = []
	for m: String in DREAMSCAPES:
		if by_mode.has(m):
			avail.append(m)
	if avail.is_empty():
		return
	var card_w := 148.0 * k
	var card_h := 56.0 * k
	var gap := 10.0 * k
	var pad := 14.0 * k
	var tray_w := pad * 2.0 + avail.size() * card_w + maxi(0, avail.size() - 1) * gap
	var tray_h := card_h + 40.0 * k
	var tray_r := Rect2(rect.position.x + 22.0 * k, rect.end.y - tray_h - 20.0 * k, tray_w, tray_h)

	ci.draw_rect(tray_r, Color(INK, 0.86 * a))
	ci.draw_rect(tray_r, Color(CYAN, 0.28 * a), false, 1.2)
	ci.draw_string(body, tray_r.position + Vector2(pad, 20.0 * k), "DREAMSCAPES  ·  STYLIZED WORLDS", HORIZONTAL_ALIGNMENT_LEFT, -1, maxi(11, int(11.5 * k)), Color(CYAN, 0.78 * a))

	for i in avail.size():
		var m: String = avail[i]
		var idx: int = by_mode[m]
		var p: Array = menu.places[idx]
		var is_sel: bool = (idx == menu.place)
		var is_here: bool = (m == Game.mode)
		var is_hov: bool = (m == _hover_mode)
		var cr := Rect2(tray_r.position.x + pad + i * (card_w + gap), tray_r.position.y + 28.0 * k, card_w, card_h)
		var fill := Color(ROSE, 0.22 * a) if is_sel else (Color(AMBER, 0.14 * a) if is_here else Color(PAPER, (0.08 if is_hov else 0.04) * a))
		var edge := Color(ROSE, 0.92 * a) if is_sel else (Color(AMBER, 0.78 * a) if is_here else Color(PAPER, (0.48 if is_hov else 0.18) * a))
		ci.draw_rect(cr, fill)
		ci.draw_rect(cr, edge, false, 1.6 if is_sel else 1.0)

		# Small custom vector emblem on the left
		var ic := Vector2(cr.position.x + 20.0 * k, cr.position.y + cr.size.y * 0.5)
		var ic_col := Color(ROSE if is_sel else (AMBER if is_here else CYAN), 0.9 * a)
		if m == "highway":
			ci.draw_line(ic + Vector2(-9, 8) * k, ic + Vector2(-2, -8) * k, ic_col, 1.5, true)
			ci.draw_line(ic + Vector2(9, 8) * k, ic + Vector2(2, -8) * k, ic_col, 1.5, true)
			ci.draw_line(ic + Vector2(0, 6) * k, ic + Vector2(0, 1) * k, ic_col, 1.5, true)
			ci.draw_line(ic + Vector2(0, -3) * k, ic + Vector2(0, -7) * k, ic_col, 1.3, true)
		elif m == "city":
			ci.draw_rect(Rect2(ic + Vector2(-9, -2) * k, Vector2(5, 11) * k), ic_col, false, 1.4)
			ci.draw_rect(Rect2(ic + Vector2(-2.5, -9) * k, Vector2(5, 18) * k), ic_col, false, 1.4)
			ci.draw_rect(Rect2(ic + Vector2(4, -5) * k, Vector2(5, 14) * k), ic_col, false, 1.4)
		else:
			ci.draw_arc(ic, 8.0 * k, 0.3, TAU - 0.5, 24, ic_col, 1.6, true)
			ci.draw_circle(ic + Vector2(7.5, -2) * k, 2.2 * k, ic_col, true, -1.0, true)

		ci.draw_string(bold if is_sel else body, cr.position + Vector2(36.0 * k, 25.0 * k), p[1], HORIZONTAL_ALIGNMENT_LEFT, int(card_w - 42.0 * k), maxi(12, int(13.5 * k)), Color(PAPER, a))
		var sub_txt := "Here now" if is_here else ("Endless" if m != "lot" else "Open lot")
		ci.draw_string(body, cr.position + Vector2(36.0 * k, 43.0 * k), sub_txt, HORIZONTAL_ALIGNMENT_LEFT, int(card_w - 42.0 * k), maxi(10, int(11.5 * k)), Color(AMBER if is_here else PAPER, (0.90 if is_here else 0.58) * a))

		var click_fn := func() -> void:
			if menu.place == idx:
				menu.go()
			else:
				menu.place = idx
		hits.append([cr, click_fn, m])

func _draw_polaroid_card(ci: CanvasItem, rect: Rect2, menu: Node, fonts: Dictionary, a: float, k: float, hits: Array, in_overlay: bool) -> void:
	var script_font: Font = fonts.script
	var body: Font = fonts.body
	var bold: Font = fonts.bold
	var p: Array = menu.places[menu.place]
	var mode: String = p[0]
	var title: String = p[1]
	var subtitle: String = p[2]
	var pic: Texture2D = p[3]
	var is_here: bool = (mode == Game.mode)

	var card_w := clampf(rect.size.x * 0.235, 320.0 * k, 410.0 * k)
	var photo_w := card_w - 28.0 * k
	var photo_h := photo_w * 0.56
	var card_h := photo_h + 158.0 * k
	var card_r := Rect2(rect.end.x - card_w - 20.0 * k, rect.position.y + 42.0 * k, card_w, card_h)

	# Drop shadow + cream editorial card backing
	for i in 4:
		var g := (5.0 + i * 5.0) * k
		ci.draw_rect(card_r.grow(g), Color(0, 0, 0, 0.12 * a))
	ci.draw_rect(card_r, Color(INK, 0.94 * a))
	ci.draw_rect(card_r, Color(ROSE if not is_here else AMBER, 0.55 * a), false, 1.5)

	# Slight tilted polaroid photograph inside the top of the card
	var photo_center := Vector2(card_r.position.x + card_w * 0.5, card_r.position.y + 16.0 * k + photo_h * 0.5)
	var tilt := sin(menu.place * 4.71) * 0.022
	ci.draw_set_transform(photo_center, tilt, Vector2.ONE)
	var border := 6.0 * k
	ci.draw_rect(Rect2(-Vector2(photo_w, photo_h) * 0.5 - Vector2.ONE * border, Vector2(photo_w, photo_h) + Vector2.ONE * border * 2.0), Color(PAPER, 0.96 * a))
	var dst := Rect2(-Vector2(photo_w, photo_h) * 0.5, Vector2(photo_w, photo_h))
	if pic != null:
		var tw := pic.get_size()
		var src := Vector2(tw.x, tw.x * 0.56)
		ci.draw_texture_rect_region(pic, dst, Rect2((tw - src) * 0.5, src), Color(1, 1, 1, a))
	else:
		draw_fallback_postcard(ci, dst, mode, title, script_font, a)
	ci.draw_set_transform(Vector2.ZERO)

	# "YOU ARE HERE" or "DOWNLOAD" badge overlaid top-right of the photo
	var installed: bool = MapStore.is_installed(mode)
	var dl_this: bool = MapStore.is_downloading(mode)
	if is_here or not installed:
		var b_txt := "YOU ARE HERE"
		var b_col := AMBER
		if not installed:
			b_col = CYAN
			if dl_this:
				b_txt = "DOWNLOADING %d%%" % roundi(MapStore.download_progress() * 100.0)
			else:
				var info := MapStore.pack_info(mode)
				var sz := MapStore.format_size(float(info.get("size_mb", 0.0)))
				b_txt = ("DOWNLOAD · " + sz) if sz != "" else "DOWNLOADABLE"
		var bfs := maxi(11, int(11.5 * k))
		var bw := bold.get_string_size(b_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, bfs).x + 16.0 * k
		var br := Rect2(card_r.end.x - bw - 18.0 * k, card_r.position.y + 22.0 * k, bw, 22.0 * k)
		ci.draw_rect(br, Color(INK, 0.88 * a))
		ci.draw_rect(br, Color(b_col, 0.92 * a), false, 1.2)
		ci.draw_string(bold, br.position + Vector2(8.0 * k, 15.5 * k), b_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, bfs, Color(b_col, a))

	# Coordinates or Dreamscape tag
	var y_info := card_r.position.y + photo_h + 40.0 * k
	var coord_str := "DREAMSCAPE"
	if REAL_PINS.has(mode):
		var pin: Dictionary = REAL_PINS[mode]
		coord_str = _fmt_coords(pin.lat, pin.lon)
	ci.draw_string(body, Vector2(card_r.position.x + 18.0 * k, y_info), coord_str, HORIZONTAL_ALIGNMENT_LEFT, -1, maxi(11, int(11.5 * k)), Color(ROSE if REAL_PINS.has(mode) else CYAN, 0.85 * a))

	# Snell Roundhand title + Avenir subtitle
	var title_px := maxi(28, int(36.0 * k))
	var tw_t := script_font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, title_px).x
	if tw_t > card_w - 36.0 * k:
		title_px = int(title_px * (card_w - 36.0 * k) / tw_t)
	ci.draw_string(script_font, Vector2(card_r.position.x + 18.0 * k, y_info + 36.0 * k), title, HORIZONTAL_ALIGNMENT_LEFT, -1, title_px, Color(PAPER, a))
	ci.draw_string(body, Vector2(card_r.position.x + 18.0 * k, y_info + 58.0 * k), subtitle, HORIZONTAL_ALIGNMENT_LEFT, int(card_w - 36.0 * k), maxi(13, int(14.5 * k)), Color(PAPER, 0.76 * a))

	# Clickable action pills along bottom of the card
	var btn_y := card_r.end.y - 44.0 * k
	var btn_h := 30.0 * k
	var bx := card_r.position.x + 18.0 * k
	var can_journey := installed and (not is_here) and mode != "lot" and Game.mode != "lot" and menu.main.get_node_or_null("journey") != null

	if not installed:
		if dl_this:
			var bar_w := card_w - 36.0 * k
			var prog := MapStore.download_progress()
			ci.draw_rect(Rect2(bx, btn_y + 18.0 * k, bar_w, 6.0 * k), Color(PAPER, 0.16 * a))
			ci.draw_rect(Rect2(bx, btn_y + 18.0 * k, bar_w * prog, 6.0 * k), Color(CYAN, 0.92 * a))
			ci.draw_string(body, Vector2(bx, btn_y + 12.0 * k), MapStore.download_status(), HORIZONTAL_ALIGNMENT_LEFT, int(bar_w), maxi(11, int(12.0 * k)), Color(CYAN, 0.90 * a))
		else:
			var info := MapStore.pack_info(mode)
			var sz := MapStore.format_size(float(info.get("size_mb", 0.0)))
			var dl_lbl := ("Download (" + sz + ")") if sz != "" else "Download Map"
			_draw_pill_btn(ci, Vector2(bx, btn_y), btn_h, dl_lbl, true, bold, a, k, hits, func() -> void:
				menu.download_map(mode), CYAN)
	else:
		# 1) Drive / Resume
		var drive_lbl := "Resume" if is_here else "Drive"
		bx += _draw_pill_btn(ci, Vector2(bx, btn_y), btn_h, drive_lbl, true, bold, a, k, hits, func() -> void:
			if in_overlay:
				menu.close_map()
				if not is_here:
					menu.go()
			else:
				menu.go()) + 8.0 * k

		# 2) Watch
		bx += _draw_pill_btn(ci, Vector2(bx, btn_y), btn_h, "Watch", false, body, a, k, hits, func() -> void:
			if in_overlay:
				menu.close_map()
			menu.go(true)) + 8.0 * k

		# 3) Seamless Journey
		if can_journey:
			_draw_pill_btn(ci, Vector2(bx, btn_y), btn_h, "Journey", false, bold, a, k, hits, func() -> void:
				menu.journey_to(mode), CYAN)

	# Bottom-right Download All Maps dock (shown whenever any packs are missing or downloading)
	_draw_download_all_dock(ci, card_r, menu, body, bold, a, k, hits)

func _draw_download_all_dock(ci: CanvasItem, card_r: Rect2, menu: Node, body: Font, bold: Font, a: float, k: float, hits: Array) -> void:
	var missing := MapStore.missing_packs()
	var dl_any := MapStore.is_downloading()
	if missing.is_empty() and not dl_any:
		return
	var dock_h := (62.0 if dl_any else 46.0) * k
	var dock_r := Rect2(card_r.position.x, card_r.end.y + 12.0 * k, card_r.size.x, dock_h)
	ci.draw_rect(dock_r, Color(INK, 0.90 * a))
	ci.draw_rect(dock_r, Color(CYAN, 0.45 * a), false, 1.2)
	if dl_any:
		var prog := MapStore.download_progress()
		var bar_w := dock_r.size.x - 108.0 * k
		var bx := dock_r.position.x + 14.0 * k
		ci.draw_string(body, Vector2(bx, dock_r.position.y + 22.0 * k), MapStore.download_status(), HORIZONTAL_ALIGNMENT_LEFT, int(bar_w), maxi(11, int(12.0 * k)), Color(CYAN, 0.95 * a))
		ci.draw_rect(Rect2(bx, dock_r.position.y + 34.0 * k, bar_w, 6.0 * k), Color(PAPER, 0.16 * a))
		ci.draw_rect(Rect2(bx, dock_r.position.y + 34.0 * k, bar_w * prog, 6.0 * k), Color(CYAN, 0.92 * a))
		_draw_pill_btn(ci, Vector2(dock_r.end.x - 86.0 * k, dock_r.position.y + 16.0 * k), 28.0 * k, "Cancel", false, bold, a, k, hits, menu.cancel_map_download, ROSE)
	else:
		var sz := MapStore.format_size(MapStore.missing_size_mb())
		var lbl := "Download All Maps (%d · %s)" % [missing.size(), sz]
		ci.draw_string(bold, Vector2(dock_r.position.x + 16.0 * k, dock_r.position.y + 28.0 * k), lbl, HORIZONTAL_ALIGNMENT_LEFT, int(dock_r.size.x - 32.0 * k), maxi(12, int(13.5 * k)), Color(CYAN, 0.96 * a))
		hits.append([dock_r, menu.download_all_maps, ""])

func _draw_pill_btn(ci: CanvasItem, pos: Vector2, h: float, label: String, primary: bool, font: Font, a: float, k: float, hits: Array, on_click: Callable, accent := ROSE) -> float:
	var fs := maxi(12, int(13.5 * k))
	var tw := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var w := tw + 24.0 * k
	var r := Rect2(pos, Vector2(w, h))
	ci.draw_rect(r, Color(accent, (0.90 if primary else 0.14) * a))
	ci.draw_rect(r, Color(accent if not primary else PAPER, (0.85 if not primary else 0.25) * a), false, 1.2)
	var tc := Color(INK if primary else PAPER, a)
	ci.draw_string(font, Vector2(r.position.x + 12.0 * k, r.position.y + h * 0.68), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, tc)
	hits.append([r, on_click, ""])
	return w

## Stylized 1986 sunset/night fallback postcard when a world's jpg is not present yet.
static func draw_fallback_postcard(ci: CanvasItem, dst: Rect2, mode: String, title: String, script_font: Font, a: float) -> void:
	var pal: Array = FALLBACK_TINTS.get(mode, [Color("140e26"), Color("ff6f9c"), Color("5ee6ff")])
	var sky: Color = pal[0]
	var mid: Color = pal[1]
	var glow: Color = pal[2]
	ci.draw_rect(dst, Color(sky, a))
	# Horizon band
	var hy := dst.position.y + dst.size.y * 0.62
	ci.draw_rect(Rect2(dst.position.x, hy - dst.size.y * 0.22, dst.size.x, dst.size.y * 0.24), Color(mid, 0.32 * a))
	ci.draw_rect(Rect2(dst.position.x, hy - dst.size.y * 0.08, dst.size.x, dst.size.y * 0.10), Color(glow, 0.35 * a))
	# Retro sun/moon disc
	var sun_c := Vector2(dst.position.x + dst.size.x * 0.5, hy - dst.size.y * 0.08)
	ci.draw_circle(sun_c, dst.size.y * 0.20, Color(mid, 0.72 * a), true, -1.0, true)
	# Silhouette skyline / hills
	var poly := PackedVector2Array([Vector2(dst.position.x, dst.end.y), Vector2(dst.position.x, hy)])
	var steps := 16
	for i in steps + 1:
		var t := float(i) / steps
		var x := dst.position.x + t * dst.size.x
		var h := dst.size.y * (0.04 + 0.14 * absf(sin(t * PI * 3.0 + mode.length())) * (0.5 + 0.5 * sin(t * PI)))
		poly.append(Vector2(x, hy - h))
	poly.append(Vector2(dst.end.x, dst.end.y))
	ci.draw_colored_polygon(poly, Color(INK, 0.94 * a))
	# Road perspective lines
	ci.draw_line(Vector2(sun_c.x - 4.0, hy), Vector2(dst.position.x + dst.size.x * 0.22, dst.end.y), Color(glow, 0.65 * a), 1.6, true)
	ci.draw_line(Vector2(sun_c.x + 4.0, hy), Vector2(dst.position.x + dst.size.x * 0.78, dst.end.y), Color(glow, 0.65 * a), 1.6, true)
	var px := maxi(20, int(dst.size.y * 0.18))
	var tw := script_font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	ci.draw_string(script_font, Vector2(dst.position.x + (dst.size.x - tw) * 0.5, dst.position.y + dst.size.y * 0.35), title, HORIZONTAL_ALIGNMENT_LEFT, -1, px, Color(PAPER, 0.85 * a))

## Spatial D-pad Up/Down selection on the World Atlas (keeps Left/Right 100% sequential for controller.gd!).
## Returns true if Down stepped past the bottom of the atlas (so the caller can focus Quit Game).
func step_vertical(menu: Node, dy: int) -> bool:
	if menu.places.size() <= 1:
		return dy > 0
	var cur_mode: String = menu.places[menu.place][0]
	var is_dream := cur_mode in DREAMSCAPES
	# Jump between Dreamscapes strip and real-world pins cleanly
	if dy > 0 and is_dream:
		return true
	if dy > 0 and not is_dream:
		# Find closest real pin further south, or drop into Dreamscapes
		var best_i := -1
		var best_score := INF
		var cinfo: Dictionary = REAL_PINS.get(cur_mode, {})
		if not cinfo.is_empty():
			for i in menu.places.size():
				var m: String = menu.places[i][0]
				if m == cur_mode or not REAL_PINS.has(m):
					continue
				var info: Dictionary = REAL_PINS[m]
				var dlat: float = cinfo.lat - info.lat
				if dlat > 1.0:
					var score := dlat + absf(info.lon - cinfo.lon) * 0.45
					if score < best_score:
						best_score = score
						best_i = i
		if best_i >= 0:
			menu.place = best_i
			return false
		for i in menu.places.size():
			if menu.places[i][0] in DREAMSCAPES:
				menu.place = i
				return false
		return true
	elif dy < 0 and is_dream:
		# Jump up into nearest real-world pin
		for i in menu.places.size():
			if REAL_PINS.has(menu.places[i][0]):
				menu.place = i
				return false
	elif dy < 0 and not is_dream:
		var cinfo: Dictionary = REAL_PINS.get(cur_mode, {})
		var best_i := -1
		var best_score := INF
		if not cinfo.is_empty():
			for i in menu.places.size():
				var m: String = menu.places[i][0]
				if m == cur_mode or not REAL_PINS.has(m):
					continue
				var info: Dictionary = REAL_PINS[m]
				var dlat: float = info.lat - cinfo.lat
				if dlat > 1.0:
					var score := dlat + absf(info.lon - cinfo.lon) * 0.45
					if score < best_score:
						best_score = score
						best_i = i
		if best_i >= 0:
			menu.place = best_i
	return false

func set_hover(hits: Array, pos: Vector2) -> void:
	_hover_mode = ""
	for i in range(hits.size() - 1, -1, -1):
		var h: Array = hits[i]
		if h.size() >= 3 and h[2] is String and h[2] != "" and (h[0] as Rect2).has_point(pos):
			_hover_mode = h[2]
			return

# ==============================================================================
# LOCAL AREA MAP
# ==============================================================================

func prepare_local(world: Node, mode: String, reset_view := true) -> void:
	if world == null:
		return
	var wid := world.get_instance_id()
	var need_rebuild := (wid != _local_world_id or mode != _local_mode)
	if not need_rebuild and _local_kind in ["city", "highway"]:
		need_rebuild = _local_dynamic_moved(world)
	if need_rebuild:
		_local_world_id = wid
		_local_mode = mode
		_major_tiles.clear()
		_minor_tiles.clear()
		_accent_tiles.clear()
		_local_places.clear()
		local_selected = -1
		_extract_world(world, mode)
	if reset_view or not cursor_active:
		center_on_car(reset_view)
		cursor_map = _player_map_pos()
		cursor_active = true
		local_selected = -1
		_snap_last_query = Vector2(INF, INF)
		update_snap(world, true)

func _local_dynamic_moved(world: Node) -> bool:
	var p := _player_map_pos()
	if _local_kind == "city":
		var c := Vector2i(floori(p.x / CityMap.S), floori(p.y / CityMap.S))
		return c != _local_city_center
	if _local_kind == "highway" and world.get("path") != null:
		var cur: int = world.get("_cur") if "_cur" in world else 0
		return absi(cur - _local_hw_chunk) >= 3
	return false

func _player_map_pos() -> Vector2:
	if Game.car == null:
		return Vector2.ZERO
	var p := Game.car.global_position
	return Vector2(p.x + Game.origin_x, p.z + Game.origin_z)

func _player_dir_2d() -> Vector2:
	if Game.car == null:
		return Vector2(0, -1)
	var f := -Game.car.global_basis.z
	var v := Vector2(f.x, f.z)
	return v.normalized() if v.length_squared() > 0.0001 else Vector2(0, -1)

func center_on_car(snap := false) -> void:
	var p := _player_map_pos()
	_target_center = p
	cursor_map = p
	local_selected = -1
	_snap_last_query = Vector2(INF, INF)
	# Start at a great neighborhood zoom level for cities, or wider for routes
	_target_zoom = 1.8 if _local_kind == "real_city" else 1.25
	if snap:
		local_center = _target_center
		local_zoom = _target_zoom

func fit_whole_area() -> void:
	_target_center = _local_bounds.get_center()
	_target_zoom = 1.0

func pan_local(delta_screen: Vector2) -> void:
	var m_per_px := _metres_per_px(_last_local_rect)
	_target_center -= delta_screen * m_per_px
	local_center = _target_center

func move_cursor_screen(delta_screen: Vector2) -> void:
	if delta_screen.length_squared() < 1e-6:
		return
	var m_per_px := _metres_per_px(_last_local_rect)
	cursor_map += delta_screen * m_per_px
	cursor_active = true
	local_selected = -1
	# Smoothly auto-pan map view when the freehand crosshair approaches the edges
	if _last_local_rect.size.x > 60.0 and _last_local_rect.size.y > 60.0:
		var rel := (cursor_map - _target_center) / m_per_px
		var half := _last_local_rect.size * 0.5
		var margin := Vector2(minf(half.x * 0.32, 150.0), minf(half.y * 0.32, 120.0))
		var lim := (half - margin).max(Vector2(30.0, 30.0))
		var push := Vector2.ZERO
		if rel.x > lim.x: push.x = rel.x - lim.x
		elif rel.x < -lim.x: push.x = rel.x + lim.x
		if rel.y > lim.y: push.y = rel.y - lim.y
		elif rel.y < -lim.y: push.y = rel.y + lim.y
		if push != Vector2.ZERO:
			_target_center += push * m_per_px

func zoom_local(factor: float) -> void:
	_target_zoom = clampf(_target_zoom * factor, 0.55, 10.0)

func step_landmark(dir: int) -> void:
	if _local_places.is_empty():
		return
	if local_selected < 0:
		local_selected = 0 if dir > 0 else _local_places.size() - 1
	else:
		local_selected = posmod(local_selected + dir, _local_places.size())
	var pos: Vector2 = _local_places[local_selected].pos
	_target_center = pos
	cursor_map = pos
	cursor_active = true
	_snap_last_query = Vector2(INF, INF)
	if Game.world != null:
		update_snap(Game.world, true)

func selected_landmark() -> Dictionary:
	if local_selected >= 0 and local_selected < _local_places.size():
		return _local_places[local_selected]
	return {}

func has_landmarks() -> bool:
	return not _local_places.is_empty()

func snap_info() -> Dictionary:
	return {
		"valid": _snap_valid,
		"pos": _snap_pos,
		"dir": _snap_dir,
		"label": _snap_label,
		"landmark": _snap_landmark,
		"station": _snap_station,
		"chunk_key": _snap_chunk_key,
		"y": _snap_y,
		"kind": _local_kind,
	}

func update_snap(world: Node, force := false) -> void:
	if world == null or not cursor_active:
		return
	if not force and (_snap_cooldown > 0.0 or cursor_map.distance_to(_snap_last_query) < 4.0):
		return
	_snap_last_query = cursor_map
	_snap_cooldown = 0.065
	_snap_valid = false
	_snap_landmark = -1
	_snap_station = -1
	_snap_chunk_key = null
	_snap_y = 0.0
	_snap_label = "Open Road"

	# Check named landmark proximity (within 60 m)
	var best_lm := -1
	var best_lm_d := 60.0
	for i in _local_places.size():
		var d: float = cursor_map.distance_to(_local_places[i].pos)
		if d < best_lm_d:
			best_lm_d = d
			best_lm = i
	_snap_landmark = best_lm

	if _local_kind == "real_city" and "lanes" in world and world.lanes != null:
		var gy: float = world.ground_y(cursor_map.x, cursor_map.y) if world.has_method("ground_y") else 0.0
		var at: Dictionary = world.lanes.nearest(cursor_map.x, gy, cursor_map.y)
		if not at.is_empty():
			_snap_valid = true
			_snap_pos = Vector2(at.pos.x, at.pos.z)
			_snap_y = at.pos.y
			var dv := Vector2(at.dir.x, at.dir.z)
			_snap_dir = dv.normalized() if dv.length_squared() > 0.0001 else Vector2(0, -1)
			_snap_label = _local_places[best_lm].name if best_lm >= 0 else "Open Road"
		return

	if _local_kind == "route" and world is RouteWorld and world.data != null and world.data.count > 0:
		var data: RouteData = world.data
		var st := clampi(data.nearest(cursor_map.x, cursor_map.y), 4, data.count - 5)
		_snap_station = st
		_snap_pos = Vector2(data.x(st), data.z(st))
		_snap_y = data.y(st)
		var tg := data.tangent(st)
		var dv := Vector2(tg.x, tg.z)
		_snap_dir = dv.normalized() if dv.length_squared() > 0.0001 else Vector2(0, -1)
		_snap_valid = true
		if best_lm >= 0:
			_snap_label = _local_places[best_lm].name
		elif data.is_bridge(st):
			_snap_label = "Bridge"
		else:
			_snap_label = "Open Road"
		return

	if _local_kind == "city" and "map_seed" in world:
		var ci := floori(cursor_map.x / CityMap.S)
		var cj := floori(cursor_map.y / CityMap.S)
		var m := CityMap.new(world.map_seed, ci, cj)
		var ox := ci * CityMap.S
		var oz := cj * CityMap.S
		var local_p := cursor_map - Vector2(ox, oz)
		var best_d2 := INF
		var best_pt := cursor_map
		var best_dir := Vector2(1, 0)
		var best_ave := false
		var best_key := Vector3i(ci, cj, 0)
		for i in range(ci - 1, ci + 2):
			for j in range(cj - 1, cj + 2):
				for axis in 2:
					var e := m.edge(axis, i, j)
					var s_lo := minf(e.t0 + 4.0, e.length * 0.5)
					var s_hi := maxf(e.length - e.t1 - 4.0, s_lo)
					var u := (11.25 if e.split() else 1.875) if e.w >= CityMap.W_AVE - 0.5 else (1.75 if e.w >= CityMap.W_STREET - 0.5 else 0.0)
					for step in 9:
						var s := lerpf(s_lo, s_hi, step / 8.0)
						var q := e.at(s, u)
						var d2 := q.distance_squared_to(local_p)
						if d2 < best_d2:
							best_d2 = d2
							best_pt = q + Vector2(ox, oz)
							best_dir = e.dir(s)
							best_ave = e.w >= CityMap.W_AVE - 0.5
							best_key = Vector3i(e.i, e.j, 0)
		_snap_valid = true
		_snap_pos = best_pt
		_snap_y = CityMap.hill(best_pt.x, best_pt.y)
		_snap_dir = best_dir.normalized() if best_dir.length_squared() > 0.0001 else Vector2(1, 0)
		_snap_chunk_key = best_key
		_snap_label = "%s %s" % [m.district(ci, cj).capitalize(), "Avenue" if best_ave else "Street"]
		return

	if _local_kind == "highway" and "path" in world and world.path != null:
		var path: Variant = world.path
		var cur_c: int = world.get("_cur") if "_cur" in world else 2
		var bx: float = world.get("_bx") if "_bx" in world else 0.0
		var bz: float = world.get("_bz") if "_bz" in world else 0.0
		var best_c := cur_c
		var best_cd2 := INF
		for c in range(maxi(0, cur_c - 12), cur_c + 25):
			var st: Array = path.state(c)
			var pt := Vector2(st[0] - bx, st[1] - bz)
			var d2 := pt.distance_squared_to(cursor_map)
			if d2 < best_cd2:
				best_cd2 = d2
				best_c = c
		var best_d2 := INF
		var best_pos3 := Vector3.ZERO
		var best_tan3 := Vector3(0, 0, -1)
		var best_chunk := best_c
		for c in range(maxi(0, best_c - 1), best_c + 2):
			var st: Array = path.state(c)
			var cx_o: float = st[0] - bx
			var cz_o: float = st[1] - bz
			var smp: Variant = path.samples(c, st)
			for n in range(0, HighwayPath.N + 1, 2):
				var idx := HighwayPath.EXT + n
				var lane_p: Vector3 = smp.p[idx] + smp.r[idx] * (HighwayPath.INNER + HighwayPath.LANE_W * 1.5)
				var wx := cx_o + lane_p.x
				var wz := cz_o + lane_p.z
				var d2 := Vector2(wx, wz).distance_squared_to(cursor_map)
				if d2 < best_d2:
					best_d2 = d2
					best_pos3 = Vector3(wx, lane_p.y, wz)
					best_tan3 = smp.t[idx]
					best_chunk = c
		_snap_valid = true
		_snap_pos = Vector2(best_pos3.x, best_pos3.z)
		_snap_y = best_pos3.y
		var dv := Vector2(best_tan3.x, best_tan3.z)
		_snap_dir = dv.normalized() if dv.length_squared() > 0.0001 else Vector2(0, -1)
		_snap_chunk_key = best_chunk
		_snap_label = "%s Highway" % str(path.type_at(best_chunk)).capitalize()
		return

	# Empty lot / fallback: open tarmac anywhere
	_snap_valid = true
	_snap_pos = cursor_map
	_snap_y = 0.0
	_snap_dir = _player_dir_2d()
	_snap_label = "Open Tarmac"

static func _bucket_push(buckets: Dictionary, a: Vector2, b: Vector2) -> void:
	var key := Vector2i(floori((a.x + b.x) * 0.5 / TILE_M), floori((a.y + b.y) * 0.5 / TILE_M))
	var arr: Variant = buckets.get(key)
	if arr == null:
		buckets[key] = [a, b]
	else:
		(arr as Array).append(a)
		(arr as Array).append(b)

static func _pack_buckets(buckets: Dictionary, dst: Dictionary) -> void:
	for k: Vector2i in buckets:
		dst[k] = PackedVector2Array(buckets[k])

func _pretty_name(key: String) -> String:
	if PLACE_PRETTY.has(key):
		return PLACE_PRETTY[key]
	var parts := key.split("_")
	for i in parts.size():
		if parts[i].length() > 0:
			parts[i] = parts[i].capitalize()
	return " ".join(parts)

func _extract_world(world: Node, mode: String) -> void:
	# 1. RealCity (lanes + meta)
	if "lanes" in world and world.lanes != null and "meta" in world:
		_local_kind = "real_city"
		_extract_real_city(world)
		return
	# 2. RouteWorld (pch, keys, blue_ridge)
	if world is RouteWorld and world.data != null and world.data.count > 0:
		_local_kind = "route"
		_extract_route(world)
		return
	# 3. Endless City (Neon Downtown)
	if mode == "city" and "map_seed" in world:
		_local_kind = "city"
		_extract_endless_city(world)
		return
	# 4. Endless Highway
	if mode == "highway" and "path" in world and world.path != null:
		_local_kind = "highway"
		_extract_highway(world)
		return
	# 5. Empty Lot / fallback
	_local_kind = "lot"
	var p := _player_map_pos()
	_local_bounds = Rect2(p - Vector2(600, 600), Vector2(1200, 1200))

func _extract_real_city(world: Node) -> void:
	var lanes: Variant = world.lanes
	var starts: PackedInt32Array = lanes.start
	var pts: PackedVector3Array = lanes.points
	var chains: PackedInt32Array = lanes.chain
	var lefts: PackedInt32Array = lanes.left
	var speeds: PackedFloat32Array = lanes.speed
	var n_lanes := starts.size() - 1
	var min_p := Vector2(INF, INF)
	var max_p := Vector2(-INF, -INF)
	var major_b := {}
	var minor_b := {}
	for id in n_lanes:
		if chains[id] < 0:
			continue
		# Deduplicate multi-lane carriageways: keep the innermost lane of each direction
		if lefts[id] >= 0:
			continue
		var is_major := speeds[id] >= 17.5
		var s0 := starts[id]
		var s1 := starts[id + 1]
		if s1 - s0 < 2:
			continue
		var dst_b := major_b if is_major else minor_b
		var p_prev := Vector2(pts[s0].x, pts[s0].z)
		min_p = min_p.min(p_prev)
		max_p = max_p.max(p_prev)
		var min_step_sq := 24.0 * 24.0 if is_major else 36.0 * 36.0
		for k in range(s0 + 1, s1):
			var p_cur := Vector2(pts[k].x, pts[k].z)
			if k == s1 - 1 or p_cur.distance_squared_to(p_prev) >= min_step_sq:
				_bucket_push(dst_b, p_prev, p_cur)
				min_p = min_p.min(p_cur)
				max_p = max_p.max(p_cur)
				p_prev = p_cur
	_pack_buckets(major_b, _major_tiles)
	_pack_buckets(minor_b, _minor_tiles)
	# Extract named landmarks from meta.places
	var meta: Dictionary = world.meta
	if meta.has("places") and meta.places is Dictionary:
		for key: String in meta.places:
			var arr: Array = meta.places[key]
			if arr.size() >= 2:
				var pos := Vector2(float(arr[0]), float(arr[1]))
				_local_places.append({"id": key, "name": _pretty_name(key), "pos": pos, "station": -1})
				min_p = min_p.min(pos)
				max_p = max_p.max(pos)
		_local_places.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.name < b.name)
	if min_p.x < max_p.x:
		var span := max_p - min_p
		_local_bounds = Rect2(min_p - span * 0.08, span * 1.16)
	else:
		var p := _player_map_pos()
		_local_bounds = Rect2(p - Vector2(2000, 2000), Vector2(4000, 4000))

func _extract_route(world: RouteWorld) -> void:
	var data: RouteData = world.data
	var step := maxi(1, data.count / 1100)
	var min_p := Vector2(INF, INF)
	var max_p := Vector2(-INF, -INF)
	var major_b := {}
	var accent_b := {}
	var prev := Vector2(data.x(0), data.z(0))
	min_p = min_p.min(prev)
	max_p = max_p.max(prev)
	var i := step
	while i < data.count:
		var cur := Vector2(data.x(i), data.z(i))
		if data.is_bridge(i):
			_bucket_push(accent_b, prev, cur)
		else:
			_bucket_push(major_b, prev, cur)
		min_p = min_p.min(cur)
		max_p = max_p.max(cur)
		prev = cur
		i += step
	_pack_buckets(major_b, _major_tiles)
	_pack_buckets(accent_b, _accent_tiles)
	if data.meta.has("places") and data.meta.places is Dictionary:
		for key: String in data.meta.places:
			var st := clampi(int(data.meta.places[key]), 0, data.count - 1)
			var pos := Vector2(data.x(st), data.z(st))
			_local_places.append({"id": key, "name": _pretty_name(key), "pos": pos, "station": st})
		_local_places.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.station < b.station)
	if min_p.x < max_p.x:
		var span := (max_p - min_p).max(Vector2(2000, 2000))
		_local_bounds = Rect2(min_p - span * 0.12, span * 1.24)

func _extract_endless_city(world: Node) -> void:
	var p := _player_map_pos()
	var ci := floori(p.x / CityMap.S)
	var cj := floori(p.y / CityMap.S)
	_local_city_center = Vector2i(ci, cj)
	var sd: int = world.map_seed
	var m := CityMap.new(sd, ci, cj)
	var ox := ci * CityMap.S
	var oz := cj * CityMap.S
	var major_b := {}
	var minor_b := {}
	var r := 6
	for i in range(ci - r, ci + r + 1):
		for j in range(cj - r, cj + r + 1):
			for axis in 2:
				var e := m.edge(axis, i, j)
				var is_ave := e.w >= CityMap.W_AVE - 0.5
				var dst_b := major_b if is_ave else minor_b
				var prev := e.hermite(0.0) + Vector2(ox, oz)
				for s in range(1, 5):
					var cur := e.hermite(s * 0.25) + Vector2(ox, oz)
					_bucket_push(dst_b, prev, cur)
					prev = cur
	_pack_buckets(major_b, _major_tiles)
	_pack_buckets(minor_b, _minor_tiles)
	_local_bounds = Rect2(p - Vector2(CityMap.S * r, CityMap.S * r), Vector2(CityMap.S * r * 2.0, CityMap.S * r * 2.0))

func _extract_highway(world: Node) -> void:
	var path: Variant = world.path
	var cur_c: int = world.get("_cur") if "_cur" in world else 2
	_local_hw_chunk = cur_c
	var bx: float = world.get("_bx") if "_bx" in world else 0.0
	var bz: float = world.get("_bz") if "_bz" in world else 0.0
	var min_p := Vector2(INF, INF)
	var max_p := Vector2(-INF, -INF)
	var major_b := {}
	var accent_b := {}
	var prev := Vector2.ZERO
	var has_prev := false
	for c in range(maxi(0, cur_c - 12), cur_c + 24):
		var st: Array = path.state(c)
		var pt := Vector2(st[0] - bx, st[1] - bz)
		if has_prev:
			var tname: String = path.type_at(c)
			if tname == "bridge" or tname == "tunnel":
				_bucket_push(accent_b, prev, pt)
			else:
				_bucket_push(major_b, prev, pt)
		min_p = min_p.min(pt)
		max_p = max_p.max(pt)
		prev = pt
		has_prev = true
	_pack_buckets(major_b, _major_tiles)
	_pack_buckets(accent_b, _accent_tiles)
	if min_p.x < max_p.x:
		var span := (max_p - min_p).max(Vector2(1800, 1800))
		_local_bounds = Rect2(min_p - span * 0.15, span * 1.30)

func _metres_per_px(rect: Rect2) -> float:
	if rect.size.x < 10.0 or rect.size.y < 10.0:
		return 10.0
	var base := maxf(_local_bounds.size.x / rect.size.x, _local_bounds.size.y / rect.size.y)
	return maxf(base / maxf(local_zoom, 0.25), 0.35)

func _world_to_screen(pt: Vector2, rect: Rect2, m_per_px: float) -> Vector2:
	return rect.get_center() + (pt - local_center) / m_per_px

func _screen_to_world(screen_pt: Vector2, rect: Rect2) -> Vector2:
	return local_center + (screen_pt - rect.get_center()) * _metres_per_px(rect)

## Draws the Local Area Map inside `ci` (hardware-clipped via `clip_contents = true`).
## `hit_offset` converts `ci`'s local coordinates into `menu_view` screen coordinates for `hits`.
func draw_local_map(ci: CanvasItem, rect: Rect2, menu: Node, fonts: Dictionary, a: float, hits: Array, hit_offset := Vector2.ZERO) -> void:
	if a <= 0.005:
		return
	_last_local_rect = Rect2(rect.position + hit_offset, rect.size)
	# Refresh dynamic worlds (Neon Downtown / Highway) if car moved
	if Game.world != null and _local_kind in ["city", "highway"] and _local_dynamic_moved(Game.world):
		prepare_local(Game.world, Game.mode, false)
	# Keep road snap preview fresh at ~15 Hz when crosshair moved
	if Game.world != null and cursor_active:
		update_snap(Game.world, false)

	var script_font: Font = fonts.script
	var body: Font = fonts.body
	var bold: Font = fonts.bold
	var k := clampf(rect.size.y / 820.0, 0.72, 1.35)
	var m_per_px := _metres_per_px(rect)
	var inv := 1.0 / m_per_px

	# Dark atmospheric plate
	ci.draw_rect(rect, Color(INK, 0.86 * a))

	# Subtle coordinate grid (batched into a single draw_multiline call)
	var grid_step := _nice_scale(140.0 * m_per_px)
	var min_w := local_center - rect.size * 0.5 * m_per_px
	var max_w := local_center + rect.size * 0.5 * m_per_px
	var grid_pts := PackedVector2Array()
	var gx := floorf(min_w.x / grid_step) * grid_step
	while gx <= max_w.x:
		var sx := rect.get_center().x + (gx - local_center.x) * inv
		if sx >= rect.position.x and sx <= rect.end.x:
			grid_pts.append(Vector2(sx, rect.position.y))
			grid_pts.append(Vector2(sx, rect.end.y))
		gx += grid_step
	var gz := floorf(min_w.y / grid_step) * grid_step
	while gz <= max_w.y:
		var sy := rect.get_center().y + (gz - local_center.y) * inv
		if sy >= rect.position.y and sy <= rect.end.y:
			grid_pts.append(Vector2(rect.position.x, sy))
			grid_pts.append(Vector2(rect.end.x, sy))
		gz += grid_step
	if grid_pts.size() >= 2:
		ci.draw_multiline(grid_pts, Color(PAPER, 0.048 * a), 1.0)

	# Empty lot radar rings
	if _local_kind == "lot":
		var car_s_lot := _world_to_screen(_player_map_pos(), rect, m_per_px)
		for rad: float in [100.0, 250.0, 500.0, 1000.0]:
			var sr := rad * inv
			if sr > 16.0 and sr < rect.size.length():
				ci.draw_arc(car_s_lot, sr, 0, TAU, 64, Color(PAPER, 0.14 * a), 1.2, true)
				ci.draw_string(body, car_s_lot + Vector2(sr * 0.71 + 4.0, -sr * 0.71), "%dm" % int(rad), HORIZONTAL_ALIGNMENT_LEFT, -1, maxi(11, int(11 * k)), Color(PAPER, 0.35 * a))

	# Zero-loop GPU-transformed batched road grid! Hardware scissor clips at rect edges.
	var xform_origin := rect.get_center() - local_center * inv
	var pad_m := 240.0
	var tx0 := floori((min_w.x - pad_m) / TILE_M)
	var tx1 := floori((max_w.x + pad_m) / TILE_M)
	var tz0 := floori((min_w.y - pad_m) / TILE_M)
	var tz1 := floori((max_w.y + pad_m) / TILE_M)
	ci.draw_set_transform(xform_origin, 0.0, Vector2(inv, inv))
	var minor_a := clampf(lerpf(0.32, 0.16, (m_per_px - 3.0) / 14.0), 0.14, 0.32) * a
	var minor_w := -1.0 if m_per_px > 5.5 else (1.15 * k * m_per_px)
	var major_w := maxf(2.1 * k * m_per_px, 1.0)
	var accent_w := maxf(2.9 * k * m_per_px, 1.0)
	_draw_tile_layer(ci, _minor_tiles, tx0, tx1, tz0, tz1, Color(PAPER, minor_a), minor_w)
	_draw_tile_layer(ci, _major_tiles, tx0, tx1, tz0, tz1, Color(PAPER, 0.74 * a), major_w)
	_draw_tile_layer(ci, _accent_tiles, tx0, tx1, tz0, tz1, Color(CYAN, 0.90 * a), accent_w)
	ci.draw_set_transform(Vector2.ZERO)

	var clip := rect.grow(-4.0)

	# Named Landmarks
	var occupied: Array[Rect2] = []
	for i in _local_places.size():
		var lp: Dictionary = _local_places[i]
		var lp_pos: Vector2 = lp.pos
		var lp_name: String = lp.name
		var sp := _world_to_screen(lp_pos, rect, m_per_px)
		if not clip.has_point(sp):
			continue
		var is_sel := (i == local_selected)
		var is_hov := (i == local_hover)
		if is_sel:
			var pr := (13.0 + 5.0 * (0.5 + 0.5 * sin(_pulse * 4.2))) * k
			ci.draw_arc(sp, pr, 0, TAU, 32, Color(ROSE, 0.55 * a), 1.8 * k, true)
			ci.draw_arc(sp, 8.5 * k, 0, TAU, 28, Color(ROSE, 0.95 * a), 2.0 * k, true)
			ci.draw_circle(sp, 4.5 * k, Color(PAPER, a), true, -1.0, true)
		else:
			ci.draw_circle(sp, (4.5 if is_hov else 3.4) * k, Color(ROSE if is_hov else PAPER, (0.95 if is_hov else 0.78) * a), true, -1.0, true)
			ci.draw_arc(sp, 6.0 * k, 0, TAU, 20, Color(INK, 0.7 * a), 1.2, true)

		var fs := maxi(12, int((14.0 if is_sel else 12.5) * k))
		var fnt := bold if is_sel else body
		var tw := fnt.get_string_size(lp_name, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var lr := Rect2(sp.x + 15.0 * k, sp.y - 10.5 * k, tw + 12.0 * k, 21.0 * k)
		var show_label := is_sel or is_hov or _no_overlap(lr, occupied)
		if show_label:
			occupied.append(lr.grow(4.0))
			ci.draw_rect(lr, Color(ROSE, 0.25 * a) if is_sel else Color(INK, 0.72 * a))
			ci.draw_rect(lr, Color(ROSE, 0.90 * a) if is_sel else Color(PAPER, (0.55 if is_hov else 0.18) * a), false, 1.3 if is_sel else 1.0)
			ci.draw_string(fnt, Vector2(lr.position.x + 6.0 * k, lr.position.y + 15.0 * k), lp_name, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(PAPER, (1.0 if is_sel or is_hov else 0.85) * a))

		var idx := i
		var click_fn := func() -> void:
			if local_selected == idx:
				menu.jump_to_landmark(_local_places[idx])
			else:
				local_selected = idx
				_target_center = _local_places[idx].pos
				cursor_map = _local_places[idx].pos
				cursor_active = true
				_snap_last_query = Vector2(INF, INF)
				if Game.world != null:
					update_snap(Game.world, true)
		hits.append([Rect2(sp + hit_offset - Vector2(14, 14) * k, Vector2(28, 28) * k), click_fn, idx])
		if show_label:
			hits.append([Rect2(lr.position + hit_offset, lr.size), click_fn, idx])

	# Live Player Car directional arrow
	var car_pos := _player_map_pos()
	var car_s := _world_to_screen(car_pos, rect, m_per_px)
	if clip.has_point(car_s):
		var dir := _player_dir_2d()
		var right := Vector2(-dir.y, dir.x)
		var ring_r := (16.0 + 6.0 * (0.5 + 0.5 * sin(_pulse * 3.5))) * k
		ci.draw_arc(car_s, ring_r, 0, TAU, 36, Color(AMBER, 0.42 * a), 1.6 * k, true)
		ci.draw_circle(car_s, 11.0 * k, Color(AMBER, 0.18 * a), true, -1.0, true)
		var arrow := PackedVector2Array([
			car_s + dir * 13.0 * k,
			car_s - dir * 8.0 * k + right * 8.5 * k,
			car_s - dir * 4.0 * k,
			car_s - dir * 8.0 * k - right * 8.5 * k,
		])
		ci.draw_colored_polygon(arrow, Color(AMBER, a))
		var outline := arrow.duplicate()
		outline.append(arrow[0])
		ci.draw_polyline(outline, Color(INK, 0.9 * a), 1.5, true)

	# Freehand Cursor Crosshair + Road-Snap Preview Dot + Dotted Tether
	if cursor_active:
		_draw_freehand_cursor(ci, rect, m_per_px, a, k)

	# Compass Rose (top-right inside map)
	_draw_compass(ci, Vector2(rect.end.x - 46.0 * k, rect.position.y + 52.0 * k), 22.0 * k, bold, a)

	# Area Title Badge (top-left inside map) — auto-sized so long names never clip
	var world_title := _world_title(menu, Game.mode)
	var world_sub := _world_sub(menu, Game.mode)
	var t_px := maxi(24, int(34 * k))
	var s_px := maxi(12, int(13.5 * k))
	var t_w := script_font.get_string_size(world_title, HORIZONTAL_ALIGNMENT_LEFT, -1, t_px).x
	var s_w := body.get_string_size(world_sub, HORIZONTAL_ALIGNMENT_LEFT, -1, s_px).x
	var box_w := clampf(maxf(t_w, s_w) + 34.0 * k, 260.0 * k, 460.0 * k)
	if t_w > box_w - 30.0 * k:
		t_px = int(t_px * (box_w - 30.0 * k) / t_w)
	var title_box := Rect2(rect.position + Vector2(20.0, 18.0) * k, Vector2(box_w, 74.0 * k))
	ci.draw_rect(title_box, Color(INK, 0.80 * a))
	ci.draw_rect(title_box, Color(PAPER, 0.18 * a), false, 1.0)
	ci.draw_string(script_font, title_box.position + Vector2(15.0, 39.0) * k, world_title, HORIZONTAL_ALIGNMENT_LEFT, -1, t_px, Color(PAPER, a))
	ci.draw_string(body, title_box.position + Vector2(16.0, 61.0) * k, world_sub, HORIZONTAL_ALIGNMENT_LEFT, int(box_w - 30.0 * k), s_px, Color(PAPER, 0.70 * a))

	# Scale bar + Zoom / Center controls (bottom-left inside map)
	var bar_m := _nice_scale(130.0 * m_per_px)
	var bar_px := bar_m * inv
	var sb_pos := Vector2(rect.position.x + 24.0 * k, rect.end.y - 26.0 * k)
	ci.draw_line(sb_pos, sb_pos + Vector2(bar_px, 0), Color(PAPER, 0.80 * a), 2.0)
	ci.draw_line(sb_pos + Vector2(0, -5 * k), sb_pos + Vector2(0, 5 * k), Color(PAPER, 0.80 * a), 1.5)
	ci.draw_line(sb_pos + Vector2(bar_px, -5 * k), sb_pos + Vector2(bar_px, 5 * k), Color(PAPER, 0.80 * a), 1.5)
	var scale_lbl := ("%.1f km" % (bar_m / 1000.0)) if bar_m >= 1000.0 else ("%d m" % int(bar_m))
	ci.draw_string(body, sb_pos + Vector2(0, -10.0 * k), scale_lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, maxi(11, int(12 * k)), Color(PAPER, 0.72 * a))

	# Zoom + / - / Center / Fit buttons (bottom-left above scale bar)
	var ctrl_y := rect.end.y - 84.0 * k
	var cx := rect.position.x + 24.0 * k
	cx += _draw_local_pill(ci, Vector2(cx, ctrl_y), 28.0 * k, "+", false, bold, a, k, hits, hit_offset, func() -> void: zoom_local(1.45), PAPER) + 6.0 * k
	cx += _draw_local_pill(ci, Vector2(cx, ctrl_y), 28.0 * k, "−", false, bold, a, k, hits, hit_offset, func() -> void: zoom_local(1.0 / 1.45), PAPER) + 6.0 * k
	cx += _draw_local_pill(ci, Vector2(cx, ctrl_y), 28.0 * k, "Car", false, body, a, k, hits, hit_offset, func() -> void: center_on_car(false), AMBER) + 6.0 * k
	_draw_local_pill(ci, Vector2(cx, ctrl_y), 28.0 * k, "All", false, body, a, k, hits, hit_offset, func() -> void: fit_whole_area(), PAPER)

	# Bottom-right Freehand Drop & Landmark Card (always shown in This Area!)
	_draw_drop_card(ci, rect, menu, fonts, car_pos, a, k, hits, hit_offset)

	# Outer atlas frame
	ci.draw_rect(rect, Color(PAPER, 0.24 * a), false, 1.5)
	ci.draw_rect(rect.grow(-6.0), Color(PAPER, 0.09 * a), false, 1.0)

func _draw_tile_layer(ci: CanvasItem, tiles: Dictionary, tx0: int, tx1: int, tz0: int, tz1: int, col: Color, width: float) -> void:
	if tiles.is_empty():
		return
	for tx in range(tx0, tx1 + 1):
		for tz in range(tz0, tz1 + 1):
			var segs: Variant = tiles.get(Vector2i(tx, tz))
			if segs != null:
				ci.draw_multiline(segs as PackedVector2Array, col, width, false)

func _draw_freehand_cursor(ci: CanvasItem, rect: Rect2, m_per_px: float, a: float, k: float) -> void:
	var cs := _world_to_screen(cursor_map, rect, m_per_px)
	var pulse := 0.5 + 0.5 * sin(_pulse * 4.5)

	# Road-snap preview dot + dotted tether
	if _snap_valid:
		var ss := _world_to_screen(_snap_pos, rect, m_per_px)
		var gap := cs.distance_to(ss)
		if gap > 5.0:
			var steps := clampi(int(gap / (8.0 * k)), 2, 48)
			var tether := PackedVector2Array()
			for i in range(0, steps, 2):
				var t0 := float(i) / steps
				var t1 := minf(float(i + 1) / steps, 1.0)
				tether.append(cs.lerp(ss, t0))
				tether.append(cs.lerp(ss, t1))
			if tether.size() >= 2:
				ci.draw_multiline(tether, Color(CYAN, 0.78 * a), 1.6 * k, true)
		# Pulsing cyan outer halo + crisp rose snap ring + paper core + heading tick
		ci.draw_arc(ss, (10.0 + 4.5 * pulse) * k, 0, TAU, 32, Color(CYAN, 0.62 * a), 1.8 * k, true)
		ci.draw_circle(ss, 6.8 * k, Color(CYAN, 0.22 * a), true, -1.0, true)
		ci.draw_arc(ss, 6.5 * k, 0, TAU, 28, Color(ROSE, 0.95 * a), 1.8 * k, true)
		ci.draw_circle(ss, 3.2 * k, Color(PAPER, a), true, -1.0, true)
		if _snap_dir.length_squared() > 0.1:
			ci.draw_line(ss + _snap_dir * 6.5 * k, ss + _snap_dir * 13.0 * k, Color(CYAN, 0.92 * a), 2.0 * k, true)

	# Crisp editorial crosshair at cursor_map
	var gap_in := 7.0 * k
	var arm_out := 17.0 * k
	var ch_col := Color(PAPER, 0.92 * a)
	ci.draw_line(cs + Vector2(-arm_out, 0), cs + Vector2(-gap_in, 0), ch_col, 1.5 * k, true)
	ci.draw_line(cs + Vector2(gap_in, 0), cs + Vector2(arm_out, 0), ch_col, 1.5 * k, true)
	ci.draw_line(cs + Vector2(0, -arm_out), cs + Vector2(0, -gap_in), ch_col, 1.5 * k, true)
	ci.draw_line(cs + Vector2(0, gap_in), cs + Vector2(0, arm_out), ch_col, 1.5 * k, true)
	ci.draw_arc(cs, 11.5 * k, 0, TAU, 32, Color(ROSE, 0.72 * a), 1.3 * k, true)

func _draw_local_pill(ci: CanvasItem, pos: Vector2, h: float, label: String, primary: bool, font: Font, a: float, k: float, hits: Array, hit_offset: Vector2, on_click: Callable, accent := ROSE) -> float:
	var fs := maxi(12, int(13.5 * k))
	var tw := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var w := tw + 24.0 * k
	var r := Rect2(pos, Vector2(w, h))
	ci.draw_rect(r, Color(accent, (0.90 if primary else 0.14) * a))
	ci.draw_rect(r, Color(accent if not primary else PAPER, (0.85 if not primary else 0.25) * a), false, 1.2)
	var tc := Color(INK if primary else PAPER, a)
	ci.draw_string(font, Vector2(r.position.x + 12.0 * k, r.position.y + h * 0.68), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, tc)
	hits.append([Rect2(r.position + hit_offset, r.size), on_click, "ui"])
	return w

func _draw_drop_card(ci: CanvasItem, rect: Rect2, menu: Node, fonts: Dictionary, car_pos: Vector2, a: float, k: float, hits: Array, hit_offset: Vector2) -> void:
	var script_font: Font = fonts.script
	var body: Font = fonts.body
	var bold: Font = fonts.bold
	var cw := 360.0 * k
	var ch := 118.0 * k
	var cr := Rect2(rect.end.x - cw - 20.0 * k, rect.end.y - ch - 20.0 * k, cw, ch)
	# Register card backdrop as UI so hovering/clicking card area never drags/teleports underneath
	hits.append([Rect2(cr.position + hit_offset, cr.size), func() -> void: pass, "ui"])
	ci.draw_rect(cr, Color(INK, 0.92 * a))
	var has_sel := local_selected >= 0 and local_selected < _local_places.size()
	var border_col := Color(ROSE if has_sel else CYAN, 0.72 * a)
	ci.draw_rect(cr, border_col, false, 1.4)

	var target_pos: Vector2 = _local_places[local_selected].pos if has_sel else (_snap_pos if _snap_valid else cursor_map)
	var dist: float = car_pos.distance_to(target_pos)
	var d_str := ("%.1f km away" % (dist / 1000.0)) if dist >= 1000.0 else ("%d m away" % int(dist))
	var kicker := ("LANDMARK  %d / %d  ·  %s" % [local_selected + 1, _local_places.size(), d_str]) if has_sel else ("FREEHAND CURSOR  ·  %s" % d_str)
	ci.draw_string(body, cr.position + Vector2(16.0, 22.0) * k, kicker, HORIZONTAL_ALIGNMENT_LEFT, -1, maxi(10, int(11 * k)), Color(ROSE if has_sel else CYAN, 0.92 * a))

	var place_name: String = _local_places[local_selected].name if has_sel else (_snap_label if _snap_valid else "No road nearby")
	var drop_line := "Drop here — %s" % place_name
	var title_px := maxi(16, int(19.5 * k))
	var tw := bold.get_string_size(drop_line, HORIZONTAL_ALIGNMENT_LEFT, -1, title_px).x
	if tw > cw - 32.0 * k:
		title_px = maxi(13, int(title_px * (cw - 32.0 * k) / tw))
	ci.draw_string(bold, cr.position + Vector2(16.0, 54.0) * k, drop_line, HORIZONTAL_ALIGNMENT_LEFT, -1, title_px, Color(PAPER, a))

	var bx := cr.position.x + 16.0 * k
	var by := cr.end.y - 40.0 * k
	var drop_fn := func() -> void:
		if has_sel:
			menu.jump_to_landmark(_local_places[local_selected])
		else:
			menu.teleport_to_map(cursor_map)
	bx += _draw_local_pill(ci, Vector2(bx, by), 28.0 * k, "Drop Here", true, bold, a, k, hits, hit_offset, drop_fn, ROSE) + 8.0 * k
	if not _local_places.is_empty():
		bx += _draw_local_pill(ci, Vector2(bx, by), 28.0 * k, "Prev", false, body, a, k, hits, hit_offset, func() -> void: step_landmark(-1), PAPER) + 6.0 * k
		_draw_local_pill(ci, Vector2(bx, by), 28.0 * k, "Next", false, body, a, k, hits, hit_offset, func() -> void: step_landmark(1), PAPER)

func _draw_compass(ci: CanvasItem, c: Vector2, r: float, bold: Font, a: float) -> void:
	ci.draw_circle(c, r + 4.0, Color(INK, 0.78 * a), true, -1.0, true)
	ci.draw_arc(c, r, 0, TAU, 36, Color(PAPER, 0.35 * a), 1.2, true)
	# North pointer (rose)
	ci.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -r * 0.78), c + Vector2(4.5, 0), c + Vector2(-4.5, 0)]), Color(ROSE, 0.95 * a))
	# South pointer (paper muted)
	ci.draw_colored_polygon(PackedVector2Array([c + Vector2(0, r * 0.78), c + Vector2(4.5, 0), c + Vector2(-4.5, 0)]), Color(PAPER, 0.40 * a))
	ci.draw_string(bold, c + Vector2(-4.5, -r - 6.0), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(ROSE, 0.95 * a))

static func _nice_scale(raw: float) -> float:
	var steps := [50.0, 100.0, 200.0, 250.0, 500.0, 1000.0, 2000.0, 5000.0, 10000.0, 25000.0, 50000.0]
	for s: float in steps:
		if s >= raw:
			return s
	return 50000.0

static func _no_overlap(r: Rect2, list: Array[Rect2]) -> bool:
	for o: Rect2 in list:
		if r.intersects(o):
			return false
	return true

func _world_title(menu: Node, mode: String) -> String:
	for w: Array in menu.WORLDS:
		if w[0] == mode:
			return w[1]
	return mode.capitalize()

func _world_sub(menu: Node, mode: String) -> String:
	for w: Array in menu.WORLDS:
		if w[0] == mode:
			return w[2]
	return ""

func _is_over_ui_hit(hits: Array, pos: Vector2) -> bool:
	for i in range(hits.size() - 1, -1, -1):
		var h: Array = hits[i]
		if (h[0] as Rect2).has_point(pos):
			return h.size() < 3 or not (h[2] is int)
	return false

func handle_local_mouse(e: InputEvent, rect: Rect2, hits: Array, menu: Node = null) -> bool:
	if e is InputEventMouseButton:
		if e.button_index == MOUSE_BUTTON_WHEEL_UP and e.pressed and rect.has_point(e.position):
			zoom_local(1.25)
			return true
		if e.button_index == MOUSE_BUTTON_WHEEL_DOWN and e.pressed and rect.has_point(e.position):
			zoom_local(1.0 / 1.25)
			return true
		if e.button_index == MOUSE_BUTTON_LEFT:
			if not e.pressed:
				var was_map := _press_on_map
				var moved := _drag_dist
				_dragging = false
				_press_on_map = false
				if was_map and moved <= 6.0 and rect.has_point(e.position) and menu != null:
					cursor_map = _screen_to_world(e.position, rect)
					cursor_active = true
					local_selected = -1
					update_snap(Game.world, true)
					menu.teleport_to_map(cursor_map)
					return true
				return was_map
			# Let hits (buttons / landmarks) handle click first
			for i in range(hits.size() - 1, -1, -1):
				if (hits[i][0] as Rect2).has_point(e.position):
					hits[i][1].call()
					return true
			if rect.has_point(e.position):
				_dragging = true
				_press_on_map = true
				_drag_last = e.position
				_drag_dist = 0.0
				return true
	elif e is InputEventMouseMotion:
		if _dragging:
			var delta: Vector2 = e.position - _drag_last
			_drag_dist += delta.length()
			if _drag_dist > 6.0:
				pan_local(delta)
			_drag_last = e.position
			return true
		local_hover = -1
		if rect.has_point(e.position):
			var over_ui := false
			for i in range(hits.size() - 1, -1, -1):
				var h: Array = hits[i]
				if (h[0] as Rect2).has_point(e.position):
					if h.size() >= 3 and h[2] is int:
						local_hover = h[2]
					else:
						over_ui = true
					break
			if not over_ui:
				cursor_map = _screen_to_world(e.position, rect)
				cursor_active = true
				local_selected = -1
	return false
