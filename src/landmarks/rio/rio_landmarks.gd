class_name RioLandmarks
## Hand-modeled iconic Rio de Janeiro landmarks:
##   - Christ the Redeemer (Cristo Redentor) atop Corcovado (705 m), warmly floodlit against the Rio sunset sky!
##   - Sugarloaf Cable Car (Bondinho do Pão de Açúcar): Praia Vermelha -> Morro da Urca -> Sugarloaf Peak
##     stations, twin catenary track cables, and 4 lit crimson-and-glass cable car pods suspended over Guanabara Bay!
##   - Copacabana Palace (Belmond Copacabana Palace): grand 1923 cream Art Deco beachfront hotel with
##     illuminated colonnade arches, turquoise pool terrace & rooftop marquee glow!
##   - Copacabana & Ipanema Beachfront Life: tropical beach kiosks (quiosques), Posto lifeguard towers &
##     warm floodlit beach volleyball / futevôlei courts casting golden pools onto the sand!
##   - Forte de Copacabana coastal granite promontory fort + Enseada de Botafogo sailboats & yachts!
const M := preload("res://src/landmarks/rio/rio_mesh.gd")
const Styles := preload("res://src/landmarks/rio/rio_styles.gd")

const LAT0 := -22.9680
const LON0 := -43.1950

const ENTRIES: Array[Dictionary] = [
	{id = "christ_the_redeemer",   name = "Cristo Redentor (Corcovado)",     lat = -22.95192, lon = -43.21049, heading =  75.0, h = 48.0, sea = false, foot = Vector2(36, 36)},
	{id = "sugarloaf_cableway",    name = "Bondinho do Pão de Açúcar",       lat = -22.95545, lon = -43.16670, heading =   0.0, h = 400.0, sea = false, foot = Vector2.ZERO},
	{id = "copacabana_palace",     name = "Copacabana Palace",               lat = -22.96728, lon = -43.17895, heading = 142.0, h = 30.0, sea = false, foot = Vector2(74, 46)},
	{id = "copacabana_beach_life", name = "Copacabana Kiosks & Volley Glow", lat = -22.97100, lon = -43.18050, heading =   0.0, h = 14.0, sea = false, foot = Vector2.ZERO},
	{id = "ipanema_beach_life",    name = "Ipanema Posto 9 & Volley Glow",   lat = -22.98730, lon = -43.20450, heading =   0.0, h = 14.0, sea = false, foot = Vector2.ZERO},
	{id = "forte_de_copacabana",   name = "Forte de Copacabana",             lat = -22.98605, lon = -43.18560, heading = 130.0, h = 16.0, sea = false, foot = Vector2(56, 46)},
	{id = "botafogo_boats",        name = "Enseada de Botafogo Yachts",      lat = -22.94650, lon = -43.17650, heading =   0.0, h = 18.0, sea = true,  foot = Vector2.ZERO},
]

static func lod_near(e: Dictionary) -> float:
	if e.id in ["christ_the_redeemer", "sugarloaf_cableway"]:
		return 3500.0
	return 850.0 if e.id == "copacabana_palace" else 650.0

static func lod_mid(e: Dictionary) -> float:
	if e.id in ["christ_the_redeemer", "sugarloaf_cableway"]:
		return 9500.0
	return 3200.0 if e.id in ["copacabana_palace", "botafogo_boats"] else 2400.0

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
		"christ_the_redeemer":   _christ_the_redeemer(m)
		"sugarloaf_cableway":    _sugarloaf_cableway(m)
		"copacabana_palace":     _copacabana_palace(m)
		"copacabana_beach_life": _beach_life(m, true)
		"ipanema_beach_life":    _beach_life(m, false)
		"forte_de_copacabana":   _forte_de_copacabana(m)
		"botafogo_boats":        _botafogo_boats(m)
		_:
			push_error("RioLandmarks: unknown id " + id)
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
	m.shader = load("res://src/landmarks/rio/shaders/%s.gdshader" % n)
	return m

# ==============================================================================
# 1. CHRIST THE REDEEMER (CRISTO REDENTOR) ATOP CORCOVADO (705 m)
#    Unmistakable Art Deco outstretched-arms statue warmly floodlit in golden-white!
#    Model frame: -Z faces East-Northeast toward Sugarloaf, Botafogo & Guanabara Bay;
#    arms stretch along +X / -X so the full iconic cross silhouette faces ALL of Zona Sul!
# ==============================================================================
static func _christ_the_redeemer(m: M) -> void:
	var soapstone := Color(0.95, 0.93, 0.87)
	var travertine := Color(0.86, 0.80, 0.70)
	var granite := Color(0.56, 0.52, 0.48)
	var gold_white := Color(1.0, 0.92, 0.74)
	var warm_amber := Color(1.0, 0.78, 0.42)
	var drop := maxf(m.drop, 28.0)

	# 1. Deep circular stone retaining bastion & multi-tiered Corcovado viewing terrace
	m.tint = granite
	m.flood = Vector2(0.4, 0.7)
	m.prism(M.ngon(16, 22.0), -drop, 1.5, "granite", "travertine")
	m.tint = travertine
	m.flood = Vector2(0.9, 1.3)
	m.prism(M.ngon(16, 17.5), 1.5, 3.6, "travertine", "travertine")
	# Circular stone balustrade wall around panoramic deck
	if m.lod == 0:
		for i in 16:
			var a := TAU * i / 16.0
			var p := Vector2(cos(a) * 16.8, sin(a) * 16.8)
			m.box(Vector3(p.x, 4.2, p.y), Vector3(0.7, 1.2, 0.7), "travertine")

	# 2. Stepped 10 m Art Deco stone pedestal (Chapel of Nossa Senhora Aparecida inside base)
	m.tint = travertine
	m.flood = Vector2(1.4, 2.0)
	m.frustum(M.rect(13.2, 13.2), 3.6, M.rect(11.4, 11.4), 7.4, "travertine", "travertine")
	m.frustum(M.rect(10.6, 10.6), 7.4, M.rect(9.0, 9.0), 13.4, "pilaster", "travertine")
	m.cornice(M.rect(9.2, 9.2), 13.0, 0.55, 0.45, "travertine")

	# 3. Heroic Art Deco Christ the Redeemer statue (heroic scale so the unmistakable cross silhouette reads crisply at 4 km!)
	#    Pedestal top y = 13.4 m; statue rises 51 m -> crown at y = 64.4 m, arms span 50 m!
	var s := 1.65
	var y0 := 13.4
	m.tint = soapstone
	m.flood = Vector2(3.6, 3.0)

	# Flowing vertical-pleated Art Deco robe / torso lofted from wide draped base up to shoulders
	var segs := 12 if m.lod < 2 else 8
	var rings := [
		M.ring(M.ellipse(segs, 3.6 * s, 2.7 * s), y0),
		M.ring(M.ellipse(segs, 3.3 * s, 2.4 * s), y0 + 6.0 * s),
		M.ring(M.ellipse(segs, 2.9 * s, 2.1 * s), y0 + 13.0 * s),
		M.ring(M.ellipse(segs, 2.6 * s, 1.9 * s), y0 + 19.5 * s),
		M.ring(M.ellipse(segs, 3.4 * s, 2.2 * s), y0 + 24.0 * s),  # broad Art Deco shoulders
		M.ring(M.ellipse(segs, 1.7 * s, 1.5 * s), y0 + 26.2 * s),  # collar / neck base
	]
	m.loft(rings, "soapstone", true)
	m.cap(M.ellipse(segs, 1.7 * s, 1.5 * s), y0 + 26.2 * s, "soapstone")

	# Sculpted diagonal Art Deco mantle fold across chest (-Z front)
	m.obox(Vector3(0.0, y0 + 17.5 * s, -1.65 * s), Vector3(2.2 * s, 0.35 * s, 0.0), Vector3(-0.3 * s, 3.6 * s, 0.0), Vector3(0.0, 0.0, 0.55 * s), "soapstone", false)

	# Iconic outstretched arms spanning 39 m (+X and -X) with unmistakable hanging pleated Art Deco sleeves!
	var y_sh := y0 + 23.0 * s
	for side: float in [-1.0, 1.0]:
		# Upper arm & forearm horizontal cylinder/beam
		var arm_rings := [
			_arm_ring(side * 2.5 * s, y_sh, 1.65 * s, 2.6 * s),
			_arm_ring(side * 6.5 * s, y_sh + 0.1 * s, 1.45 * s, 2.85 * s),  # deepest billowing sleeve drape!
			_arm_ring(side * 10.5 * s, y_sh + 0.2 * s, 1.20 * s, 2.20 * s),
			_arm_ring(side * 13.2 * s, y_sh + 0.25 * s, 0.90 * s, 1.15 * s), # wrist
			_arm_ring(side * 15.0 * s, y_sh + 0.18 * s, 0.62 * s, 0.85 * s), # open hand palm
		]
		# Keep consistent ring ordering for both +X and -X arms
		if side < 0.0:
			arm_rings.reverse()
		m.loft(arm_rings, "soapstone", false)
		# End cap on open hand
		m.box(Vector3(side * 15.1 * s, y_sh + 0.15 * s, 0.0), Vector3(1.1 * s, 1.1 * s, 0.9 * s), "soapstone")

	# Sculpted serene Art Deco head (slightly tilted forward looking down over Rio!)
	var y_head := y0 + 26.2 * s
	var h_rings := [
		M.ring(M.ellipse(segs, 1.35 * s, 1.30 * s, 0.0, -0.15 * s), y_head),
		M.ring(M.ellipse(segs, 1.75 * s, 1.85 * s, 0.0, -0.35 * s), y_head + 1.6 * s),
		M.ring(M.ellipse(segs, 1.80 * s, 1.90 * s, 0.0, -0.45 * s), y_head + 3.1 * s),
		M.ring(M.ellipse(segs, 1.25 * s, 1.35 * s, 0.0, -0.35 * s), y_head + 4.3 * s),
		M.ring(M.ellipse(segs, 0.35 * s, 0.35 * s, 0.0, -0.25 * s), y_head + 4.7 * s),
	]
	m.loft(h_rings, "soapstone", true)

	# 4. Iconic golden-white nocturnal floodlighting (makes Cristo Redentor's outstretched-arms silhouette unmistakable!)
	# Crisp warm emissive highlight on front & back of arms + torso (NO huge circular orb hiding the cross silhouette!)
	for side_z: float in [-1.0, 1.0]:
		var n := Vector3(0.0, 0.0, side_z)
		var zz := side_z * 1.15 * s
		m.gq(Vector3(-14.6 * s, y_sh - 1.4 * s, zz), Vector3(14.6 * s, y_sh - 1.4 * s, zz),
			Vector3(14.6 * s, y_sh + 0.9 * s, zz), Vector3(-14.6 * s, y_sh + 0.9 * s, zz),
			n, gold_white, 2.6, 0.0)
		m.gq(Vector3(-2.5 * s, y0 + 1.5 * s, zz * 1.65), Vector3(2.5 * s, y0 + 1.5 * s, zz * 1.65),
			Vector3(2.3 * s, y_head + 4.0 * s, zz * 1.15), Vector3(-2.3 * s, y_head + 4.0 * s, zz * 1.15),
			n, gold_white, 2.4, 0.0)

	# Delicate upward golden floodlight fixtures around observation terrace (subtle halo so the statue cross stays razor-sharp!)
	for i in 8:
		var a := TAU * i / 8.0
		m.pt(Vector3(cos(a) * 12.5, 4.4, sin(a) * 12.5), 1.1, warm_amber, 10.0, 0.0, float(i) / 8.0)
	m.pt(Vector3(0.0, y_head + 2.2 * s, 0.0), 1.8, gold_white, 6.5, 0.0, 0.2)
	m.pt(Vector3(-14.2 * s, y_sh, 0.0), 1.5, gold_white, 6.0, 0.0, 0.3)
	m.pt(Vector3(14.2 * s, y_sh, 0.0), 1.5, gold_white, 6.0, 0.0, 0.4)
	m.pool(Vector3(0.0, 3.7, 0.0), Vector3(20.0, 0.0, 0.0), Vector3(0.0, 0.0, 20.0), warm_amber, 1.5)

static func _arm_ring(x: float, y_top: float, half_z: float, drape_h: float) -> PackedVector3Array:
	# Cross-section of Christ's outstretched arm with hanging triangular Art Deco sleeve drapery below!
	return PackedVector3Array([
		Vector3(x, y_top + 0.85, -half_z * 0.75),
		Vector3(x, y_top + 0.85,  half_z * 0.75),
		Vector3(x, y_top - 0.55,  half_z),
		Vector3(x, y_top - drape_h,  half_z * 0.38),
		Vector3(x, y_top - drape_h, -half_z * 0.38),
		Vector3(x, y_top - 0.55, -half_z),
	])

# ==============================================================================
# 2. SUGARLOAF CABLE CAR (BONDINHO DO PÃO DE AÇÚCAR)
#    Praia Vermelha -> Morro da Urca -> Sugarloaf Peak stations, twin catenary
#    track cables, and 4 glowing red-and-glass Bondinho cable car pods!
# ==============================================================================
static func _sugarloaf_cableway(m: M) -> void:
	var p_base := Vector3.ZERO
	var p_urca: Vector3 = m.opts.get("urca_rel", Vector3(256.0, 206.0, -422.0))
	var p_sugar: Vector3 = m.opts.get("sugar_rel", Vector3(1242.0, 382.0, -696.0))

	var cream := Color(0.92, 0.88, 0.80)
	var steel := Color(0.26, 0.28, 0.32)
	var red_pod := Color(0.88, 0.18, 0.16)
	var warm_glass := Color(1.0, 0.82, 0.44)
	var beacon_red := Color(1.0, 0.08, 0.06)

	# 1. Praia Vermelha Base Station (modernist concrete canopy & lit glass boarding hall)
	m.tint = cream
	m.flood = Vector2(0.8, 0.6)
	m.prism(M.rect(24.0, 18.0, 0.0, 0.0), -6.0, 7.5, "palace_win", "roof")
	m.box(Vector3(0.0, 8.2, 0.0), Vector3(27.0, 1.1, 21.0), "palace_stucco")
	m.tint = steel
	m.flood = Vector2.ZERO
	m.box(Vector3(0.0, 11.5, -6.0), Vector3(10.0, 6.0, 3.0), "steel")
	m.pool(Vector3(0.0, 0.3, 0.0), Vector3(18.0, 0.0, 0.0), Vector3(0.0, 0.0, 18.0), warm_glass, 1.1)

	# 2. Morro da Urca Mid-Station (220 m bluff: panoramic terrace, glass restaurant pavilion & cable portals!)
	m.tint = cream
	m.flood = Vector2(1.1, 1.0)
	m.prism(M.ngon(12, 26.0, p_urca.x, p_urca.z), p_urca.y - 26.0, p_urca.y + 2.0, "travertine", "travertine")
	m.prism(M.rect(32.0, 18.0, p_urca.x, p_urca.z), p_urca.y + 2.0, p_urca.y + 11.5, "cable_glass", "roof")
	m.box(p_urca + Vector3(0.0, 12.2, 0.0), Vector3(36.0, 1.2, 22.0), "palace_stucco")
	for i in 8:
		var a := TAU * i / 8.0
		m.pt(p_urca + Vector3(cos(a) * 22.0, 4.0, sin(a) * 22.0), 1.3, warm_glass, 14.0, 0.0, float(i) / 8.0)

	# 3. Sugarloaf Peak Summit Station (396 m sheer granite peak: cantilevered lookout deck + aviation beacons!)
	m.tint = cream
	m.flood = Vector2(1.2, 1.2)
	m.prism(M.ngon(10, 19.0, p_sugar.x, p_sugar.z), p_sugar.y - 28.0, p_sugar.y + 2.2, "granite", "travertine")
	m.prism(M.rect(24.0, 15.0, p_sugar.x, p_sugar.z), p_sugar.y + 2.2, p_sugar.y + 10.5, "cable_glass", "roof")
	m.box(p_sugar + Vector3(0.0, 11.2, 0.0), Vector3(28.0, 1.1, 18.0), "palace_stucco")
	# Summit steel antenna mast & blinking red aviation beacon visible across all of Copacabana & Botafogo!
	m.tint = steel
	m.strut(p_sugar + Vector3(4.0, 11.5, -2.0), p_sugar + Vector3(4.0, 29.0, -2.0), 0.35, "steel")
	m.pt(p_sugar + Vector3(4.0, 29.5, -2.0), 2.2, beacon_red, 26.0, 2.0, 0.25)
	m.pt(p_sugar + Vector3(-12.0, 12.0, 0.0), 1.8, warm_glass, 14.0, 0.0, 0.5)
	m.pt(p_sugar + Vector3(12.0, 12.0, 0.0), 1.8, warm_glass, 14.0, 0.0, 0.7)

	# 4. Twin Aerial Catenary Cable Spans + 4 Glowing Bondinho Cable Car Pods!
	var spans := [
		[p_base + Vector3(0.0, 13.0, -4.0), p_urca + Vector3(-4.0, 13.5, 6.0), 22.0, [0.36, 0.68]],
		[p_urca + Vector3(10.0, 13.5, -2.0), p_sugar + Vector3(-10.0, 12.0, 2.0), 34.0, [0.34, 0.66]],
	]
	for sp: Array in spans:
		var a: Vector3 = sp[0]
		var b: Vector3 = sp[1]
		var sag: float = sp[2]
		var dir := (b - a)
		var horiz := Vector3(dir.x, 0.0, dir.z).normalized()
		var side_v := Vector3(-horiz.z, 0.0, horiz.x)
		# Parallel twin steel cables (each 4.8 m apart) so both ascending & descending Bondinhos run side by side!
		m.tint = steel
		m.flood = Vector2.ZERO
		for lane: float in [-1.0, 1.0]:
			var off := side_v * (lane * 4.5)
			m.catenary(a + off, b + off, sag, 0.48, 14 if m.lod < 2 else 8, "steel", 4)
			# Upper haul cable
			m.catenary(a + off + Vector3(0.0, 1.8, 0.0), b + off + Vector3(0.0, 1.8, 0.0), sag * 0.94, 0.28, 12 if m.lod < 2 else 6, "steel", 4)

		# 2 Iconic Bondinho Cable Car Pods on this span (one ascending, one descending!)
		var pod_ts: Array = sp[3]
		for pi in pod_ts.size():
			var t: float = pod_ts[pi]
			var lane := -1.0 if pi == 0 else 1.0
			var off := side_v * (lane * 4.5)
			var cp := a.lerp(b, t) + off
			cp.y -= 4.0 * sag * t * (1.0 - t)
			_bondinho_pod(m, cp, horiz, side_v, red_pod, cream, steel, warm_glass)

static func _bondinho_pod(m: M, cable_pos: Vector3, fwd: Vector3, right: Vector3, red_pod: Color, cream: Color, steel: Color, warm_glass: Color) -> void:
	# Overhead wheel bogie & curved steel suspension hanger arm
	m.tint = steel
	m.flood = Vector2.ZERO
	m.obox(cable_pos + Vector3(0.0, 0.6, 0.0), fwd * 2.8, Vector3(0.0, 0.5, 0.0), right * 0.6, "steel")
	m.strut(cable_pos, cable_pos + Vector3(0.0, -5.8, 0.0), 0.34, "steel", 4)
	# Iconic rounded-faceted Bondinho panoramic cabin (heroic 9.2 m x 5.8 m x 5.2 m so it pops clearly across Botafogo Bay!)
	var c := cable_pos + Vector3(0.0, -8.5, 0.0)
	# Lower crimson-red skirt
	m.tint = red_pod
	m.flood = Vector2(1.4, 1.6)
	m.obox(c + Vector3(0.0, -1.4, 0.0), fwd * 4.6, Vector3(0.0, 1.3, 0.0), right * 2.8, "cable_red")
	# Panoramic glowing glass midsection
	m.tint = cream
	m.obox(c + Vector3(0.0, 1.0, 0.0), fwd * 4.4, Vector3(0.0, 1.3, 0.0), right * 2.65, "cable_glass")
	# Warm glowing emissive interior windows on all 4 sides of the pod
	var gy0 := c.y - 0.15
	var gy1 := c.y + 2.15
	for sgn: float in [-1.0, 1.0]:
		var n := right * sgn
		var base := c + n * 2.75
		m.gq(base - fwd * 3.8 + Vector3(0, gy0 - c.y, 0), base + fwd * 3.8 + Vector3(0, gy0 - c.y, 0),
			base + fwd * 3.8 + Vector3(0, gy1 - c.y, 0), base - fwd * 3.8 + Vector3(0, gy1 - c.y, 0),
			n, warm_glass, 4.0, 0.0)
	# Cream-white retro-modernist roof cap
	m.tint = cream
	m.obox(c + Vector3(0.0, 2.6, 0.0), fwd * 4.6, Vector3(0.0, 0.45, 0.0), right * 2.8, "palace_stucco")
	# Warm glowing cabin beacon point so the suspended Bondinhos gleam like jewels in the dusk sky!
	m.pt(c + Vector3(0.0, 0.8, 0.0), 4.2, warm_glass, 28.0, 0.0, 0.35)

# ==============================================================================
# 3. COPACABANA PALACE (BELMOND COPACABANA PALACE, AV. ATLÂNTICA 1702)
#    Grand 1923 cream Art Deco beachfront hotel with warm illuminated arches,
#    sweeping terrace stairs, turquoise courtyard pool & rooftop golden glow!
# ==============================================================================
static func _copacabana_palace(m: M) -> void:
	var ivory := Color(0.95, 0.91, 0.82)
	var cream := Color(0.91, 0.85, 0.73)
	var gold := Color(0.98, 0.82, 0.42)
	var amber := Color(1.0, 0.74, 0.34)
	var aqua := Color(0.24, 0.86, 0.92)
	var drop := maxf(m.drop, 4.0)

	# 1. Grounded travertine podium terrace facing Avenida Atlântica (-Z is SE toward Copacabana Beach!)
	m.tint = cream
	m.flood = Vector2(0.9, 0.7)
	m.prism(M.rect(74.0, 44.0, 0.0, 2.0), -drop, 2.2, "travertine", "travertine")

	# Sweeping ceremonial beachfront staircase (-Z)
	for step in 5:
		var y0 := 0.0 + step * 0.44
		m.box(Vector3(0.0, y0 + 0.22, -20.0 - (4 - step) * 0.7), Vector3(22.0 - step * 0.8, 0.44, 0.75), "travertine")

	# 2. Ground-floor rhythmic illuminated arched arcade across entire 72 m beachfront facade!
	m.tint = ivory
	m.flood = Vector2(1.4, 1.0)
	# Recessed warm glowing arcade interior wall behind arches
	m.box(Vector3(0.0, 5.2, -16.8), Vector3(68.0, 6.0, 1.0), "palace_stucco")
	# 11 grand illuminated Art Deco arch bays facing Copacabana Beach!
	for i in 11:
		var bx := -30.0 + i * 6.0
		# Classic piers between arches
		m.box(Vector3(bx - 3.0, 5.2, -19.2), Vector3(1.15, 6.2, 1.3), "pilaster")
		if i == 10:
			m.box(Vector3(bx + 3.0, 5.2, -19.2), Vector3(1.15, 6.2, 1.3), "pilaster")
		# Arched spandrel lintel above each bay
		m.box(Vector3(bx, 7.6, -19.2), Vector3(5.0, 1.2, 1.2), "palace_stucco")
		# Warm golden illuminated arch glow inside each colonnade opening!
		m.gq(Vector3(bx - 2.1, 2.3, -17.3), Vector3(bx + 2.1, 2.3, -17.3),
			Vector3(bx + 2.1, 6.9, -17.3), Vector3(bx - 2.1, 6.9, -17.3),
			Vector3.FORWARD, amber, 2.1, 0.0)
		m.pt(Vector3(bx, 6.4, -18.5), 0.75, amber, 12.0, 0.0, float(i) * 0.09)
	# Warm light pools spilling from the arched colonnade onto the Copacabana Palace terrace!
	for px: float in [-24.0, -12.0, 0.0, 12.0, 24.0]:
		m.pool(Vector3(px, 2.25, -19.8), Vector3(6.5, 0.0, 0.0), Vector3(0.0, 0.0, 4.5), amber, 1.2)

	# 3. Main 6-story Art Deco symmetrical hotel block + flanking wings
	m.tint = ivory
	m.flood = Vector2(1.2, 0.9)
	m.prism(M.rect(70.0, 32.0, 0.0, 0.0), 8.2, 23.6, "palace_win", "roof")
	# Projecting symmetrical side pavilions framing the beachfront facade
	for sx: float in [-27.0, 27.0]:
		m.prism(M.rect(16.0, 36.0, sx, -1.0), 2.2, 25.4, "palace_win", "roof")
		m.cornice(M.rect(16.2, 36.2, sx, -1.0), 24.8, 0.75, 0.65, "palace_stucco")
	# Grand central Art Deco pedimented crown & rooftop balustrade
	m.prism(M.rect(26.0, 28.0, 0.0, -1.5), 23.6, 27.6, "palace_win", "roof")
	m.cornice(M.rect(70.4, 32.4, 0.0, 0.0), 23.1, 0.70, 0.65, "palace_stucco")
	m.cornice(M.rect(26.4, 28.4, 0.0, -1.5), 27.1, 0.75, 0.70, "palace_stucco")

	# Iconic golden rooftop marquee strip glowing softly above the central pediment!
	m.tint = gold
	m.box(Vector3(0.0, 28.8, -14.8), Vector3(20.0, 1.6, 0.5), "gold")
	m.gq(Vector3(-9.6, 28.2, -15.15), Vector3(9.6, 28.2, -15.15),
		Vector3(9.6, 29.4, -15.15), Vector3(-9.6, 29.4, -15.15),
		Vector3.FORWARD, gold, 3.0, 0.0)
	for px: float in [-18.0, -9.0, 0.0, 9.0, 18.0]:
		m.pt(Vector3(px, 24.5, -17.0), 1.1, amber, 12.0, 0.0, absf(px) * 0.03)

	# 4. Famous illuminated turquoise Copacabana Palace swimming pool in rear/side terrace!
	m.gq(Vector3(-12.0, 2.35, 19.0), Vector3(12.0, 2.35, 19.0),
		Vector3(12.0, 2.35, 29.0), Vector3(-12.0, 2.35, 29.0),
		Vector3.UP, aqua, 1.85, 0.0)
	m.pool(Vector3(0.0, 2.4, 24.0), Vector3(14.0, 0.0, 0.0), Vector3(0.0, 0.0, 7.0), aqua, 1.1)

# ==============================================================================
# 4. COPACABANA & IPANEMA BEACHFRONT LIFE
#    Tropical open-air beach kiosks (quiosques), Posto lifeguard pavilions, &
#    warm floodlit beach volleyball / futevôlei courts glowing on golden sand!
# ==============================================================================
static func _beach_life(m: M, is_copa: bool) -> void:
	var wood := Color(0.56, 0.36, 0.22)
	var cream := Color(0.94, 0.89, 0.78)
	var coral := Color(0.90, 0.44, 0.34)
	var steel := Color(0.75, 0.76, 0.78)
	var warm_amber := Color(1.0, 0.76, 0.36)
	var volley_gold := Color(1.0, 0.88, 0.62)

	# Beachfront positions relative to the landmark anchor (placed right on the golden sand strip!)
	var items: Array = m.opts.get("spots", [])
	if items.is_empty():
		return

	for idx in items.size():
		var sp: Dictionary = items[idx]
		var pos: Vector3 = sp.pos
		var yaw: float = sp.yaw
		var kind: String = sp.kind
		var saved := m.xf
		m.xf = Transform3D(Basis(Vector3.UP, yaw), pos)

		if kind == "kiosk":
			# Classic Rio beachfront Quiosque: dark timber deck, glowing under-bar counter, warm coral/cream canopy!
			m.tint = wood
			m.flood = Vector2(0.9, 0.5)
			m.box(Vector3(0.0, 0.25, 0.0), Vector3(11.0, 0.5, 5.5), "wood")
			m.box(Vector3(0.0, 1.4, -0.4), Vector3(6.5, 1.8, 2.4), "wood")
			# 4 timber roof columns
			for sx: float in [-4.6, 4.6]:
				for sz: float in [-2.1, 2.1]:
					m.box(Vector3(sx, 2.2, sz), Vector3(0.24, 3.6, 0.24), "wood")
			# Sloped warm coral-terracotta tropical pavilion canopy
			m.tint = coral if idx % 2 == 0 else cream
			m.flood = Vector2(1.1, 0.8)
			m.frustum(M.rect(12.2, 6.6), 3.9, M.rect(10.0, 4.6), 4.65, "palace_stucco", "palace_stucco")
			# Warm glowing under-canopy amber light strip & soft sand pool!
			m.gq(Vector3(-4.2, 3.82, -1.6), Vector3(4.2, 3.82, -1.6),
				Vector3(4.2, 3.82, 1.6), Vector3(-4.2, 3.82, 1.6),
				Vector3.DOWN, warm_amber, 1.6, 0.0)
			m.pt(Vector3(-2.6, 3.5, 0.0), 0.55, warm_amber, 8.5, 0.0, float(idx) * 0.13)
			m.pt(Vector3(2.6, 3.5, 0.0), 0.55, warm_amber, 8.5, 0.0, float(idx) * 0.17)
			m.pool(Vector3(0.0, 0.15, 0.0), Vector3(9.5, 0.0, 0.0), Vector3(0.0, 0.0, 7.5), warm_amber, 0.95)
		elif kind == "posto":
			# Iconic modernist concrete Rio Posto lifeguard pavilion (Posto 2..6 / Posto 9)
			m.tint = cream
			m.flood = Vector2(1.0, 0.8)
			m.prism(M.rect(14.0, 7.0), -0.8, 3.4, "palace_stucco", "roof")
			m.box(Vector3(0.0, 4.1, 0.0), Vector3(16.4, 0.75, 8.6), "palace_stucco")
			m.pt(Vector3(0.0, 3.3, -3.7), 1.0, warm_amber, 15.0, 0.0, 0.4)
			m.pool(Vector3(0.0, 0.15, -2.5), Vector3(10.0, 0.0, 0.0), Vector3(0.0, 0.0, 6.0), warm_amber, 1.0)
		else:
			# Iconic Rio floodlit beach volleyball / futevôlei court right on the golden sand!
			m.tint = steel
			m.flood = Vector2.ZERO
			# Two net posts + high white net band
			for sx: float in [-4.5, 4.5]:
				m.strut(Vector3(sx, -0.5, 0.0), Vector3(sx, 2.6, 0.0), 0.07, "steel", 4)
			m.tint = cream
			m.box(Vector3(0.0, 2.25, 0.0), Vector3(9.0, 0.75, 0.06), "palace_stucco")
			# Tall corner floodlight masts throwing unmistakable warm golden pools onto the beach sand!
			m.tint = steel
			for sx: float in [-7.2, 7.2]:
				m.strut(Vector3(sx, -0.5, -5.2), Vector3(sx, 8.8, -5.2), 0.11, "steel", 4)
				m.box(Vector3(sx, 8.9, -4.7), Vector3(0.9, 0.35, 0.7), "steel")
				m.pt(Vector3(sx, 8.6, -4.5), 1.35, volley_gold, 22.0, 0.0, float(idx) * 0.19)
			m.pool(Vector3(0.0, 0.16, 0.0), Vector3(12.5, 0.0, 0.0), Vector3(0.0, 0.0, 10.5), volley_gold, 1.35)

		m.xf = saved

# ==============================================================================
# 5. FORTE DE COPACABANA (Historic coastal promontory bastion & beacon)
# ==============================================================================
static func _forte_de_copacabana(m: M) -> void:
	var stone := Color(0.76, 0.70, 0.60)
	var cream := Color(0.90, 0.85, 0.76)
	var amber := Color(1.0, 0.74, 0.36)
	var drop := maxf(m.drop, 8.0)

	m.tint = stone
	m.flood = Vector2(0.8, 0.6)
	m.prism(M.ngon(8, 28.0), -drop, 5.2, "granite", "travertine")
	m.tint = cream
	m.prism(M.rect(28.0, 16.0, 0.0, -4.0), 5.2, 10.4, "palace_win", "roof")
	# Coastal watchtower & warm harbour beacon lantern
	m.prism(M.ngon(8, 3.6, 10.0, -10.0), 5.2, 15.0, "travertine", "roof")
	m.pt(Vector3(10.0, 15.8, -10.0), 1.8, amber, 22.0, 1.0, 0.3)
	for i in 6:
		var a := TAU * i / 6.0
		m.pt(Vector3(cos(a) * 24.0, 5.8, sin(a) * 24.0), 0.9, amber, 12.0, 0.0, float(i) * 0.15)

# ==============================================================================
# 6. ENSEADA DE BOTAFOGO & URCA SAILBOATS / YACHTS
# ==============================================================================
static func _botafogo_boats(m: M) -> void:
	var hull_w := Color(0.95, 0.94, 0.92)
	var teak := Color(0.55, 0.36, 0.20)
	var steel := Color(0.84, 0.86, 0.90)
	var warm := Color(1.0, 0.78, 0.42)
	var red_nav := Color(1.0, 0.18, 0.14)
	var green_nav := Color(0.16, 0.95, 0.42)

	# 18 peaceful sailboats & yachts anchored across Botafogo Bay under Sugarloaf!
	var boats := [
		[-180, -140, 16.0, 0.4], [-90, -210, 19.0, 1.1], [20, -160, 14.0, 2.3], [140, -190, 22.0, 0.8],
		[-220, -20, 15.0, 1.8], [-110, -50, 24.0, 0.2], [40, -30, 17.0, 2.8], [190, -60, 15.0, 1.4],
		[-160, 110, 18.0, 0.9], [-40, 90, 14.0, 2.1], [90, 130, 21.0, 0.5], [240, 80, 16.0, 1.9],
		[340, -120, 20.0, 1.2], [430, -40, 16.0, 2.6], [310, 140, 18.0, 0.7], [480, 90, 15.0, 1.5],
		[-260, 180, 15.0, 2.4], [120, 240, 17.0, 0.3],
	]
	for idx in boats.size():
		var b: Array = boats[idx]
		var L: float = b[2]
		var W: float = L * 0.26
		var saved := m.xf
		m.xf = Transform3D(Basis(Vector3.UP, float(b[3])), Vector3(float(b[0]), 0.0, float(b[1])))
		# Sleek white hull & teak cabin
		m.tint = hull_w
		m.flood = Vector2(0.5, 0.5)
		var hull := PackedVector2Array([
			Vector2(0.0, -L * 0.54), Vector2(W * 0.48, -L * 0.12), Vector2(W * 0.46, L * 0.46),
			Vector2(-W * 0.46, L * 0.46), Vector2(-W * 0.48, -L * 0.12)
		])
		m.prism(hull, -0.5, 1.25, "boat_hull", "wood")
		m.tint = teak
		m.box(Vector3(0.0, 1.85, L * 0.06), Vector3(W * 0.62, 1.15, L * 0.38), "cable_glass")
		# Slender white sailboat mast & warm glowing masthead / cabin light!
		m.tint = steel
		var mh := L * 0.78
		m.strut(Vector3(0.0, 1.3, -L * 0.04), Vector3(0.0, mh, -L * 0.04), 0.09, "steel", 4)
		m.pt(Vector3(0.0, mh + 0.3, -L * 0.04), 0.75, warm if idx % 3 != 0 else (red_nav if idx % 2 == 0 else green_nav), 14.0, 1.0, float(idx) * 0.11)
		m.pt(Vector3(0.0, 2.2, L * 0.06), 0.95, warm, 13.0, 0.0, float(idx) * 0.17)
		m.pool(Vector3(0.0, 0.08, 0.0), Vector3(W * 2.2, 0.0, 0.0), Vector3(0.0, 0.0, L * 0.85), warm, 0.65)
		m.xf = saved
