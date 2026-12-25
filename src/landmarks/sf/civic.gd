extends RefCounted
## Civic and park landmarks: City Hall, Palace of Fine Arts, Conservatory of Flowers, GGP Windmills, Mission Dolores. Front is -Z.
const M := preload("res://src/landmarks/sf/sf_mesh.gd")
const WARM := Color(1.0, 0.76, 0.44)
const GOLD := Color(0.92, 0.74, 0.34)
const STONE := Color(0.84, 0.82, 0.76)

static func turned(m: M, a: float, at := Vector3.ZERO) -> void:
	m.xf = Transform3D(Basis(Vector3.UP, a), at)

## San Francisco City Hall: grand Beaux-Arts granite block topped by a ribbed Baroque dome (93.7 m).
static func city_hall(m: M) -> void:
	var y0 := -3.0 - m.drop
	var copper := Color(0.32, 0.40, 0.38)
	m.tint = Color(0.76, 0.74, 0.69)
	m.flood = Vector2(0.55, 0.25)
	# Rusticated granite plinth and grand entry steps on -Z and +Z.
	m.prism(M.rect(122, 94), y0, 5.8, "block", "stone")
	for sg: float in [-1.0, 1.0]:
		m.prism(M.rect(36, 7.0, 0, sg * 49.5), y0, 2.2, "stone", "stone")
		m.prism(M.rect(32, 4.0, 0, sg * 48.0), 2.2, 4.4, "stone", "stone")
	# Main Beaux-Arts 4-story civic wings and corner pavilions.
	m.tint = STONE
	m.flood = Vector2(0.50, 0.30)
	m.prism(M.rect(118, 86), 5.8, 25.4, "civic", "roof")
	m.cornice(M.rect(118, 86), 24.4, 1.3, 1.4)
	m.prism(M.rect(118, 86), 25.4, 27.6, "stone", "roof")
	# Corner pavilions slightly proud of the facade.
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			m.prism(M.rect(24, 22, sx * 48.5, sz * 34.5), 5.8, 28.4, "civic", "roof")
			m.cornice(M.rect(24, 22, sx * 48.5, sz * 34.5), 27.2, 1.2, 1.0)
	# Projecting front (-Z) and rear (+Z) classical porticos with pediments and colonnades.
	for sg: float in [-1.0, 1.0]:
		var zc := sg * 44.5
		m.prism(M.rect(42, 7.5, 0, zc), 5.8, 26.2, "stone", "stone")
		m.gable(0, zc + sg * 1.6, 36.0, 4.5, 26.2, 6.2, true, STONE, "stone", "stone")
		if m.lod < 2:
			for i in 10:
				var x := (i - 4.5) * 3.8
				m.column(Vector2(x, zc + sg * 3.4), 5.8, 24.0, 0.72, 8)
			for i in 6:
				for sx: float in [-1.0, 1.0]:
					m.column(Vector2(sx * (23.0 + i * 3.6), sg * 43.8), 7.0, 23.6, 0.58, 6)
		m.arch_window(Vector3(0, 6.4, sg * 48.3), Vector3(-sg, 0, 0), 4.6, 8.2, WARM, 1.1, 0.4)
		m.pool(Vector3(0, 0.2, sg * 54.0), Vector3(24, 0, 0), Vector3(0, 0, 10), WARM, 0.7)
	# Central square podium supporting the grand drum.
	m.tint = STONE
	m.flood = Vector2(0.75, 0.45)
	m.prism(M.rect(36, 36), 25.0, 35.5, "stone", "stone")
	m.cornice(M.rect(36, 36), 34.5, 1.1, 1.2)
	# Circular colonnaded drum (35.5..53.5 m).
	var n: int = [32, 20, 12][m.lod]
	m.flood = Vector2(0.95, 0.70)
	m.lathe(PackedVector2Array([Vector2(17.2, 35.5), Vector2(16.6, 36.5), Vector2(16.6, 51.5), Vector2(17.6, 52.0), Vector2(17.6, 53.5), Vector2(15.6, 53.5)]), n, "stone", 0, 0, false)
	if m.lod < 2:
		var cols := 16 if m.lod == 0 else 8
		for i in cols:
			var a := TAU * i / cols
			var p := Vector2(cos(a) * 16.5, sin(a) * 16.5)
			m.column(p, 36.5, 51.5, 0.62, 8)
			turned(m, a + PI / cols)
			m.arch_window(Vector3(0, 39.2, -16.65), Vector3(-1, 0, 0), 2.4, 8.6, WARM, 1.2)
		m.xf = Transform3D.IDENTITY
	# Ribbed Baroque dome (53.5..76.5 m) with gold ribs and finial cupola to 93.7 m.
	m.tint = copper
	m.flood = Vector2(0.85, 0.95)
	var dome_prof := PackedVector2Array()
	for i in 9:
		var t := float(i) / 8.0
		var ang := t * PI * 0.48
		var r := 15.2 * pow(cos(ang), 0.85)
		var y := 53.5 + 23.0 * sin(ang)
		dome_prof.append(Vector2(maxf(r, 4.4), y))
	m.lathe(dome_prof, n, "slate")
	# Gilded ribs and ornamental bands on the dome.
	m.tint = GOLD
	m.flood = Vector2(1.1, 1.2)
	m.lathe(PackedVector2Array([Vector2(15.6, 53.4), Vector2(15.7, 54.4), Vector2(15.3, 54.8)]), n, "gold", 0, 0, false)
	if m.lod < 2:
		var ribs := 16 if m.lod == 0 else 8
		for i in ribs:
			var a := TAU * i / ribs
			var path := PackedVector3Array()
			for j in 7:
				var ang := (float(j) / 6.0) * PI * 0.47
				var r := 15.35 * pow(cos(ang), 0.85)
				path.append(Vector3(cos(a) * r, 53.8 + 22.8 * sin(ang), sin(a) * r))
			m.cable(path, 0.24, 4, "gold")
	# Cupola lantern (76.5..88.0 m) + gold spire finial to 93.7 m.
	m.tint = STONE
	m.flood = Vector2(1.0, 0.9)
	m.lathe(PackedVector2Array([Vector2(5.2, 76.0), Vector2(4.6, 77.2), Vector2(4.6, 85.2), Vector2(5.2, 85.8), Vector2(4.4, 86.4)]), 12 if m.lod < 2 else 8, "stone", 0, 0, false)
	if m.lod < 2:
		for i in 8:
			turned(m, TAU * i / 8.0)
			m.arch_window(Vector3(0, 77.6, -4.65), Vector3(-1, 0, 0), 1.6, 6.2, WARM, 1.6)
		m.xf = Transform3D.IDENTITY
	m.tint = GOLD
	m.flood = Vector2(1.1, 1.3)
	m.dome(0, 0, 86.2, 4.4, 3.6, 12 if m.lod < 2 else 8, "gold", 4)
	m.lathe(PackedVector2Array([Vector2(0.85, 89.5), Vector2(0.35, 91.5), Vector2(0.55, 92.2), Vector2(0.08, 93.7)]), 8, "gold")
	m.pt(Vector3(0, 93.8, 0), 0.65, WARM, 10.0)

## Palace of Fine Arts: rose-terracotta Greco-Roman rotunda (49.4 m) and curved lagoon colonnade.
static func palace(m: M) -> void:
	var y0 := -3.0 - m.drop
	var ochre := Color(0.84, 0.66, 0.52)
	var rose := Color(0.70, 0.44, 0.34)
	var cream := Color(0.88, 0.78, 0.66)
	var n: int = [32, 20, 12][m.lod]
	# Stepped circular rotunda podium.
	m.tint = cream
	m.flood = Vector2(0.55, 0.35)
	m.lathe(PackedVector2Array([Vector2(24.0, y0), Vector2(24.0, 0.8), Vector2(21.6, 0.8), Vector2(21.6, 2.2), Vector2(19.6, 2.2), Vector2(19.6, 3.2)]), n, "stone", 0, 0, false)
	m.cap(M.ngon(n, 19.6), 3.2, "stone")
	# 8 colossal pier pairs around the open rotunda drum (3.2..24.0 m).
	m.tint = ochre
	m.flood = Vector2(0.85, 0.70)
	for i in 8:
		var a := TAU * i / 8.0
		var r := 17.4
		turned(m, a)
		m.box(Vector3(0, 13.6, -r), Vector3(3.4, 20.8, 2.8), "stone")
		if m.lod < 2:
			m.column(Vector2(-2.2, -r - 0.6), 3.2, 23.2, 0.72, 8)
			m.column(Vector2(2.2, -r - 0.6), 3.2, 23.2, 0.72, 8)
			# Sculptural weeping figure box on the attic above each pier.
			m.tint = cream
			m.box(Vector3(0, 29.0, -r - 1.2), Vector3(4.0, 5.2, 2.6), "stone")
			m.tint = ochre
	m.xf = Transform3D.IDENTITY
	# Ring entablature and attic frieze (23.6..32.0 m).
	m.tint = cream
	m.flood = Vector2(0.95, 0.75)
	m.lathe(PackedVector2Array([Vector2(19.2, 23.6), Vector2(19.2, 25.4), Vector2(18.0, 25.4), Vector2(18.0, 31.2), Vector2(19.0, 31.8), Vector2(17.2, 32.6)]), n, "stone", 0, 0, false)
	# Warm glowing inner dome light so the open rotunda glows like a lantern at dusk/night!
	m.pt(Vector3(0, 20.0, 0), 2.4, WARM, 14.0)
	m.pool(Vector3(0, 3.35, 0), Vector3(17, 0, 0), Vector3(0, 0, 17), WARM, 0.85)
	# Coffered rose-terracotta dome rising to 49.4 m.
	m.tint = rose
	m.flood = Vector2(0.75, 0.55)
	var prof := PackedVector2Array()
	for i in 9:
		var t := float(i) / 8.0
		var ang := t * PI * 0.49
		prof.append(Vector2(maxf(17.0 * cos(ang), 0.12), 32.4 + 17.0 * sin(ang)))
	m.lathe(prof, n, "tiles")
	# Curved classical pergola colonnade behind the rotunda (+Z arc, 10 column pairs).
	if m.lod < 2:
		m.tint = ochre
		m.flood = Vector2(0.65, 0.45)
		var arc_n := 12 if m.lod == 0 else 6
		var r_arc := 34.0
		var prev := Vector3.ZERO
		for i in arc_n + 1:
			var a := lerpf(-0.95, 0.95, float(i) / arc_n)
			var cx := sin(a) * r_arc
			var cz := 12.0 + cos(a) * r_arc * 0.55
			m.column(Vector2(cx, cz), y0, 16.5, 0.78, 8)
			if m.lod == 0:
				m.column(Vector2(cx * 0.90, cz - 3.6), y0, 16.5, 0.72, 8)
			var top := Vector3(cx, 17.5, cz)
			if i > 0:
				m.bar(prev, top, 2.2, "stone", 2.0)
				if m.lod == 0:
					m.bar(prev + Vector3(0, 0, -3.6), top + Vector3(0, 0, -3.6), 1.8, "stone", 1.8)
			prev = top

## Conservatory of Flowers: gleaming white Victorian wood-and-glass greenhouse (18.3 m).
static func conservatory(m: M) -> void:
	var y0 := -2.0 - m.drop
	var white := Color(0.95, 0.94, 0.90)
	var glass := Color(0.76, 0.84, 0.86)
	# White masonry base wall.
	m.tint = white
	m.flood = Vector2(0.55, 0.35)
	m.prism(M.rect(72, 16), y0, 1.8, "stone", "stone")
	m.prism(M.rect(18, 22), y0, 2.2, "stone", "stone")
	for sg: float in [-1.0, 1.0]:
		m.prism(M.rect(12, 20, sg * 32.0, 0), y0, 1.8, "stone", "stone")
	# Symmetrical glasshouse wings with vaulted roofs.
	m.tint = glass
	m.flood = Vector2(0.65, 0.55)
	m.prism(M.rect(70, 15.2), 1.8, 6.2, "glasshouse", "")
	m.gable(0, 0, 70.0, 15.2, 6.2, 3.8, false, glass, "glasshouse", "glasshouse")
	for sg: float in [-1.0, 1.0]:
		m.prism(M.rect(11.4, 19.2, sg * 32.0, 0), 1.8, 7.6, "glasshouse", "")
		m.hip(sg * 32.0, 0, 11.4, 19.2, 7.6, 3.6, glass, "glasshouse")
	# Central palm pavilion + octagonal Victorian glass dome rising to 18.3 m.
	m.prism(M.rect(17.4, 21.2), 2.2, 9.5, "glasshouse", "")
	var n: int = [16, 12, 8][m.lod]
	m.lathe(PackedVector2Array([Vector2(8.6, 9.5), Vector2(8.2, 12.2), Vector2(6.8, 14.6), Vector2(4.0, 16.4), Vector2(2.2, 16.8), Vector2(2.2, 17.6), Vector2(0.15, 18.3)]), n, "glasshouse")
	# Crisp white ribs and entrance portico on -Z.
	m.tint = white
	m.flood = Vector2(0.70, 0.45)
	m.cornice(M.rect(71, 15.6), 5.8, 0.45, 0.35)
	m.cornice(M.rect(17.8, 21.6), 9.2, 0.55, 0.45)
	m.prism(M.rect(6.4, 4.2, 0, -12.4), y0, 5.4, "stone", "")
	m.gable(0, -12.4, 6.4, 4.2, 5.4, 2.2, true, white, "stone", "stone")
	m.arch_window(Vector3(0, 0.4, -14.55), Vector3(-1, 0, 0), 2.6, 4.4, WARM, 1.2, 0.2)
	# Warm interior greenhouse glow at night.
	for x: float in [-26.0, -14.0, 0.0, 14.0, 26.0]:
		m.pt(Vector3(x, 5.2, 0), 1.2, Color(1.0, 0.86, 0.58), 8.0)

## Golden Gate Park windmills: octagonal shingled tower with gallery and 4 timber-lattice sails.
static func windmill(m: M) -> void:
	_mill(m, 31.0, 5.6, 15.5, Color(0.56, 0.44, 0.34))

static func windmill_south(m: M) -> void:
	_mill(m, 34.0, 6.4, 17.5, Color(0.46, 0.37, 0.30))

static func _mill(m: M, h: float, r_base: float, blade: float, body_col: Color) -> void:
	var y0 := -3.0 - m.drop
	var cap_y := h - 5.2
	var gal_y := 6.5
	m.tint = Color(0.58, 0.54, 0.48)
	m.flood = Vector2(0.35, 0.2)
	m.prism(M.ngon(8, r_base * 1.12), y0, 3.2, "block", "stone")
	# Tapering octagonal shingled tower.
	m.tint = body_col
	m.flood = Vector2(0.42, 0.28)
	m.frustum(M.ngon(8, r_base), 3.2, M.ngon(8, r_base * 0.54), cap_y, "boards")
	# Wooden gallery walkway deck around the waist.
	m.tint = Color(0.76, 0.72, 0.64)
	m.prism(M.ngon(8, r_base * 1.26), gal_y - 0.5, gal_y, "boards", "boards")
	if m.lod < 2:
		var g := M.ngon(8, r_base * 1.24)
		for i in 8:
			var a := g[i]
			var b := g[(i + 1) % 8]
			m.panel(Vector3(a.x, gal_y, a.y), Vector3(b.x, gal_y, b.y), Vector3(b.x, gal_y + 1.1, b.y), Vector3(a.x, gal_y + 1.1, a.y), Vector3(M.out_normal(g, i).x, 0, M.out_normal(g, i).y), 6, 1, 1, 0.2, 0.15)
	# Domed cap to full height h.
	m.tint = Color(0.36, 0.34, 0.32)
	m.dome(0, 0, cap_y, r_base * 0.58, h - cap_y, 8, "slate", 4)
	# Hub & 4 wooden lattice sails facing -Z (angled 30 deg for classic silhouette).
	var hub := Vector3(0, cap_y + 0.6, -r_base * 0.68)
	m.tint = Color(0.84, 0.80, 0.72)
	m.box(hub + Vector3(0, 0, 0.8), Vector3(1.2, 1.2, 2.0), "boards")
	for i in 4:
		var a := deg_to_rad(30.0 + 90.0 * i)
		var dir := Vector3(cos(a), sin(a), 0)
		var side := Vector3(-sin(a), cos(a), 0)
		var tip := hub + dir * blade
		m.bar(hub, tip, 0.36, "boards")
		if m.lod < 2:
			var b0 := hub + dir * 2.4
			m.panel(b0 - side * 0.35, tip - side * 0.35, tip + side * 1.65, b0 + side * 1.65, Vector3(0, 0, -1), 12, 3, 1, 0.18, 0.25)
	m.arch_window(Vector3(0, 0.5, -r_base * 1.05), Vector3(-1, 0, 0), 1.6, 2.8, WARM, 1.0)

## Mission Dolores (1791 white adobe chapel) + twin-towered Mission Dolores Basilica (35.5 m).
static func mission(m: M) -> void:
	var y0 := -3.0 - m.drop
	var adobe := Color(0.92, 0.89, 0.82)
	var basilica := Color(0.86, 0.81, 0.72)
	var tile := Color(0.64, 0.33, 0.22)
	# Historic 1791 adobe chapel on the left (-X = -17 m).
	m.tint = adobe
	m.flood = Vector2(0.70, 0.45)
	m.prism(M.rect(11.0, 34.0, -17.0, 4.0), y0, 8.2, "plaster", "")
	m.gable(-17.0, 4.0, 11.0, 34.0, 8.2, 3.0, true, tile, "tiles", "plaster")
	# Iconic stepped mission front facade with 4 engaged columns and 3 bell niches.
	m.prism(M.rect(11.6, 1.6, -17.0, -13.2), y0, 10.6, "plaster", "plaster")
	m.prism(M.rect(6.8, 1.4, -17.0, -13.2), 10.6, 12.8, "plaster", "plaster")
	if m.lod < 2:
		for x: float in [-21.4, -18.8, -15.2, -12.6]:
			m.column(Vector2(x, -14.2), 0.0, 8.0, 0.42, 8, "plaster")
		for x: float in [-19.4, -17.0, -14.6]:
			m.arch_window(Vector3(x, 8.2, -14.05), Vector3(-1, 0, 0), 1.2, 2.0, Color(0.28, 0.22, 0.16), 0.15)
	m.arch_window(Vector3(-17.0, 0.3, -14.05), Vector3(-1, 0, 0), 2.2, 4.2, WARM, 0.9, 0.2)
	# Ornate twin-towered Basilica on the right (+X = +8 m).
	m.tint = basilica
	m.flood = Vector2(0.65, 0.40)
	m.prism(M.rect(24.0, 52.0, 8.0, 2.0), y0, 16.5, "civic", "")
	m.gable(8.0, 2.0, 24.0, 52.0, 16.5, 6.2, true, tile, "tiles", "stone")
	m.arch_window(Vector3(8.0, 0.6, -24.08), Vector3(-1, 0, 0), 4.0, 7.2, WARM, 1.1, 0.45)
	m.arch_window(Vector3(8.0, 11.2, -24.08), Vector3(-1, 0, 0), 3.2, 4.6, WARM, 0.9, 0.3)
	for sg: float in [-1.0, 1.0]:
		var tx := 8.0 + sg * 10.2
		m.flood = Vector2(0.85, 0.60)
		m.prism(M.rect(7.2, 7.2, tx, -22.2), y0, 22.0, "stone", "stone")
		m.cornice(M.rect(7.2, 7.2, tx, -22.2), 21.2, 0.8, 0.5)
		m.prism(M.rect(5.8, 5.8, tx, -22.2), 22.0, 29.5, "stone", "stone")
		if m.lod < 2:
			for f in 4:
				turned(m, PI * 0.5 * f, Vector3(tx, 0, -22.2))
				m.arch_window(Vector3(0, 23.0, -2.95), Vector3(-1, 0, 0), 2.0, 5.2, WARM, 0.85, 0.2)
			m.xf = Transform3D.IDENTITY
		m.tint = tile
		m.dome(tx, -22.2, 29.5, 2.9, 4.2, 10 if m.lod < 2 else 6, "tiles", 4)
		m.tint = GOLD
		m.bar(Vector3(tx, 33.6, -22.2), Vector3(tx, 35.5, -22.2), 0.16, "gold")
		m.tint = basilica
