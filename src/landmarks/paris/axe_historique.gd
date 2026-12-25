extends RefCounted
## Axe Historique landmarks:
##  1. Arc de Triomphe (Place Charles de Gaulle, 45m x 22m x 50m, recessed warm arch uplight & Eternal Flame)
##  2. Obelisk of Luxor & Place de la Concorde fountains (32.6m pink granite & gold pyramidion)
##  3. Louvre Glass Pyramid & Cour Napoléon reflecting pools (35.4m x 21.65m glowing diamond glass)
const M := preload("res://src/landmarks/paris/paris_mesh.gd")

const LIMESTONE := Color(0.84, 0.79, 0.69)
const LIMESTONE_WARM := Color(0.86, 0.80, 0.68)
const GRANITE := Color(0.62, 0.60, 0.58)
const PINK_GRANITE := Color(0.74, 0.56, 0.48)
const GOLD := Color(0.96, 0.78, 0.26)
const BRONZE := Color(0.24, 0.30, 0.26)
const WATER_DARK := Color(0.14, 0.22, 0.28)
const WARM_LIGHT := Color(1.0, 0.76, 0.36)
const FLAME_COL := Color(1.0, 0.58, 0.16)

## 1. Arc de Triomphe — heading 295.6 deg (-Z points NW along Champs-Élysées / La Défense!).
## Grand central arch opens straight along Z (-Z to +Z), width 45 m along X, depth 22 m along Z, height 50 m.
static func arc_de_triomphe(m: M) -> void:
	m.tint = LIMESTONE
	m.flood = Vector2(1.15, 1.35)

	# Stepped circular Étoile central island plinth (keeps base grounded on the hilltop slope)
	m.tint = GRANITE
	m.prism(M.ngon(24 if m.lod < 2 else 12, 29.0), -2.5, 0.45, "granite", "stone")
	m.tint = LIMESTONE

	# Four corner piers framing both the grand main arch (14.6m wide along X) and transverse side arches (8.4m wide along Z)!
	# Outer footprint: x in [-22.5, +22.5], z in [-11.0, +11.0]
	# Main arch gap: x in [-7.3, +7.3], y = 0..29.2m
	# Transverse arch gap: z in [-4.2, +4.2], y = 0..18.7m
	var pier_xs := [[-22.5, -7.3], [7.3, 22.5]]
	var pier_zs := [[-11.0, -4.2], [4.2, 11.0]]
	for xr: Array in pier_xs:
		var xc: float = (xr[0] + xr[1]) * 0.5
		var xw: float = xr[1] - xr[0]
		for zr: Array in pier_zs:
			var zc: float = (zr[0] + zr[1]) * 0.5
			var zd: float = zr[1] - zr[0]
			# Lower pier shafts up to transverse arch springing (y = 0..14.5m)
			m.prism(M.rect(xw, zd, xc, zc), -0.5, 14.5, "limestone", "")
			# High-relief sculptural trophy plinths on the grand SE (+Z) & NW (-Z) faces (La Marseillaise etc.)
			if m.lod < 2:
				var sz: float = 1.0 if zc > 0.0 else -1.0
				m.tint = LIMESTONE_WARM
				m.box(Vector3(xc, 9.2, sz * 11.65), Vector3(7.6, 11.2, 1.3), "limestone")
				m.box(Vector3(xc, 2.2, sz * 11.9), Vector3(8.6, 4.4, 1.7), "granite")
				m.tint = LIMESTONE
		# Side transverse arch spandrel & semicircular vault (y = 14.5..22.0m spanning z = -4.2..+4.2)
		var segs := 8 if m.lod < 2 else 4
		var prev_a := 0.0
		for i in segs:
			var a0 := PI * i / segs
			var a1 := PI * (i + 1) / segs
			var z0 := -cos(a0) * 4.2
			var z1 := -cos(a1) * 4.2
			var y0 := 14.5 + sin(a0) * 4.2
			var y1 := 14.5 + sin(a1) * 4.2
			var y_top := 22.0
			# Outer side spandrel faces
			var xo: float = xr[0] if xc < 0.0 else xr[1]
			var nx: float = -1.0 if xc < 0.0 else 1.0
			m.bq(Vector3(xo, y0, z0), Vector3(xo, y1, z1), Vector3(xo, y_top, z1), Vector3(xo, y_top, z0), Vector3(nx, 0, 0), "limestone")
			# Inner main-arch face spandrel
			var xi: float = xr[1] if xc < 0.0 else xr[0]
			m.bq(Vector3(xi, y1, z1), Vector3(xi, y0, z0), Vector3(xi, y_top, z0), Vector3(xi, y_top, z1), Vector3(-nx, 0, 0), "limestone")
			# Vault intrados underside
			var vn := Vector3(0.0, -sin((a0 + a1) * 0.5), cos((a0 + a1) * 0.5)).normalized()
			m.bq(Vector3(xr[0], y0, z0), Vector3(xr[1], y0, z0), Vector3(xr[1], y1, z1), Vector3(xr[0], y1, z1), vn, "limestone")
			prev_a = a1
		# Solid pier blocks above the transverse arch up to the main vault springing (y = 14.5..22.0m at ends, 22.0..29.2m full depth)
		m.prism(M.rect(xw, 6.8, xc, -7.6), 14.5, 22.0, "limestone", "")
		m.prism(M.rect(xw, 6.8, xc,  7.6), 14.5, 22.0, "limestone", "")
		m.prism(M.rect(xw, 22.0, xc, 0.0), 22.0, 29.6, "limestone", "")

	# Grand Central Barrel Vault Arch (x = -7.3..+7.3, springing at y = 21.9m, crown at y = 29.2m)
	var m_segs := 12 if m.lod < 2 else 6
	for i in m_segs:
		var a0 := PI * i / m_segs
		var a1 := PI * (i + 1) / m_segs
		var x0 := -cos(a0) * 7.3
		var x1 := -cos(a1) * 7.3
		var y0 := 21.9 + sin(a0) * 7.3
		var y1 := 21.9 + sin(a1) * 7.3
		var y_top := 32.5
		# Front (-Z) and Back (+Z) spandrel faces above the grand arch
		m.bq(Vector3(x0, y0, -11.0), Vector3(x1, y1, -11.0), Vector3(x1, y_top, -11.0), Vector3(x0, y_top, -11.0), Vector3(0, 0, -1), "limestone")
		m.bq(Vector3(x1, y1,  11.0), Vector3(x0, y0,  11.0), Vector3(x0, y_top,  11.0), Vector3(x1, y_top,  11.0), Vector3(0, 0,  1), "limestone")
		# Warmly uplighted recessed barrel vault ceiling!
		m.flood = Vector2(2.2, 2.2)
		var vn := Vector3(cos((a0 + a1) * 0.5), -sin((a0 + a1) * 0.5), 0.0).normalized()
		m.bq(Vector3(x0, y0, -11.0), Vector3(x0, y0, 11.0), Vector3(x1, y1, 11.0), Vector3(x1, y1, -11.0), vn, "limestone")
		m.flood = Vector2(1.15, 1.35)

	# Bold Impost Cornice at y = 21.5m wrapping both massive piers
	m.cornice(M.rect(15.6, 22.4, -14.9, 0.0), 21.0, 1.35, 0.85, "stone")
	m.cornice(M.rect(15.6, 22.4,  14.9, 0.0), 21.0, 1.35, 0.85, "stone")

	# Grand Upper Entablature, Frieze, Attic Story (with 30 shields) & Crowning Cornice (y = 29.6..50.0m)
	m.prism(M.rect(45.0, 22.0), 29.6, 35.8, "limestone", "")
	m.cornice(M.rect(45.2, 22.2), 35.4, 2.6, 1.85, "stone")
	m.prism(M.rect(44.2, 21.2), 38.0, 47.4, "limestone", "stone")
	m.cornice(M.rect(44.6, 21.6), 47.0, 2.4, 1.45, "stone")
	# Sculpted attic medallions (shields of Napoleonic victories) along the grand faces
	if m.lod == 0:
		m.tint = LIMESTONE_WARM
		for sz: float in [-10.8, 10.8]:
			for k in range(-5, 6):
				m.box(Vector3(k * 3.8, 42.6, sz), Vector3(1.5, 1.9, 0.5), "stone")
		m.tint = LIMESTONE

	# Warm Recessed Arch Uplighting + Tomb of the Unknown Soldier & Eternal Flame!
	m.tint = BRONZE
	m.prism(M.ngon(12, 1.8), 0.45, 0.72, "bronze", "bronze")
	# Glowing Eternal Flame under the grand arch center (calm < 1 Hz breath mode 3.0)
	m.gq(Vector3(-0.65, 0.75, 0.0), Vector3(0.65, 0.75, 0.0), Vector3(0.12, 2.1, 0.0), Vector3(-0.12, 2.1, 0.0), Vector3(0, 0, 1), FLAME_COL, 6.5, 3.0, 0.2)
	m.gq(Vector3(0.0, 0.75, -0.65), Vector3(0.0, 0.75, 0.65), Vector3(0.0, 2.1, 0.12), Vector3(0.0, 2.1, -0.12), Vector3(1, 0, 0), FLAME_COL, 6.5, 3.0, 0.5)
	m.pt(Vector3(0.0, 1.45, 0.0), 0.85, FLAME_COL, 8.5)
	# Soft warm golden pools inside the arch & along the grand facade plinths
	m.pool(Vector3(0.0, 0.55, 0.0), Vector3(11.0, 0, 0), Vector3(0, 0, 15.0), WARM_LIGHT, 0.95)
	m.pool(Vector3(0.0, 28.8, 0.0), Vector3(6.8, 0, 0), Vector3(0, 0, 10.5), WARM_LIGHT, 0.85)
	for sx: float in [-14.8, 14.8]:
		for sz: float in [-12.2, 12.2]:
			m.pt(Vector3(sx, 2.6, sz), 0.72, WARM_LIGHT, 5.0)
			m.pool(Vector3(sx, 0.55, sz), Vector3(7.5, 0, 0), Vector3(0, 0, 5.5), WARM_LIGHT, 0.65)

## 2. Obelisk of Luxor & Place de la Concorde — 32.6m Egyptian obelisk + flanking fountains.
static func concorde_obelisk(m: M) -> void:
	# Circular raised granite island & base steps
	m.tint = GRANITE
	m.flood = Vector2(1.0, 1.1)
	m.prism(M.ngon(16, 11.5), -2.0, 0.55, "granite", "stone")
	m.prism(M.rect(7.2, 7.2), 0.55, 1.85, "granite", "stone")
	# Pedestal with gilded bronze hieroglyph frieze panels (y = 1.85..9.2m)
	m.prism(M.rect(5.2, 5.2), 1.85, 8.6, "granite", "stone")
	m.cornice(M.rect(5.2, 5.2), 8.5, 0.85, 0.65, "granite")
	m.tint = GOLD
	m.flood = Vector2(1.3, 1.5)
	for side in 4:
		var a := side * PI * 0.5
		var n := Vector3(cos(a), 0, sin(a))
		m.box(n * 2.68 + Vector3(0, 5.2, 0), Vector3(3.4 if absf(n.z) > 0.5 else 0.14, 3.6, 3.4 if absf(n.x) > 0.5 else 0.14), "gold")
	# 23 m Tapered Aswan Pink-Granite Obelisk Shaft (y = 9.3..29.6m)
	m.tint = PINK_GRANITE
	m.flood = Vector2(1.5, 1.9)
	m.frustum(M.rect(2.45, 2.45), 9.3, M.rect(1.55, 1.55), 29.6, "obelisk")
	# Gleaming Gilded Pyramidion Apex (y = 29.6..32.8m)
	m.tint = GOLD
	m.flood = Vector2(2.0, 2.4)
	m.pyramid(0.0, 0.0, 1.58, 1.58, 29.6, 32.8, "gold")
	m.pt(Vector3(0.0, 32.8, 0.0), 0.72, GOLD, 6.5)
	m.pool(Vector3(0.0, 0.65, 0.0), Vector3(11.0, 0, 0), Vector3(0, 0, 11.0), WARM_LIGHT, 0.85)

	# Flanking Fontaine des Fleuves (+X) & Fontaine des Mers (-X) on the Concorde plaza axis!
	if m.lod < 2:
		for sx: float in [-42.0, 42.0]:
			m.tint = GRANITE
			m.flood = Vector2(0.9, 1.0)
			m.prism(M.ngon(16, 8.6, sx, 0.0), -1.2, 1.05, "granite", "stone")
			m.tint = WATER_DARK
			m.cap(M.ngon(16, 7.6, sx, 0.0), 0.92, "water_basin")
			m.tint = BRONZE
			m.flood = Vector2(1.2, 1.4)
			m.lathe(PackedVector2Array([
				Vector2(2.8, 0.9), Vector2(2.2, 3.6), Vector2(4.2, 4.1), Vector2(1.6, 4.4),
				Vector2(1.1, 6.8), Vector2(2.4, 7.3), Vector2(0.55, 8.8), Vector2(0.15, 9.4)
			]), 10, "bronze", sx, 0.0, true)
			m.pt(Vector3(sx, 4.6, 0.0), 0.85, WARM_LIGHT, 5.0)
			m.pool(Vector3(sx, 1.05, 0.0), Vector3(8.5, 0, 0), Vector3(0, 0, 8.5), WARM_LIGHT, 0.72)

## 3. Louvre Glass Pyramid (Cour Napoléon) — 35.4m square glowing diamond-paned glass pyramid + 3 mini pyramids + reflecting pools.
static func louvre_pyramid(m: M) -> void:
	# Cour Napoléon pale limestone courtyard terrace
	m.tint = LIMESTONE
	m.flood = Vector2(0.75, 0.85)
	m.prism(M.rect(68.0, 68.0), -2.0, 0.35, "limestone", "stone")

	# Reflecting water pools surrounding the Grand Pyramid
	m.tint = WATER_DARK
	for offset: Vector2 in [Vector2(-24.0, 0.0), Vector2(24.0, 0.0), Vector2(0.0, -24.0), Vector2(0.0, 24.0)]:
		var w := 12.0 if absf(offset.x) > 1.0 else 36.0
		var d := 36.0 if absf(offset.x) > 1.0 else 12.0
		m.prism(M.rect(w, d, offset.x, offset.y), 0.30, 0.55, "granite", "water_basin")

	# Main Glass Pyramid: 35.4 m x 35.4 m base, 21.65 m tall!
	m.tint = Color(0.85, 0.88, 0.92)
	m.flood = Vector2(1.8, 1.4)
	m.pyramid(0.0, 0.0, 35.4, 35.4, 0.45, 22.1, "glass_pyramid")
	# Crisp dark-steel structural corner hip ribs
	m.tint = Color(0.20, 0.22, 0.25)
	var apex := Vector3(0.0, 22.15, 0.0)
	for sx: float in [-17.7, 17.7]:
		for sz: float in [-17.7, 17.7]:
			m.bar(Vector3(sx, 0.45, sz), apex, 0.28, "steel")
	# Golden warm radiance pouring from inside the Louvre Pyramid!
	m.pool(Vector3(0.0, 0.60, 0.0), Vector3(26.0, 0, 0), Vector3(0, 0, 26.0), WARM_LIGHT, 1.15)
	m.pt(Vector3(0.0, 10.0, 0.0), 2.2, WARM_LIGHT, 5.5)
	m.pt(Vector3(0.0, 22.2, 0.0), 0.65, GOLD, 5.5)

	# Three companion smaller glass pyramids (7.5m base x 5.2m tall)
	if m.lod < 2:
		m.tint = Color(0.85, 0.88, 0.92)
		for pos: Vector2 in [Vector2(-24.0, 22.0), Vector2(24.0, 22.0), Vector2(24.0, -22.0)]:
			m.pyramid(pos.x, pos.y, 7.6, 7.6, 0.45, 5.65, "glass_pyramid")
			m.pt(Vector3(pos.x, 2.8, pos.y), 1.6, WARM_LIGHT, 7.5)
