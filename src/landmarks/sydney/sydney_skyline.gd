extends RefCounted
## Iconic Sydney Skyline & Harbour Landmarks:
##   1. Sydney Tower Eye (Centrepoint) — 309m cable-stayed shaft with golden rotating turret & spire!
##   2. Crown Sydney (Barangaroo) — 271m twisting sculptural 3-petal crystal glass tower on Darling Harbour!
##   3. Luna Park Sydney Harbour Glow — Milsons Point Art Deco carnival entrance, glowing Big Top & 40m Ferris Wheel!
##   4. Bondi Beach Golden Cove & Pavilion — warm golden surf cove & terracotta coastal pavilion on Campbell Parade!
const M := preload("res://src/landmarks/sydney/sydney_mesh.gd")

const GOLD_BRIGHT := Color(0.96, 0.78, 0.34)
const GOLD_DEEP := Color(0.76, 0.58, 0.24)
const CONCRETE := Color(0.76, 0.74, 0.70)
const CABLE_SILVER := Color(0.78, 0.80, 0.84)
const CROWN_GLASS := Color(0.56, 0.74, 0.86)
const CROWN_FIN := Color(0.92, 0.91, 0.88)
const WARM_AMBER := Color(1.0, 0.80, 0.42)
const CARNIVAL_RED := Color(0.92, 0.26, 0.24)
const CARNIVAL_CREAM := Color(0.96, 0.90, 0.76)
const CARNIVAL_CYAN := Color(0.32, 0.88, 1.0)
const CARNIVAL_MAGENTA := Color(1.0, 0.34, 0.68)
const BONDI_SAND := Color(0.92, 0.82, 0.60)
const TERRACOTTA := Color(0.76, 0.38, 0.26)
const WHITEWASH := Color(0.94, 0.92, 0.87)

# ==============================================================================
# 1. SYDNEY TOWER EYE (Centrepoint) — 309 m tall above Sydney CBD!
# ==============================================================================
static func sydney_tower(m: M) -> void:
	# Base Westfield commercial podium (y = -2 .. 48 m)
	m.tint = CONCRETE
	m.flood = Vector2(0.35, 0.45)
	m.prism(M.rect(42.0, 42.0), -2.0, 46.0, "crown_glass", "roof")
	m.tint = GOLD_DEEP
	m.prism(M.ngon(16, 13.5), 46.0, 52.0, "concrete", "concrete")

	# Slender central concrete core shaft (y = 52 .. 248 m, radius 3.8 m)
	m.tint = CONCRETE * Color(1.04, 1.03, 1.02)
	m.flood = Vector2(0.55, 0.75)
	var seg_c := 16 if m.lod < 2 else 10
	m.lathe(PackedVector2Array([
		Vector2(4.2, 52.0), Vector2(3.8, 145.0), Vector2(3.8, 244.0), Vector2(6.5, 250.0)
	]), seg_c, "concrete", 0.0, 0.0, true)

	# Intermediate steel tension ring collars along the waist
	m.tint = GOLD_DEEP
	for ry: float in [115.0, 155.0, 195.0]:
		var rr := lerpf(5.8, 8.2, absf(ry - 155.0) / 80.0)
		m.lathe(PackedVector2Array([Vector2(rr, ry - 0.9), Vector2(rr + 0.5, ry), Vector2(rr, ry + 0.9)]), seg_c, "tower_gold", 0.0, 0.0, false)

	# Signature 56 criss-crossing hyperboloid steel stay cables forming the famous twisted hourglass cage!
	var n_cables := 28 if m.lod == 0 else (18 if m.lod == 1 else 12)
	var y_bot := 51.0
	var y_top := 248.0
	var r_bot := 12.6
	var r_top := 14.5
	var twist := deg_to_rad(105.0)
	for i in n_cables:
		var a0 := TAU * float(i) / n_cables
		var p_bot := Vector3(cos(a0) * r_bot, y_bot, sin(a0) * r_bot)
		var p_cw := Vector3(cos(a0 + twist) * r_top, y_top, sin(a0 + twist) * r_top)
		var p_ccw := Vector3(cos(a0 - twist) * r_top, y_top, sin(a0 - twist) * r_top)
		m.wire(p_bot, p_cw, 0.14, CABLE_SILVER, 0.55)
		m.wire(p_bot, p_ccw, 0.14, CABLE_SILVER, 0.55)

	# Iconic 4-tier Golden Rotating Turret / Observation Basket (y = 247 .. 275 m, radius up to 17.6 m!)
	var seg_t := 24 if m.lod < 2 else 14
	m.tint = GOLD_BRIGHT
	m.flood = Vector2(1.15, 1.35)
	m.lathe(PackedVector2Array([
		Vector2(6.5,  246.5),
		Vector2(14.8, 250.5),   # Sloped golden underbelly
		Vector2(16.6, 253.5),   # Lower golden rim
		Vector2(17.6, 261.0),   # Widest Skywalk / 360 Bar & Dining turret waist
		Vector2(16.2, 268.5),   # Upper observation deck rim
		Vector2(13.2, 273.5),   # Tapered golden cap
		Vector2(5.5,  276.0),
	]), seg_t, "tower_gold", 0.0, 0.0, true)

	# Glowing panoramic golden restaurant & observation window rings wrapping the turret!
	m.tint = Color(0.95, 0.78, 0.42)
	m.lathe(PackedVector2Array([
		Vector2(16.9, 254.2), Vector2(17.75, 258.5), Vector2(17.75, 262.8), Vector2(16.8, 267.4)
	]), seg_t, "tower_turret", 0.0, 0.0, false)

	# Bright warm amber window lights ringing the turret so Sydney Tower gleams across the entire harbour!
	var n_pts := 18 if m.lod < 2 else 10
	for i in n_pts:
		var a := TAU * float(i) / n_pts
		m.pt(Vector3(cos(a) * 18.0, 260.5, sin(a) * 18.0), 0.70, WARM_AMBER, 9.5)
		if m.lod == 0:
			m.pt(Vector3(cos(a) * 16.9, 265.2, sin(a) * 16.9), 0.50, WARM_AMBER, 7.5)

	# Slender white/gold communications spire rising from 275 m to 309 m + pulsing red aviation beacon!
	m.tint = GOLD_BRIGHT
	m.flood = Vector2(1.0, 1.2)
	m.lathe(PackedVector2Array([
		Vector2(5.5, 275.5), Vector2(2.6, 281.0), Vector2(1.5, 294.0), Vector2(0.55, 308.5), Vector2(0.18, 309.5)
	]), 10, "tower_gold", 0.0, 0.0, true)
	m.beacon(Vector3(0.0, 310.0, 0.0), 1.05)

# ==============================================================================
# 2. CROWN SYDNEY (Barangaroo) — 271 m twisting sculptural 3-petal glass tower!
# ==============================================================================
static func _crown_ring(y: float, h: float, twist_rad: float, segs: int) -> PackedVector3Array:
	var u := clampf(y / h, 0.0, 1.0)
	# Graceful sculptural taper: wider faceted base -> slender twisting waist -> asymmetric crown spire!
	var base_r := lerpf(24.0, 9.5, pow(u, 0.85)) * (1.0 - 0.12 * sin(u * PI))
	var ang_off := twist_rad * pow(u, 1.15)
	var out := PackedVector3Array()
	for i in segs:
		var a := TAU * float(i) / segs
		# 3-petal sculptural trefoil cross section (WilkinsonEyre's iconic twisting petals!)
		var petal := 1.0 + 0.24 * cos(3.0 * a) + 0.06 * sin(6.0 * a)
		var r := base_r * petal
		# Slight sculptural offset toward the summit so the tip leans elegantly over Darling Harbour
		var drift_x := sin(u * PI * 0.85) * 2.8
		var drift_z := -pow(u, 1.6) * 3.5
		out.append(Vector3(cos(a + ang_off) * r + drift_x, y, sin(a + ang_off) * r + drift_z))
	return out

static func crown_sydney(m: M) -> void:
	var total_h := 271.0
	var twist := deg_to_rad(64.0)
	var n_slices := 24 if m.lod == 0 else (14 if m.lod == 1 else 8)
	var segs := 24 if m.lod < 2 else 12

	# Sculptural 4-storey waterfront podium at Barangaroo
	m.tint = CROWN_FIN
	m.flood = Vector2(0.45, 0.55)
	m.prism(M.ngon(12, 31.0), -2.0, 16.0, "crown_glass", "roof")

	# Main twisting crystalline 3-petal glass tower loft (y = 14 .. 264 m)
	m.tint = CROWN_GLASS
	m.flood = Vector2(0.45, 0.85)
	var rings := []
	for j in n_slices + 1:
		var y := lerpf(14.0, 264.0, float(j) / n_slices)
		rings.append(_crown_ring(y, total_h, twist, segs))
	m.loft(rings, "crown_glass", true, true)

	# Three sculptural soaring crown petal tips peaking asymmetrically between 256 m and 271 m!
	m.tint = CROWN_FIN
	m.flood = Vector2(0.95, 1.30)
	var top_r: PackedVector3Array = rings[n_slices]
	var apex := Vector3(1.5, total_h, -3.5)
	for i in segs:
		var p0 := top_r[i]
		var p1 := top_r[(i + 1) % segs]
		var n := (p1 - p0).cross(apex - p0).normalized()
		if n.y < 0.0:
			n = -n
		m.tri(m.body, p0, p1, apex, [n], [Vector2(0, 0), Vector2(4, 0), Vector2(2, 10)], [Vector2(m.style("crown_fin"), 1.25)], Color(m.tint.r, m.tint.g, m.tint.b, m.seed))

	# Signature twisting champagne-white aluminum diagonal fin ribbons climbing the glass petals!
	if m.lod < 2:
		m.tint = CROWN_FIN
		var fin_steps := n_slices
		for petal_idx in 3:
			var prev := Vector3.ZERO
			for j in fin_steps + 1:
				var u := float(j) / fin_steps
				var y := lerpf(16.0, 265.0, u)
				var base_r := lerpf(24.0, 9.5, pow(u, 0.85)) * (1.0 - 0.12 * sin(u * PI)) * 1.26
				var a := TAU * float(petal_idx) / 3.0 + twist * pow(u, 1.15)
				var cur := Vector3(cos(a) * base_r + sin(u * PI * 0.85) * 2.8, y, sin(a) * base_r - pow(u, 1.6) * 3.5)
				if j > 0:
					m.bar(prev, cur, 0.95, "crown_fin")
				if j % 3 == 0 and u > 0.35:
					m.pt(cur, 0.45, Color(0.92, 0.96, 1.0), 6.0)
				prev = cur

	# Luminous crown lantern & red aviation beacon at 271m!
	m.pt(apex + Vector3(0, -3.0, 0), 1.1, Color(0.88, 0.95, 1.0), 9.0)
	m.beacon(apex + Vector3(0, 1.2, 0), 0.9)

# ==============================================================================
# 3. LUNA PARK SYDNEY HARBOUR GLOW (Milsons Point Waterfront!)
# ==============================================================================
static func luna_park_base(m: M) -> void:
	# Harbour boardwalk promenade slab right on the North Shore water edge
	m.tint = Color(0.76, 0.72, 0.64)
	m.flood = Vector2(0.55, 0.65)
	m.prism(M.rect(86.0, 92.0), -2.5, 2.2, "sandstone", "sandstone")

	# Iconic Art Deco Twin-Turret Carnival Entrance Portal facing Sydney Harbour (-Z)!
	var ez := -26.0
	for sg: float in [-1.0, 1.0]:
		var tx := sg * 12.5
		m.tint = CARNIVAL_CREAM
		m.flood = Vector2(1.0, 1.25)
		m.prism(M.rect(5.2, 5.2, tx, ez), 2.2, 24.5, "carnival", "carnival")
		m.tint = CARNIVAL_RED
		m.frustum(M.rect(5.6, 5.6, tx, ez), 24.5, M.rect(1.0, 1.0, tx, ez), 32.0, "carnival", "carnival")
		m.tint = GOLD_BRIGHT
		m.bar(Vector3(tx, 31.5, ez), Vector3(tx, 36.5, ez), 0.35, "tower_gold")
		m.pt(Vector3(tx, 37.0, ez), 0.75, WARM_AMBER, 11.0)
		# Carnival string bulbs outlining each Art Deco entrance tower
		for k in range(5):
			var ly := 5.5 + k * 4.5
			m.pt(Vector3(tx, ly, ez - 2.8), 0.42, WARM_AMBER, 8.5)
			m.pt(Vector3(tx + sg * 2.8, ly, ez), 0.42, CARNIVAL_CYAN if k % 2 == 0 else WARM_AMBER, 8.0)

	# Glowing Golden Art Deco Festival Archway spanning between the twin turrets!
	m.tint = GOLD_BRIGHT
	m.flood = Vector2(1.15, 1.35)
	m.box(Vector3(0.0, 16.5, ez), Vector3(22.0, 7.5, 3.8), "carnival", true)
	# Warm glowing semicircular festival archway & neon garland bulbs!
	var arch_pts := 11
	for i in arch_pts:
		var a := PI * float(i) / (arch_pts - 1)
		var px := cos(a) * 9.8
		var py := 11.0 + sin(a) * 10.5
		m.pt(Vector3(px, py, ez - 2.2), 0.55, WARM_AMBER if i % 2 == 0 else CARNIVAL_MAGENTA, 10.5)
	m.gq(Vector3(-8.5, 13.5, ez - 2.05), Vector3(8.5, 13.5, ez - 2.05), Vector3(8.5, 19.2, ez - 2.05), Vector3(-8.5, 19.2, ez - 2.05), Vector3(0, 0, -1), WARM_AMBER, 1.8)

	# Ferris Wheel A-frame support legs (hub centered at x = -22, y = 23.5m, z = +8m -> 40m tall!)
	var wx := -22.0
	var wz := 8.0
	var hub_y := 23.5
	m.tint = CARNIVAL_CREAM
	m.flood = Vector2(0.8, 0.9)
	for sg_z: float in [-1.0, 1.0]:
		var hz := wz + sg_z * 2.4
		m.bar(Vector3(wx - 9.5, 2.0, hz + sg_z * 3.5), Vector3(wx, hub_y, hz), 0.85, "bridge_steel")
		m.bar(Vector3(wx + 9.5, 2.0, hz + sg_z * 3.5), Vector3(wx, hub_y, hz), 0.85, "bridge_steel")
	m.bar(Vector3(wx, hub_y, wz - 3.0), Vector3(wx, hub_y, wz + 3.0), 1.3, "tower_gold")

	# Festive Big Top & Coney Island Pavilion silhouettes glowing along the waterfront!
	m.tint = CARNIVAL_CREAM
	m.flood = Vector2(0.75, 0.95)
	m.prism(M.rect(34.0, 26.0, 20.0, 14.0), 2.2, 13.5, "carnival", "roof")
	m.tint = CARNIVAL_RED
	m.frustum(M.rect(35.0, 27.0, 20.0, 14.0), 13.5, M.rect(10.0, 6.0, 20.0, 14.0), 21.0, "carnival", "carnival")
	# Warm carnival light festoons across the waterfront!
	for k in range(-3, 4):
		m.pt(Vector3(20.0 + k * 5.0, 14.2, 0.5), 0.45, WARM_AMBER if k % 2 == 0 else CARNIVAL_CYAN, 8.5)
	m.pool(Vector3(0.0, 2.4, ez - 4.0), Vector3(26.0, 0, 0), Vector3(0, 0, 18.0), WARM_AMBER, 1.2)
	m.pool(Vector3(wx, 2.4, wz), Vector3(22.0, 0, 0), Vector3(0, 0, 22.0), CARNIVAL_MAGENTA, 0.95)

## Separately rotated 40m Luna Park Harbour Ferris Wheel (centered at local (0, 0, 0), rotates around local Z!).
static func luna_park_wheel(m: M) -> void:
	var r_out := 19.0
	var r_in := 16.5
	var segs := 24
	m.tint = CARNIVAL_CREAM
	m.flood = Vector2(1.0, 1.1)
	for i in segs:
		var a0 := TAU * float(i) / segs
		var a1 := TAU * float(i + 1) / segs
		var p0 := Vector3(cos(a0) * r_out, sin(a0) * r_out, 0.0)
		var p1 := Vector3(cos(a1) * r_out, sin(a1) * r_out, 0.0)
		var q0 := Vector3(cos(a0) * r_in, sin(a0) * r_in, 0.0)
		var q1 := Vector3(cos(a1) * r_in, sin(a1) * r_in, 0.0)
		for sg_z: float in [-1.5, 1.5]:
			m.bar(p0 + Vector3(0, 0, sg_z), p1 + Vector3(0, 0, sg_z), 0.35, "carnival")
			m.bar(q0 + Vector3(0, 0, sg_z), q1 + Vector3(0, 0, sg_z), 0.28, "carnival")
		# Radial spokes & bright carnival rim lights!
		m.wire(Vector3(0, 0, -1.5), p0 + Vector3(0, 0, -1.5), 0.08, CARNIVAL_CREAM, 0.65, 2.0)
		m.wire(Vector3(0, 0,  1.5), p0 + Vector3(0, 0,  1.5), 0.08, CARNIVAL_CREAM, 0.65, 2.0)
		var pod_col := WARM_AMBER if i % 3 == 0 else (CARNIVAL_CYAN if i % 3 == 1 else CARNIVAL_MAGENTA)
		m.pt(p0 + Vector3(0, 0, -1.8), 0.65, pod_col, 11.5)
		m.pt(p0 + Vector3(0, 0,  1.8), 0.65, pod_col, 11.5)
		# Gondola capsule hung at every other rim vertex
		if i % 2 == 0:
			m.tint = pod_col
			m.box(p0, Vector3(1.8, 2.1, 2.6), "carnival", true)

# ==============================================================================
# 4. BONDI BEACH GOLDEN COVE & HISTORIC BONDI PAVILION
# ==============================================================================
static func bondi_beach(m: M) -> void:
	# Sweeping 900m golden Bondi Beach sand crescent sloping cleanly above the foreshore (y=3.55m) into the Pacific surf (y=-0.35m)!
	m.tint = BONDI_SAND
	m.flood = Vector2(0.14, 0.14)
	var st_sand := m.style("sand")
	var col_s := Color(m.tint.r, m.tint.g, m.tint.b, m.seed)
	var n_len := 20 if m.lod < 2 else 10
	var half_l := 430.0
	for i in n_len:
		var u0 := -1.0 + 2.0 * float(i) / n_len
		var u1 := -1.0 + 2.0 * float(i + 1) / n_len
		var z0 := u0 * half_l
		var z1 := u1 * half_l
		# Subtle golden crescent curvature hugging the cove!
		var bend0 := -28.0 * (1.0 - u0 * u0)
		var bend1 := -28.0 * (1.0 - u1 * u1)
		var p_back0 := Vector3(-56.0 + bend0, 3.60, z0)
		var p_back1 := Vector3(-56.0 + bend1, 3.60, z1)
		var p_mid0 := Vector3(18.0 + bend0, 2.05, z0)
		var p_mid1 := Vector3(18.0 + bend1, 2.05, z1)
		var p_sea0 := Vector3(82.0 + bend0, -0.35, z0)
		var p_sea1 := Vector3(82.0 + bend1, -0.35, z1)
		m.quad(m.body, p_back0, p_back1, p_mid1, p_mid0, [Vector3(0.03, 0.999, 0.0)],
			[Vector2(0, z0), Vector2(0, z1), Vector2(74, z1), Vector2(74, z0)],
			[Vector2(st_sand, 0.1)], col_s)
		m.quad(m.body, p_mid0, p_mid1, p_sea1, p_sea0, [Vector3(0.04, 0.999, 0.0)],
			[Vector2(74, z0), Vector2(74, z1), Vector2(138, z1), Vector2(138, z0)],
			[Vector2(st_sand, 0.08)], col_s)

	# Historic 1929 Bondi Pavilion (Mediterranean whitewashed colonnade + warm terracotta tiled hip roof!)
	m.tint = WHITEWASH
	m.flood = Vector2(0.55, 0.65)
	m.prism(M.rect(24.0, 96.0, -78.0, 18.0), 1.5, 11.2, "sandstone", "roof")
	m.tint = TERRACOTTA
	m.frustum(M.rect(25.5, 97.5, -78.0, 18.0), 11.2, M.rect(12.0, 82.0, -78.0, 18.0), 15.8, "terracotta", "terracotta")
	# Warm promenade lamps along the Bondi Beach seawall!
	for k in range(-6, 7):
		var lz := k * 55.0
		var lb := -28.0 * (1.0 - pow(lz / half_l, 2.0))
		m.pt(Vector3(-44.0 + lb, 8.2, lz), 0.50, WARM_AMBER, 7.5)
