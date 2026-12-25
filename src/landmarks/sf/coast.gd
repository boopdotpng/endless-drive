extends RefCounted
## Coastal and waterfront landmarks: Fort Point, Alcatraz group, Cliff House, Waterfront Ballpark, Pier 39. Front is -Z.
const M := preload("res://src/landmarks/sf/sf_mesh.gd")
const WARM := Color(1.0, 0.74, 0.42)
const BRICK := Color(0.55, 0.28, 0.21)

static func turned(m: M, a: float, at := Vector3.ZERO) -> void:
	m.xf = Transform3D(Basis(Vector3.UP, a), at)

## Fort Point: 4-tier Civil War red-brick casemate fort tucked right beneath the Golden Gate south arch (20.6 m).
static func fort_point(m: M) -> void:
	var y0 := -3.0 - m.drop
	# Granite seawall foundation.
	m.tint = Color(0.58, 0.56, 0.52)
	m.flood = Vector2(0.35, 0.20)
	m.prism(M.rect(56, 82), y0, 2.6, "block", "stone")
	# Four massive brick curtain wings framing the open interior parade court.
	m.tint = BRICK
	m.flood = Vector2(0.45, 0.25)
	m.prism(M.rect(54, 13, 0, -33.5), 2.6, 17.6, "casemate", "stone")
	m.prism(M.rect(54, 13, 0, 33.5), 2.6, 17.6, "casemate", "stone")
	m.prism(M.rect(13, 56, -20.5, 0), 2.6, 17.6, "casemate", "stone")
	m.prism(M.rect(13, 56, 20.5, 0), 2.6, 17.6, "casemate", "stone")
	# Stone cornice belt and parapet embrasure wall.
	m.tint = Color(0.68, 0.65, 0.60)
	m.cornice(M.rect(54.2, 80.2), 16.6, 0.8, 0.45)
	m.tint = BRICK
	m.prism(M.rect(54.0, 2.0, 0, -39.0), 17.6, 19.1, "brickwall", "stone")
	m.prism(M.rect(54.0, 2.0, 0, 39.0), 17.6, 19.1, "brickwall", "stone")
	m.prism(M.rect(2.0, 76.0, -26.0, 0), 17.6, 19.1, "brickwall", "stone")
	m.prism(M.rect(2.0, 76.0, 26.0, 0), 17.6, 19.1, "brickwall", "stone")
	# Historic white iron/brick lighthouse turret on the north-west parapet corner (20.6 m).
	m.tint = Color(0.90, 0.88, 0.84)
	m.lathe(PackedVector2Array([Vector2(1.8, 17.6), Vector2(1.5, 19.4), Vector2(1.7, 19.6), Vector2(1.1, 20.1), Vector2(0.15, 20.6)]), 10 if m.lod < 2 else 6, "metal", -22.5, -35.5)
	m.pt(Vector3(-22.5, 19.8, -35.5), 0.35, WARM, 7.0)

## Alcatraz Cellhouse & Lighthouse (26.0 m).
static func alcatraz(m: M) -> void:
	var y0 := -4.0 - m.drop
	m.tint = Color(0.76, 0.73, 0.66)
	m.flood = Vector2(0.32, 0.18)
	# Main weathered concrete cellblock (42 x 98 m).
	m.prism(M.rect(42, 98, 0, 4), y0, 13.8, "prison", "roof")
	m.cornice(M.rect(42, 98, 0, 4), 13.0, 0.8, 0.35)
	# Administration wing at the south-east end.
	m.prism(M.rect(32, 20, -4, -44), y0, 11.4, "barracks", "roof")
	# Roof monitor / skylight ridge along cellblock spine.
	m.prism(M.rect(12, 74, 0, 4), 13.8, 16.0, "concrete", "roof")
	# Iconic octagonal white concrete Alcatraz Lighthouse rising to 26.0 m.
	m.tint = Color(0.92, 0.90, 0.86)
	m.flood = Vector2(0.55, 0.45)
	m.frustum(M.ngon(8, 3.2, 14.0, -34.0), y0, M.ngon(8, 2.2, 14.0, -34.0), 21.8, "stone")
	m.prism(M.ngon(8, 2.8, 14.0, -34.0), 21.8, 22.5, "stone", "stone")
	m.tint = Color(0.18, 0.19, 0.20)
	m.prism(M.ngon(8, 1.8, 14.0, -34.0), 22.5, 24.4, "metal", "")
	m.dome(14.0, -34.0, 24.4, 1.9, 1.6, 8, "metal", 3)
	# Bright warm lighthouse lantern beacon visible across the Bay!
	m.pt(Vector3(14.0, 23.6, -34.0), 1.4, Color(1.0, 0.92, 0.72), 18.0, 2.0, 0.23)

## Alcatraz Building 64 Barracks above the dock (21.0 m).
static func barracks(m: M) -> void:
	var y0 := -4.0 - m.drop
	m.tint = Color(0.75, 0.72, 0.65)
	m.flood = Vector2(0.25, 0.12)
	m.prism(M.rect(82, 24), y0, 17.5, "barracks", "roof")
	m.cornice(M.rect(82, 24), 16.8, 0.7, 0.35)
	for x: float in [-28.0, 0.0, 28.0]:
		m.prism(M.rect(14, 26.5, x, 0), y0, 19.2, "barracks", "roof")
	m.prism(M.rect(20, 10), 17.5, 21.0, "concrete", "roof")

## Alcatraz Water Tower: 6 braced steel legs supporting a riveted tank (28.7 m).
static func water_tower(m: M) -> void:
	var y0 := -3.0 - m.drop
	m.tint = Color(0.56, 0.60, 0.62)
	m.flood = Vector2(0.25, 0.20)
	var legs := 6
	for i in legs:
		var a := TAU * i / legs
		var b := TAU * ((i + 1) % legs) / legs
		var p0 := Vector3(cos(a) * 6.2, y0, sin(a) * 6.2)
		var p1 := Vector3(cos(a) * 4.8, 16.5, sin(a) * 4.8)
		m.bar(p0, p1, 0.45, "steelwork")
		if m.lod < 2:
			var q0 := Vector3(cos(b) * 6.2, y0, sin(b) * 6.2)
			var q1 := Vector3(cos(b) * 4.8, 16.5, sin(b) * 4.8)
			var pm := p0.lerp(p1, 0.5)
			var qm := q0.lerp(q1, 0.5)
			m.bar(pm, qm, 0.25, "steelwork")
			m.wire(p0, qm, 0.08, m.tint, 0.15)
			m.wire(q0, pm, 0.08, m.tint, 0.15)
			m.wire(pm, q1, 0.08, m.tint, 0.15)
			m.wire(qm, p1, 0.08, m.tint, 0.15)
	m.bar(Vector3(0, y0, 0), Vector3(0, 16.5, 0), 0.9, "steelwork")
	var n: int = [16, 10, 6][m.lod]
	m.tint = Color(0.62, 0.66, 0.68)
	m.lathe(PackedVector2Array([Vector2(0.6, 14.5), Vector2(4.9, 16.5), Vector2(4.9, 25.0), Vector2(5.2, 25.2), Vector2(0.15, 28.7)]), n, "metal")

## Cliff House: neoclassical cream-stucco dining pavilion above Ocean Beach (13.0 m).
static func cliff_house(m: M) -> void:
	var y0 := -7.0 - m.drop
	# Dark basalt bluff retaining base.
	m.tint = Color(0.32, 0.30, 0.28)
	m.flood = Vector2(0.25, 0.15)
	m.prism(M.rect(68, 30), y0, 0.6, "block", "stone")
	# Main 1909 neoclassical cream-concrete wing.
	m.tint = Color(0.90, 0.87, 0.80)
	m.flood = Vector2(0.65, 0.40)
	m.prism(M.rect(46, 22, -8, 0), 0.6, 10.6, "civic", "roof")
	m.cornice(M.rect(46, 22, -8, 0), 9.8, 0.8, 0.55)
	m.prism(M.rect(20, 23, -8, 0), 10.6, 13.0, "stone", "roof")
	# Panoramic glass dining wing on the ocean side (+X).
	m.tint = Color(0.66, 0.74, 0.78)
	m.prism(M.rect(20, 18, 22, 2), 0.6, 8.6, "lobby", "roof")
	if m.lod < 2:
		for i in 5:
			m.arch_window(Vector3(-24.0 + i * 8.0, 2.2, -11.08), Vector3(-1, 0, 0), 3.6, 5.4, WARM, 1.2, 0.25)
			m.arch_window(Vector3(-24.0 + i * 8.0, 2.2, 11.08), Vector3(1, 0, 0), 3.6, 5.4, WARM, 1.1, 0.25)
	m.pool(Vector3(-8, 0.7, -14.0), Vector3(20, 0, 0), Vector3(0, 0, 6), WARM, 0.6)

## Waterfront brick ballpark (215 x 205 m, 42.0 m light towers).
static func ballpark(m: M) -> void:
	var y0 := -3.0 - m.drop
	# Green grass outfield & infield diamond.
	m.tint = Color(0.18, 0.34, 0.14)
	m.flood = Vector2(0.45, 0.45)
	m.prism(M.ngon(16, 88.0), y0, 1.0, "leaf", "leaf")
	# Horseshoe 3-tier retro red-brick grandstand wrapping south, west, and north-west.
	m.tint = BRICK
	m.flood = Vector2(0.50, 0.30)
	var segs := 14 if m.lod < 2 else 8
	for i in segs:
		var a0 := lerpf(-2.15, 1.55, float(i) / segs)
		var a1 := lerpf(-2.15, 1.55, float(i + 1) / segs)
		var r_in := 76.0
		var r_out := 98.0
		var p := PackedVector2Array([
			Vector2(cos(a0) * r_in, sin(a0) * r_in), Vector2(cos(a1) * r_in, sin(a1) * r_in),
			Vector2(cos(a1) * r_out, sin(a1) * r_out), Vector2(cos(a0) * r_out, sin(a0) * r_out)])
		m.prism(p, y0, 25.5, "stand", "roof")
	# Iconic right-field brick arcade wall overlooking the bay.
	m.prism(M.rect(10.0, 96.0, 82.0, -8.0), y0, 11.5, "brickwall", "stone")
	# Center-field scoreboard pavilion.
	m.tint = Color(0.14, 0.16, 0.18)
	m.box(Vector3(46.0, 21.0, -76.0), Vector3(44.0, 18.0, 4.0), "metal")
	m.gq(Vector3(26.0, 14.0, -73.8), Vector3(66.0, 14.0, -73.8), Vector3(66.0, 28.0, -73.8), Vector3(26.0, 28.0, -73.8), Vector3(0, 0, 1), Color(0.95, 0.85, 0.62), 1.4)
	# 6 tall steel stadium light towers rising to 42.0 m.
	m.tint = Color(0.24, 0.28, 0.30)
	for i in 6:
		var a := lerpf(-2.0, 1.4, float(i) / 5.0)
		var x := cos(a) * 90.0
		var z := sin(a) * 90.0
		m.bar(Vector3(x, 24.0, z), Vector3(x, 42.0, z), 1.4, "steelwork")
		m.box(Vector3(x, 40.5, z), Vector3(8.5, 4.0, 2.2), "metal")
		m.pt(Vector3(x, 40.5, z), 2.2, Color(1.0, 0.94, 0.84), 16.0)

## Pier 39 / Fisherman's Wharf: timber pier, colourful waterfront boathouses, and sea lion floats (13.0 m).
static func sea_lions(m: M) -> void:
	var wood := Color(0.36, 0.30, 0.25)
	var deck_y := 2.2
	# Heavy timber pier deck on dark pilings.
	m.tint = wood
	m.flood = Vector2(0.35, 0.20)
	m.prism(M.rect(36.0, 118.0), deck_y - 0.7, deck_y, "boards", "boards")
	if m.lod < 2:
		for iz in 12:
			for ix in 4:
				m.bar(Vector3((ix - 1.5) * 10.5, -2.5, (iz - 5.5) * 10.0), Vector3((ix - 1.5) * 10.5, deck_y - 0.6, (iz - 5.5) * 10.0), 0.55, "boards")
	# Colourful two-story waterfront timber village buildings along both sides of the pier walkway.
	var hues := [Color(0.58, 0.44, 0.34), Color(0.46, 0.56, 0.58), Color(0.68, 0.34, 0.28), Color(0.76, 0.68, 0.52)]
	for i in 4:
		var z := -38.0 + i * 25.0
		for sg: float in [-1.0, 1.0]:
			m.tint = hues[(i + (0 if sg < 0 else 2)) % 4]
			m.flood = Vector2(0.55, 0.35)
			m.prism(M.rect(11.5, 20.0, sg * 11.2, z), deck_y, deck_y + 6.4, "works", "")
			m.gable(sg * 11.2, z, 11.5, 20.0, deck_y + 6.4, 2.8, true, Color(0.28, 0.32, 0.34), "slate", "boards")
	# End-of-pier harbour cupola pavilion reaching 13.0 m.
	m.tint = Color(0.86, 0.82, 0.74)
	m.prism(M.ngon(8, 5.2, 0, -52.0), deck_y, deck_y + 6.8, "boards", "")
	m.frustum(M.ngon(8, 5.6, 0, -52.0), deck_y + 6.8, M.ngon(8, 0.15, 0, -52.0), 13.0, "slate")
	# Warm wharf globe lamps down the promenade.
	for i in 6:
		m.pt(Vector3(0, deck_y + 4.4, -44.0 + i * 18.0), 0.4, WARM, 8.0)
	# Floating wooden K-Dock pontoons beside the west edge (-X) with lounging sea lions!
	m.tint = Color(0.48, 0.42, 0.34)
	for i in 5:
		var fz := -34.0 + i * 17.0
		m.prism(M.rect(9.0, 12.5, -26.5, fz), -0.2, 0.32, "boards", "boards")
		if m.lod == 0:
			m.tint = Color(0.26, 0.20, 0.16)
			for k in 3:
				m.box(Vector3(-28.5 + k * 2.1, 0.62, fz - 3.0 + k * 2.8), Vector3(0.8, 0.55, 1.9), "plaster")
			m.tint = Color(0.48, 0.42, 0.34)
