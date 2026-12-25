extends RefCounted
## Neighbourhood street landmarks: Chinatown Dragon Gate, Grant Ave Pagodas, Chocolate Square, Lombard Street,
## North Beach Neon Corner, and Castro Theatre. Front is -Z.
const M := preload("res://src/landmarks/sf/sf_mesh.gd")
const WARM := Color(1.0, 0.74, 0.40)
const RED_LAC := Color(0.72, 0.17, 0.13)
const JADE := Color(0.18, 0.48, 0.33)
const GOLD := Color(0.94, 0.74, 0.28)
const NEON_RED := Color(1.0, 0.22, 0.18)
const NEON_CYAN := Color(0.32, 0.90, 1.0)
const NEON_PINK := Color(1.0, 0.34, 0.68)

## Chinatown Dragon Gate spanning Grant Ave cleanly (roadway clear width 12.4 m, height 9.6 m).
static func gate(m: M) -> void:
	var y0 := -2.0 - m.drop
	# Four vermilion columns on granite pedestals (inner pair clear of roadway at +-6.4 m, outer at +-10.4 m).
	for x: float in [-10.4, -6.4, 6.4, 10.4]:
		m.tint = Color(0.72, 0.70, 0.66)
		m.flood = Vector2(0.45, 0.25)
		m.prism(M.rect(1.5, 1.5, x, 0), y0, 1.5, "stone", "stone")
		m.tint = RED_LAC
		m.flood = Vector2(0.65, 0.45)
		m.column(Vector2(x, 0), 1.5, 6.2 if absf(x) > 8.0 else 7.6, 0.42, 8, "paint")
	# Carved green-and-gold lintel beams across all three bays (clear headroom > 5.4 m).
	m.tint = JADE
	m.box(Vector3(0, 6.3, 0), Vector3(13.2, 1.2, 1.2), "paint")
	m.tint = GOLD
	m.box(Vector3(0, 6.3, 0), Vector3(12.8, 0.28, 1.32), "gold")
	for sg: float in [-1.0, 1.0]:
		m.tint = JADE
		m.box(Vector3(sg * 8.4, 5.4, 0), Vector3(4.2, 0.9, 1.0), "paint")
		# Side pagoda hip roofs.
		m.hip(sg * 8.6, 0, 5.4, 3.2, 5.9, 1.6, JADE, "tiles")
	# Central two-tier upturned jade-tile pagoda roof rising to 9.6 m.
	m.hip(0, 0, 14.2, 3.8, 6.9, 1.4, JADE, "tiles")
	m.tint = RED_LAC
	m.box(Vector3(0, 8.3, 0), Vector3(9.4, 0.55, 1.5), "paint")
	m.hip(0, 0, 10.8, 3.1, 8.5, 1.1, JADE, "tiles")
	# Gold ridge dragon ornaments & glowing red ceremonial lanterns under the eaves.
	m.tint = GOLD
	m.box(Vector3(0, 9.52, 0), Vector3(6.4, 0.20, 0.24), "gold")
	for x: float in [-8.4, -3.2, 0.0, 3.2, 8.4]:
		m.pt(Vector3(x, 5.0 if absf(x) > 5.0 else 5.5, 0), 0.38, Color(1.0, 0.34, 0.16), 10.0)
	m.pool(Vector3(0, 0.1, 0), Vector3(12, 0, 0), Vector3(0, 0, 6), Color(1.0, 0.42, 0.22), 0.65)

## Iconic Grant Avenue corner pagoda buildings (Sing Chong 27 m & Sing Fat 25 m).
static func pagoda_a(m: M) -> void:
	_pagoda(m, 18.0, 25.0, 27.0, Color(0.86, 0.72, 0.48), 1.0)

static func pagoda_b(m: M) -> void:
	_pagoda(m, 19.0, 23.0, 25.0, Color(0.82, 0.64, 0.44), -1.0)

static func _pagoda(m: M, w: float, d: float, h: float, wall_col: Color, corner_z: float) -> void:
	var y0 := -3.0 - m.drop
	var main_h := h - 9.5
	m.tint = wall_col
	m.flood = Vector2(0.55, 0.30)
	m.prism(M.rect(w, d), y0, 4.4, "shop", "stone")
	m.prism(M.rect(w - 0.4, d - 0.4), 4.4, main_h, "flats", "roof")
	# Jade-green glazed tile skirt cornice wrapping the building.
	m.hip(0, 0, w + 1.8, d + 1.8, main_h - 0.4, 1.6, JADE, "tiles")
	# Corner 3-tier pagoda tower rising to full height h.
	var cx := -w * 0.5 + 3.6
	var cz := corner_z * (d * 0.5 - 3.6)
	var y := main_h + 0.4
	for tier in 3:
		var s := 6.6 - tier * 1.4
		var th := 2.6 if tier < 2 else 2.2
		m.tint = RED_LAC if tier == 1 else wall_col
		m.flood = Vector2(0.85, 0.65)
		m.prism(M.rect(s, s, cx, cz), y, y + th, "flats" if tier == 0 else "paint", "")
		m.hip(cx, cz, s + 2.2, s + 2.2, y + th - 0.2, 1.1 if tier < 2 else (h - (y + th - 0.2) - 0.6), JADE, "tiles")
		y += th + 0.7
	m.tint = GOLD
	m.bar(Vector3(cx, h - 1.2, cz), Vector3(cx, h, cz), 0.16, "gold")
	# Glowing Chinatown red lanterns along the storefront overhang.
	for i in 5:
		m.pt(Vector3(-w * 0.5 - 0.8, 4.1, lerpf(-d * 0.4, d * 0.4, i / 4.0)), 0.30, Color(1.0, 0.30, 0.15), 8.0)

## Old Chocolate Works Square: terraced 19th-century red-brick factory blocks & French-chateau clock tower (34.0 m).
static func chocolate(m: M) -> void:
	var y0 := -4.0 - m.drop
	var brick := Color(0.56, 0.28, 0.21)
	var slate := Color(0.28, 0.31, 0.33)
	# Terraced brick plaza plinth.
	m.tint = Color(0.60, 0.56, 0.52)
	m.prism(M.rect(122, 78), y0, 3.0, "block", "stone")
	# Three classic brick factory buildings framing the central square.
	m.tint = brick
	m.flood = Vector2(0.55, 0.35)
	m.prism(M.rect(36, 72, -40, 0), 3.0, 17.5, "works", "roof")
	m.cornice(M.rect(36, 72, -40, 0), 16.8, 0.8, 0.45)
	m.prism(M.rect(48, 28, 8, 22), 3.0, 15.5, "works", "roof")
	m.prism(M.rect(32, 42, 42, -8), 3.0, 13.5, "works", "roof")
	# French-chateau Clock Tower at the waterfront edge rising to 34.0 m.
	var tx := -16.0
	var tz := -28.0
	m.flood = Vector2(0.85, 0.60)
	m.prism(M.rect(11.0, 11.0, tx, tz), 3.0, 24.5, "brickwall", "stone")
	m.cornice(M.rect(11.0, 11.0, tx, tz), 23.8, 0.8, 0.55)
	m.tint = slate
	m.frustum(M.rect(11.4, 11.4, tx, tz), 24.5, M.rect(5.4, 5.4, tx, tz), 31.8, "slate", "slate")
	m.tint = GOLD
	m.bar(Vector3(tx, 31.8, tz), Vector3(tx, 34.0, tz), 0.18, "gold")
	# Illuminated clock faces on all four sides of the tower.
	for f in 4:
		var a := PI * 0.5 * f
		var n := Vector3(sin(a), 0, -cos(a))
		var r := Vector3(cos(a), 0, sin(a))
		var c := Vector3(tx, 20.5, tz) + n * 5.58
		m.gq(c - r * 1.8 - Vector3.UP * 1.8, c + r * 1.8 - Vector3.UP * 1.8, c + r * 1.8 + Vector3.UP * 1.8, c - r * 1.8 + Vector3.UP * 1.8, n, Color(1.0, 0.90, 0.70), 1.6)
	# Vintage steel rooftop illuminated sign (real words, no brand name) facing north toward the bay (-Z).
	if m.lod < 2:
		m.tint = Color(0.22, 0.22, 0.24)
		for sx: float in [-26.0, -14.0, -2.0, 10.0, 22.0]:
			m.bar(Vector3(sx, 15.5, 16.0), Vector3(sx, 22.8, 16.0), 0.32, "steelwork")
		m.text("BAYSIDE SQUARE", Vector3(-2.0, 20.2, 15.5), Vector3(-1, 0, 0), 3.4, 0.28, Vector3(0, 0, -1), WARM, 2.4)

## Crooked block of Lombard Street: Victorian black-iron lamp posts & low brick coping flanking the hairpins.
## The terraced hydrangea beds and brick pavers are already shaded seamlessly by the terrain ground shader.
static func lombard(m: M) -> void:
	var ga: Variant = m.opts.get("ground_at", null)
	var gy := func(x: float, z: float) -> float:
		if ga is Callable:
			return ga.call(x, z)
		return -x * 0.24
	for sg: float in [-1.0, 1.0]:
		for i in 5:
			var xm := -40.0 + i * 20.0
			var z := sg * 8.4
			var y := float(gy.call(xm, z))
			m.tint = Color(0.14, 0.15, 0.16)
			m.flood = Vector2(0.2, 0.2)
			m.lathe(PackedVector2Array([Vector2(0.24, y - 0.6), Vector2(0.22, y + 0.5), Vector2(0.11, y + 0.7), Vector2(0.08, y + 3.6)]), 6, "metal", xm, z)
			m.pt(Vector3(xm, y + 3.85, z), 0.34, WARM, 8.5)
			m.pool(Vector3(xm, y + 0.05, z - sg * 2.2), Vector3(4.5, 0, 0), Vector3(0, 0, 4.5), WARM, 0.35)

## Classic 1986 North Beach neon corner building (19.0 m).
static func north_beach(m: M) -> void:
	var y0 := -3.0 - m.drop
	m.tint = Color(0.84, 0.76, 0.66)
	m.flood = Vector2(0.55, 0.30)
	m.prism(M.rect(23, 21), y0, 4.4, "shop", "stone")
	m.prism(M.rect(22.6, 20.6), 4.4, 18.2, "flats", "roof")
	m.cornice(M.rect(22.6, 20.6), 17.5, 0.9, 0.65)
	m.prism(M.rect(22.6, 20.6), 18.2, 19.0, "stone", "roof")
	# Striped corner cafe awning.
	m.tint = Color(0.68, 0.18, 0.16)
	m.box(Vector3(0, 4.1, -11.4), Vector3(18.0, 0.45, 2.0), "paint")
	# Vintage 1986 neon blade and marquee signs ("JAZZ", "CAFE", "BOOKS") — real words, no real brand names.
	m.sign_box("JAZZ", Vector3(-10.8, 11.4, -12.8), Vector3(0, 0, -1), 1.6, 7.6, Vector3(-1, 0, 0), Color(0.08, 0.05, 0.12), 0.5, NEON_PINK, 3.0, true, true)
	m.sign_box("ESPRESSO", Vector3(1.0, 5.2, -11.6), Vector3(-1, 0, 0), 11.5, 1.6, Vector3(0, 0, -1), Color(0.06, 0.08, 0.12), 0.5, NEON_CYAN, 2.6, false, false)
	m.sign_box("BOOKS", Vector3(11.6, 8.8, -1.5), Vector3(0, 0, 1), 7.8, 1.5, Vector3(1, 0, 0), Color(0.10, 0.06, 0.04), 0.5, WARM, 2.4, false, false)
	m.pool(Vector3(-4, 0.15, -13.5), Vector3(11, 0, 0), Vector3(0, 0, 5), NEON_PINK, 0.55)
	m.pool(Vector3(4, 0.15, -13.5), Vector3(9, 0, 0), Vector3(0, 0, 5), NEON_CYAN, 0.50)

## Castro Theatre: 1922 Spanish Colonial Baroque cream-stucco movie palace + vertical neon blade (26.0 m).
static func castro(m: M) -> void:
	var y0 := -3.0 - m.drop
	var cream := Color(0.91, 0.87, 0.78)
	var tile := Color(0.62, 0.31, 0.20)
	# Auditorium hall behind the facade.
	m.tint = cream
	m.flood = Vector2(0.45, 0.25)
	m.prism(M.rect(31, 46, 0, 3), y0, 16.4, "plaster", "roof")
	# Ornate stepped Baroque front facade on -Z.
	m.flood = Vector2(0.85, 0.60)
	m.prism(M.rect(32.5, 5.0, 0, -21.5), y0, 17.6, "stone", "stone")
	m.prism(M.rect(18.0, 4.2, 0, -21.8), 17.6, 20.6, "stone", "stone")
	m.gable(0, -21.8, 18.0, 4.2, 20.6, 2.6, true, tile, "tiles", "stone")
	# Cathedral arch window high on the front facade.
	m.arch_window(Vector3(0, 9.6, -24.1), Vector3(-1, 0, 0), 5.4, 7.6, WARM, 1.2, 0.4)
	# Grand glowing retro marquee overhanging the sidewalk (-Z).
	m.tint = Color(0.16, 0.15, 0.18)
	m.box(Vector3(0, 5.4, -26.4), Vector3(16.0, 2.2, 4.4), "metal")
	m.gq(Vector3(-7.6, 4.6, -28.65), Vector3(7.6, 4.6, -28.65), Vector3(7.6, 6.2, -28.65), Vector3(-7.6, 6.2, -28.65), Vector3(0, 0, -1), Color(1.0, 0.94, 0.82), 1.8)
	m.gq(Vector3(-7.2, 4.25, -28.2), Vector3(7.2, 4.25, -28.2), Vector3(7.2, 4.25, -24.2), Vector3(-7.2, 4.25, -24.2), Vector3.DOWN, WARM, 2.4)
	if m.lod < 2:
		m.text("TONIGHT 1986", Vector3(0, 5.4, -28.75), Vector3(-1, 0, 0), 0.9, 0.09, Vector3(0, 0, -1), NEON_RED, 2.2)
	# Iconic towering vertical neon blade sign rising to 26.0 m ("CASTRO").
	m.sign_box("CASTRO", Vector3(0, 17.2, -26.8), Vector3(0, 0, -1), 2.3, 17.4, Vector3(-1, 0, 0), Color(0.12, 0.04, 0.06), 0.7, NEON_RED, 3.6, true, true, 0.55)
	m.pt(Vector3(0, 26.0, -26.8), 0.65, GOLD, 12.0)
	m.pool(Vector3(0, 0.15, -27.5), Vector3(12, 0, 0), Vector3(0, 0, 7), WARM, 0.95)
