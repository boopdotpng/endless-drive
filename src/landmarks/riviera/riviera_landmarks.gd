class_name RivieraLandmarks
## Hand-modeled iconic French Riviera landmarks (Nice -> Villefranche -> Eze -> Monaco):
##   - Monte Carlo Casino (Casino de Monte-Carlo) & manicured Place du Casino fountain plaza
##   - Port Hercule Marina & Illuminated Superyachts (Monaco Harbour)
##   - Prince's Palace on the Rock of Monaco (Le Rocher citadel)
##   - Villefranche-sur-Mer Citadel (Citadelle Saint-Elme) & Bay Yachts
##   - Pont du Diable Stone Viaduct (Moyenne Corniche at Eze-Village)
##   - Tour Bellanda & Colline du Chateau ramparts overlooking Nice Promenade des Anglais
const M := preload("res://src/landmarks/riviera/riviera_mesh.gd")
const Styles := preload("res://src/landmarks/riviera/riviera_styles.gd")

const LAT0 := 43.7220
const LON0 := 7.3515

const ENTRIES: Array[Dictionary] = [
	{id = "casino_monte_carlo",   name = "Casino de Monte-Carlo",          lat = 43.73928, lon = 7.42810, heading = 338.0, h = 38.0, sea = false, foot = Vector2(72, 64), lift = 6.5},
	{id = "port_hercule_marina",  name = "Port Hercule Superyachts",       lat = 43.73510, lon = 7.42480, heading =   0.0, h = 24.0, sea = true,  foot = Vector2.ZERO},
	{id = "princes_palace",       name = "Prince's Palace of Monaco",      lat = 43.73115, lon = 7.42025, heading =  32.0, h = 36.0, sea = false, foot = Vector2(90, 74), lift = 3.0},
	{id = "villefranche_citadel", name = "Citadelle de Villefranche",      lat = 43.70155, lon = 7.31100, heading = 118.0, h = 26.0, sea = false, foot = Vector2(100, 92)},
	{id = "villefranche_yachts",  name = "Rade de Villefranche Yachts",    lat = 43.70220, lon = 7.31680, heading =   0.0, h = 22.0, sea = true,  foot = Vector2.ZERO},
	{id = "eze_viaduct",          name = "Viaduc d'Eze (Pont du Diable)",  lat = 43.72975, lon = 7.35827, heading =  88.0, h = 42.0, sea = false, foot = Vector2.ZERO},
	{id = "bellanda_tower",       name = "Tour Bellanda (Nice)",           lat = 43.69415, lon = 7.28100, heading = 210.0, h = 28.0, sea = false, foot = Vector2(40, 40)},
]

static func entry(id: String) -> Dictionary:
	for e in ENTRIES:
		if e.id == id:
			return e
	return {}

static func lod_near(e: Dictionary) -> float:
	return 750.0 if e.id in ["casino_monte_carlo", "port_hercule_marina", "princes_palace"] else 520.0

static func lod_mid(e: Dictionary) -> float:
	return 3200.0 if e.id in ["princes_palace", "port_hercule_marina", "villefranche_citadel"] else 2200.0

static func to_map(lat: float, lon: float, lat0 := LAT0, lon0 := LON0) -> Vector2:
	var f := deg_to_rad(lat0)
	return Vector2((lon - lon0) * (111412.84 * cos(f) - 93.5 * cos(3.0 * f)), -(lat - lat0) * (111132.95 - 559.85 * cos(2.0 * f)))

static func basis(heading: float) -> Basis:
	return Basis(Vector3.UP, -deg_to_rad(heading))

static func xform(e: Dictionary, gy := 0.0, lat0 := LAT0, lon0 := LON0) -> Transform3D:
	var p := to_map(e.lat, e.lon, lat0, lon0)
	return Transform3D(basis(e.heading), Vector3(p.x, gy, p.y))

static func build(id: String, lod := 0, opts := {}) -> Dictionary:
	var m := M.new()
	m.lod = clampi(lod, 0, 2)
	m.seed = fposmod(id.hash() * 0.000123, 1.0) * 0.98 + 0.01
	m.drop = opts.get("drop", 0.0)
	m.opts = opts
	match id:
		"casino_monte_carlo":   _casino_monte_carlo(m)
		"port_hercule_marina":  _port_hercule_marina(m)
		"princes_palace":       _princes_palace(m)
		"villefranche_citadel": _villefranche_citadel(m)
		"villefranche_yachts":  _villefranche_yachts(m)
		"eze_viaduct":          _eze_viaduct(m)
		"bellanda_tower":       _bellanda_tower(m)
		_:
			push_error("RivieraLandmarks: unknown id " + id)
			return {}
	return m.arrays()

static var _mats := {}
static func materials() -> Dictionary:
	if _mats.is_empty():
		CityMaterials.ensure_globals()
		var g: Array[Vector4] = []
		var k: Array[Vector4] = []
		var f: Array[Vector4] = []
		var l: Array[Vector3] = []
		for r: Array in Styles.ROWS.values():
			g.append(Vector4(r[0], r[1], r[2], r[3]))
			k.append(Vector4(r[4], r[5], r[6], r[7]))
			f.append(Vector4(r[8], r[9], 0, 0))
			l.append(Vector3(r[10], r[11], r[12]))
		var b := _mat("body")
		b.set_shader_parameter("grid", g)
		b.set_shader_parameter("look", k)
		b.set_shader_parameter("finish", f)
		b.set_shader_parameter("lamp", l)
		b.set_shader_parameter("noise_tex", load(CityMaterials.TEXTURES + "noise.res"))
		b.set_shader_parameter("asphalt_tex", load(CityMaterials.TEXTURES + "asphalt.res"))
		var p := _mat("points")
		p.render_priority = 2
		_mats = {"body": b, "glow": _mat("glow"), "points": p, "pools": _mat("pools")}
	return _mats

static func set_haze(beta: float, ceiling := 1e5) -> void:
	if _mats.has("points"):
		_mats.points.set_shader_parameter("haze", Vector2(beta, ceiling))

static func _mat(n: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://src/landmarks/riviera/shaders/%s.gdshader" % n)
	return m

# ==============================================================================
# 1. CASINO DE MONTE-CARLO (Belle Epoque twin-turreted palace + Place du Casino)
# ==============================================================================
static func _casino_monte_carlo(m: M) -> void:
	var cream := Color(0.92, 0.86, 0.74)
	var warm_stone := Color(0.86, 0.78, 0.64)
	var copper := Color(0.28, 0.56, 0.48)
	var gold := Color(0.96, 0.78, 0.34)
	var amber := Color(1.0, 0.74, 0.32)
	var drop := maxf(m.drop, 4.0)

	# Grounded marble & limestone podium extending cleanly into sloping Monte Carlo hillside
	m.tint = warm_stone
	m.flood = Vector2(0.8, 0.5)
	m.prism(M.rect(64.0, 44.0, 0.0, 4.0), -drop, 2.2, "limestone", "marble")

	# Grand symmetrical ceremonial entrance steps facing Place du Casino (-Z)
	for step in 5:
		var y0 := 0.0 + step * 0.44
		var w := 24.0 - step * 0.8
		m.box(Vector3(0.0, y0 + 0.22, -19.2 + step * 0.7), Vector3(w, 0.44, 1.4), "marble")

	# Main Belle Epoque palace body (ornate cream limestone with tall warmly lit arched windows)
	m.tint = cream
	m.flood = Vector2(1.45, 0.65)
	m.prism(M.rect(56.0, 34.0, 0.0, 3.0), 2.2, 16.5, "casino_win", "roof")
	m.cornice(M.rect(56.0, 34.0, 0.0, 3.0), 16.2, 0.9, 1.1, "limestone")
	m.cornice(M.rect(56.0, 34.0, 0.0, 3.0), 9.4, 0.45, 0.55, "limestone")

	# Projecting central atrium pavilion & grand portico facing -Z
	m.flood = Vector2(1.85, 0.95)
	m.prism(M.rect(24.0, 8.0, 0.0, -15.5), 2.2, 18.2, "casino_win", "limestone")
	m.cornice(M.rect(24.0, 8.0, 0.0, -15.5), 17.8, 0.85, 1.0, "limestone")

	# Sculptural classical triangular pediment & gilded central crest medallion
	var ped_w := 12.2
	var ped_y := 18.6
	var ped_top := 23.4
	var ped_z := -19.6
	m.bq(Vector3(-ped_w, ped_y, ped_z), Vector3(ped_w, ped_y, ped_z), Vector3(0.0, ped_top, ped_z), Vector3(0.0, ped_top, ped_z), Vector3.FORWARD, "limestone")
	m.box(Vector3(0.0, ped_y + 1.8, ped_z + 2.8), Vector3(21.0, 3.6, 5.4), "limestone")
	m.tint = gold
	m.gdisc(Vector3(0.0, ped_y + 2.0, ped_z - 0.12), Vector3.FORWARD, 1.55, 14, Color(1.0, 0.82, 0.36), 2.8)

	# Classical Ionic colonnade along front portico + ornate glass-and-gold porte-cochere canopy
	m.tint = cream
	m.flood = Vector2(1.7, 1.1)
	for i in 6:
		var cx := lerpf(-10.0, 10.0, i / 5.0)
		m.column(Vector2(cx, -20.2), 2.2, 16.5, 0.55, 10, "pilaster")
	m.tint = gold
	m.box(Vector3(0.0, 7.2, -21.8), Vector3(17.0, 0.42, 4.4), "gold")
	m.gq(Vector3(-8.2, 6.95, -19.8), Vector3(8.2, 6.95, -19.8), Vector3(8.2, 6.95, -23.8), Vector3(-8.2, 6.95, -23.8), Vector3.DOWN, amber, 2.6)

	# Iconic TWIN BELLE EPOQUE TURRETS (flanking square drums + verdigris copper baroque cupolas + gilded spires!)
	for sx: float in [-1.0, 1.0]:
		var tx := sx * 18.2
		var tz := -13.5
		m.tint = cream
		m.flood = Vector2(1.75, 1.15)
		m.prism(M.rect(9.6, 9.6, tx, tz), 2.2, 20.5, "pilaster", "limestone")
		m.cornice(M.rect(9.6, 9.6, tx, tz), 20.0, 0.8, 0.85, "limestone")
		# Octagonal ornate lantern drum
		m.prism(M.ngon(8, 4.4, tx, tz, 0.5), 20.5, 24.4, "casino_win", "limestone")
		# Bulbous Baroque verdigris-copper cupola
		m.tint = copper
		m.flood = Vector2(1.3, 0.85)
		var cup := PackedVector2Array([
			Vector2(4.5, 24.4), Vector2(4.7, 26.0), Vector2(4.1, 28.0),
			Vector2(2.6, 30.2), Vector2(1.1, 31.8), Vector2(0.55, 32.8),
		])
		m.lathe(cup, 12 if m.lod == 0 else 8, "copper", tx, tz, true)
		# Gilded finial spire + warm lantern glow!
		m.tint = gold
		m.lathe(PackedVector2Array([Vector2(0.55, 32.8), Vector2(0.22, 35.2), Vector2(0.03, 37.0)]), 6, "gold", tx, tz, true)
		m.pt(Vector3(tx, 33.4, tz), 0.75, amber, 14.0, 1.0, sx * 0.25)

	# Grand vaulted Salle Garnier Opera roof dome behind the central facade
	m.tint = copper
	m.flood = Vector2(1.1, 0.7)
	m.frustum(M.rect(28.0, 22.0, 0.0, 5.0), 16.5, M.rect(21.0, 15.0, 0.0, 5.0), 23.8, "copper", "copper")
	m.tint = gold
	m.box(Vector3(0.0, 24.1, 5.0), Vector3(18.0, 0.65, 0.5), "gold")
	# Rear sea-facing Salle Garnier terrace pavilion overlooking the Mediterranean (+Z)
	m.tint = cream
	m.flood = Vector2(1.4, 0.8)
	m.prism(M.rect(34.0, 10.0, 0.0, 22.0), -drop, 14.5, "casino_win", "limestone")
	m.cornice(M.rect(34.0, 10.0, 0.0, 22.0), 14.2, 0.7, 0.8, "limestone")

	# Manicured Place du Casino Fountain Plaza in front (-Z)!
	var fz := -32.0
	m.tint = Color(0.90, 0.87, 0.80)
	m.flood = Vector2(0.9, 0.6)
	m.prism(M.ngon(18 if m.lod == 0 else 10, 9.2, 0.0, fz), -1.0, 0.75, "marble", "marble")
	# Shimmering turquoise-gold ornamental mirror basin
	m.gdisc(Vector3(0.0, 0.80, fz), Vector3.UP, 8.2, 16, Color(0.18, 0.76, 0.82), 1.45, 5.0)
	# Central sculptural gilded fountain tier
	m.tint = gold
	m.lathe(PackedVector2Array([Vector2(1.4, 0.75), Vector2(0.7, 2.2), Vector2(2.4, 2.8), Vector2(0.5, 4.2), Vector2(0.12, 5.2)]), 8, "gold", 0.0, fz, true)
	m.pt(Vector3(0.0, 5.4, fz), 0.9, Color(0.72, 0.96, 1.0), 12.0, 1.0, 0.1)

	# Classical Belle Epoque globe streetlamps & soft golden floodlight pools across Place du Casino!
	m.tint = Color(0.20, 0.24, 0.22)
	for i in 8:
		var a := TAU * i / 8.0 + 0.35
		var lx := cos(a) * 14.5
		var lz := fz + sin(a) * 12.5
		if m.lod < 2:
			m.box(Vector3(lx, 2.2, lz), Vector3(0.24, 4.4, 0.24), "steel")
		m.pt(Vector3(lx, 4.7, lz), 0.55, Color(1.0, 0.84, 0.50), 14.0, 0.0, i * 0.12)
		m.pool(Vector3(lx, 0.18, lz), Vector3(4.5, 0, 0), Vector3(0, 0, 4.5), amber, 1.2)

	# Warm plaza flood pools washing the grand entrance
	m.pool(Vector3(0.0, 2.35, -21.0), Vector3(14.0, 0, 0), Vector3(0, 0, 8.0), amber, 1.9)
	m.pool(Vector3(-18.2, 2.35, -18.5), Vector3(6.0, 0, 0), Vector3(0, 0, 6.0), amber, 1.5)
	m.pool(Vector3(18.2, 2.35, -18.5), Vector3(6.0, 0, 0), Vector3(0, 0, 6.0), amber, 1.5)


# ==============================================================================
# 2. PORT HERCULE MARINA & ILLUMINATED SUPERYACHTS (Monaco Harbour)
# ==============================================================================
static func _port_hercule_marina(m: M) -> void:
	var stone := Color(0.82, 0.77, 0.68)
	var warm_amber := Color(1.0, 0.72, 0.30)

	# Finger pontoons extending cleanly inside Port Hercule water basin (43.7338..43.7364, 7.4226..7.4272)
	m.tint = stone
	m.flood = Vector2(0.6, 0.4)
	for pz: float in [-85.0, 0.0, 85.0]:
		m.box(Vector3(-60.0, 0.45, pz), Vector3(155.0, 1.3, 6.5), "limestone")
		for k in 6:
			var lx := -128.0 + k * 27.0
			m.pt(Vector3(lx, 2.2, pz), 0.42, warm_amber, 10.0, 0.0, k * 0.15)

	# Harbour breakwater pierhead navigation lights (red port, green starboard)
	m.pt(Vector3(158.0, 6.5, -105.0), 0.95, Color(1.0, 0.12, 0.08), 20.0, 2.0, 0.1)
	m.pt(Vector3(158.0, 6.5, 92.0), 0.95, Color(0.12, 1.0, 0.42), 20.0, 2.0, 0.6)

	# Fleet of 20 gleaming illuminated luxury superyachts moored cleanly in Port Hercule!
	# [x, z, yaw_deg, length_m, beam_m, decks, hull_tint]
	var yachts := [
		# Row 0: Foreground superyachts moored right along Quai Albert 1er / Route de la Piscine!
		[-175.0,  -45.0,  86.0, 48.0,  8.8, 3, Color(0.97, 0.96, 0.95)],
		[-168.0,   12.0,  90.0, 56.0, 10.2, 4, Color(0.96, 0.96, 0.98)],
		[-155.0,   68.0,  85.0, 44.0,  8.2, 3, Color(0.16, 0.22, 0.34)],
		# Row 1: Mega-yachts along North Quai Louis II / Yacht Club
		[-95.0, -112.0,  95.0, 64.0, 11.2, 4, Color(0.96, 0.96, 0.98)],
		[-25.0, -116.0,  92.0, 56.0, 10.0, 3, Color(0.92, 0.94, 0.98)],
		[ 45.0, -114.0,  88.0, 68.0, 12.0, 4, Color(0.14, 0.20, 0.30)],
		[112.0, -106.0, 115.0, 52.0,  9.5, 3, Color(0.96, 0.95, 0.92)],
		# Row 2: Moored along North Pontoon
		[-105.0, -52.0,  88.0, 44.0,  8.4, 3, Color(0.96, 0.96, 0.97)],
		[ -48.0, -50.0,  90.0, 48.0,  8.8, 3, Color(0.95, 0.94, 0.92)],
		[  12.0, -48.0,  92.0, 54.0,  9.6, 3, Color(0.18, 0.24, 0.34)],
		[  75.0, -50.0,  96.0, 46.0,  8.6, 3, Color(0.96, 0.96, 0.98)],
		# Row 3: Central Basin Showcase Superyachts (right in front of Blvd Albert 1er!)
		[-108.0,  28.0,  88.0, 50.0,  9.2, 3, Color(0.97, 0.96, 0.95)],
		[ -42.0,  32.0,  90.0, 62.0, 11.0, 4, Color(0.96, 0.96, 0.98)],
		[  26.0,  30.0,  92.0, 52.0,  9.4, 3, Color(0.20, 0.28, 0.36)],
		[  92.0,  26.0,  98.0, 44.0,  8.2, 3, Color(0.95, 0.95, 0.96)],
		# Row 4: South Pontoon & Quai Antoine 1er (below Prince's Palace on Le Rocher!)
		[-98.0,   62.0,  85.0, 38.0,  7.4, 2, Color(0.96, 0.95, 0.92)],
		[-44.0,   62.0,  88.0, 42.0,  8.0, 3, Color(0.96, 0.96, 0.98)],
		[ 14.0,   60.0,  90.0, 46.0,  8.5, 3, Color(0.16, 0.22, 0.32)],
		[-78.0,  112.0,  82.0, 40.0,  7.8, 2, Color(0.96, 0.96, 0.97)],
		[-18.0,  114.0,  88.0, 48.0,  8.8, 3, Color(0.95, 0.94, 0.90)],
		[ 44.0,  110.0,  94.0, 58.0, 10.4, 4, Color(0.96, 0.96, 0.98)],
	]
	for idx in yachts.size():
		var y: Array = yachts[idx]
		_superyacht(m, Vector3(y[0], 0.0, y[1]), deg_to_rad(y[2]), y[3], y[4], y[5], y[6], idx * 0.17)


static func _villefranche_yachts(m: M) -> void:
	# Picturesque fleet of Riviera yachts anchored in sheltered turquoise Rade de Villefranche!
	var boats := [
		[-110.0, -70.0,  35.0, 42.0,  8.0, 3, Color(0.96, 0.96, 0.98)],
		[ -35.0, -95.0,  22.0, 34.0,  6.8, 2, Color(0.16, 0.24, 0.34)],
		[  45.0, -55.0,  40.0, 50.0,  9.2, 3, Color(0.97, 0.96, 0.94)],
		[ -85.0,  15.0,  28.0, 32.0,  6.4, 2, Color(0.96, 0.95, 0.92)],
		[  10.0,  25.0,  32.0, 46.0,  8.6, 3, Color(0.96, 0.96, 0.98)],
		[  95.0,  10.0,  18.0, 38.0,  7.2, 2, Color(0.18, 0.28, 0.36)],
		[ -55.0,  95.0,  38.0, 36.0,  7.0, 2, Color(0.95, 0.95, 0.96)],
		[  40.0, 105.0,  26.0, 54.0,  9.8, 3, Color(0.97, 0.96, 0.95)],
	]
	for idx in boats.size():
		var b: Array = boats[idx]
		_superyacht(m, Vector3(b[0], 0.0, b[1]), deg_to_rad(b[2]), b[3], b[4], b[5], b[6], idx * 0.23)


## Sculpted multi-deck Mediterranean superyacht with glowing salon decks & underwater harbour reflection pools!
static func _superyacht(m: M, pos: Vector3, yaw: float, length: float, beam: float, decks: int, hull_col: Color, ph: float) -> void:
	var keep := m.xf
	m.xf = keep * Transform3D(Basis(Vector3.UP, -yaw), pos)
	var hl := length * 0.5
	var hb := beam * 0.5
	var freeboard := 2.4 + decks * 0.55

	# Sculpted flared hull (waterline -> flared sheer deck)
	var p_water := PackedVector2Array([
		Vector2(0.0, -hl * 0.94),
		Vector2(hb * 0.65, -hl * 0.45),
		Vector2(hb * 0.88, hl * 0.15),
		Vector2(hb * 0.82, hl * 0.88),
		Vector2(-hb * 0.82, hl * 0.88),
		Vector2(-hb * 0.88, hl * 0.15),
		Vector2(-hb * 0.65, -hl * 0.45),
	])
	var p_deck := PackedVector2Array([
		Vector2(0.0, -hl),
		Vector2(hb * 0.78, -hl * 0.48),
		Vector2(hb, hl * 0.12),
		Vector2(hb * 0.94, hl * 0.92),
		Vector2(-hb * 0.94, hl * 0.92),
		Vector2(-hb, hl * 0.12),
		Vector2(-hb * 0.78, -hl * 0.48),
	])
	m.tint = hull_col
	m.flood = Vector2(0.18, 0.12)
	m.frustum(p_water, -0.5, p_deck, freeboard, "yacht_hull")
	m.tint = Color(0.68, 0.48, 0.30)
	m.cap(p_deck, freeboard, "yacht_teak")

	# Stepped white & tinted-glass luxury superstructure decks with glowing golden interiors
	var y := freeboard
	var warm_deck := Color(1.0, 0.78, 0.40)
	for d in decks:
		var frac := 1.0 - d * 0.22
		var dw := beam * (0.76 - d * 0.12)
		var dl := length * (0.58 - d * 0.13)
		var dz := hl * (0.10 + d * 0.04)
		var dh := 2.35
		m.tint = Color(0.95, 0.95, 0.97)
		m.flood = Vector2(0.22, 0.14)
		m.prism(M.rect(dw, dl, 0.0, dz), y, y + dh, "yacht_glass", "yacht_hull")
		# Warm golden deck-edge accent strip along both sides & aft terrace!
		if m.lod < 2:
			m.gq(Vector3(dw * 0.5 + 0.06, y + 0.18, dz - dl * 0.46), Vector3(dw * 0.5 + 0.06, y + 0.18, dz + dl * 0.46),
				Vector3(dw * 0.5 + 0.06, y + 0.42, dz + dl * 0.46), Vector3(dw * 0.5 + 0.06, y + 0.42, dz - dl * 0.46), Vector3.RIGHT, warm_deck, 2.2)
			m.gq(Vector3(-dw * 0.5 - 0.06, y + 0.18, dz + dl * 0.46), Vector3(-dw * 0.5 - 0.06, y + 0.18, dz - dl * 0.46),
				Vector3(-dw * 0.5 - 0.06, y + 0.42, dz - dl * 0.46), Vector3(-dw * 0.5 - 0.06, y + 0.42, dz + dl * 0.46), Vector3.LEFT, warm_deck, 2.2)
		y += dh

	# Sleek radar mast, satcom domes & glowing masthead anchor light!
	m.tint = Color(0.96, 0.96, 0.98)
	m.box(Vector3(0.0, y + 2.8, hl * 0.06), Vector3(0.45, 5.6, 0.95), "yacht_hull")
	if m.lod == 0:
		for sx: float in [-1.0, 1.0]:
			m.dome(sx * 1.4, hl * 0.06, y + 0.1, 0.85, 1.1, 8, "yacht_hull", 4)
	m.pt(Vector3(0.0, y + 6.0, hl * 0.06), 0.45, Color(1.0, 0.92, 0.72), 14.0, 1.0, ph)
	m.pt(Vector3(0.0, freeboard + 1.0, hl * 0.90), 0.55, warm_deck, 11.0, 0.0, ph + 0.3)

	# Glowing underwater turquoise/amber deck light reflections shimmering on the harbour water!
	m.pool(Vector3(0.0, 0.08, hl * 0.15), Vector3(beam * 1.15, 0, 0), Vector3(0, 0, length * 0.62), Color(0.18, 0.78, 0.90), 1.05)
	m.pool(Vector3(0.0, 0.09, hl * 0.48), Vector3(beam * 0.85, 0, 0), Vector3(0, 0, length * 0.35), warm_deck, 1.35)
	m.xf = keep


# ==============================================================================
# 3. PRINCE'S PALACE ON THE ROCK OF MONACO (Le Rocher fortified citadel)
# ==============================================================================
static func _princes_palace(m: M) -> void:
	var ochre := Color(0.88, 0.74, 0.54)
	var rock_wall := Color(0.76, 0.70, 0.60)
	var terra := Color(0.72, 0.34, 0.22)
	var amber := Color(1.0, 0.74, 0.34)
	var drop := maxf(m.drop, 18.0)

	# Massive battered cliffside fortress ramparts dropping deeply into Le Rocher!
	m.tint = rock_wall
	m.flood = Vector2(1.4, 0.6)
	m.frustum(M.rect(96.0, 74.0, 0.0, 0.0), -drop, M.rect(86.0, 66.0, 0.0, 0.0), 4.5, "fortress", "limestone")
	# Projecting star-bastion prow jutting out over Port Hercule (-Z)
	var bast := PackedVector2Array([Vector2(-24, -33), Vector2(0, -48), Vector2(24, -33), Vector2(18, -24), Vector2(-18, -24)])
	m.frustum(bast, -drop, bast, 4.2, "fortress", "limestone")

	# Renaissance fortified ochre palace courtyard wings (U-shaped grand palace)
	m.tint = ochre
	m.flood = Vector2(1.5, 0.75)
	# Central main wing
	m.prism(M.rect(64.0, 18.0, 0.0, 12.0), 4.2, 18.0, "palace_win", "roof")
	m.tint = terra
	m.hip_roof(0.0, 12.0, 65.5, 19.5, 18.0, 22.8, "terracotta")
	# West & East wings framing the Cour d'Honneur
	for sx: float in [-1.0, 1.0]:
		m.tint = ochre
		m.prism(M.rect(18.0, 38.0, sx * 27.0, -4.0), 4.2, 16.5, "palace_win", "roof")
		m.tint = terra
		m.hip_roof(sx * 27.0, -4.0, 19.2, 39.2, 16.5, 20.8, "terracotta")

	# Iconic crenellated medieval limestone watchtowers (Tour Sainte-Marie + corner bastion towers!)
	var towers := [
		[-32.0, -24.0, 11.5, 28.5, Color(0.86, 0.82, 0.74)],  # Tour Sainte-Marie (pale limestone)
		[ 32.0, -24.0, 10.5, 25.0, ochre],
		[-34.0,  18.0, 10.0, 24.0, ochre],
		[ 34.0,  18.0, 10.0, 24.0, ochre],
	]
	for t: Array in towers:
		var tx: float = t[0]
		var tz: float = t[1]
		var tw: float = t[2]
		var th: float = t[3]
		m.tint = t[4]
		m.flood = Vector2(1.7, 0.9)
		m.frustum(M.rect(tw + 1.6, tw + 1.6, tx, tz), -drop * 0.6, M.rect(tw, tw, tx, tz), th, "fortress", "limestone")
		m.cornice(M.rect(tw, tw, tx, tz), th - 1.1, 0.9, 0.85, "fortress")
		# Medieval merlons / crenellations along parapet
		if m.lod < 2:
			for k in 4:
				var off := lerpf(-tw * 0.42, tw * 0.42, k / 3.0)
				m.box(Vector3(tx + off, th + 0.7, tz - tw * 0.48), Vector3(1.4, 1.4, 0.8), "fortress")
				m.box(Vector3(tx + off, th + 0.7, tz + tw * 0.48), Vector3(1.4, 1.4, 0.8), "fortress")
				m.box(Vector3(tx - tw * 0.48, th + 0.7, tz + off), Vector3(0.8, 1.4, 1.4), "fortress")
				m.box(Vector3(tx + tw * 0.48, th + 0.7, tz + off), Vector3(0.8, 1.4, 1.4), "fortress")
		m.pt(Vector3(tx, th + 2.2, tz), 0.75, amber, 13.0, 0.0, tx * 0.02)

	# Warm golden uplight pools illuminating the palace bastion over Port Hercule!
	m.pool(Vector3(0.0, 4.6, -34.0), Vector3(26.0, 0, 0), Vector3(0, 0, 14.0), amber, 1.6)
	m.pool(Vector3(0.0, 4.6, -6.0), Vector3(22.0, 0, 0), Vector3(0, 0, 14.0), amber, 1.3)


# ==============================================================================
# 4. VILLEFRANCHE-SUR-MER CITADEL (Citadelle Saint-Elme star-fortress)
# ==============================================================================
static func _villefranche_citadel(m: M) -> void:
	var stone := Color(0.76, 0.68, 0.56)
	var ochre := Color(0.84, 0.62, 0.42)
	var terra := Color(0.70, 0.34, 0.22)
	var amber := Color(1.0, 0.72, 0.32)
	var drop := maxf(m.drop, 22.0)

	# Star-fortified polygonal ramparts plunging directly into Villefranche sea cliffs!
	var star := PackedVector2Array([
		Vector2(-38, -32), Vector2(-4, -26), Vector2(0, -48), Vector2(22, -28),
		Vector2(48, -14), Vector2(36, 16), Vector2(44, 42), Vector2(8, 36),
		Vector2(-24, 46), Vector2(-42, 18),
	])
	var star_top := PackedVector2Array()
	for p in star:
		star_top.append(p * 0.90)
	m.tint = stone
	m.flood = Vector2(1.3, 0.6)
	m.frustum(star, -drop, star_top, 9.5, "fortress", "limestone")

	# Cylindrical stone bartizan sentry turrets at the seaward bastion corners
	for c: Vector2 in [Vector2(0, -43), Vector2(43, -12), Vector2(39, 37), Vector2(-34, -28)]:
		m.tint = stone
		m.prism(M.ngon(10 if m.lod == 0 else 6, 3.2, c.x, c.y), 6.0, 13.8, "fortress", "limestone")
		m.tint = terra
		m.dome(c.x, c.y, 13.8, 3.4, 3.0, 8, "terracotta", 4)
		m.pt(Vector3(c.x, 17.2, c.y), 0.55, amber, 11.0, 0.0, c.x * 0.03)

	# Interior ochre-stucco fortified barracks & chapel with terracotta roofs
	m.tint = ochre
	m.flood = Vector2(1.2, 0.7)
	m.prism(M.rect(34.0, 14.0, -4.0, 2.0), 9.5, 19.0, "palace_win", "roof")
	m.tint = terra
	m.hip_roof(-4.0, 2.0, 35.5, 15.5, 19.0, 23.2, "terracotta")
	m.tint = ochre
	m.prism(M.rect(14.0, 26.0, 16.0, 8.0), 9.5, 17.5, "palace_win", "roof")
	m.tint = terra
	m.hip_roof(16.0, 8.0, 15.5, 27.5, 17.5, 21.2, "terracotta")
	m.pool(Vector3(4.0, 9.8, -16.0), Vector3(22.0, 0, 0), Vector3(0, 0, 18.0), amber, 1.3)


# ==============================================================================
# 5. VIADUC D'EZE (Pont du Diable — Mediterranean multi-arch stone viaduct)
# ==============================================================================
static func _eze_viaduct(m: M) -> void:
	# Spans 140 m along local -Z..+Z under Moyenne Corniche road deck (deck at y = 0, gorge piers drop to y = -48m)
	var limestone := Color(0.84, 0.78, 0.66)
	var amber := Color(1.0, 0.70, 0.28)
	m.tint = limestone
	m.flood = Vector2(0.95, 0.45)

	var spans := 5
	var span_len := 26.0
	var total := spans * span_len
	var half_w := 6.6
	var pier_h := 46.0

	# Tall tapered Provencal stone piers rising out of the gorge
	for i in spans + 1:
		var z := -total * 0.5 + i * span_len
		m.frustum(M.rect(half_w * 2.35, 5.2, 0.0, z), -pier_h, M.rect(half_w * 2.0, 3.6, 0.0, z), -1.2, "fortress", "limestone")

	# Semicircular limestone arch rings & spandrel walls between piers
	for i in spans:
		var zc := -total * 0.5 + (i + 0.5) * span_len
		var r := span_len * 0.5 - 1.6
		var arch_y := -r - 2.0
		var segs := 10 if m.lod == 0 else 6
		for s in segs:
			var a0 := PI * s / segs
			var a1 := PI * (s + 1) / segs
			var z0 := zc - cos(a0) * r
			var y0 := arch_y + sin(a0) * r
			var z1 := zc - cos(a1) * r
			var y1 := arch_y + sin(a1) * r
			# Spandrel side walls from arch intrados up to deck level (y = -0.3)
			for side: float in [-1.0, 1.0]:
				var x := side * half_w
				m.bq(Vector3(x, y0, z0), Vector3(x, y1, z1), Vector3(x, -0.3, z1), Vector3(x, -0.3, z0), Vector3(side, 0, 0), "limestone")
			# Vaulted stone arch soffit underside
			var mid_a := (a0 + a1) * 0.5
			var n_in := Vector3(0.0, -sin(mid_a), cos(mid_a)).normalized()
			m.bq(Vector3(-half_w, y0, z0), Vector3(half_w, y0, z0), Vector3(half_w, y1, z1), Vector3(-half_w, y1, z1), n_in, "fortress")
		# Warm golden arch lantern accent on the viaduct parapet (flush low stone coping)
		for side: float in [-1.0, 1.0]:
			m.box(Vector3(side * (half_w + 0.35), 0.25, zc), Vector3(0.45, 0.70, span_len), "limestone")
			m.pt(Vector3(side * (half_w + 0.35), 1.6, zc), 0.35, amber, 6.0, 0.0, i * 0.2)


# ==============================================================================
# 6. TOUR BELLANDA & COLLINE DU CHATEAU (overlooking Nice Promenade des Anglais)
# ==============================================================================
static func _bellanda_tower(m: M) -> void:
	var cream := Color(0.90, 0.80, 0.62)
	var stone := Color(0.78, 0.72, 0.62)
	var terra := Color(0.74, 0.36, 0.24)
	var amber := Color(1.0, 0.74, 0.34)
	var drop := maxf(m.drop, 16.0)

	# Coastal limestone bastion terrace plunging into Nice headland
	m.tint = stone
	m.flood = Vector2(1.2, 0.6)
	m.frustum(M.ngon(12, 22.0), -drop, M.ngon(12, 19.0), 4.0, "fortress", "limestone")
	# Iconic cylindrical ochre-cream Bellanda Watchtower
	m.tint = cream
	m.flood = Vector2(1.65, 0.95)
	m.prism(M.ngon(16 if m.lod == 0 else 10, 9.5), 4.0, 22.5, "palace_win", "limestone")
	m.cornice(M.ngon(16 if m.lod == 0 else 10, 9.5), 22.0, 0.9, 1.1, "limestone")
	# Terraced belvedere parapet & terracotta pavilion roof
	m.prism(M.ngon(12, 6.2), 22.5, 25.2, "pilaster", "limestone")
	m.tint = terra
	m.dome(0.0, 0.0, 25.2, 6.6, 2.8, 12, "terracotta", 5)
	m.pt(Vector3(0.0, 28.6, 0.0), 0.8, amber, 14.0, 1.0, 0.2)
	m.pool(Vector3(0.0, 4.3, 0.0), Vector3(16.0, 0, 0), Vector3(0, 0, 16.0), amber, 1.5)
