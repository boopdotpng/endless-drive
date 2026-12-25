class_name CapeTownLandmarks
## Hand-modeled iconic Cape Town landmarks:
##   - Chapman's Peak Rock-Cut Half-Tunnel Overhangs & Cliffside Lookout Bastion
##   - Table Mountain Upper Cableway Station (1,006 m summit lip) + Lower Station + Sweeping Aerial Cablecars
##   - Cape Town Stadium (DHL Stadium, Green Point) glowing sculpted white saddle-roof bowl
##   - Green Point Lighthouse (red-and-white diagonal candy-striped coastal beacon + keeper's cottage)
##   - Camps Bay Beachfront Promenade Pavilion & Warm Coastal Terrace Glow
##   - Hout Bay Harbour Breakwater, Fishing Boats & Navigation Beacons
const M := preload("res://src/landmarks/cape_town/ct_mesh.gd")
const Styles := preload("res://src/landmarks/cape_town/ct_styles.gd")

const LAT0 := -34.000
const LON0 := 18.390

const ENTRIES: Array[Dictionary] = [
	{id = "chapmans_peak_overhang", name = "Chapman's Peak Lookout & Gallery", lat = -34.08780, lon = 18.35595, heading =  16.0, h = 14.0, sea = false, foot = Vector2(26, 44)},
	{id = "table_mountain_upper",   name = "Table Mountain Upper Cableway",    lat = -33.95748, lon = 18.40299, heading = 340.0, h = 24.0, sea = false, foot = Vector2(46, 36)},
	{id = "table_mountain_lower",   name = "Table Mountain Aerial Cableway",   lat = -33.94845, lon = 18.40340, heading = 180.0, h = 680.0, sea = false, foot = Vector2(30, 24)},
	{id = "cape_town_stadium",      name = "Cape Town Stadium",                lat = -33.90350, lon = 18.41110, heading =  12.0, h = 58.0, sea = false, foot = Vector2(260, 220)},
	{id = "green_point_light",      name = "Green Point Lighthouse",           lat = -33.90130, lon = 18.40320, heading = 330.0, h = 26.0, sea = false, foot = Vector2(28, 28)},
	{id = "camps_bay_pavilion",     name = "Camps Bay Beachfront Pavilion",    lat = -33.95135, lon = 18.37735, heading = 286.0, h = 12.0, sea = false, foot = Vector2(36, 22)},
	{id = "hout_bay_marina",        name = "Hout Bay Harbour",                 lat = -34.05100, lon = 18.34720, heading = 115.0, h = 16.0, sea = true,  foot = Vector2.ZERO},
]

static func entry(id: String) -> Dictionary:
	for e in ENTRIES:
		if e.id == id:
			return e
	return {}

static func lod_near(e: Dictionary) -> float:
	return 950.0 if e.id in ["cape_town_stadium", "table_mountain_upper", "table_mountain_lower", "camps_bay_pavilion"] else 620.0

static func lod_mid(e: Dictionary) -> float:
	return 6500.0 if e.id in ["table_mountain_upper", "table_mountain_lower", "cape_town_stadium", "green_point_light"] else 3200.0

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
		"chapmans_peak_overhang": _chapmans_peak_overhang(m)
		"table_mountain_upper":   _table_mountain_upper(m)
		"table_mountain_lower":   _table_mountain_lower(m)
		"cape_town_stadium":      _cape_town_stadium(m)
		"green_point_light":      _green_point_lighthouse(m)
		"camps_bay_pavilion":     _camps_bay_pavilion(m)
		"hout_bay_marina":        _hout_bay_marina(m)
		_:
			push_error("CapeTownLandmarks: unknown id " + id)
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
	m.shader = load("res://src/landmarks/cape_town/shaders/%s.gdshader" % n)
	return m

# ==============================================================================
# 1. CHAPMAN'S PEAK ROCK-CUT HALF-TUNNEL GALLERY & CLIFFSIDE LOOKOUT BASTION
# ==============================================================================
static func _chapmans_peak_overhang(m: M) -> void:
	var rust := Color(0.76, 0.50, 0.34)
	var ochre := Color(0.84, 0.62, 0.42)
	var amber := Color(1.0, 0.72, 0.30)
	var drop := maxf(m.drop, 12.0)

	# Dramatic carved stone lookout bastion jutting out on the Atlantic (left / -X) side of the cliff curve!
	m.tint = rust
	m.flood = Vector2(0.85, 0.55)
	m.prism(M.ngon(8, 7.2, -13.5, 0.0, 0.5), -drop, 0.35, "sandstone", "sandstone")
	# Curved stone parapet wall around the seaward rim of the bastion
	m.tint = ochre
	for i in 5:
		var a0 := PI * 0.55 + PI * 0.90 * i / 5.0
		var a1 := PI * 0.55 + PI * 0.90 * (i + 1) / 5.0
		var p0 := Vector2(-13.5 + cos(a0) * 6.7, sin(a0) * 6.7)
		var p1 := Vector2(-13.5 + cos(a1) * 6.7, sin(a1) * 6.7)
		var mid := (p0 + p1) * 0.5
		var dir := (p1 - p0)
		var n := Vector2(dir.y, -dir.x).normalized()
		m.obox(Vector3(mid.x, 0.85, mid.y), Vector3(dir.x * 0.5, 0, dir.y * 0.5), Vector3(0, 0.55, 0), Vector3(n.x * 0.32, 0, n.y * 0.32), "sandstone")

	# Sculpted sandstone cliffside buttress flanking the inland cliff face (well clear of the roadway!)
	m.tint = rust
	m.flood = Vector2(1.15, 0.70)
	m.box(Vector3(12.2, 5.2, 0.0), Vector3(4.8, 12.0, 24.0), "sandstone")
	# High cantilevered sandstone ledge 7.2 m above the road
	m.tint = ochre
	m.box(Vector3(8.5, 7.8, 0.0), Vector3(7.5, 2.0, 22.0), "sandstone")

	# Warm amber sodium lookout lanterns & golden glow pools washing the lookout terrace!
	for lz: float in [-8.0, 0.0, 8.0]:
		m.pt(Vector3(-14.2, 2.8, lz * 0.45), 0.55, amber, 12.0, 0.0, lz * 0.1)
	m.pool(Vector3(-12.5, 0.42, 0.0), Vector3(6.5, 0, 0), Vector3(0, 0, 6.5), amber, 1.5)


# ==============================================================================
# 2. TABLE MOUNTAIN UPPER CABLEWAY STATION (Perched on 1,006 m western cliff lip!)
# ==============================================================================
static func _table_mountain_upper(m: M) -> void:
	var sandstone := Color(0.78, 0.62, 0.48)
	var crisp_white := Color(0.95, 0.94, 0.90)
	var steel := Color(0.28, 0.32, 0.36)
	var amber := Color(1.0, 0.78, 0.36)
	var drop := maxf(m.drop, 22.0)

	# Massive Table Mountain sandstone cliff retaining bastion clinging to the 1,006 m sheer precipice!
	m.tint = sandstone
	m.flood = Vector2(1.1, 0.8)
	m.prism(M.rect(36.0, 26.0, 0.0, 2.0), -drop, 3.2, "sandstone", "sandstone")
	# Terraced cliffside observation decks stepping out toward Camps Bay & the Atlantic
	m.prism(M.rect(42.0, 14.0, 0.0, -9.0), -drop * 0.7, 2.6, "sandstone", "sandstone")

	# Classic Upper Cableway Station Hall (warm Cape sandstone lower masonry + bright panoramic glass lounge)
	m.tint = crisp_white
	m.flood = Vector2(1.65, 1.15)
	m.prism(M.rect(28.0, 18.0, 0.0, 2.0), 3.2, 11.2, "cable_glass", "roof")
	# Cantilevered cantilevered viewing deck roof slab
	m.tint = crisp_white
	m.box(Vector3(0.0, 11.6, 1.0), Vector3(32.0, 0.9, 22.0), "plaster")
	# Iconic sandstone bistro / observatory turret pavilion on the east side
	m.tint = sandstone
	m.prism(M.ngon(10, 6.2, 14.0, 3.0), 3.2, 13.8, "pavilion_win", "roof")

	# Cableway steel arrival portal gantry projecting out over the sheer northern precipice (-Z)
	m.tint = steel
	m.flood = Vector2(0.8, 0.6)
	for sx: float in [-4.5, 4.5]:
		m.box(Vector3(sx, 8.2, -13.5), Vector3(0.9, 10.5, 1.1), "steel")
		m.tube(Vector3(sx, 12.8, -5.0), Vector3(sx, 13.0, -17.5), 0.45, "steel", 6)
	m.box(Vector3(0.0, 13.0, -14.2), Vector3(11.0, 1.0, 1.4), "steel")

	# Warm golden panoramic glow strips + red aircraft warning beacons visible across the entire Cape Peninsula!
	m.gq(Vector3(-13.2, 5.2, -7.1), Vector3(13.2, 5.2, -7.1), Vector3(13.2, 9.6, -7.1), Vector3(-13.2, 9.6, -7.1), Vector3.FORWARD, amber, 2.6)
	m.pt(Vector3(-12.0, 16.5, 2.0), 1.8, Color(1.0, 0.10, 0.06), 34.0, 2.0, 0.15)
	m.pt(Vector3(14.0, 16.5, 3.0), 1.8, Color(1.0, 0.10, 0.06), 34.0, 2.0, 0.65)
	m.pt(Vector3(0.0, 14.5, -14.0), 1.4, amber, 22.0, 0.0, 0.3)
	m.pool(Vector3(0.0, 3.3, -9.0), Vector3(14.0, 0, 0), Vector3(0, 0, 7.0), amber, 1.8)


# ==============================================================================
# 3. TABLE MOUNTAIN LOWER CABLEWAY STATION + SWEEPING CABLES & AERIAL CABLECARS
# ==============================================================================
static func _table_mountain_lower(m: M) -> void:
	var sandstone := Color(0.82, 0.68, 0.54)
	var white := Color(0.95, 0.94, 0.92)
	var steel := Color(0.24, 0.28, 0.32)
	var amber := Color(1.0, 0.78, 0.34)
	var drop := maxf(m.drop, 8.0)

	# Lower Cableway Station on Tafelberg Road (y ~ 360 m)
	m.tint = sandstone
	m.flood = Vector2(1.2, 0.8)
	m.prism(M.rect(24.0, 16.0, 0.0, 0.0), -drop, 7.5, "pavilion_win", "roof")
	m.tint = white
	m.box(Vector3(0.0, 8.2, 0.0), Vector3(26.5, 1.1, 18.0), "plaster")

	# Sweeping twin haul cables climbing dramatically ~645 m vertically over ~1005 m horizontally to the Upper Station!
	# Note: Lower station heading = 180 deg, so local -Z points SOUTH straight up the cliff to Upper Station!
	var top_y: float = m.opts.get("top_dy", 645.0)
	var top_z: float = m.opts.get("top_dz", -1005.0)
	var top_x: float = m.opts.get("top_dx", 38.0)
	var segs := 10 if m.lod < 2 else 5
	m.tint = steel
	for sx: float in [-3.8, 3.8]:
		var prev := Vector3(sx, 11.0, -6.0)
		for k in range(1, segs + 1):
			var t := float(k) / float(segs)
			# Natural catenary sag (~28 m mid-span)
			var sag := -28.0 * 4.0 * t * (1.0 - t)
			var p := Vector3(lerpf(sx, top_x + sx, t), lerpf(11.0, top_y + 12.0, t) + sag, lerpf(-6.0, top_z, t))
			m.tube(prev, p, 0.24 if m.lod == 0 else 0.38, "steel", 4)
			prev = p

	# Two iconic rotating spherical white-and-sunset-orange Table Mountain Cablecars suspended mid-air!
	for spec: Array in [[-3.8, 0.36], [3.8, 0.68]]:
		var sx: float = spec[0]
		var t: float = spec[1]
		var sag := -28.0 * 4.0 * t * (1.0 - t)
		var cp := Vector3(lerpf(sx, top_x + sx, t), lerpf(11.0, top_y + 12.0, t) + sag, lerpf(-6.0, top_z, t))
		# Hanger arm
		m.tint = steel
		m.tube(cp, cp + Vector3(0.0, -5.2, 0.0), 0.22, "steel", 4)
		# Spherical panoramic glass cabin with glowing golden interior!
		var cy := cp.y - 7.5
		m.tint = Color(0.96, 0.52, 0.16)
		m.lathe(PackedVector2Array([Vector2(0.4, cy - 2.4), Vector2(2.6, cy - 1.6), Vector2(3.1, cy - 0.6)]), 8, "plaster", cp.x, cp.z, true)
		m.tint = white
		m.lathe(PackedVector2Array([Vector2(3.1, cy + 1.2), Vector2(2.4, cy + 2.2), Vector2(0.4, cy + 2.6)]), 8, "plaster", cp.x, cp.z, true)
		m.pt(Vector3(cp.x, cy + 0.3, cp.z), 2.8, amber, 18.0, 0.0, t)


# ==============================================================================
# 4. CAPE TOWN STADIUM (DHL STADIUM, GREEN POINT — Iconic Glowing White Bowl!)
# ==============================================================================
static func _cape_town_stadium(m: M) -> void:
	var pearl := Color(0.95, 0.96, 0.98)
	var silver := Color(0.84, 0.87, 0.92)
	var warm_white := Color(1.0, 0.94, 0.82)
	var cyan_white := Color(0.86, 0.94, 1.0)
	var drop := maxf(m.drop, 4.0)

	# Elevated circular urban park podium
	m.tint = Color(0.76, 0.74, 0.70)
	m.flood = Vector2(0.8, 0.5)
	m.prism(M.ngon(28 if m.lod < 2 else 14, 148.0, 0.0, 0.0), -drop, 3.0, "plaster", "roof")

	# Sculpted elliptical glowing white PTFE outer bowl with the signature undulating saddle-wave roofline!
	# Major axis along Z (136 m half-length), minor axis along X (114 m half-width), height 42..54 m!
	var segs := 36 if m.lod == 0 else (24 if m.lod == 1 else 14)
	var outer_rings: Array = []
	var roof_outer := PackedVector3Array()
	var roof_inner := PackedVector3Array()

	# 5 vertical profile stations creating the famous curved flared chalice / flower-petal silhouette!
	var profiles := [
		[0.88, 0.00],
		[0.97, 0.25],
		[1.04, 0.58],
		[1.01, 0.84],
		[0.95, 1.00],
	]
	for p: Array in profiles:
		var r_fac: float = p[0]
		var h_fac: float = p[1]
		var ring_pts := PackedVector3Array()
		for i in segs:
			var a := TAU * i / segs
			var ca := cos(a)
			var sa := sin(a)
			# Iconic saddle wave: higher on east/west sidelines (cos^2 a), dipping smoothly at north/south ends!
			var h_top := 40.0 + 13.5 * (ca * ca)
			var y := 3.0 + (h_top - 3.0) * h_fac
			ring_pts.append(Vector3(ca * 116.0 * r_fac, y, sa * 138.0 * r_fac))
		outer_rings.append(ring_pts)

	# Outer luminous white sculpted facade shell (balanced floodlight so curved vertical ribs stay crisp & sculpted!)
	m.tint = pearl
	m.flood = Vector2(0.75, 1.15)
	m.loft(outer_rings, "membrane", true, true, false)

	# Translucent cantilevered inner roof canopy sloping gently inward toward the open elliptical oculus!
	for i in segs:
		var a := TAU * i / segs
		var ca := cos(a)
		var sa := sin(a)
		var h_top := 40.0 + 13.5 * (ca * ca)
		roof_outer.append(Vector3(ca * 110.2, h_top, sa * 131.1))
		roof_inner.append(Vector3(ca * 62.0, h_top - 4.5, sa * 84.0))
	m.tint = silver
	m.flood = Vector2(1.0, 1.45)
	m.loft([roof_outer, roof_inner], "membrane", true, true, false)

	# Inner stadium seating bowl tiers sloping down to the vibrant emerald pitch
	var bowl_top := PackedVector3Array()
	var bowl_mid := PackedVector3Array()
	var bowl_bot := PackedVector3Array()
	for i in segs:
		var a := TAU * i / segs
		var ca := cos(a)
		var sa := sin(a)
		bowl_top.append(Vector3(ca * 98.0, 34.0, sa * 118.0))
		bowl_mid.append(Vector3(ca * 74.0, 17.5, sa * 94.0))
		bowl_bot.append(Vector3(ca * 48.0, 3.6, sa * 68.0))
	m.tint = Color(0.55, 0.58, 0.64)
	m.flood = Vector2(1.2, 1.6)
	m.loft([bowl_top, bowl_mid, bowl_bot], "plaster", false, true, true)

	# Illuminated green football pitch inside the bowl
	m.tint = Color(0.24, 0.58, 0.24)
	m.flood = Vector2(1.5, 1.5)
	m.cap(M.rect(74.0, 112.0, 0.0, 0.0), 3.4, "turf", true)

	# Iconic glowing luminous white rim ring & warm translucent stadium halo visible from Sea Point, Signal Hill & Waterfront!
	for i in segs:
		var i2 := (i + 1) % segs
		var p0 := roof_outer[i]
		var p1 := roof_outer[i2]
		var q0 := p0 + Vector3(0.0, -3.2, 0.0)
		var q1 := p1 + Vector3(0.0, -3.2, 0.0)
		var n := Vector3(p0.x, 0.0, p0.z).normalized()
		m.gq(q0, q1, p1, p0, n, cyan_white, 1.65, 0.0, float(i) / segs)
		# Inner floodlight oculus glow ring
		var r0 := roof_inner[i]
		var r1 := roof_inner[i2]
		m.gq(r0, r1, r1 + Vector3(0.0, -2.0, 0.0), r0 + Vector3(0.0, -2.0, 0.0), -n, warm_white, 2.4, 0.0, float(i) / segs)

	# Signature glowing stadium crown floodlights & warm concourse pools around the perimeter
	for i in 16:
		var a := TAU * i / 16.0
		var ca := cos(a)
		var sa := sin(a)
		var h_top := 40.0 + 13.5 * (ca * ca)
		m.pt(Vector3(ca * 82.0, h_top - 1.5, sa * 102.0), 3.6, warm_white, 24.0, 0.0, i * 0.06)
		m.pool(Vector3(ca * 130.0, 3.2, sa * 150.0), Vector3(18.0, 0, 0), Vector3(0, 0, 18.0), warm_white, 1.35)


# ==============================================================================
# 5. GREEN POINT LIGHTHOUSE (Red & White Diagonal Candy-Striped Coastal Beacon!)
# ==============================================================================
static func _green_point_lighthouse(m: M) -> void:
	var white := Color(0.96, 0.95, 0.92)
	var red := Color(0.78, 0.10, 0.08)
	var black := Color(0.14, 0.16, 0.18)
	var beacon_gold := Color(1.0, 0.94, 0.74)
	var drop := maxf(m.drop, 4.0)

	# Crisp white masonry coastal plinth
	m.tint = white
	m.flood = Vector2(1.0, 0.7)
	m.prism(M.rect(22.0, 16.0, 0.0, 2.0), -drop, 2.2, "plaster", "roof")

	# Historic white-walled Keeper's Cottage flanking the lighthouse tower with classic crimson-red pitched roof!
	m.tint = white
	m.flood = Vector2(1.3, 0.9)
	m.prism(M.rect(18.0, 9.5, 0.0, 4.5), 2.2, 6.8, "pavilion_win", "")
	m.tint = red
	m.prism(M.rect(19.0, 10.5, 0.0, 4.5), 6.8, 7.6, "roof", "roof")

	# Iconic SQUARE DIAGONAL RED-AND-WHITE CANDY-STRIPED LIGHTHOUSE TOWER (19.5 m tall above base!)
	m.tint = white
	m.flood = Vector2(1.6, 1.3)
	m.prism(M.rect(5.4, 5.4, 0.0, -1.8), 2.2, 18.5, "lh_stripe", "plaster")
	# Upper observation gallery deck & dark iron balustrade
	m.tint = white
	m.box(Vector3(0.0, 18.9, -1.8), Vector3(6.8, 0.85, 6.8), "plaster")
	m.tint = black
	m.prism(M.ngon(12, 2.5, 0.0, -1.8), 19.3, 20.4, "steel", "steel")

	# Glowing Fresnel Lantern Room glass cylinder (20.4..23.2 m) + crimson red dome cupola + lightning rod!
	var segs := 12 if m.lod < 2 else 8
	for i in segs:
		var a0 := TAU * i / segs
		var a1 := TAU * (i + 1) / segs
		var p0 := Vector3(cos(a0) * 1.9, 20.4, -1.8 + sin(a0) * 1.9)
		var p1 := Vector3(cos(a1) * 1.9, 20.4, -1.8 + sin(a1) * 1.9)
		var n := Vector3(cos((a0 + a1) * 0.5), 0.0, sin((a0 + a1) * 0.5))
		m.gq(p0, p1, p1 + Vector3(0.0, 2.8, 0.0), p0 + Vector3(0.0, 2.8, 0.0), n, beacon_gold, 4.2, 5.0, 0.0)
	m.tint = red
	m.lathe(PackedVector2Array([Vector2(2.2, 23.2), Vector2(2.0, 24.4), Vector2(1.1, 25.4), Vector2(0.18, 26.2), Vector2(0.04, 27.6)]), 10, "plaster", 0.0, -1.8, true)

	# Bright pulsing Fresnel lens star visible for kilometres along Sea Point & Table Bay!
	m.pt(Vector3(0.0, 21.8, -1.8), 2.6, beacon_gold, 38.0, 2.0, 0.0)
	m.pool(Vector3(0.0, 2.35, -3.5), Vector3(11.0, 0, 0), Vector3(0, 0, 11.0), Color(1.0, 0.84, 0.48), 1.6)


# ==============================================================================
# 6. CAMPS BAY BEACHFRONT PAVILION & WARM PROMENADE GLOW
# ==============================================================================
static func _camps_bay_pavilion(m: M) -> void:
	var white := Color(0.96, 0.95, 0.92)
	var teak := Color(0.68, 0.48, 0.30)
	var amber := Color(1.0, 0.74, 0.32)
	var drop := maxf(m.drop, 4.0)

	# Elevated coastal timber & white-plaster beachfront boardwalk deck overlooking Camps Bay white sands!
	m.tint = teak
	m.flood = Vector2(1.1, 0.8)
	m.prism(M.rect(34.0, 16.0, 0.0, 0.0), -drop, 1.4, "timber", "timber")

	# Crisp white coastal pavilion café & sunset lounge with warm glowing panoramic windows!
	m.tint = white
	m.flood = Vector2(1.75, 1.2)
	m.prism(M.rect(24.0, 9.5, 0.0, 2.2), 1.4, 6.2, "pavilion_win", "roof")
	# Sculpted white coastal overhanging pergola canopy with warm timber soffit
	m.tint = white
	m.box(Vector3(0.0, 6.45, -1.2), Vector3(29.0, 0.55, 14.5), "plaster")
	m.tint = teak
	for i in 7:
		var px := lerpf(-12.5, 12.5, i / 6.0)
		m.box(Vector3(px, 3.8, -6.5), Vector3(0.38, 4.8, 0.38), "timber")
	# Glowing golden soffit light strip & café terrace pools!
	m.gq(Vector3(-12.2, 6.12, -2.5), Vector3(12.2, 6.12, -2.5), Vector3(12.2, 6.12, -6.5), Vector3(-12.2, 6.12, -6.5), Vector3.DOWN, amber, 2.6)
	for i in 5:
		var px := lerpf(-12.0, 12.0, i / 4.0)
		m.pt(Vector3(px, 5.8, -6.5), 0.55, amber, 12.0, 0.0, i * 0.15)
	m.pool(Vector3(0.0, 1.52, -4.5), Vector3(15.0, 0, 0), Vector3(0, 0, 7.5), amber, 2.0)


# ==============================================================================
# 7. HOUT BAY HARBOUR BREAKWATER, FISHING BOATS & PIERHEAD BEACONS
# ==============================================================================
static func _hout_bay_marina(m: M) -> void:
	var stone := Color(0.74, 0.62, 0.48)
	var white := Color(0.95, 0.94, 0.91)
	var navy := Color(0.14, 0.22, 0.34)
	var rust := Color(0.70, 0.24, 0.16)
	var amber := Color(1.0, 0.72, 0.30)

	# Stone breakwater pier jutting into Hout Bay
	m.tint = stone
	m.flood = Vector2(0.7, 0.5)
	m.box(Vector3(0.0, 0.8, 0.0), Vector3(185.0, 2.4, 9.5), "sandstone")
	# Pierhead red & green harbour navigation beacons
	m.pt(Vector3(92.0, 5.5, 0.0), 1.4, Color(1.0, 0.12, 0.08), 26.0, 2.0, 0.2)
	m.pt(Vector3(-90.0, 5.5, 18.0), 1.2, Color(0.12, 1.0, 0.42), 24.0, 2.0, 0.7)
	for k in 6:
		m.pt(Vector3(-75.0 + k * 30.0, 4.2, 0.0), 0.55, amber, 12.0, 0.0, k * 0.14)

	# Fleet of classic Cape fishing trawlers & white coastal yachts moored inside Hout Bay harbour
	var boats := [
		[-55.0, 24.0, 18.0, 4.6, navy],
		[-22.0, 28.0, 22.0, 5.4, rust],
		[ 14.0, 24.0, 16.0, 4.2, white],
		[ 48.0, 26.0, 20.0, 5.0, navy],
		[-38.0, 52.0, 24.0, 5.6, white],
		[ 10.0, 56.0, 19.0, 4.8, rust],
		[ 52.0, 52.0, 26.0, 6.0, white],
	]
	for b: Array in boats:
		var bx: float = b[0]
		var bz: float = b[1]
		var bl: float = b[2]
		var bw: float = b[3]
		var hcol: Color = b[4]
		m.tint = hcol
		m.box(Vector3(bx, 0.9, bz), Vector3(bl, 2.2, bw), "hull")
		m.tint = white
		m.box(Vector3(bx - bl * 0.12, 2.8, bz), Vector3(bl * 0.42, 2.0, bw * 0.72), "plaster")
		m.pt(Vector3(bx, 5.6, bz), 0.45, amber, 10.0, 1.0, bx * 0.03)
		m.pool(Vector3(bx, 0.15, bz), Vector3(bl * 0.55, 0, 0), Vector3(0, 0, bw * 1.4), amber, 0.85)
