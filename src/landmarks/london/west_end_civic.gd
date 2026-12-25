extends RefCounted
## Historic Civic & West End London landmarks:
## - St Paul's Cathedral (111m grand Baroque dome + peristyle colonnade + twin west towers)
## - Nelson's Column & Trafalgar Square fountains (52m)
## - Piccadilly Circus curved 1986 neon screens + Shaftesbury Memorial (Eros)
const M := preload("res://src/landmarks/london/london_mesh.gd")

const PORTLAND := Color(0.84, 0.81, 0.74)
const PORTLAND_DARK := Color(0.68, 0.65, 0.59)
const LEAD_DOME := Color(0.46, 0.50, 0.55)
const GRANITE := Color(0.46, 0.45, 0.44)
const BRONZE := Color(0.22, 0.24, 0.20)
const GOLD := Color(0.96, 0.80, 0.28)
const WARM_FLOOD := Color(1.0, 0.86, 0.58)

## St Paul's Cathedral (111m tall, Ludgate Hill).
## Anchor: lat=51.51377, lon=-0.09848, heading=253.2 (-Z points West toward Ludgate Hill / West Front!).
static func st_pauls(m: M) -> void:
	var lo := -2.5 - m.drop

	# ---- Cruciform Portland-Stone Basilica (Nave 146m along Z, Transepts 74m along X)
	m.tint = PORTLAND
	m.flood = Vector2(0.75, 0.65)
	# Stepped stone podium
	m.prism(M.rect(48.0, 148.0, 0.0, 0.0), lo, 2.6, "granite", "stone")
	# Main Nave & Choir (36m wide x 140m long x 32m high)
	m.prism(M.rect(36.0, 140.0, 0.0, 0.0), 2.4, 31.5, "cathedral", "lead_dome")
	m.cornice(M.rect(36.0, 140.0, 0.0, 0.0), 30.8, 1.5, 1.1, "portland")
	# North & South Transepts (72m wide x 34m deep x 32m high)
	m.prism(M.rect(72.0, 34.0, 0.0, 2.0), 2.4, 31.5, "cathedral", "lead_dome")
	m.cornice(M.rect(72.0, 34.0, 0.0, 2.0), 30.8, 1.5, 1.1, "portland")
	# Apse at East End (+Z)
	m.prism(M.ngon(12, 15.0, 0.0, 68.0), 2.4, 29.0, "cathedral", "lead_dome")

	# ---- Classical West Front Portico & Twin Baroque Bell Towers (facing -Z toward Ludgate Hill!)
	var wz := -71.0
	m.flood = Vector2(0.95, 0.85)
	m.prism(M.rect(46.0, 10.0, 0.0, wz + 4.0), 2.4, 33.0, "portland", "stone")
	# Double-tiered portico columns + triangular pediment
	if m.lod < 2:
		for cx: float in [-12.0, -7.2, -2.4, 2.4, 7.2, 12.0]:
			m.column(Vector2(cx, wz - 1.8), 2.4, 17.5, 0.72, 8, "portland")
			m.column(Vector2(cx, wz - 1.5), 18.0, 31.0, 0.65, 8, "portland")
	m.bq(Vector3(-15.5, 32.0, wz - 2.6), Vector3(15.5, 32.0, wz - 2.6), Vector3(0.0, 39.5, wz - 2.6), Vector3(0.0, 39.5, wz - 2.6), Vector3(0, 0, -1), "portland")
	m.bq(Vector3(-15.5, 32.0, wz + 2.0), Vector3(15.5, 32.0, wz + 2.0), Vector3(0.0, 39.5, wz + 2.0), Vector3(0.0, 39.5, wz + 2.0), Vector3(0, 0, 1), "portland")

	# Twin Ornate Western Bell Towers (y = 32..67m!)
	for sx: float in [-19.0, 19.0]:
		m.tint = PORTLAND
		m.flood = Vector2(0.9, 1.1)
		m.prism(M.rect(10.5, 10.5, sx, wz + 3.0), 32.0, 48.0, "cathedral", "stone")
		m.prism(M.ngon(8, 4.4, sx, wz + 3.0), 48.0, 57.5, "portland", "stone")
		m.tint = LEAD_DOME
		m.dome(sx, wz + 3.0, 57.2, 4.2, 7.2, 12, "lead_dome", 6)
		m.tint = GOLD
		m.bar(Vector3(sx, 64.0, wz + 3.0), Vector3(sx, 68.0, wz + 3.0), 0.28, "gold")

	# ---- GRAND CENTRAL PERISTYLE DRUM & ICONIC LEAD-GREY DOME (rising to 111m!)
	var dz := 2.0
	var segs := 24 if m.lod == 0 else (16 if m.lod == 1 else 10)
	# Lower stone plinth drum (y = 30..44m)
	m.tint = PORTLAND
	m.flood = Vector2(1.0, 1.25)
	m.prism(M.ngon(segs, 19.6, 0.0, dz), 30.0, 43.5, "portland", "stone")
	# Inner peristyle cylinder (warmly backlit at night so the outer colonnade silhouettes!)
	m.tint = PORTLAND_DARK
	m.flood = Vector2(1.35, 1.45)
	m.prism(M.ngon(segs, 16.4, 0.0, dz), 43.5, 58.0, "cathedral", "stone")
	# Free-standing Corinthian colonnade ring around the drum (24 columns!)
	m.tint = PORTLAND
	m.flood = Vector2(0.95, 1.15)
	if m.lod < 2:
		var ncols := 24 if m.lod == 0 else 12
		for i in ncols:
			var a := TAU * i / ncols
			m.column(Vector2(cos(a) * 18.8, dz + sin(a) * 18.8), 43.5, 57.2, 0.72, 6, "portland")
	# Stone Gallery cornice ring + upper attic drum (y = 57..66m)
	m.prism(M.ngon(segs, 19.8, 0.0, dz), 56.8, 59.0, "portland", "stone")
	m.prism(M.ngon(segs, 17.4, 0.0, dz), 58.8, 66.0, "cathedral", "stone")

	# Iconic Sweeping Baroque Lead-Grey Dome (y = 65.5..88.5m!)
	m.tint = LEAD_DOME
	m.flood = Vector2(0.9, 1.25)
	var dprof := PackedVector2Array([
		Vector2(17.5, 65.5), Vector2(17.2, 70.0), Vector2(16.0, 75.0),
		Vector2(13.8, 80.0), Vector2(10.2, 84.5), Vector2(5.4, 88.0), Vector2(4.2, 89.0)
	])
	m.lathe(dprof, segs, "lead_dome", 0.0, dz, true)

	# Golden Gallery + Baroque Stone Lantern (y = 88.5..103m) + Golden Orb & Cross (111m!)
	m.tint = PORTLAND
	m.flood = Vector2(1.2, 1.4)
	m.prism(M.ngon(12, 4.6, 0.0, dz), 88.5, 91.5, "portland", "stone")
	m.prism(M.ngon(8, 3.2, 0.0, dz), 91.5, 100.5, "cathedral", "stone")
	m.tint = LEAD_DOME
	m.dome(0.0, dz, 100.2, 3.0, 4.2, 10, "lead_dome", 5)
	m.tint = GOLD
	m.flood = Vector2(1.4, 1.6)
	m.dome(0.0, dz, 104.2, 1.3, 2.4, 8, "gold", 4)
	m.bar(Vector3(0.0, 106.0, dz), Vector3(0.0, 111.5, dz), 0.45, "gold")
	m.bar(Vector3(-1.8, 109.2, dz), Vector3(1.8, 109.2, dz), 0.42, "gold")

	# Warm floodlight halos around the peristyle & golden cross!
	for i in 8:
		var a := TAU * i / 8.0
		m.pt(Vector3(cos(a) * 19.5, 55.0, dz + sin(a) * 19.5), 1.8, WARM_FLOOD, 7.5)
	m.pt(Vector3(0.0, 107.0, dz), 2.0, GOLD, 12.0)


## Nelson's Column (52m) & Trafalgar Square Fountains.
## Anchor: lat=51.50776, lon=-0.12793, heading=254.5.
static func trafalgar_square(m: M) -> void:
	var lo := -2.5 - m.drop

	# ---- Stepped Granite Plinth & 4 Bronze Lions at the corners
	m.tint = GRANITE
	m.flood = Vector2(0.85, 0.95)
	m.prism(M.rect(14.5, 14.5, 0.0, 0.0), lo, 2.2, "granite", "stone")
	m.prism(M.rect(7.2, 7.2, 0.0, 0.0), 2.0, 9.8, "granite", "stone")
	m.cornice(M.rect(7.2, 7.2, 0.0, 0.0), 9.4, 0.9, 0.65, "granite")

	# 4 corner pedestals + stylized sculpted bronze Landseer Lions!
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var lx := sx * 6.4
			var lz := sz * 6.4
			m.tint = GRANITE
			m.prism(M.rect(4.2, 4.2, lx, lz), 1.8, 4.0, "granite", "stone")
			m.tint = BRONZE
			var dir := Vector3(sx, 0, sz).normalized()
			var rt := Vector3(-dir.z, 0, dir.x)
			# Reclining lion body + proud head silhouette
			m.obox(Vector3(lx, 4.9, lz), rt * 0.95, Vector3.UP * 0.85, dir * 1.9, "bronze", true)
			m.obox(Vector3(lx, 5.9, lz) + dir * 1.1, rt * 0.72, Vector3.UP * 0.82, dir * 0.85, "bronze", true)

	# ---- Tall Fluted Granite Corinthian Column (y = 10..44m) + Statue of Admiral Nelson (52m!)
	m.tint = GRANITE
	m.flood = Vector2(0.95, 1.25)
	m.column(Vector2(0.0, 0.0), 9.8, 44.5, 2.05, 14 if m.lod == 0 else 8, "granite")
	# Ornate bronze Corinthian capital
	m.tint = BRONZE
	m.frustum(M.ngon(8, 2.1, 0.0, 0.0), 43.8, M.ngon(8, 3.1, 0.0, 0.0), 46.6, "bronze", "stone")
	# Nelson statue plinth + Admiral silhouette rising to 52m
	m.prism(M.ngon(8, 1.5, 0.0, 0.0), 46.6, 48.2, "granite", "stone")
	m.prism(M.ngon(8, 0.95, 0.0, 0.0), 48.2, 52.2, "bronze", "stone")
	m.pt(Vector3(0.0, 49.5, 0.0), 0.55, WARM_FLOOD, 4.2)
	m.pool(Vector3(0.0, 0.25, 0.0), Vector3(16, 0, 0), Vector3(0, 0, 16), WARM_FLOOD, 1.1)

	# ---- Twin Illuminated Trafalgar Square Fountains just north of the column (local +X in heading 254.5 frame -> N is +X!)
	for fz: float in [-18.0, 18.0]:
		var fx := 34.0
		m.tint = GRANITE
		m.prism(M.ngon(12, 8.2, fx, fz), lo, 1.3, "granite", "stone")
		m.gdisc(Vector3(fx, 1.38, fz), Vector3.UP, 7.2, 12, Color(0.26, 0.72, 0.92), 1.35)
		m.tint = BRONZE
		m.lathe(PackedVector2Array([Vector2(1.4, 1.3), Vector2(0.8, 3.2), Vector2(2.6, 3.8), Vector2(0.6, 5.2), Vector2(0.2, 6.2)]), 8, "bronze", fx, fz)
		m.pt(Vector3(fx, 4.2, fz), 1.4, Color(0.55, 0.92, 1.0), 8.5)


## Piccadilly Circus — Sweeping 1986 Curved Neon Advertising Screens + Shaftesbury Memorial (Eros)!
## Anchor: lat=51.51035, lon=-0.13455, heading=222.0 (-Z faces SW straight out over Piccadilly Circus!).
static func piccadilly_lights(m: M) -> void:
	var lo := -2.5 - m.drop

	# ---- Curved Corner Building Behind the Famous Piccadilly Lights
	m.tint = Color(0.54, 0.50, 0.44)
	m.flood = Vector2(0.5, 0.35)
	m.prism(M.rect(34.0, 26.0, 0.0, 4.0), lo, 24.0, "shop", "roof")
	m.cornice(M.rect(34.0, 26.0, 0.0, 4.0), 23.2, 1.2, 0.7, "stone")

	# ---- Sweeping Curved 1986 Neon & Backlit Billboards Wrapping the Circus Corner (y = 6..23.5m)!
	# Curved arc facing -Z (SSW toward Regent St St James's & Piccadilly!) with radius 22.8m
	var arc_cx := 0.0
	var arc_cz := 11.0
	var arc_r := 23.0
	# 6 iconic retro-modern illuminated panels (2 rows x 3 columns, rich 1986 crimson, cyan, gold, magenta, emerald, electric blue)
	# All original non-trademarked London 1986 copy!
	var panels := [
		[-0.68, -0.23, 15.2, 23.2, Color(0.95, 0.10, 0.24), "LONDON 86",  Color(1.0, 0.96, 0.88), 3.2],
		[-0.21,  0.21, 15.2, 23.2, Color(0.08, 0.56, 0.98), "WEST END",   Color(1.0, 0.94, 0.50), 3.4],
		[ 0.23,  0.68, 15.2, 23.2, Color(0.96, 0.52, 0.08), "STEREO FM",  Color(1.0, 0.98, 0.92), 3.2],
		[-0.68, -0.23,  6.8, 14.6, Color(0.76, 0.14, 0.86), "SOHO NIGHT", Color(0.55, 1.0, 0.95), 3.1],
		[-0.21,  0.21,  6.8, 14.6, Color(0.08, 0.80, 0.56), "SOUND 86",   Color(1.0, 0.95, 0.85), 3.3],
		[ 0.23,  0.68,  6.8, 14.6, Color(0.92, 0.16, 0.42), "CINEMA",     Color(1.0, 0.90, 0.35), 3.1],
	]
	var segs := 5 if m.lod < 2 else 2
	for p: Array in panels:
		var a0: float = p[0]
		var a1: float = p[1]
		var y0: float = p[2]
		var y1: float = p[3]
		var bg: Color = p[4]
		var label: String = p[5]
		var ink: Color = p[6]
		var en: float = p[7]
		# Curved illuminated screen backdrop
		for s in segs:
			var t0 := lerpf(a0, a1, float(s) / segs)
			var t1 := lerpf(a0, a1, float(s + 1) / segs)
			var p0 := Vector3(arc_cx + sin(t0) * arc_r, y0, arc_cz - cos(t0) * arc_r)
			var p1 := Vector3(arc_cx + sin(t1) * arc_r, y0, arc_cz - cos(t1) * arc_r)
			var p2 := Vector3(arc_cx + sin(t1) * arc_r, y1, arc_cz - cos(t1) * arc_r)
			var p3 := Vector3(arc_cx + sin(t0) * arc_r, y1, arc_cz - cos(t0) * arc_r)
			var mid_a := (t0 + t1) * 0.5
			var n := Vector3(sin(mid_a), 0.0, -cos(mid_a))
			m.gq(p0, p1, p2, p3, n, bg, en * 0.42, 5.0)
			# Crisp glowing neon border strips top & bottom
			m.gline(p0 + n * 0.12, p1 + n * 0.12, 0.26, n, ink, en * 0.90, 5.0)
			m.gline(p3 + n * 0.12, p2 + n * 0.12, 0.26, n, ink, en * 0.90, 5.0)
		# Crisp bright neon lettering centered on the chord of each curved panel (left-to-right from viewer looking along -nm)!
		var am := (a0 + a1) * 0.5
		var nm := Vector3(sin(am), 0.0, -cos(am))
		var rt := Vector3(-cos(am), 0.0, -sin(am))
		var tc := Vector3(arc_cx + sin(am) * (arc_r + 0.35), (y0 + y1) * 0.5, arc_cz - cos(am) * (arc_r + 0.35))
		var w_span := (a1 - a0) * arc_r
		var tsize := minf(2.6, w_span * 0.74 / maxf(M.text_width(label, 1.0), 0.1))
		m.text(label, tc, rt, tsize, tsize * 0.12, nm, ink, en * 1.15)
		m.pt(tc + nm * 0.5, 0.65, bg, 3.8)

	# Glowing colourful spill pools on the wet Piccadilly tarmac!
	m.pool(Vector3(-8.0, 0.2, -22.0), Vector3(14, 0, 0), Vector3(0, 0, 14), Color(1.0, 0.22, 0.45), 1.3)
	m.pool(Vector3( 8.0, 0.2, -22.0), Vector3(14, 0, 0), Vector3(0, 0, 14), Color(0.18, 0.72, 1.0), 1.3)

	# ---- Shaftesbury Memorial Fountain (Eros) in the circus plaza in front!
	# Exact OSM Shaftesbury Memorial (lon=-0.13449, lat=51.50990) in heading=195 frame: local (-17.0, 0, -47.3)
	var ex := -17.0
	var ez := -47.3
	m.tint = PORTLAND
	m.flood = Vector2(0.85, 0.95)
	m.prism(M.ngon(8, 5.2, ex, ez), lo, 1.4, "granite", "stone")
	m.prism(M.ngon(8, 3.8, ex, ez), 1.4, 2.6, "granite", "stone")
	m.tint = BRONZE
	m.lathe(PackedVector2Array([
		Vector2(2.4, 2.6), Vector2(1.4, 4.8), Vector2(2.2, 5.8),
		Vector2(1.1, 7.6), Vector2(0.65, 9.6), Vector2(0.35, 11.4)
	]), 8, "bronze", ex, ez)
	m.tint = GOLD
	m.bar(Vector3(ex - 1.1, 11.2, ez), Vector3(ex + 1.1, 12.2, ez), 0.35, "gold")
	m.pt(Vector3(ex, 11.8, ez), 0.42, WARM_FLOOD, 4.2)
