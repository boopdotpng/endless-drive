extends RefCounted
## One Times Square and the sign kit around it, about 1986. Every name is invented.
## Parts hang on a wall: origin on the wall plane at pavement level (marquees, blades) or at the panel's bottom centre
## (spectaculars). +Z points away from the wall, +X to the viewer's right.
const M := preload("res://src/landmarks/nyc/lm_mesh.gd")
const RED := Color(1.0, 0.07, 0.04)
const PINK := Color(1.0, 0.10, 0.45)
const AMBER := Color(1.0, 0.50, 0.08)
const GOLD := Color(1.0, 0.72, 0.22)
const GREEN := Color(0.12, 1.0, 0.35)
const BLUE := Color(0.10, 0.38, 1.0)
const CYAN := Color(0.10, 0.85, 1.0)
const WHITE := Color(1.0, 0.95, 0.86)

## id: [kind, args...]. Spectaculars list width and height so that a placer can fit them.
const PARTS := {
	"ts_marquee_admiral": ["marquee", 14.0, 4.8, "ADMIRAL", ["MIDNIGHT INTERCHANGE", "PLUS  THE LONG LOT"], RED, GOLD, 13.0],
	"ts_marquee_paloma": ["marquee", 12.0, 4.4, "PALOMA", ["RETURN OF THE", "NIGHT PARADE"], PINK, CYAN, 12.0],
	"ts_marquee_regal": ["marquee", 16.0, 5.0, "ROXBURY", ["THREE BIG HITS", "FISTS OF THUNDER ROAD"], AMBER, RED, 15.0],
	"ts_marquee_star": ["marquee", 11.0, 4.2, "STARLITE", ["ALL SEATS $2.50", "OPEN ALL NIGHT"], BLUE, GOLD, 13.0],
	"ts_blade_peep": ["blade", 11.0, "ARCADE", GREEN, PINK],
	"ts_blade_hotel": ["blade", 16.0, "HOTEL", RED, WHITE],
	"ts_blade_dance": ["blade", 14.0, "BALLROOM", PINK, AMBER],
	"ts_blade_steak": ["blade", 10.0, "STEAKS", AMBER, RED],
	"ts_cola": ["cola", 18.0, 13.0],
	"ts_stereo": ["stereo", 20.0, 12.0],
	"ts_coffee": ["coffee", 12.0, 16.0],
	"ts_film": ["film", 22.0, 10.0],
	"ts_airline": ["airline", 24.0, 9.0],
	"ts_whisky": ["whisky", 10.0, 17.0],
	"ts_painted": ["painted", 16.0, 9.0],
}

static func part(m: M, id: String) -> void:
	var a: Array = PARTS[id]
	match a[0]:
		"marquee":
			marquee(m, a[1], a[2], a[3], a[4], a[5], a[6])
			blade(m, Vector3(-float(a[1]) * 0.5 + 1.0, float(a[2]) + 3.6, 0), a[7], a[3], a[5], a[6])
		"blade": blade(m, Vector3(0, 6.0, 0), a[1], a[2], a[3], a[4])
		"cola": _cola(m, a[1], a[2])
		"stereo": _stereo(m, a[1], a[2])
		"coffee": _coffee(m, a[1], a[2])
		"film": _film(m, a[1], a[2])
		"airline": _airline(m, a[1], a[2])
		"whisky": _whisky(m, a[1], a[2])
		"painted": _painted(m, a[1], a[2])

const Z := Vector3(0, 0, 1)

## Row of lamps. Far levels draw one long quad instead.
static func bulbs(m: M, a: Vector3, b: Vector3, step: float, col: Color, n: Vector3, mode := 3.0, e := 9.0) -> void:
	var l := a.distance_to(b)
	if m.lod == 0:
		var k := maxi(roundi(l / step), 1)
		for i in k:
			m.pt(a.lerp(b, (i + 0.5) / k), 0.075, col, e, mode, fposmod(i / 24.0, 0.98))
	elif m.lod == 1:
		m.gline(a, b, 0.12, n, col, 1.8)

static func frame(m: M, w: float, h: float, col: Color, e := 5.0, y := 0.0, z := 0.3, t := 0.14) -> void:
	var c := [Vector3(-w / 2, y, z), Vector3(w / 2, y, z), Vector3(w / 2, y + h, z), Vector3(-w / 2, y + h, z)]
	for i in 4:
		m.gline(c[i], c[(i + 1) % 4], t if m.lod < 2 else t * 2.0, Z, col, e)

static func board(m: M, w: float, h: float, col: Color, legs := true) -> void:
	m.tint = col
	m.flood = Vector2(0.10, 0.10)
	m.box(Vector3(0, h / 2, 0), Vector3(w, h, 0.5), "metal", true)
	m.tint = Color(0.10, 0.10, 0.11)
	if legs and m.lod == 0:
		for i in 5:
			var x := (i / 4.0 - 0.5) * (w - 1.0)
			m.bar(Vector3(x, 0.2, -0.3), Vector3(x, 0.2, -2.2), 0.14)
			m.bar(Vector3(x, h - 0.5, -0.3), Vector3(x, h * 0.4, -2.2), 0.14)

static func marquee(m: M, w: float, y: float, name: String, lines: Array, neon: Color, trim: Color) -> void:
	var d := 4.6
	var h := 3.0
	m.tint = Color(0.14, 0.10, 0.10)
	m.flood = Vector2(0.2, 0.2)
	m.prism(PackedVector2Array([Vector2(-w / 2, 0), Vector2(-w / 2 + 0.7, d), Vector2(w / 2 - 0.7, d), Vector2(w / 2, 0)]), y, y + h, "metal", "roof")
	# Milk-glass letter boards on three sides.
	var b := Color(1.0, 0.93, 0.78)
	var fw := w - 2.0
	m.gq(Vector3(-fw / 2, y + 0.45, d + 0.04), Vector3(fw / 2, y + 0.45, d + 0.04), Vector3(fw / 2, y + 2.55, d + 0.04), Vector3(-fw / 2, y + 2.55, d + 0.04), Z, b, 0.9)
	for s: float in [-1.0, 1.0]:
		var p0 := Vector3(s * (w / 2 + 0.02), y + 0.45, 0.4)
		var p1 := Vector3(s * (w / 2 - 0.62), y + 0.45, d - 0.3)
		m.gq(p0, p1, p1 + Vector3(0, 2.1, 0), p0 + Vector3(0, 2.1, 0), Vector3(s, 0, 0.15).normalized(), b, 0.9)
	m.gq(Vector3(-w / 2 + 0.1, y - 0.02, 0.1), Vector3(w / 2 - 0.1, y - 0.02, 0.1), Vector3(w / 2 - 0.8, y - 0.02, d - 0.1), Vector3(-w / 2 + 0.8, y - 0.02, d - 0.1), Vector3.DOWN, Color(1.0, 0.60, 0.28), 0.6)
	if m.lod < 2:
		m.tint = Color(0.03, 0.02, 0.02)
		m.flood = Vector2.ZERO
		for i in lines.size():
			var size := minf(0.78, 0.78 * (fw - 0.6) / M.text_width(lines[i], 0.78))
			m.text_c(lines[i], Vector3(0, y + 1.55 - i * 1.0, d + 0.14), Vector3.RIGHT, size, 0.12, Z, Color.BLACK, 0.0, "solid")
			if m.lod < 2:
				for s: float in [-1.0, 1.0]:
					var n := Vector3(s, 0, 0.15).normalized()
					var r := Vector3.UP.cross(n)
					var sz := minf(0.6, 0.6 * 3.4 / M.text_width(lines[i], 0.6))
					m.text_c(lines[i], Vector3(s * (w / 2 - 0.27), y + 1.6 - i * 1.0, d / 2) + n * 0.10, r, sz, 0.09, n, Color.BLACK, 0.0, "solid")
	# Running lamps on both edges and under the canopy.
	for yy: float in [y + 0.2, y + h - 0.2]:
		bulbs(m, Vector3(-w / 2 + 0.7, yy, d + 0.08), Vector3(w / 2 - 0.7, yy, d + 0.08), 0.34, GOLD, Z)
		for s: float in [-1.0, 1.0]:
			bulbs(m, Vector3(s * w / 2, yy, 0.1), Vector3(s * (w / 2 - 0.7), yy, d), 0.34, GOLD, Vector3(s, 0, 0))
	if m.lod == 0:
		for i in 6:
			for j in 3:
				m.pt(Vector3((i - 2.5) * (w - 2) / 6, y - 0.1, 0.9 + j * 1.4), 0.09, GOLD, 8.0)
		# Glazed doors and poster cases below.
		m.gq(Vector3(-w * 0.28, 0.1, 0.06), Vector3(w * 0.28, 0.1, 0.06), Vector3(w * 0.28, 3.2, 0.06), Vector3(-w * 0.28, 3.2, 0.06), Z, Color(1.0, 0.72, 0.42), 1.0)
		for i in 5:
			m.box(Vector3((i / 4.0 - 0.5) * w * 0.56, 1.6, 0.1), Vector3(0.12, 3.2, 0.12), "metal")
		for s: float in [-1.0, 1.0]:
			m.gq(Vector3(s * w * 0.39 - 0.6, 0.9, 0.08), Vector3(s * w * 0.39 + 0.6, 0.9, 0.08), Vector3(s * w * 0.39 + 0.6, 2.9, 0.08), Vector3(s * w * 0.39 - 0.6, 2.9, 0.08), Z, Color(0.9, 0.45, 0.35) if s > 0 else Color(0.35, 0.5, 0.9), 0.8)
	# House name in neon on the crown of the canopy.
	var size := minf(1.7, 1.7 * (w * 0.62) / M.text_width(name, 1.7))
	m.tint = Color(0.10, 0.06, 0.07)
	m.box(Vector3(0, y + h + 1.2, d - 0.5), Vector3(w * 0.74, 2.4, 0.3), "metal")
	m.text_c(name, Vector3(0, y + h + 0.45, d - 0.25), Vector3.RIGHT, size, 0.16, Z, neon, 6.0)
	m.text_c(name, Vector3(0, y + h + 0.45, d - 0.22), Vector3.RIGHT, size, 0.05, Z, Color(1, 0.9, 0.85), 5.0)
	m.xf = m.xf * Transform3D(Basis(), Vector3(0, y + h, d - 0.32))
	frame(m, w * 0.74, 2.4, trim, 4.5, 0.0, 0.06, 0.09)
	m.xf = m.xf * Transform3D(Basis(), Vector3(0, -(y + h), -(d - 0.32)))

## Upright sign standing off the wall, both sides lettered top to bottom.
static func blade(m: M, o: Vector3, h: float, name: String, neon: Color, trim: Color) -> void:
	var w := 2.5
	m.tint = Color(0.09, 0.06, 0.08)
	m.flood = Vector2(0.15, 0.15)
	m.box(o + Vector3(0, h / 2, 0.6 + w / 2), Vector3(0.55, h, w), "metal", true)
	var step := (h - 1.2) / name.length()
	var size := minf(step * 0.78, 1.7)
	for s: float in [-1.0, 1.0]:
		var n := Vector3(s, 0, 0)
		var r := Vector3.UP.cross(n)
		var f := o + Vector3(s * 0.30, 0, 0.6 + w / 2)
		if m.lod < 2:
			for i in name.length():
				m.text_c(name[i], f + Vector3(0, h - 0.6 - (i + 1) * step + (step - size) / 2, 0), r, size, 0.20, n, neon, 6.0)
		else:
			m.gq(f + r * 0.6 + Vector3(0, 0.6, 0), f - r * 0.6 + Vector3(0, 0.6, 0), f - r * 0.6 + Vector3(0, h - 0.6, 0), f + r * 0.6 + Vector3(0, h - 0.6, 0), n, neon, 2.0)
		for q: float in [-1.0, 1.0]:
			var e := f + r * q * (w / 2 - 0.16)
			m.gline(e + Vector3(0, 0.2, 0), e + Vector3(0, h - 0.2, 0), 0.10, n, trim, 5.0)
			bulbs(m, e + Vector3(0, 0.3, 0) - r * q * 0.25, e + Vector3(0, h - 0.3, 0) - r * q * 0.25, 0.42, GOLD, n)
	# Bulb-studded finial.
	bulbs(m, o + Vector3(0, h + 0.15, 0.6), o + Vector3(0, h + 0.15, 0.6 + w), 0.3, GOLD, Vector3.UP)

static func disc(m: M, c: Vector3, r: float, col: Color, e: float, mode := 0.0, ph := 0.0, n := 18) -> void:
	for i in n:
		var a := TAU * i / n
		var b := TAU * (i + 1) / n
		m.gq(c, c + Vector3(cos(a), sin(a), 0) * r, c + Vector3(cos(b), sin(b), 0) * r, c, Z, col, e, mode, ph)

static func circle(m: M, c: Vector3, r: float, w: float, col: Color, e: float, mode := 0.0, ph := 0.0, n := 20) -> void:
	for i in n:
		m.gline(c + Vector3(cos(TAU * i / n), sin(TAU * i / n), 0) * r, c + Vector3(cos(TAU * (i + 1) / n), sin(TAU * (i + 1) / n), 0) * r, w, Z, col, e, mode, ph)

static func _cola(m: M, w: float, h: float) -> void:
	board(m, w, h, Color(0.42, 0.03, 0.03))
	# Bottle cap sunburst that opens in rings, script beneath.
	var c := Vector3(0, h * 0.63, 0.3)
	disc(m, c, 2.1, Color(1.0, 0.10, 0.05), 2.4)
	for r in 3:
		for i in 24 if m.lod == 0 else 12:
			var a := TAU * i / (24 if m.lod == 0 else 12)
			var d := Vector3(cos(a), sin(a), 0)
			m.gline(c + d * (2.4 + r * 0.95), c + d * (3.2 + r * 0.95), 0.13, Z, [WHITE, GOLD, RED][r], 5.0, 3.0, 1.0 - r / 3.0)
	m.text_c("HALCYON", Vector3(0, 1.9, 0.32), Vector3.RIGHT, 2.3, 0.34, Z, WHITE, 5.0)
	m.text_c("COLA", c + Vector3(0, -0.62, 0.06), Vector3.RIGHT, 1.25, 0.20, Z, WHITE, 6.0)
	m.text_c("COOL ALL NIGHT", Vector3(0, 0.6, 0.32), Vector3.RIGHT, 0.75, 0.10, Z, GOLD, 5.0, "tube", 4.0)
	frame(m, w - 0.5, h - 0.5, RED, 5.0, 0.25)
	bulbs(m, Vector3(-w / 2 + 0.6, h - 0.6, 0.35), Vector3(w / 2 - 0.6, h - 0.6, 0.35), 0.5, GOLD, Z)
	bulbs(m, Vector3(-w / 2 + 0.6, 0.55, 0.35), Vector3(w / 2 - 0.6, 0.55, 0.35), 0.5, GOLD, Z)

static func _stereo(m: M, w: float, h: float) -> void:
	board(m, w, h, Color(0.03, 0.04, 0.09))
	m.text_c("NOVATONE", Vector3(0, h - 3.4, 0.3), Vector3.RIGHT, 2.5, 0.36, Z, CYAN, 5.0)
	m.text_c("HI-FI  STEREO  VIDEO", Vector3(0, h - 5.0, 0.3), Vector3.RIGHT, 0.9, 0.13, Z, PINK, 5.0)
	# Bar meters that climb.
	var n := 16
	for i in n:
		var k := 3 + int(absf(sin(i * 1.7)) * 5.0)
		for j in k:
			var x := (i - (n - 1) / 2.0) * (w - 2.4) / n
			m.gq(Vector3(x - 0.42, 0.8 + j * 0.62, 0.3), Vector3(x + 0.42, 0.8 + j * 0.62, 0.3), Vector3(x + 0.42, 1.2 + j * 0.62, 0.3), Vector3(x - 0.42, 1.2 + j * 0.62, 0.3), Z,
				GREEN if j < 4 else (AMBER if j < 6 else RED), 2.6, 4.0 if j > 2 else 0.0, i * 0.13 + j * 0.05)
	frame(m, w - 0.5, h - 0.5, BLUE, 5.0, 0.25)

static func _coffee(m: M, w: float, h: float) -> void:
	board(m, w, h, Color(0.16, 0.08, 0.04))
	# A cup with neon steam in three phases.
	m.gq(Vector3(-2.6, 7.6, 0.3), Vector3(2.0, 7.6, 0.3), Vector3(2.6, 11.0, 0.3), Vector3(-3.2, 11.0, 0.3), Z, Color(1.0, 0.92, 0.8), 1.6)
	circle(m, Vector3(3.2, 9.5, 0.32), 1.0, 0.3, Color(1.0, 0.92, 0.8), 2.5, 0.0, 0.0, 12)
	m.gline(Vector3(-4.0, 7.3, 0.3), Vector3(3.6, 7.3, 0.3), 0.3, Z, GOLD, 4.0)
	for i in 3:
		var x := -1.8 + i * 1.5
		var prev := Vector3(x, 11.6, 0.32)
		for j in 7:
			var q := Vector3(x + sin(j * 1.1 + i) * 0.42, 11.6 + (j + 1) * 0.5, 0.32)
			m.gline(prev, q, 0.16, Z, Color(0.75, 0.88, 1.0), 4.0, 3.0, 1.0 - j / 7.0)
			prev = q
	m.text_c("KING", Vector3(0, 4.4, 0.3), Vector3.RIGHT, 2.0, 0.3, Z, RED, 6.0)
	m.text_c("JAVA", Vector3(0, 1.8, 0.3), Vector3.RIGHT, 2.0, 0.3, Z, RED, 6.0)
	m.text_c("FRESH EVERY HOUR", Vector3(0, 0.7, 0.3), Vector3.RIGHT, 0.6, 0.09, Z, GOLD, 5.0)
	frame(m, w - 0.5, h - 0.5, AMBER, 5.0, 0.25)

static func _film(m: M, w: float, h: float) -> void:
	board(m, w, h, Color(0.45, 0.28, 0.02))
	m.gq(Vector3(-w / 2 + 0.6, 1.0, 0.27), Vector3(w / 2 - 0.6, 1.0, 0.27), Vector3(w / 2 - 0.6, h - 1.0, 0.27), Vector3(-w / 2 + 0.6, h - 1.0, 0.27), Z, Color(1.0, 0.62, 0.05), 0.85)
	m.tint = Color(0.35, 0.03, 0.03)
	m.text_c("CHROMA", Vector3(0, h * 0.42, 0.33), Vector3.RIGHT, 3.4, 0.62, Z, RED, 0.0, "solid")
	m.text_c("CHROMA", Vector3(0, h * 0.42, 0.40), Vector3.RIGHT, 3.4, 0.14, Z, RED, 6.0)
	m.text_c("COLOR FILM  -  TRUE AS LIFE", Vector3(0, 1.8, 0.33), Vector3.RIGHT, 0.95, 0.15, Z, WHITE, 4.0)
	for y: float in [0.5, h - 0.5]:
		var n := int(w / 1.1)
		for i in n:
			var x := (i + 0.5 - n / 2.0) * 1.1
			m.gq(Vector3(x - 0.28, y - 0.22, 0.3), Vector3(x + 0.28, y - 0.22, 0.3), Vector3(x + 0.28, y + 0.22, 0.3), Vector3(x - 0.28, y + 0.22, 0.3), Z, WHITE, 2.4, 3.0, i / 6.0)

static func _airline(m: M, w: float, h: float) -> void:
	board(m, w, h, Color(0.03, 0.08, 0.25))
	m.gq(Vector3(-w / 2 + 0.4, 0.4, 0.27), Vector3(w / 2 - 0.4, 0.4, 0.27), Vector3(w / 2 - 0.4, h - 0.4, 0.27), Vector3(-w / 2 + 0.4, h - 0.4, 0.27), Z, Color(0.04, 0.12, 0.5), 0.8)
	for i in 5:
		m.gline(Vector3(-w / 2 + 1, 1.2 + i * 0.5, 0.3), Vector3(w / 2 - 1.5, 4.4 + i * 0.85, 0.3), 0.18, Z, [RED, AMBER, GOLD, PINK, WHITE][i], 3.5, 3.0, i * 0.2)
	m.text_c("AEROLUX", Vector3(-2.0, h - 3.2, 0.34), Vector3.RIGHT, 2.1, 0.32, Z, WHITE, 5.0)
	m.text_c("RIO  PARIS  TOKYO", Vector3(3.6, 0.9, 0.34), Vector3.RIGHT, 1.05, 0.15, Z, GOLD, 4.5, "tube", 4.0)
	frame(m, w - 0.4, h - 0.4, WHITE, 3.0, 0.2)

static func _whisky(m: M, w: float, h: float) -> void:
	board(m, w, h, Color(0.05, 0.12, 0.07))
	# A bottle that glows amber.
	m.gq(Vector3(-1.7, 5.2, 0.3), Vector3(1.7, 5.2, 0.3), Vector3(1.7, 11.0, 0.3), Vector3(-1.7, 11.0, 0.3), Z, AMBER, 1.4)
	m.gq(Vector3(-1.7, 11.0, 0.3), Vector3(1.7, 11.0, 0.3), Vector3(0.55, 12.6, 0.3), Vector3(-0.55, 12.6, 0.3), Z, AMBER, 1.4)
	m.gq(Vector3(-0.55, 12.6, 0.3), Vector3(0.55, 12.6, 0.3), Vector3(0.55, 15.2, 0.3), Vector3(-0.55, 15.2, 0.3), Z, AMBER, 1.2)
	m.gq(Vector3(-1.5, 6.4, 0.34), Vector3(1.5, 6.4, 0.34), Vector3(1.5, 9.4, 0.34), Vector3(-1.5, 9.4, 0.34), Z, WHITE, 1.3)
	m.tint = Color(0.1, 0.05, 0.02)
	m.text_c("12", Vector3(0, 7.2, 0.4), Vector3.RIGHT, 1.4, 0.24, Z, RED, 0.0, "solid")
	m.text_c("CASCADE", Vector3(0, 2.8, 0.32), Vector3.RIGHT, 1.35, 0.2, Z, GOLD, 5.5)
	m.text_c("BLENDED WHISKY", Vector3(0, 1.3, 0.32), Vector3.RIGHT, 0.75, 0.1, Z, GREEN, 5.0)
	frame(m, w - 0.5, h - 0.5, GOLD, 5.0, 0.25)

static func _painted(m: M, w: float, h: float) -> void: ## Hand-painted board under gooseneck lamps.
	board(m, w, h, Color(0.80, 0.74, 0.62))
	m.flood = Vector2(0.7, 1.5)
	m.tint = Color(0.82, 0.76, 0.63)
	m.box(Vector3(0, h / 2, 0.2), Vector3(w - 0.4, h - 0.4, 0.2), "stone")
	m.tint = Color(0.62, 0.10, 0.08)
	m.box(Vector3(0, 1.3, 0.3), Vector3(w - 0.4, 2.2, 0.1), "stone")
	m.text_c("THE LAST FERRY", Vector3(0, h * 0.52, 0.36), Vector3.RIGHT, 1.5, 0.28, Z, RED, 0.0, "solid")
	m.tint = Color(0.10, 0.12, 0.25)
	m.text_c("A NEW MUSICAL", Vector3(0, h * 0.36, 0.36), Vector3.RIGHT, 0.8, 0.14, Z, RED, 0.0, "solid")
	m.tint = Color(0.92, 0.86, 0.70)
	m.text_c("NOW IN ITS THIRD YEAR", Vector3(0, 0.9, 0.4), Vector3.RIGHT, 0.75, 0.13, Z, RED, 0.0, "solid")
	for i in 5:
		var x := (i / 4.0 - 0.5) * (w - 2)
		m.tint = Color(0.08, 0.08, 0.08)
		if m.lod == 0:
			m.bar(Vector3(x, h, 0.2), Vector3(x, h + 0.7, 1.6), 0.08)
		m.pt(Vector3(x, h + 0.6, 1.6), 0.16, GOLD, 10.0)

# ------------------------------------------------------------- buildings
static func tower(m: M) -> void:
	## Trapezoid block, reclad in pale panels in the sixties; the narrow north front carries the signs.
	var p := PackedVector2Array([Vector2(-6.2, -25), Vector2(0.4, -25), Vector2(12, 18), Vector2(-7.2, 18)])
	m.tint = Color(0.78, 0.76, 0.71)
	m.prism(p, -1, 5.2, "shop", "")
	m.prism(p, 5.2, 102.7, "stone")
	m.ribs(p, 20, 102.7, 6.2, 0.35, 0.3)
	# Narrow strips of windows on the long sides.
	for i in [1, 3]:
		var a := p[i]
		var b := p[(i + 1) % 4]
		var n := M.out_normal(p, i)
		for k in 4:
			var u := 0.16 + k * 0.2
			m.wall(a.lerp(b, u) + n * 0.12, a.lerp(b, u + 0.09) + n * 0.12, 20, 98, n, "rock")
	m.cornice(p, 101.6, 1.8, 0.4)
	m.prism(M.scaled(p, 0.6, 0.6), 102.7, 109, "stone")
	# News zipper round all four sides at the third floor.
	var g := M.grow(p, 0.55)
	m.tint = Color(0.07, 0.07, 0.07)
	m.cornice(p, 13.2, 3.2, 0.5, "metal")
	var x := 0.0
	for i in 4:
		var a := g[(i + 1) % 4]
		var b := g[i]
		var n := M.out_normal(g, i)
		var r := Vector3.UP.cross(Vector3(n.x, 0, n.y))
		if (b - a).dot(Vector2(r.x, r.z)) < 0.0:
			var t := a
			a = b
			b = t
		var l := a.distance_to(b)
		m.quad(m.zipper, Vector3(a.x, 13.9, a.y), Vector3(b.x, 13.9, b.y), Vector3(b.x, 15.5, b.y), Vector3(a.x, 15.5, a.y), [Vector3(n.x, 0, n.y)], [Vector2(x, 0), Vector2(x + l, 0), Vector2(x + l, 1), Vector2(x, 1)], [Vector2.ZERO], Color.WHITE)
		x += l
	# North front (-Z), top to bottom: lamp-matrix board, two spectaculars.
	var base := m.xf
	m.xf = base * Transform3D(Basis(Vector3.UP, PI), Vector3(-2.9, 0, -25.4))
	m.tint = Color(0.06, 0.06, 0.07)
	m.box(Vector3(0, 28, 0), Vector3(11.5, 17, 0.8), "metal", true)
	var pal := [RED, GOLD, BLUE, GREEN, PINK, CYAN]
	var nx := 14 if m.lod == 0 else 7
	var ny := 20 if m.lod == 0 else 10
	for i in nx:
		for j in ny:
			var u := (i + 0.5) / nx - 0.5
			var v := (j + 0.5) / ny
			var ring := Vector2(u * 11.0, (v - 0.5) * 16.0).length()
			var c: Color = pal[int(ring * 0.75) % 6]
			var s := Vector2(10.6 / nx, 16.0 / ny) * 0.42
			var o := Vector3(u * 10.6, 20.0 + v * 16.0, 0.45)
			m.gq(o + Vector3(-s.x, -s.y, 0), o + Vector3(s.x, -s.y, 0), o + Vector3(s.x, s.y, 0), o + Vector3(-s.x, s.y, 0), Z, c, 2.4, 3.0, 1.0 - fposmod(ring / 9.0, 1.0))
	m.xf = base * Transform3D(Basis(Vector3.UP, PI), Vector3(-2.9, 39.5, -25.4))
	_whisky(m, 10.0, 17.0)
	m.xf = base * Transform3D(Basis(Vector3.UP, PI), Vector3(-2.9, 59, -25.4))
	_coffee(m, 12.0, 16.0)
	m.xf = base * Transform3D(Basis(Vector3.UP, PI), Vector3(-2.9, 79, -25.3))
	m.tint = Color(0.06, 0.06, 0.07)
	m.box(Vector3(0, 9, 0), Vector3(9, 18, 0.6), "metal", true)
	for i in 5:
		m.text_c("TODAY"[i], Vector3(0, 14.4 - i * 3.3, 0.35), Vector3.RIGHT, 2.5, 0.4, Z, WHITE, 4.0)
	m.xf = base
	# Flagpole with the New Year ball parked at its foot, unlit until midnight; a few lamps mark it.
	m.tint = Color(0.75, 0.75, 0.74)
	m.lathe(PackedVector2Array([Vector2(0.3, 109), Vector2(0.12, 130)]), 5, "metal", 0, 0, false)
	m.lathe(PackedVector2Array([Vector2(0.1, 110), Vector2(0.9, 110.6), Vector2(0.9, 111.4), Vector2(0.1, 112)]), 8, "metal", 0, 0)
	m.beacon(Vector3(0, 130.5, 0), 0.4)

## Low corner block at the north end of the square under a cliff of signs; the hotel tower there came in 1990.
static func duffy(m: M) -> void:
	m.tint = Color(0.50, 0.38, 0.30)
	var p := PackedVector2Array([Vector2(-17, -26), Vector2(10, -26), Vector2(9.5, 33), Vector2(-3, 33), Vector2(-8, 14), Vector2(-12, -17)])
	m.prism(p, -1, 5, "shop", "")
	m.prism(p, 5, 17, "office30")
	m.cornice(p, 16.4, 1.2, 0.7)
	var base := m.xf
	m.tint = Color(0.12, 0.12, 0.13)
	if m.lod < 2:
		for x: float in [-5.0, 0.0, 6.0, 11.0]:
			for z: float in [22.0, 29.0]:
				m.bar(Vector3(x, 17, z), Vector3(x, 58, z), 0.5)
			for i in 8:
				m.bar(Vector3(x, 17 + i * 5, 22 if i % 2 == 0 else 29), Vector3(x, 22 + i * 5, 29 if i % 2 == 0 else 22), 0.22)
	for s: Array in [["_film", 22.0, 10.0, 18.0], ["_stereo", 20.0, 12.0, 28.6], ["_cola", 18.0, 13.0, 41.2]]:
		m.xf = base * Transform3D(Basis(), Vector3(3.0, s[3], 31.0))
		match s[0]:
			"_film": _film(m, s[1], s[2])
			"_stereo": _stereo(m, s[1], s[2])
			"_cola": _cola(m, s[1], s[2])
	m.xf = base
	m.beacon(Vector3(3, 55.5, 30), 0.4)
