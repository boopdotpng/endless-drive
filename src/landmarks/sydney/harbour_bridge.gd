extends RefCounted
## Sydney Harbour Bridge ("The Coathanger") — monumental 503m through-arch steel truss bridge
## with four 89m Art Deco granite pylons, vertical hanger cables, overhead wind-bracing portals,
## and warm golden string lights tracing the iconic double-parabolic arch across Sydney Harbour.
## Aligned directly to the solved OSM road deck via opts.deck (PackedVector2Array of (t_along_-Z, y))
## and opts.half (deck half-width ~23.7m -> arches placed outside the full 8-lane roadway!).
const M := preload("res://src/landmarks/sydney/sydney_mesh.gd")

const BRIDGE_GREY := Color(0.42, 0.45, 0.48)     # Classic Sydney Harbour Bridge battleship steel-grey
const BRIDGE_DARK := Color(0.30, 0.33, 0.36)     # Under-deck plate girders & heavy steel hinges
const GRANITE := Color(0.64, 0.61, 0.56)         # Moruya grey-warm granite Art Deco pylons
const GRANITE_TRIM := Color(0.74, 0.70, 0.64)    # Pylon stepped crowns & pilasters
const CABLE_STEEL := Color(0.56, 0.59, 0.62)     # Heavy steel vertical hangers
const LAMP_GOLD := Color(1.0, 0.84, 0.48)        # Warm golden arch string lights & sodium deck lamps
const LIGHT_CREAM := Color(1.0, 0.92, 0.72)      # Crisp upper-arch outline fairy lamps

static func _deck_y(deck: PackedVector2Array, t: float) -> float:
	if deck.is_empty():
		return 52.0
	if t <= deck[0].x:
		return deck[0].y
	for i in deck.size() - 1:
		if t <= deck[i + 1].x:
			var f := (t - deck[i].x) / maxf(deck[i + 1].x - deck[i].x, 0.01)
			return lerpf(deck[i].y, deck[i + 1].y, f)
	return deck[deck.size() - 1].y

## Lower arch chord height above water (springs at y=13m at +-251.5m, rises to y=114m at crown z=0).
static func _y_low(u: float) -> float:
	return 13.0 + 101.0 * (1.0 - u * u)

## Upper arch chord height above water (tall coat-hanger end-posts at y=67m at +-251.5m, rises to y=134m at crown z=0).
static func _y_high(u: float) -> float:
	return 67.0 + 67.0 * (1.0 - u * u)

static func build(m: M) -> void:
	var deck: PackedVector2Array = m.opts.get("deck", PackedVector2Array())
	var road_half: float = maxf(float(m.opts.get("half", 23.7)), 22.0)
	var arch_x := road_half + 1.9         # Twin steel arches at +-25.6m: clears full 47.4m roadway + sidewalks!
	var pylon_x := road_half + 3.4        # Granite pylons centered at +-27.1m (inner face clear of road by >1.4m!)
	var half_span := 251.5                # Exact 503m main harbour arch span!
	var pylon_z := 261.0                  # Twin pairs of 89m Art Deco granite pylons at Dawes Pt (+261) & Milsons Pt (-261)

	# ---- 1. Four Monumental 89m Art Deco Moruya Granite Pylons (2 North, 2 South)
	for sg_z: float in [-1.0, 1.0]:
		var pz := sg_z * pylon_z
		var yd := _deck_y(deck, -pz)
		for sg_x: float in [-1.0, 1.0]:
			var px := sg_x * pylon_x
			# Massive tapered granite plinth descending into the harbour bedrock (y = -4 .. 34m)
			m.tint = GRANITE
			m.flood = Vector2(0.32, 0.44)
			m.frustum(M.rect(11.4, 24.0, px, pz), -4.0, M.rect(10.0, 21.5, px, pz), 34.0, "granite", "granite")
			# Main Art Deco fluted granite tower shaft rising to 82m!
			m.tint = GRANITE * Color(1.04, 1.03, 1.02)
			m.flood = Vector2(0.38, 0.56)
			m.prism(M.rect(9.4, 20.0, px, pz), 34.0, 82.0, "pylon_flute", "granite")
			# Stepped Art Deco granite crown & observation turret (y = 82 .. 89m)
			m.tint = GRANITE_TRIM
			m.cornice(M.rect(9.6, 20.2, px, pz), 76.0, 1.8, 0.85, "granite")
			m.prism(M.rect(8.4, 18.0, px, pz), 82.0, 86.5, "granite", "granite")
			m.prism(M.rect(7.0, 15.2, px, pz), 86.5, 89.2, "granite", "granite")
			# Recessed dark vertical arched observation window slits on the seaward & landward faces
			if m.lod < 2:
				m.tint = BRIDGE_DARK
				m.box(Vector3(px, 68.0, pz - 10.1), Vector3(3.4, 12.0, 0.4), "concrete")
				m.box(Vector3(px, 68.0, pz + 10.1), Vector3(3.4, 12.0, 0.4), "concrete")
				m.box(Vector3(px + sg_x * 4.75, 68.0, pz), Vector3(0.4, 12.0, 6.2), "concrete")
			# Warm architectural pylon crown glow + aviation beacon!
			m.pt(Vector3(px, 90.0, pz), 0.75, LAMP_GOLD, 6.5)
			m.beacon(Vector3(px, 91.2, pz), 0.65)
		# Heavy stone cross-arch beam spanning underneath the roadway deck between the twin pylons (below deck!)
		m.tint = GRANITE
		m.flood = Vector2(0.45, 0.55)
		m.box(Vector3(0.0, yd - 5.5, pz), Vector3(pylon_x * 2.0, 8.5, 16.0), "granite", true)
		m.pool(Vector3(0.0, yd + 0.18, pz), Vector3(22.0, 0, 0), Vector3(0, 0, 14.0), LAMP_GOLD, 0.85)

	# ---- 2. Twin Monumental Through-Arch Steel Trusses (503m Span, 28 Warren Truss Bays!)
	var bays := 28 if m.lod == 0 else (18 if m.lod == 1 else 12)
	m.flood = Vector2(0.45, 0.62)

	for i in bays:
		var u0 := -1.0 + 2.0 * float(i) / bays
		var u1 := -1.0 + 2.0 * float(i + 1) / bays
		var z0 := u0 * half_span
		var z1 := u1 * half_span
		var yl0 := _y_low(u0)
		var yl1 := _y_low(u1)
		var yh0 := _y_high(u0)
		var yh1 := _y_high(u1)
		var yd0 := _deck_y(deck, -z0)
		var yd1 := _deck_y(deck, -z1)

		for sg_x: float in [-1.0, 1.0]:
			var ax := sg_x * arch_x
			var lo0 := Vector3(ax, yl0, z0)
			var lo1 := Vector3(ax, yl1, z1)
			var hi0 := Vector3(ax, yh0, z0)
			var hi1 := Vector3(ax, yh1, z1)

			# Heavy box-girder lower & upper arch chords!
			m.tint = BRIDGE_GREY
			m.bar(lo0, lo1, 2.35, "bridge_steel", 2.75)
			m.bar(hi0, hi1, 2.05, "bridge_steel", 2.35)

			# Vertical truss post at node i (and final end-post at i == bays - 1)
			m.bar(lo0, hi0, 1.35, "bridge_steel")
			if i == bays - 1:
				m.bar(lo1, hi1, 1.45, "bridge_steel")

			# Crisp alternating Warren truss diagonal bracing between lower & upper chords!
			m.tint = BRIDGE_GREY * Color(0.95, 0.96, 0.98)
			if i % 2 == 0:
				m.bar(lo0, hi1, 1.05, "bridge_steel")
			else:
				m.bar(hi0, lo1, 1.05, "bridge_steel")

			# Vertical steel hanger cables dropping from the arch down to the deck girder (or columns below deck!)
			if i > 0:
				if yl0 > yd0 + 2.5:
					# Twin heavy steel hanger cables suspending the roadway deck!
					m.wire(lo0, Vector3(ax, yd0 - 1.2, z0), 0.24, CABLE_STEEL, 0.35)
					if m.lod == 0:
						m.wire(lo0 + Vector3(0, 0, 0.85), Vector3(ax, yd0 - 1.2, z0 + 0.85), 0.16, CABLE_STEEL, 0.30)
				elif yl0 < yd0 - 2.0:
					# Heavy steel support columns rising from the lower arch up to the deck near the pylons!
					m.tint = BRIDGE_DARK
					m.bar(lo0, Vector3(ax, yd0 - 1.2, z0), 1.45, "bridge_steel")

			# Deck side truss fascia girder & protective steel parapet railing along the full bridge deck!
			m.tint = BRIDGE_DARK
			m.bar(Vector3(ax, yd0 - 1.8, z0), Vector3(ax, yd1 - 1.8, z1), 1.35, "bridge_steel", 2.6)
			m.tint = BRIDGE_GREY
			m.bar(Vector3(ax, yd0 + 1.15, z0), Vector3(ax, yd1 + 1.15, z1), 0.45, "bridge_steel", 0.95)

			# Iconic warm golden-cream string lights tracing BOTH arch chords across the harbour!
			m.pt(hi0 + Vector3(0, 1.4, 0), 0.62, LIGHT_CREAM, 11.0)
			if m.lod < 2:
				m.pt(lo0 + Vector3(0, -1.2, 0), 0.48, LAMP_GOLD, 8.0)
				# Mid-bay arch bead light for silky parabolic outline at dusk & night!
				m.pt((hi0 + hi1) * 0.5 + Vector3(0, 1.4, 0), 0.52, LIGHT_CREAM, 9.5)

		# ---- Overhead Lateral Wind-Bracing Portals linking East & West Arches HIGH above the roadway!
		# Only place cross-bracing where BOTH upper & lower chords clear the roadway by >= 14m!
		m.tint = BRIDGE_GREY
		if yh0 > yd0 + 14.0:
			var hi_w0 := Vector3(-arch_x, yh0, z0)
			var hi_e0 := Vector3( arch_x, yh0, z0)
			var hi_w1 := Vector3(-arch_x, yh1, z1)
			var hi_e1 := Vector3( arch_x, yh1, z1)
			m.bar(hi_w0, hi_e0, 1.25, "bridge_steel")
			if m.lod < 2:
				# Iconic overhead X-bracing diagonals visible looking up while driving across the Harbour Bridge!
				m.bar(hi_w0, hi_e1, 0.72, "bridge_steel")
				m.bar(hi_e0, hi_w1, 0.72, "bridge_steel")
		if yl0 > yd0 + 16.0:
			var lo_w0 := Vector3(-arch_x, yl0, z0)
			var lo_e0 := Vector3( arch_x, yl0, z0)
			m.bar(lo_w0, lo_e0, 1.15, "bridge_steel")
			if m.lod < 2:
				var lo_w1 := Vector3(-arch_x, yl1, z1)
				var lo_e1 := Vector3( arch_x, yl1, z1)
				m.bar(lo_w0, lo_e1, 0.65, "bridge_steel")
				m.bar(lo_e0, lo_w1, 0.65, "bridge_steel")

		# Under-deck cross-girders spanning beneath the roadway (clear below deck surface at yd0 - 2.6m)
		if m.lod < 2:
			m.tint = BRIDGE_DARK
			m.bar(Vector3(-arch_x, yd0 - 2.6, z0), Vector3(arch_x, yd0 - 2.6, z0), 1.4, "bridge_steel", 2.2)

		# Warm roadway bridge lamp standards along both edges of the deck
		if i % 2 == 0 and m.lod < 2:
			for sg_x: float in [-1.0, 1.0]:
				var lx := sg_x * (arch_x - 1.2)
				m.tint = BRIDGE_GREY
				m.bar(Vector3(lx, yd0 + 0.8, z0), Vector3(lx, yd0 + 7.2, z0), 0.25, "bridge_steel")
				m.pt(Vector3(lx - sg_x * 1.4, yd0 + 7.3, z0), 0.48, LAMP_GOLD, 7.5)

	# Crown summit flags & aviation beacons at the 134m apex (z = 0)!
	for sg_x: float in [-1.0, 1.0]:
		var ax := sg_x * arch_x
		m.tint = BRIDGE_GREY
		m.bar(Vector3(ax, 134.0, 0.0), Vector3(ax, 142.0, 0.0), 0.30, "bridge_steel")
		m.beacon(Vector3(ax, 142.5, 0.0), 0.85)

	# ---- 3. Approach Steel Deck Trusses & Piers beyond the Pylons (z = 272 .. 420m & -272 .. -420m)
	m.flood = Vector2(0.30, 0.35)
	for sg_z: float in [-1.0, 1.0]:
		var z_a := sg_z * 271.0
		var z_b := sg_z * 415.0
		var segs := 6 if m.lod < 2 else 3
		for k in segs:
			var za := lerpf(z_a, z_b, float(k) / segs)
			var zb := lerpf(z_a, z_b, float(k + 1) / segs)
			var ya := _deck_y(deck, -za)
			var yb := _deck_y(deck, -zb)
			for sg_x: float in [-1.0, 1.0]:
				var ax := sg_x * (road_half + 1.2)
				# Deep under-deck Warren steel truss girders supporting the Dawes Pt & Milsons Pt approach spans
				m.tint = BRIDGE_DARK
				m.bar(Vector3(ax, ya - 1.6, za), Vector3(ax, yb - 1.6, zb), 1.2, "bridge_steel", 2.0)
				m.bar(Vector3(ax, ya - 8.5, za), Vector3(ax, yb - 8.5, zb), 1.1, "bridge_steel", 1.5)
				m.bar(Vector3(ax, ya - 8.5, za), Vector3(ax, yb - 1.6, zb), 0.75, "bridge_steel")
				m.tint = BRIDGE_GREY
				m.bar(Vector3(ax, ya + 1.0, za), Vector3(ax, yb + 1.0, zb), 0.42, "bridge_steel", 0.9)
				# Tapered granite approach piers every 2 spans
				if k % 2 == 1:
					m.tint = GRANITE
					m.prism(M.rect(3.4, 4.6, ax, zb), -2.0, yb - 8.2, "granite", "granite")
