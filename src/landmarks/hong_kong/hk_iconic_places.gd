extends RefCounted
## Iconic Hong Kong Hilltop, Waterfront, and Neon Canyon Landmarks:
## - Peak Tower (Terry Farrell's upturned wok-shaped Sky Terrace 428 perched on Victoria Peak!)
## - Tsim Sha Tsui Clock Tower (44m red-brick & granite Edwardian harbourfront landmark!)
## - Overhanging vertical Cantonese neon street sign gantries across Wan Chai & Causeway Bay!
const M := preload("res://src/landmarks/hong_kong/hk_mesh.gd")

const RED_BRICK := Color(0.64, 0.24, 0.18)
const GRANITE_W := Color(0.84, 0.81, 0.76)
const PEAK_RED := Color(0.56, 0.24, 0.20)
const PEAK_SILVER := Color(0.80, 0.82, 0.86)
const IRON_DARK := Color(0.18, 0.20, 0.24)
const WARM_AMBER := Color(1.00, 0.82, 0.44)
const NEON_MAGENTA := Color(1.00, 0.16, 0.56)
const NEON_CYAN := Color(0.14, 0.92, 1.00)
const NEON_GOLD := Color(1.00, 0.78, 0.18)
const NEON_RED := Color(1.00, 0.24, 0.14)
const NEON_JADE := Color(0.18, 1.00, 0.56)
const NEON_VIOLET := Color(0.76, 0.30, 1.00)
const NEON_CREAM := Color(1.00, 0.94, 0.78)

# ===================================================================== 1. PEAK TOWER (Victoria Peak Overlook!)
static func peak_tower(m: M) -> void:
	# Extra deep foundation for Victoria Peak's steep mountain ridge!
	var lo := -12.0 - m.drop
	# Recessed sculptural red-granite & warm-lit glass base podium
	m.tint = PEAK_RED
	m.flood = Vector2(0.55, 0.95)
	m.prism(M.rect(42.0, 22.0), lo, 14.0, "granite", "roof")
	m.tint = Color(0.82, 0.84, 0.86)
	m.flood = Vector2(0.75, 1.15)
	m.prism(M.rect(36.0, 19.0), 14.0, 21.0, "peak_glass", "roof")

	# Iconic curved upturned WOK / CRESCENT BOWL upper structure (68m wide x 25m deep, rising gracefully at both ends!)
	# Built as a smooth loft of cross-sectional ribs along X from -34m to +34m!
	var segs := 14 if m.lod < 2 else 8
	var half_w := 34.0
	var half_d := 12.5
	var rings := []
	for i in segs + 1:
		var u := -1.0 + 2.0 * float(i) / segs       # -1 .. +1 across width
		var x := u * half_w
		var curve := u * u                          # 0 at centre, 1 at tips -> dramatic upturned wok crescent!
		var y_bot := 18.0 + curve * 10.5
		var y_top := 28.5 + curve * 9.5
		var d_bot := half_d * (0.76 - curve * 0.10)
		var d_top := half_d * (1.00 + curve * 0.06)
		rings.append(PackedVector3Array([
			Vector3(x, y_bot, -d_bot), Vector3(x, y_bot, d_bot),
			Vector3(x, y_top,  d_top), Vector3(x, y_top, -d_top),
		]))

	# Loft along X by emitting the 4 faces of each rib segment cleanly
	m.tint = PEAK_SILVER
	m.flood = Vector2(0.65, 1.35)
	for i in segs:
		var r0: PackedVector3Array = rings[i]
		var r1: PackedVector3Array = rings[i + 1]
		# North viewing glass face (-Z, looking straight down over Central & Victoria Harbour!)
		m.tint = Color(0.88, 0.90, 0.94)
		m.bq(r0[0], r1[0], r1[3], r0[3], Vector3(0, 0, -1), "peak_glass")
		# South face (+Z)
		m.bq(r1[1], r0[1], r0[2], r1[2], Vector3(0, 0, 1), "peak_glass")
		# Underside belly of the wok (warm illuminated metallic curve!)
		m.tint = PEAK_SILVER
		m.bq(r0[1], r1[1], r1[0], r0[0], Vector3(0, -1, 0), "silver_steel")
		# Sky Terrace 428 viewing roof deck
		m.tint = Color(0.30, 0.30, 0.34)
		m.bq(r0[3], r1[3], r1[2], r0[2], Vector3(0, 1, 0), "stone")
		# Glowing warm-amber Sky Terrace rim lights along both upper edges (visible from Central & TST!)
		m.gbar(r0[3] + Vector3(0, 0.6, -0.3), r1[3] + Vector3(0, 0.6, -0.3), 0.75, WARM_AMBER, 3.8, 0.0)
		m.gbar(r0[2] + Vector3(0, 0.6,  0.3), r1[2] + Vector3(0, 0.6,  0.3), 0.75, WARM_AMBER, 3.8, 0.0)
		m.gbar(r0[0] + Vector3(0, -0.3, -0.3), r1[0] + Vector3(0, -0.3, -0.3), 0.55, NEON_GOLD, 2.8, 0.0)

	# End caps of the wok tips
	for end_i in [0, segs]:
		var r: PackedVector3Array = rings[end_i]
		var nx := -1.0 if end_i == 0 else 1.0
		m.tint = PEAK_SILVER
		m.bq(r[0], r[1], r[2], r[3], Vector3(nx, 0, 0), "silver_steel")
		m.gbar(r[3] + Vector3(nx * 0.3, 0.5, 0), r[2] + Vector3(nx * 0.3, 0.5, 0), 0.80, WARM_AMBER, 3.6, 0.0)

	# Structural diagonal support struts cradling the upturned wok
	m.tint = PEAK_RED
	for sx: float in [-22.0, 22.0]:
		for sz: float in [-8.5, 8.5]:
			m.bar(Vector3(sx * 0.65, 6.0, sz), Vector3(sx, 22.5, sz), 1.4, "steel")

	# Warm hilltop glow beacon visible from down in Victoria Harbour!
	m.pt(Vector3(0.0, 32.0, 0.0), 4.0, WARM_AMBER, 11.5)
	m.beacon(Vector3(-33.0, 39.0, 0.0), 0.8)
	m.beacon(Vector3( 33.0, 39.0, 0.0), 0.8)


# ===================================================================== 2. TSIM SHA TSUI CLOCK TOWER (44 m)
static func tst_clock_tower(m: M) -> void:
	var lo := -2.5 - m.drop
	# Granite base plinth
	m.tint = GRANITE_W
	m.flood = Vector2(0.55, 0.90)
	m.prism(M.rect(8.4, 8.4), lo, 6.0, "granite", "granite")

	# Red-brick Edwardian shaft with white-granite corner quoins
	m.tint = RED_BRICK
	m.flood = Vector2(0.45, 0.95)
	m.prism(M.rect(7.2, 7.2), 6.0, 27.5, "red_brick", "granite")
	if m.lod < 2:
		m.tint = GRANITE_W
		for sx: float in [-3.55, 3.55]:
			for sz: float in [-3.55, 3.55]:
				m.bar(Vector3(sx, 6.0, sz), Vector3(sx, 27.5, sz), 0.65, "granite")

	# White granite clock stage & balcony cornice (y = 27.5..35.5 m)
	m.tint = GRANITE_W
	m.flood = Vector2(0.85, 1.35)
	m.prism(M.rect(8.2, 8.2), 27.0, 28.4, "granite", "granite")
	m.prism(M.rect(7.0, 7.0), 28.4, 35.2, "granite", "granite")

	# Four glowing warm-amber illuminated clock dials + hands!
	for side in 4:
		var ang := side * PI * 0.5
		var n := Vector3(sin(ang), 0.0, -cos(ang))
		var r := Vector3(cos(ang), 0.0, sin(ang))
		var c := n * 3.65 + Vector3(0.0, 31.8, 0.0)
		m.gdisc(c, n, 1.75, 16 if m.lod < 2 else 8, WARM_AMBER, 3.2, 4.8)
		if m.lod < 2:
			m.gline(c + n * 0.08, c + n * 0.08 + Vector3.UP * 1.25 + r * 0.35, 0.16, n, Color(0.10, 0.08, 0.06), 1.0, 4.8)
			m.gline(c + n * 0.08, c + n * 0.08 + r * 0.95 - Vector3.UP * 0.25, 0.18, n, Color(0.10, 0.08, 0.06), 1.0, 4.8)

	# Octagonal granite cupola turret + lightning rod spire to 44 m
	m.tint = GRANITE_W
	m.prism(M.ngon(8, 2.8, 0.0, 0.0, 0.5), 35.2, 39.5, "clock_win", "granite")
	m.frustum(M.ngon(8, 2.7, 0.0, 0.0, 0.5), 39.5, M.ngon(8, 0.25, 0.0, 0.0, 0.5), 42.2, "granite", "granite")
	m.tint = PEAK_SILVER
	m.bar(Vector3(0, 42.0, 0), Vector3(0, 44.5, 0), 0.22, "silver_steel")
	m.pt(Vector3(0.0, 38.0, 0.0), 2.4, WARM_AMBER, 9.0)


# ===================================================================== 3. OVERHANGING VERTICAL CANTONESE NEON SIGNS
## Builds a dense Wong Kar-wai 1986 Hong Kong street canyon of overhanging neon signboards projecting across the road!
## Local -Z runs along the street; signs cantilever inward from +/-X buildings at safe drivable clearance (y = 6.5..18 m)!
static func neon_canyon_wanchai(m: M) -> void:
	# Lockhart Road (Wan Chai): dense 160m neon corridor projecting from both sides!
	var specs := [
		# [z_along, side (-1 left / +1 right), mount_x, overhang, y_bot, height, style_vertical, chars, eng, frame_col, text_col]
		[-70.0, -1, 10.5, 6.2,  6.8,  8.5, true,  "香港酒樓", "JADE",   NEON_MAGENTA, NEON_GOLD],
		[-62.0,  1, 10.5, 5.8,  8.2,  3.2, false, "金龍大押", "PAWN",   NEON_GOLD,    NEON_RED],
		[-50.0, -1, 10.5, 6.8,  7.5,  9.2, true,  "夜王酒家", "CLUB",   NEON_CYAN,    NEON_MAGENTA],
		[-40.0,  1, 10.5, 6.5,  6.8,  8.8, true,  "海星大樓", "HOTEL",  NEON_JADE,    NEON_GOLD],
		[-28.0, -1, 10.5, 7.2,  9.0,  3.4, false, "玉龍茶樓", "CAFE",   NEON_RED,     NEON_CREAM],
		[-18.0,  1, 10.5, 6.2,  7.0,  9.5, true,  "金宮夜酒", "BAR",    NEON_MAGENTA, NEON_CYAN],
		[ -6.0, -1, 10.5, 6.6,  6.8,  8.6, true,  "大港茶樓", "TEA",    NEON_GOLD,    NEON_JADE],
		[  6.0,  1, 10.5, 7.0,  8.6,  3.5, false, "星海酒家", "SEAFOOD",NEON_CYAN,    NEON_CREAM],
		[ 18.0, -1, 10.5, 6.4,  7.2,  9.0, true,  "金龍大押", "PAWN",   NEON_RED,     NEON_GOLD],
		[ 30.0,  1, 10.5, 6.6,  6.8,  8.8, true,  "玉宮夜星", "LOUNGE", NEON_VIOLET,  NEON_CYAN],
		[ 44.0, -1, 10.5, 6.8,  8.0,  3.4, false, "香港茶樓", "DIMSUM", NEON_JADE,    NEON_GOLD],
		[ 56.0,  1, 10.5, 6.2,  7.0,  9.2, true,  "大王酒樓", "PALACE", NEON_MAGENTA, NEON_CREAM],
		[ 70.0, -1, 10.5, 6.5,  7.4,  8.6, true,  "金星大押", "CINEMA", NEON_GOLD,    NEON_RED],
	]
	_emit_neon_corridor(m, specs)

static func neon_canyon_cwb(m: M) -> void:
	# Hennessy Road / Causeway Bay: grand wider boulevard neon signs & twin overhanging vertical towers!
	var specs := [
		[-65.0, -1, 13.0, 7.2,  7.2, 10.2, true,  "金龍大樓", "PLAZA",  NEON_CYAN,    NEON_GOLD],
		[-52.0,  1, 13.0, 7.5,  8.5,  3.6, false, "香港酒家", "CLUB86", NEON_MAGENTA, NEON_CREAM],
		[-38.0, -1, 13.0, 6.8,  7.0,  9.6, true,  "玉星夜宮", "HOTEL",  NEON_GOLD,    NEON_RED],
		[-22.0,  1, 13.0, 7.4,  7.4, 10.0, true,  "海王酒樓", "BAR",    NEON_JADE,    NEON_CYAN],
		[ -6.0, -1, 13.0, 7.8,  9.2,  3.8, false, "大金茶樓", "CAFE",   NEON_RED,     NEON_GOLD],
		[ 10.0,  1, 13.0, 7.0,  7.0,  9.8, true,  "港星大押", "PAWN",   NEON_VIOLET,  NEON_MAGENTA],
		[ 26.0, -1, 13.0, 7.2,  7.6,  9.4, true,  "金宮夜酒", "JAZZ",   NEON_MAGENTA, NEON_GOLD],
		[ 44.0,  1, 13.0, 7.6,  8.6,  3.6, false, "玉海大樓", "ARCADE", NEON_CYAN,    NEON_CREAM],
		[ 62.0, -1, 13.0, 7.0,  7.2, 10.0, true,  "星龍酒家", "CINEMA", NEON_GOLD,    NEON_JADE],
	]
	_emit_neon_corridor(m, specs)

static func _emit_neon_corridor(m: M, specs: Array) -> void:
	for idx in specs.size():
		var sp: Array = specs[idx]
		var z: float = sp[0]
		var side: float = float(sp[1])          # -1 mounts on -X wall projecting toward +X; +1 mounts on +X wall projecting toward -X
		var mx: float = side * float(sp[2])     # building facade mount X
		var reach: float = sp[3]                # projection out over the street!
		var y0: float = sp[4]
		var h: float = sp[5]
		var vertical: bool = sp[6]
		var chars: String = sp[7]
		var eng: String = sp[8]
		var fcol: Color = sp[9]
		var tcol: Color = sp[10]

		var tip_x := mx - side * reach
		var sign_w := 2.4 if vertical else minf(reach - 0.8, 5.8)
		var x_outer := tip_x
		var x_inner := tip_x + side * sign_w
		var x_lo := minf(x_outer, x_inner)
		var x_hi := maxf(x_outer, x_inner)
		var xc := (x_lo + x_hi) * 0.5
		var yc := y0 + h * 0.5
		var thick := 0.36

		# Dark-iron cantilever mounting frame & diagonal tension rods back to the building facade!
		m.tint = IRON_DARK
		m.bar(Vector3(mx, y0 + 0.4, z), Vector3(x_outer, y0 + 0.4, z), 0.22, "dark_steel")
		m.bar(Vector3(mx, y0 + h - 0.4, z), Vector3(x_outer, y0 + h - 0.4, z), 0.22, "dark_steel")
		if m.lod < 2:
			m.bar(Vector3(mx, y0 + h + 1.8, z), Vector3(x_outer, y0 + h - 0.3, z), 0.14, "dark_steel")
			m.bar(Vector3(mx, y0 - 1.2, z), Vector3(x_inner, y0 + 0.4, z), 0.14, "dark_steel")

		# Dark lacquered metal signboard cabinet (faces both directions along the street: -Z and +Z!)
		m.tint = Color(0.08, 0.09, 0.12)
		m.box(Vector3(xc, yc, z), Vector3(sign_w, h, thick), "dark_steel", true)

		# Double-sided glowing neon border frame + crisp Cantonese characters + English sub-label!
		var mode := 4.8
		for nz_s: float in [-1.0, 1.0]:
			var n := Vector3(0.0, 0.0, nz_s)
			var right := Vector3(nz_s, 0.0, 0.0)
			var zf := z + nz_s * (thick * 0.5 + 0.06)
			# Outer glowing neon tube frame
			var bl := Vector3(x_lo + 0.12, y0 + 0.12, zf)
			var br := Vector3(x_hi - 0.12, y0 + 0.12, zf)
			var tr := Vector3(x_hi - 0.12, y0 + h - 0.12, zf)
			var tl := Vector3(x_lo + 0.12, y0 + h - 0.12, zf)
			m.gline(bl, br, 0.16, n, fcol, 3.8, mode, idx * 0.13)
			m.gline(br, tr, 0.16, n, fcol, 3.8, mode, idx * 0.13)
			m.gline(tr, tl, 0.16, n, fcol, 3.8, mode, idx * 0.13)
			m.gline(tl, bl, 0.16, n, fcol, 3.8, mode, idx * 0.13)
			# Subtle backlit colour wash on the panel face
			m.gq(bl, br, tr, tl, n, fcol * 0.24, 1.4, mode, idx * 0.13)

			if vertical:
				var c_sz := minf(sign_w * 0.66, (h - 1.6) / maxf(float(chars.length()), 1.0) * 0.82)
				var step_y := (h - 1.5) / maxf(float(chars.length()), 1.0)
				m.hanzi_column(chars, Vector3(xc, y0 + h - 0.45, zf + nz_s * 0.04), right, c_sz, step_y, 0.14, n, tcol, 4.4, mode)
				if m.lod == 0:
					m.text(eng, Vector3(xc, y0 + 0.65, zf + nz_s * 0.04), right, 0.52, 0.09, n, fcol, 4.0, mode)
			else:
				# Horizontal overhanging Hong Kong signboard: Hanzi row + crisp English word below!
				var c_sz := minf(h * 0.46, (sign_w - 0.8) / maxf(float(chars.length()), 1.0) * 0.84)
				var step_x := (sign_w - 0.7) / maxf(float(chars.length()), 1.0)
				var start_x := xc - right.x * step_x * (chars.length() - 1) * 0.5
				for ci in chars.length():
					var cx_i := start_x + right.x * ci * step_x
					m.hanzi_column(chars[ci], Vector3(cx_i, y0 + h - 0.35, zf + nz_s * 0.04), right, c_sz, c_sz, 0.13, n, tcol, 4.4, mode)
				if m.lod == 0:
					m.text(eng, Vector3(xc, y0 + 0.68, zf + nz_s * 0.04), right, 0.62, 0.10, n, fcol, 4.0, mode)

		# Subtle neon reflection pool on wet asphalt below (kept gentle so cars stay crisp)
		m.pool(Vector3(xc, 0.03, z), Vector3(4.5, 0.0, 0.0), Vector3(0.0, 0.0, 4.5), fcol, 0.26)
