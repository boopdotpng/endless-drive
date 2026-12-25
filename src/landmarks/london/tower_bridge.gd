extends RefCounted
## Tower Bridge — iconic twin Victorian Gothic stone towers, high-level walkways,
## powder-blue & white suspension chains, river piers, and warm Victorian bridge lamps.
## Aligned directly to the solved OSM road deck via opts.deck (PackedVector2Array of (t_along_-Z, y)).
const M := preload("res://src/landmarks/london/london_mesh.gd")

const GRANITE := Color(0.62, 0.59, 0.54)
const PORTLAND := Color(0.80, 0.75, 0.65)
const SLATE := Color(0.22, 0.25, 0.30)
const BRIDGE_BLUE := Color(0.32, 0.62, 0.82)
const BRIDGE_WHITE := Color(0.92, 0.93, 0.91)
const GOLD := Color(0.95, 0.78, 0.28)
const LAMP_WARM := Color(1.0, 0.80, 0.44)

static func _deck_y(deck: PackedVector2Array, t: float) -> float:
	if deck.is_empty():
		return 11.5
	if t <= deck[0].x:
		return deck[0].y
	for i in deck.size() - 1:
		if t <= deck[i + 1].x:
			var f := (t - deck[i].x) / maxf(deck[i + 1].x - deck[i].x, 0.01)
			return lerpf(deck[i].y, deck[i + 1].y, f)
	return deck[deck.size() - 1].y

static func build(m: M) -> void:
	var deck: PackedVector2Array = m.opts.get("deck", PackedVector2Array())
	var half_span := 38.0        # Twin main towers at z = -38m (north) and z = +38m (south) -> 76m bascule span!
	var abut_z := 120.0          # North & South stone abutment towers at +-120m
	var road_half := 6.6         # Generous clear width for 2-lane carriageway + sidewalks
	var side_x := 8.8            # Chain & railing x-offset outside carriageway

	# ---- 1. Twin Main River Piers + Victorian Gothic Stone Towers (z = -38 and +38)
	for sg: float in [-1.0, 1.0]:
		var tz := sg * half_span
		var yd := _deck_y(deck, -tz)

		# Massive Cornish granite river pier with pointed cutwaters (x = +-12.5m, z = tz +- 11m)
		m.tint = GRANITE
		m.flood = Vector2(0.75, 0.55)
		var pier := PackedVector2Array([
			Vector2(-15.5, tz), Vector2(-11.5, tz - 9.5), Vector2(11.5, tz - 9.5),
			Vector2(15.5, tz), Vector2(11.5, tz + 9.5), Vector2(-11.5, tz + 9.5)
		])
		m.prism(pier, -3.5, yd - 0.5, "granite", "stone")

		# Tower legs flanking the open road portal (x = -11.4..-6.2 and +6.2..+11.4, clearing 12.4m wide road!)
		m.tint = PORTLAND
		m.flood = Vector2(0.50, 0.68)
		var portal_top := yd + 9.6
		for sx: float in [-1.0, 1.0]:
			m.prism(M.rect(5.4, 13.6, sx * 8.8, tz), yd - 0.8, portal_top + 1.0, "portland", "")
		# Gothic arch bridge spanning over the carriageway + upper tower shaft up to y = 51m!
		m.prism(M.rect(23.0, 13.6, 0.0, tz), portal_top, 50.5, "tower_win", "stone")
		# Decorative pointed portal lintel relief (blue & white trim!)
		m.tint = BRIDGE_BLUE
		m.box(Vector3(0.0, portal_top + 0.35, tz - 6.9), Vector3(13.2, 0.8, 0.4), "tower_blue")
		m.box(Vector3(0.0, portal_top + 0.35, tz + 6.9), Vector3(13.2, 0.8, 0.4), "tower_blue")

		# Crenellated stone stringcourses & walkway gallery cornice
		m.tint = PORTLAND
		m.cornice(M.rect(23.2, 13.8, 0.0, tz), 29.0, 1.1, 0.65, "stone")
		m.cornice(M.rect(23.2, 13.8, 0.0, tz), 42.0, 1.2, 0.75, "stone")
		m.cornice(M.rect(23.4, 14.0, 0.0, tz), 49.8, 1.4, 0.95, "stone")

		# 4 Iconic Octagonal Corner Turrets with dark-slate conical spires!
		for sx: float in [-10.8, 10.8]:
			for sz2: float in [-6.2, 6.2]:
				m.tint = PORTLAND
				m.flood = Vector2(0.9, 1.2)
				m.prism(M.ngon(8, 2.3, sx, tz + sz2), yd - 0.5, 53.5, "portland", "stone")
				m.tint = SLATE
				m.frustum(M.ngon(8, 2.5, sx, tz + sz2), 53.2, M.ngon(8, 0.25, sx, tz + sz2), 62.5, "slate")
				m.tint = GOLD
				m.bar(Vector3(sx, 62.0, tz + sz2), Vector3(sx, 65.0, tz + sz2), 0.22, "gold")

		# Steep central Gothic pitched roof & gilded cresting (y = 50.5..63.5m)
		m.tint = SLATE
		m.flood = Vector2(0.8, 1.1)
		m.frustum(M.rect(20.0, 11.4, 0.0, tz), 50.5, M.rect(12.0, 2.0, 0.0, tz), 62.0, "slate")
		m.tint = GOLD
		m.bar(Vector3(-6.2, 62.2, tz), Vector3(6.2, 62.2, tz), 0.55, "gold")
		# Warm tower floodlights & subtle red aviation beacons at the spire peaks
		m.pt(Vector3(-6.0, 63.0, tz), 0.7, LAMP_WARM, 7.0)
		m.pt(Vector3( 6.0, 63.0, tz), 0.7, LAMP_WARM, 7.0)
		m.beacon(Vector3(0.0, 64.5, tz), 0.65)
		m.pool(Vector3(0.0, yd + 0.15, tz), Vector3(8.0, 0, 0), Vector3(0, 0, 10.0), LAMP_WARM, 1.1)

	# ---- 2. Twin High-Level Pedestrian Walkways connecting the two towers (y = 42.2..46.8m)
	for sx: float in [-6.8, 6.8]:
		var y0 := 42.5
		var y1 := 46.6
		var za := -half_span + 6.5
		var zb :=  half_span - 6.5
		# Bottom & top blue-painted steel chords
		m.tint = BRIDGE_BLUE
		m.flood = Vector2(1.0, 1.0)
		m.bar(Vector3(sx - 1.5, y0, za), Vector3(sx - 1.5, y0, zb), 0.65, "tower_blue")
		m.bar(Vector3(sx + 1.5, y0, za), Vector3(sx + 1.5, y0, zb), 0.65, "tower_blue")
		m.bar(Vector3(sx - 1.5, y1, za), Vector3(sx - 1.5, y1, zb), 0.65, "tower_blue")
		m.bar(Vector3(sx + 1.5, y1, za), Vector3(sx + 1.5, y1, zb), 0.65, "tower_blue")
		# Walkway floor & roof slabs
		m.tint = BRIDGE_WHITE
		m.box(Vector3(sx, y0 - 0.15, 0.0), Vector3(3.2, 0.45, zb - za), "paint", true)
		m.tint = SLATE
		m.box(Vector3(sx, y1 + 0.15, 0.0), Vector3(3.4, 0.45, zb - za), "slate", true)
		# Crisp see-through steel lattice truss sides!
		m.tint = BRIDGE_BLUE
		m.panel(Vector3(sx - 1.55, y0, za), Vector3(sx - 1.55, y0, zb), Vector3(sx - 1.55, y1, zb), Vector3(sx - 1.55, y1, za), Vector3(-1, 0, 0), 16.0, 1.0, 0, 0.16, 0.7)
		m.panel(Vector3(sx + 1.55, y0, zb), Vector3(sx + 1.55, y0, za), Vector3(sx + 1.55, y1, za), Vector3(sx + 1.55, y1, zb), Vector3( 1, 0, 0), 16.0, 1.0, 0, 0.16, 0.7)
		# Warm glowing walkway lights along the span
		for k in range(-3, 4):
			m.pt(Vector3(sx, y0 + 2.0, k * 9.5), 1.0, LAMP_WARM, 7.5)

	# ---- 3. Signature Powder-Blue & White Suspension Chains (Main Towers -> Bank Abutments)
	for sg: float in [-1.0, 1.0]:
		var z_tower := sg * (half_span + 6.5)
		var z_abut := sg * abut_z
		var y_top := 44.5
		var y_abut := _deck_y(deck, -z_abut) + 12.0

		# Smaller Gothic shore abutment towers at z = +-120m (open portal for road!)
		var y_ad := _deck_y(deck, -z_abut)
		m.tint = PORTLAND
		m.flood = Vector2(0.85, 0.95)
		for sx: float in [-1.0, 1.0]:
			m.prism(M.rect(4.6, 8.8, sx * 9.0, z_abut), -2.0, y_ad + 15.0, "portland", "stone")
			m.tint = SLATE
			m.pyramid(sx * 9.0, z_abut, 4.6, 8.6, y_ad + 15.0, y_ad + 21.0, "slate")
			m.tint = PORTLAND
		m.prism(M.rect(22.5, 8.8, 0.0, z_abut), y_ad + 9.4, y_ad + 14.5, "portland", "stone")

		# Catenary suspension chains on East & West sides (x = +-side_x)
		var steps := 14 if m.lod < 2 else 8
		for sx: float in [-side_x, side_x]:
			var prev := Vector3.ZERO
			for i in steps + 1:
				var u := float(i) / steps
				var zz := lerpf(z_tower, z_abut, u)
				# Graceful hyperbolic-parabolic chain sweep from tower (y=44.5) down to deck level near mid-approach and up to abutment!
				var yd := _deck_y(deck, -zz)
				var yy := lerpf(y_top, y_abut, u) - sin(u * PI) * 14.5
				yy = maxf(yy, yd + 3.2)
				var cur := Vector3(sx, yy, zz)
				if i > 0:
					# Twin heavy blue-and-white suspension eye-bar chains
					m.tint = BRIDGE_BLUE
					m.bar(prev, cur, 1.15, "tower_blue", 1.55)
					m.tint = BRIDGE_WHITE
					m.bar(prev + Vector3(0, 0.85, 0), cur + Vector3(0, 0.85, 0), 0.36, "paint")
				# Vertical white suspender rods & warm chain globes!
				if i > 0 and i < steps:
					m.wire(cur, Vector3(sx, yd + 0.5, zz), 0.085, BRIDGE_WHITE, 0.45)
					if i % 2 == 0 or m.lod == 0:
						m.pt(cur + Vector3(0, 1.15, 0), 0.40, LAMP_WARM, 6.0)
				prev = cur

	# ---- 4. Blue & White Bridge Deck Parapets & Victorian Street Globes along the whole 240m span!
	m.flood = Vector2(0.32, 0.32)
	var seg_len := 10.0
	var zz := -abut_z
	while zz < abut_z:
		var z2 := minf(zz + seg_len, abut_z)
		var y1 := _deck_y(deck, -zz)
		var y2 := _deck_y(deck, -z2)
		for sx: float in [-side_x, side_x]:
			m.tint = BRIDGE_BLUE
			m.bar(Vector3(sx, y1 + 1.05, zz), Vector3(sx, y2 + 1.05, z2), 0.35, "tower_blue", 0.9)
			m.tint = BRIDGE_WHITE
			m.bar(Vector3(sx, y1 - 0.5, zz), Vector3(sx, y2 - 0.5, z2), 0.55, "paint", 1.2)
			# Classic Victorian bridge globes every 20m
			if int(absf(zz)) % 20 == 0 and absf(absf(zz) - half_span) > 9.0:
				m.tint = BRIDGE_BLUE
				m.bar(Vector3(sx, y1 + 1.2, zz), Vector3(sx, y1 + 4.4, zz), 0.22, "tower_blue")
				m.pt(Vector3(sx, y1 + 4.7, zz), 0.45, LAMP_WARM, 6.5)
		zz += seg_len
