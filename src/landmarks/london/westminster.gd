extends RefCounted
## Westminster & Royal London landmarks:
## - Elizabeth Tower (Big Ben) & Palace of Westminster
## - London Eye (static A-frame base + separate rotating wheel)
## - Buckingham Palace & Victoria Memorial
const M := preload("res://src/landmarks/london/london_mesh.gd")

const HONEY_STONE := Color(0.84, 0.74, 0.56)
const HONEY_DARK := Color(0.68, 0.58, 0.43)
const PORTLAND := Color(0.84, 0.81, 0.75)
const SLATE := Color(0.24, 0.27, 0.31)
const GOLD := Color(0.95, 0.78, 0.28)
const DIAL_GLOW := Color(1.0, 0.88, 0.56)
const DARK_IRON := Color(0.14, 0.14, 0.15)
const WHITE_STEEL := Color(0.90, 0.92, 0.94)

## Palace of Westminster + Elizabeth Tower (Big Ben) + Victoria Tower.
## Anchor: Palace centre (lat=51.49940, lon=-0.12465, heading=6.3 so -Z is North toward Westminster Bridge, +X is East facing the Thames).
static func palace_westminster(m: M) -> void:
	var lo := -2.5 - m.drop

	# ---- Riverfront Terrace & Main Gothic Palace Range (260m N-S x 76m E-W)
	m.tint = HONEY_DARK
	m.flood = Vector2(0.55, 0.35)
	m.prism(M.rect(86.0, 266.0, 4.0, 0.0), lo, 3.8, "granite", "stone")

	# Main Thames riverfront facade (east side, x = +10..+42, z = -126..+126)
	m.tint = HONEY_STONE
	m.flood = Vector2(0.85, 0.72)
	m.prism(M.rect(34.0, 252.0, 24.0, 0.0), 3.6, 22.5, "westminster", "slate")
	m.cornice(M.rect(34.0, 252.0, 24.0, 0.0), 22.0, 1.3, 0.7, "stone")

	# Western Westminster Hall / Commons / Lords courtyard wings
	m.flood = Vector2(0.55, 0.45)
	m.prism(M.rect(42.0, 228.0, -16.0, 2.0), 3.6, 20.5, "westminster", "slate")
	m.prism(M.rect(24.0, 108.0, -28.0, -52.0), 3.6, 23.0, "westminster", "slate")

	# Projecting end pavilions & central riverfront pavilion
	m.flood = Vector2(0.95, 0.85)
	for zp: float in [-112.0, 0.0, 112.0]:
		var len_z := 28.0 if zp == 0.0 else 22.0
		m.prism(M.rect(38.0, len_z, 25.0, zp), 3.6, 26.5, "westminster", "slate")
		if m.lod < 2:
			m.tint = SLATE
			m.pyramid(25.0, zp, 34.0, len_z - 2.0, 26.5, 34.0, "slate")
			m.tint = HONEY_STONE

	# Gothic riverfront pinnacles (signature skyline rhythm!)
	if m.lod < 2:
		var step := 18.0 if m.lod == 0 else 36.0
		var z := -120.0
		while z <= 120.0:
			m.tint = HONEY_STONE
			m.flood = Vector2(0.8, 0.95)
			m.prism(M.rect(2.2, 2.2, 41.2, z), 21.5, 31.5, "gothic", "")
			m.pyramid(41.2, z, 2.2, 2.2, 31.5, 37.5, "stone")
			z += step

	# ---- Central Lobby Octagonal Lantern Spire (slender Gothic spire rising to 91m in the heart of the Palace)
	m.tint = HONEY_STONE
	m.flood = Vector2(0.85, 1.15)
	m.prism(M.ngon(8, 8.2, 4.0, 0.0), 21.0, 40.0, "gothic", "stone")
	m.frustum(M.ngon(8, 7.6, 4.0, 0.0), 40.0, M.ngon(8, 3.6, 4.0, 0.0), 62.0, "slate")
	m.prism(M.ngon(8, 3.4, 4.0, 0.0), 62.0, 74.0, "gothic", "stone")
	m.tint = SLATE
	m.frustum(M.ngon(8, 3.3, 4.0, 0.0), 74.0, M.ngon(8, 0.25, 4.0, 0.0), 91.0, "slate")
	m.pt(Vector3(4.0, 91.5, 0.0), 0.55, DIAL_GLOW, 6.0)

	# ---- Victoria Tower (South end: massive 23m square Gothic tower rising to 98.5m!)
	var vz := 124.0
	var vx := -14.0
	m.tint = HONEY_STONE
	m.flood = Vector2(0.95, 1.1)
	m.prism(M.rect(23.0, 23.0, vx, vz), lo, 86.0, "westminster", "stone")
	m.cornice(M.rect(23.0, 23.0, vx, vz), 84.5, 2.0, 1.2, "stone")
	# 4 corner octagonal turrets on Victoria Tower
	for sx: float in [-11.5, 11.5]:
		for sz: float in [-11.5, 11.5]:
			m.prism(M.ngon(8, 2.6, vx + sx, vz + sz), lo, 95.0, "gothic", "stone")
			m.tint = SLATE
			m.pyramid(vx + sx, vz + sz, 4.6, 4.6, 95.0, 102.0, "slate")
			m.tint = HONEY_STONE
	# Iron roof crown + tall flagstaff
	m.tint = SLATE
	m.pyramid(vx, vz, 20.0, 20.0, 86.0, 96.0, "slate")
	m.tint = GOLD
	m.bar(Vector3(vx, 95.0, vz), Vector3(vx, 114.0, vz), 0.35, "gold")
	m.beacon(Vector3(vx, 114.5, vz), 0.65)

	# ---- ELIZABETH TOWER (BIG BEN) — North end right beside Westminster Bridge!
	# Exact local position matching OSM (lon=-0.12457, lat=51.50070): x = +16.0, z = -142.0
	var bx := 16.0
	var bz := -142.0
	m.tint = HONEY_STONE
	m.flood = Vector2(1.05, 1.35)

	# Square stone shaft (12.4m x 12.4m, y = lo..54m) with Gothic vertical fluting
	m.prism(M.rect(12.4, 12.4, bx, bz), lo, 54.0, "gothic", "stone")
	# Corner buttress piers for strong Gothic silhouette
	if m.lod < 2:
		for sx: float in [-6.0, 6.0]:
			for sz: float in [-6.0, 6.0]:
				m.prism(M.rect(2.2, 2.2, bx + sx, bz + sz), lo, 67.5, "stone", "stone")

	# Cantilevered Clock Stage (y = 53.5..68.0m, 14.4m square)
	m.cornice(M.rect(12.8, 12.8, bx, bz), 52.8, 1.5, 1.1, "stone")
	m.flood = Vector2(1.25, 1.45)
	m.prism(M.rect(14.4, 14.4, bx, bz), 54.0, 68.0, "gothic", "stone")
	m.cornice(M.rect(14.4, 14.4, bx, bz), 67.5, 1.6, 1.1, "stone")

	# 4 GLOWING GOLDEN CLOCK FACES (7.2m diameter on N, S, E, W sides, centre y = 61.0m!)
	var clock_y := 61.0
	var dial_r := 3.65
	var faces := [
		[Vector3(0, 0, -1), Vector3(1, 0, 0)],   # North (facing Victoria Embankment & Westminster Bridge!)
		[Vector3(1, 0, 0),  Vector3(0, 0, 1)],   # East (facing Thames & London Eye!)
		[Vector3(0, 0, 1),  Vector3(-1, 0, 0)],  # South
		[Vector3(-1, 0, 0), Vector3(0, 0, -1)],  # West (facing Parliament Square & Whitehall!)
	]
	for f: Array in faces:
		var n: Vector3 = f[0]
		var rt: Vector3 = f[1]
		var center := Vector3(bx, clock_y, bz) + n * 7.30
		# Gilded square clock frame
		m.tint = GOLD
		m.obox(center - n * 0.08, rt * 4.4, Vector3.UP * 4.4, n * 0.14, "gold", false)
		# Backlit glowing opal-amber clock dial (crisp & readable so hands & markers stay sharp!)
		m.gdisc(center + n * 0.08, n, dial_r, 20 if m.lod == 0 else 12, DIAL_GLOW, 1.75, 5.0)
		# Dark iron chapter ring, 12 hour markers, and iconic clock hands (10:10)
		if m.lod < 2:
			for h in 12:
				var a := TAU * h / 12.0
				var p0 := center + n * 0.14 + (rt * sin(a) + Vector3.UP * cos(a)) * (dial_r * 0.70)
				var p1 := center + n * 0.14 + (rt * sin(a) + Vector3.UP * cos(a)) * (dial_r * 0.94)
				m.gline(p0, p1, 0.24 if h % 3 == 0 else 0.15, n, DARK_IRON, 0.15, 5.0)
			# Hour hand (pointing near 10 o'clock) & Minute hand (pointing near 2 o'clock)
			var h_dir := (rt * sin(-PI / 3.0) + Vector3.UP * cos(-PI / 3.0))
			var m_dir := (rt * sin(PI / 3.0) + Vector3.UP * cos(PI / 3.0))
			m.gline(center + n * 0.18, center + n * 0.18 + h_dir * (dial_r * 0.58), 0.38, n, DARK_IRON, 0.12, 5.0)
			m.gline(center + n * 0.19, center + n * 0.19 + m_dir * (dial_r * 0.86), 0.28, n, DARK_IRON, 0.12, 5.0)
			m.gdisc(center + n * 0.20, n, 0.40, 8, GOLD, 1.1, 5.0)
		# Subtle distant glow sprite (tight radius so it doesn't poke out the tower sides!)
		m.pt(center + n * 0.2, 0.95, DIAL_GLOW, 4.5)

	# Open Belfry Stage (y = 68..76m) with warm golden interior glow
	m.tint = SLATE
	m.flood = Vector2(0.7, 0.9)
	m.frustum(M.rect(14.6, 14.6, bx, bz), 68.2, M.rect(10.6, 10.6, bx, bz), 74.5, "slate")
	m.tint = HONEY_STONE
	m.prism(M.rect(9.4, 9.4, bx, bz), 74.0, 80.5, "gothic", "stone")
	# Warm glowing belfry lantern windows
	for f: Array in faces:
		var n: Vector3 = f[0]
		var rt: Vector3 = f[1]
		var c := Vector3(bx, 77.2, bz) + n * 4.8
		m.gq(c - rt * 3.0 - Vector3.UP * 2.2, c + rt * 3.0 - Vector3.UP * 2.2,
			c + rt * 3.0 + Vector3.UP * 2.2, c - rt * 3.0 + Vector3.UP * 2.2, n, DIAL_GLOW, 2.8)

	# Steep Gothic Slate Spire (y = 80.5..95.5m) + Gilded Finial & Ayrton Light!
	m.tint = SLATE
	m.frustum(M.rect(9.8, 9.8, bx, bz), 80.2, M.rect(1.6, 1.6, bx, bz), 92.5, "slate")
	m.tint = GOLD
	m.pyramid(bx, bz, 2.2, 2.2, 92.0, 96.5, "gold")
	m.bar(Vector3(bx, 95.5, bz), Vector3(bx, 99.5, bz), 0.25, "gold")
	# Ayrton Light (warm golden parliamentary beacon!)
	m.pt(Vector3(bx, 93.5, bz), 1.4, Color(1.0, 0.92, 0.65), 14.0)
	m.beacon(Vector3(bx, 99.8, bz), 0.6)

	# Warm floodlight pools along the palace base
	m.pool(Vector3(bx, 4.2, bz - 8.0), Vector3(14, 0, 0), Vector3(0, 0, 14), DIAL_GLOW, 1.1)


## London Eye — static cantilevered A-frame support base anchored on the South Bank embankment.
## Anchor: lat=51.50334, lon=-0.11968, heading=7.3 (wheel plane runs along local Z = N-S; +X is East inland, -X is West over the Thames).
static func london_eye_base(m: M) -> void:
	var lo := -2.5 - m.drop
	var hub := Vector3(0.0, 75.0, 0.0)
	var foot_x := 28.0       # inland embankment footing (+X = east)
	var foot_z := 26.0

	# Embankment concrete & granite foundation plinth
	m.tint = PORTLAND
	m.flood = Vector2(0.5, 0.3)
	m.prism(M.rect(18.0, 62.0, foot_x, 0.0), lo, 4.5, "granite", "stone")

	# Twin massive angled white steel A-frame legs rising from South Bank embankment to the spindle hub!
	m.tint = WHITE_STEEL
	m.flood = Vector2(0.8, 1.1)
	m.bar(Vector3(foot_x, 3.5, -foot_z), hub + Vector3(3.5, 0.0, 0.0), 3.2, "steel")
	m.bar(Vector3(foot_x, 3.5,  foot_z), hub + Vector3(3.5, 0.0, 0.0), 3.2, "steel")
	# Horizontal cross-bracing between A-frame legs
	m.bar(Vector3(foot_x * 0.62, 32.0, -foot_z * 0.60), Vector3(foot_x * 0.62, 32.0, foot_z * 0.60), 1.8, "steel")
	m.bar(Vector3(foot_x * 0.34, 52.0, -foot_z * 0.30), Vector3(foot_x * 0.34, 52.0, foot_z * 0.30), 1.5, "steel")
	# Backstay tension cables anchoring the hub inland
	for sz: float in [-18.0, -8.0, 8.0, 18.0]:
		m.wire(hub + Vector3(3.5, 0.0, 0.0), Vector3(foot_x + 14.0, 3.5, sz), 0.24, WHITE_STEEL, 0.5)
	# Central cantilevered steel spindle housing
	m.bar(hub + Vector3(6.0, 0.0, 0.0), hub + Vector3(-5.5, 0.0, 0.0), 4.6, "steel")
	m.pt(hub + Vector3(-6.0, 0.0, 0.0), 2.2, Color(0.95, 0.42, 0.88), 11.0)
	m.pt(hub + Vector3(6.5, 0.0, 0.0), 2.2, Color(0.95, 0.42, 0.88), 11.0)


## London Eye — rotating wheel assembly (built centred at origin (0, 0, 0) in the Y-Z plane so london.gd rotates it smoothly around local X!).
static func london_eye_wheel(m: M) -> void:
	var r_out := 60.0
	var r_in := 55.2
	var segs := 32 if m.lod == 0 else (24 if m.lod == 1 else 16)
	var rim_col := Color(0.92, 0.94, 0.96)
	var pod_glow := Color(1.0, 0.88, 0.72)
	var rim_neon := Color(0.88, 0.32, 0.95)   # Iconic London Eye dusk magenta-violet rim lighting!

	m.tint = rim_col
	m.flood = Vector2(0.95, 0.95)
	for i in segs:
		var a0 := TAU * i / segs
		var a1 := TAU * (i + 1) / segs
		var p0 := Vector3(0.0, sin(a0) * r_out, cos(a0) * r_out)
		var p1 := Vector3(0.0, sin(a1) * r_out, cos(a1) * r_out)
		var q0 := Vector3(0.0, sin(a0) * r_in, cos(a0) * r_in)
		var q1 := Vector3(0.0, sin(a1) * r_in, cos(a1) * r_in)

		# Outer dual steel rims + inner chord (triangular truss section)
		m.bar(p0 + Vector3(-2.6, 0, 0), p1 + Vector3(-2.6, 0, 0), 0.75, "steel")
		m.bar(p0 + Vector3( 2.6, 0, 0), p1 + Vector3( 2.6, 0, 0), 0.75, "steel")
		m.bar(q0, q1, 0.85, "steel")
		if m.lod < 2:
			m.bar(p0 + Vector3(-2.6, 0, 0), q0, 0.45, "steel")
			m.bar(p0 + Vector3( 2.6, 0, 0), q0, 0.45, "steel")
			m.bar(p0 + Vector3(-2.6, 0, 0), p0 + Vector3(2.6, 0, 0), 0.42, "steel")

		# Radial tensioned bicycle-spoke cables to hub
		if m.lod < 2 or i % 2 == 0:
			m.wire(Vector3(-3.2, 0, 0), q0, 0.14, rim_col, 0.45, 0.0)
			m.wire(Vector3( 3.2, 0, 0), q0, 0.14, rim_col, 0.45, 0.0)

		# Iconic glowing glass passenger capsule mounted outside the outer rim (32 capsules!)
		var rad_dir := Vector3(0.0, sin(a0), cos(a0))
		var tan_dir := Vector3(0.0, cos(a0), -sin(a0))
		var pod_c := rad_dir * (r_out + 2.6)
		m.tint = Color(0.88, 0.93, 0.98)
		m.obox(pod_c, Vector3(3.4, 0, 0), rad_dir * 1.65, tan_dir * 2.1, "city_glass", true)
		# Warm illuminated cabin light + magenta rim accent visible across Westminster & the Thames!
		m.pt(pod_c, 1.6, pod_glow, 9.5)
		if i % 2 == 0:
			m.pt(p0, 2.0, rim_neon, 8.5)
		m.tint = rim_col


## Buckingham Palace & Victoria Memorial (facing ENE straight down The Mall!).
## Anchor: lat=51.50135, lon=-0.14245, heading=56.5 (-Z points ENE straight down The Mall!).
static func buckingham_palace(m: M) -> void:
	var lo := -2.5 - m.drop

	# ---- Stately Portland-Stone East Front (108m wide x 24m high) + Courtyard Wings
	m.tint = PORTLAND
	m.flood = Vector2(0.88, 0.72)
	# Main East Front range facing The Mall (local z = -34..-10)
	m.prism(M.rect(108.0, 24.0, 0.0, -22.0), lo, 23.0, "palace", "slate")
	m.cornice(M.rect(108.0, 24.0, 0.0, -22.0), 22.5, 1.5, 1.0, "portland")
	# North & South courtyard wings + West State Rooms range
	m.flood = Vector2(0.45, 0.35)
	m.prism(M.rect(24.0, 82.0, -42.0, 20.0), lo, 21.5, "palace", "slate")
	m.prism(M.rect(24.0, 82.0,  42.0, 20.0), lo, 21.5, "palace", "slate")
	m.prism(M.rect(108.0, 24.0,  0.0, 52.0), lo, 22.0, "palace", "slate")

	# Central pedimented portico & royal balcony facing The Mall!
	m.flood = Vector2(1.15, 0.95)
	m.prism(M.rect(28.0, 5.0, 0.0, -35.5), lo, 24.2, "palace", "portland")
	# Triangular classical pediment above central balcony
	m.bq(Vector3(-14.5, 24.2, -38.1), Vector3(14.5, 24.2, -38.1), Vector3(0.0, 29.8, -38.1), Vector3(0.0, 29.8, -38.1), Vector3(0, 0, -1), "portland")
	m.bq(Vector3(-14.5, 24.2, -33.0), Vector3(14.5, 24.2, -33.0), Vector3(0.0, 29.8, -33.0), Vector3(0.0, 29.8, -33.0), Vector3(0, 0, 1), "portland")
	# Projecting end pavilions on the East Front
	for sx: float in [-42.0, 42.0]:
		m.prism(M.rect(20.0, 4.0, sx, -35.0), lo, 24.2, "palace", "portland")
	# Classical pilasters along the East Front
	if m.lod < 2:
		for i in range(-48, 49, 8):
			m.column(Vector2(float(i), -34.4), 5.0, 22.0, 0.65, 8, "portland")
	# Royal Standard flagstaff
	m.tint = GOLD
	m.bar(Vector3(0.0, 29.5, -35.5), Vector3(0.0, 42.0, -35.5), 0.28, "gold")

	# Forecourt stone balustrade & gilded gates
	m.tint = DARK_IRON
	m.box(Vector3(0.0, 2.2, -56.0), Vector3(92.0, 4.4, 0.6), "steel")
	m.tint = PORTLAND
	for gx: float in [-46.0, -16.0, 16.0, 46.0]:
		m.prism(M.rect(3.0, 3.0, gx, -56.0), lo, 6.2, "portland", "stone")
		m.pt(Vector3(gx, 6.8, -56.0), 0.85, DIAL_GLOW, 7.5)

	# ---- Victoria Memorial (white marble pedestal + tall gilded Winged Victory at local z = -102m in front of palace!)
	var vz := -104.0
	m.tint = Color(0.92, 0.90, 0.86)
	m.flood = Vector2(1.0, 1.15)
	m.prism(M.ngon(16, 15.0, 0.0, vz), lo, 2.2, "portland", "stone")
	m.prism(M.ngon(8, 8.5, 0.0, vz), 2.0, 7.5, "portland", "stone")
	m.prism(M.rect(5.5, 5.5, 0.0, vz), 7.5, 19.5, "portland", "stone")
	m.tint = GOLD
	m.flood = Vector2(1.3, 1.5)
	m.dome(0.0, vz, 19.5, 2.0, 5.5, 10, "gold")
	m.pt(Vector3(0.0, 24.5, vz), 1.6, Color(1.0, 0.84, 0.35), 11.0)
	m.pool(Vector3(0.0, 0.3, -46.0), Vector3(36, 0, 0), Vector3(0, 0, 16), DIAL_GLOW, 0.95)
