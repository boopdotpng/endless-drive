extends RefCounted
## Iconic Hong Kong Island Skyscrapers:
## - Bank of China Tower (367.4m I.M. Pei crystalline diagonal triangular prisms + glowing white X-bracing!)
## - Two International Finance Centre / IFC2 (415.8m stepped silver-glass waterfront obelisk + glowing spire fins!)
## - HSBC Main Building (178.8m Norman Foster High-Tech steel exoskeleton + glowing A-frame suspension trusses!)
## - Lippo Centre (172m / 186m Paul Rudolph "Koala Tree" stepped octagonal twin towers!)
## - Central Plaza (374.0m Wan Chai golden triangular Art Deco-modern spire + neon time-band mast!)
## - The Center (346.0m Central 8-pointed star tower + luminous neon-rimmed stepped crown!)
## - Jardine House (178.5m iconic Central waterfront tower with circular porthole windows!)
const M := preload("res://src/landmarks/hong_kong/hk_mesh.gd")

const BOC_GLASS := Color(0.56, 0.74, 0.86)
const BOC_SILVER := Color(0.86, 0.90, 0.94)
const BOC_WHITE := Color(0.95, 0.98, 1.00)
const IFC_GLASS := Color(0.68, 0.80, 0.88)
const IFC_SILVER := Color(0.82, 0.86, 0.90)
const IFC_CROWN := Color(0.84, 0.95, 1.00)
const HSBC_STEEL := Color(0.46, 0.50, 0.56)
const HSBC_GLASS := Color(0.58, 0.72, 0.80)
const LIPPO_BLUE := Color(0.32, 0.54, 0.76)
const PLAZA_GOLD := Color(0.86, 0.76, 0.50)
const PLAZA_GLOW := Color(1.00, 0.84, 0.44)
const CENTER_GLASS := Color(0.54, 0.66, 0.76)
const GRANITE := Color(0.66, 0.63, 0.58)
const NEON_CYAN := Color(0.18, 0.92, 1.00)
const NEON_MAGENTA := Color(1.00, 0.20, 0.64)
const NEON_GOLD := Color(1.00, 0.80, 0.25)
const NEON_VIOLET := Color(0.68, 0.34, 1.00)
const NEON_JADE := Color(0.22, 1.00, 0.62)

# ===================================================================== 1. BANK OF CHINA TOWER (367.4 m)
static func bank_of_china(m: M) -> void:
	var lo := -2.5 - m.drop
	var h := 25.5                # 51m x 51m square footprint subdivided into 4 triangular quadrants!

	# Stepped granite podium base with warm sheltered arcade
	m.tint = GRANITE
	m.flood = Vector2(0.35, 0.70)
	m.prism(M.rect(58.0, 58.0), lo, 14.0, "granite", "roof")
	m.tint = Color(0.84, 0.86, 0.90)
	m.prism(M.rect(53.0, 53.0), 14.0, 22.0, "boc_glass", "roof")

	# Four triangular quadrants stepping up like growing bamboo:
	# Corner vertices: C0=(-h,-h), C1=(+h,-h), C2=(+h,+h), C3=(-h,+h), Center=(0,0)
	# Each quadrant is a right-triangle prism topped by an iconic 45-degree sloped glass roof!
	var qs := [
		# [p_corner, p_left, p_right, y_eave, y_peak]
		[Vector2( h, -h), Vector2( 0,  0), Vector2( h,  h), 104.0, 142.0],   # Q1 East (lowest step)
		[Vector2(-h, -h), Vector2( 0,  0), Vector2( h, -h), 174.0, 212.0],   # Q2 North
		[Vector2(-h,  h), Vector2( 0,  0), Vector2(-h, -h), 244.0, 282.0],   # Q3 West
		[Vector2( h,  h), Vector2( 0,  0), Vector2(-h,  h), 282.0, 315.0],   # Q4 South (tallest crystalline peak!)
	]

	for qi in qs.size():
		var q: Array = qs[qi]
		var pc: Vector2 = q[0]   # outer corner of the right triangle
		var p0: Vector2 = q[1]   # tower centre (0,0) — always the highest ridge of the sloped roof!
		var p1: Vector2 = q[2]   # adjacent outer corner
		var y_lo: float = q[3]
		var y_hi: float = q[4]
		# Build the 3 vertical triangular prism walls with sloped top edges!
		var poly := PackedVector2Array([pc, p1, p0])
		var ys := [y_lo, lerpf(y_lo, y_hi, 0.42), y_hi]
		m.tint = BOC_GLASS
		m.flood = Vector2(0.35, 1.05)
		for ei in 3:
			var a2: Vector2 = poly[ei]
			var b2: Vector2 = poly[(ei + 1) % 3]
			var ya: float = ys[ei]
			var yb: float = ys[(ei + 1) % 3]
			var n2 := M.out_normal(poly, ei)
			m.bq(
				Vector3(a2.x, 14.0, a2.y), Vector3(b2.x, 14.0, b2.y),
				Vector3(b2.x, yb, b2.y), Vector3(a2.x, ya, a2.y),
				Vector3(n2.x, 0.0, n2.y), "boc_glass"
			)
		# Sloped 45-degree triangular glass skylight roof!
		var r0 := Vector3(pc.x, ys[0], pc.y)
		var r1 := Vector3(p1.x, ys[1], p1.y)
		var r2 := Vector3(p0.x, ys[2], p0.y)
		var rn := (r1 - r0).cross(r2 - r0).normalized()
		if rn.y < 0.0:
			rn = -rn
		m.tint = BOC_SILVER
		m.flood = Vector2(0.65, 1.45)
		m.btri(r0, r1, r2, rn, "boc_glass")

		# Glowing white crystalline roof rim lines!
		var rim_w := 0.85 if m.lod < 2 else 1.25
		m.gbar(r0 + rn * 0.2, r1 + rn * 0.2, rim_w, BOC_WHITE, 3.8, 0.0)
		m.gbar(r1 + rn * 0.2, r2 + rn * 0.2, rim_w, BOC_WHITE, 3.8, 0.0)
		m.gbar(r2 + rn * 0.2, r0 + rn * 0.2, rim_w, BOC_WHITE, 3.8, 0.0)

	# THE UNMISTAKABLE BANK OF CHINA EXTERIOR X-BRACING SPACE FRAME (silver steel + glowing white night outline!)
	# Each of the 4 exterior faces has bold triangular diamond / X-bracing tiers climbing to its step height!
	var face_specs := [
		# [a2, b2, top_a, top_b, out_n]
		[Vector2(-h, -h), Vector2( h, -h), 212.0, 142.0, Vector3( 0, 0, -1)], # North face
		[Vector2( h, -h), Vector2( h,  h), 142.0, 282.0, Vector3( 1, 0,  0)], # East face
		[Vector2( h,  h), Vector2(-h,  h), 315.0, 282.0, Vector3( 0, 0,  1)], # South face
		[Vector2(-h,  h), Vector2(-h, -h), 282.0, 212.0, Vector3(-1, 0,  0)], # West face
	]
	var tier_h := 52.0
	var bw := 0.95 if m.lod < 2 else 1.35
	for fs: Array in face_specs:
		var a2: Vector2 = fs[0]
		var b2: Vector2 = fs[1]
		var ta: float = fs[2]
		var tb: float = fs[3]
		var n: Vector3 = fs[4]
		var off := n * 0.42
		var mid2 := (a2 + b2) * 0.5
		# Vertical outer corner mega-columns + glowing white edge lines
		m.tint = BOC_SILVER
		m.bar(Vector3(a2.x, 14.0, a2.y) + off, Vector3(a2.x, ta, a2.y) + off, 1.35, "silver_steel")
		m.gbar(Vector3(a2.x, 18.0, a2.y) + n * 0.68, Vector3(a2.x, ta, a2.y) + n * 0.68, bw, BOC_WHITE, 3.6, 0.0)
		# Stacked X-bracing triangular trusses (each tier 52m high!)
		var y := 22.0
		while y < minf(ta, tb) - 10.0:
			var y2 := minf(y + tier_h, minf(ta, tb))
			var ym := (y + y2) * 0.5
			var bl := Vector3(a2.x, y, a2.y) + off
			var br := Vector3(b2.x, y, b2.y) + off
			var tl := Vector3(a2.x, y2, a2.y) + off
			var tr := Vector3(b2.x, y2, b2.y) + off
			var cx := Vector3(mid2.x, ym, mid2.y) + off
			# Horizontal transfer girder + crisp white glow
			m.tint = BOC_SILVER
			if m.lod < 2:
				m.bar(bl, br, 1.0, "silver_steel")
				m.bar(bl, tr, 0.9, "silver_steel")
				m.bar(br, tl, 0.9, "silver_steel")
			m.gbar(bl + n * 0.28, br + n * 0.28, bw * 0.9, BOC_WHITE, 3.2, 0.0)
			m.gbar(bl + n * 0.28, tr + n * 0.28, bw, BOC_WHITE, 3.8, 0.0)
			m.gbar(br + n * 0.28, tl + n * 0.28, bw, BOC_WHITE, 3.8, 0.0)
			# Subtle central diamond highlight
			if m.lod == 0:
				m.gline(cx + n * 0.35 - Vector3(0, 1.5, 0), cx + n * 0.35 + Vector3(0, 1.5, 0), 1.6, n, BOC_WHITE, 2.8)
			y += tier_h

	# Twin slender illuminated white radio masts rising from the 315m peak to 367.4m!
	m.tint = BOC_SILVER
	for mx: float in [-4.2, 4.2]:
		var base_p := Vector3(mx, 304.0, 4.0)
		var top_p := Vector3(mx, 367.4, 4.0)
		m.bar(base_p, top_p, 1.15, "silver_steel")
		m.gbar(base_p + Vector3(0, 8.0, 0), top_p, 0.65, BOC_WHITE, 3.4, 0.0)
		m.beacon(top_p + Vector3(0, 0.8, 0), 0.95)
	m.pt(Vector3(0.0, 316.0, 0.0), 4.2, BOC_WHITE, 12.0)


# ===================================================================== 2. TWO INTERNATIONAL FINANCE CENTRE (415.8 m)
static func two_ifc(m: M) -> void:
	var lo := -2.5 - m.drop
	# Expansive harbourfront podium base
	m.tint = IFC_SILVER
	m.flood = Vector2(0.4, 0.85)
	m.prism(M.chamfer_rect(64.0, 64.0, 6.0), lo, 22.0, "ifc_glass", "roof")

	# 4 stepped tapering silver-glass obelisk tiers rising to 396m
	var tiers := [
		[22.0,  140.0, 56.0, 6.0],
		[140.0, 245.0, 51.0, 5.5],
		[245.0, 325.0, 46.0, 5.0],
		[325.0, 386.0, 41.0, 4.5],
	]
	for ti in tiers.size():
		var t: Array = tiers[ti]
		var y0: float = t[0]
		var y1: float = t[1]
		var w: float = t[2]
		var ch: float = t[3]
		m.tint = Color(0.42, 0.54, 0.64)
		m.flood = Vector2(0.10 + ti * 0.05, 0.24 + ti * 0.06)
		m.prism(M.chamfer_rect(w, w, ch), y0, y1, "ifc_glass", "roof")
		# Glowing horizontal setback ring at each tier transition!
		if ti > 0:
			var p := M.chamfer_rect(w + 0.5, w + 0.5, ch)
			for i in p.size():
				var a := p[i]
				var b := p[(i + 1) % p.size()]
				m.gbar(Vector3(a.x, y0 + 0.4, a.y), Vector3(b.x, y0 + 0.4, b.y), 0.75, IFC_CROWN, 2.8, 5.8, ti * 0.25)

	# Iconic bright silver-white vertical spine ribs rising up all 4 faces!
	m.tint = IFC_SILVER
	for side in 4:
		var ang := side * PI * 0.5
		var n := Vector3(sin(ang), 0.0, -cos(ang))
		var r := Vector3(cos(ang), 0.0, sin(ang))
		for rx: float in [-11.5, 0.0, 11.5]:
			var p_bot := n * 28.4 + r * rx + Vector3(0, 22.0, 0)
			var p_top := n * 21.0 + r * (rx * 0.74) + Vector3(0, 386.0, 0)
			if m.lod < 2:
				m.bar(p_bot, p_top, 0.95, "silver_steel")
			if absf(rx) < 1.0:
				m.gbar(p_bot + n * 0.55, p_top + n * 0.55, 0.65, IFC_CROWN, 2.4, 0.0)

	# SIGNATURE CROWN SPIRE FINS (y = 380 .. 415.8 m): sculpted open vertical blades glowing over Victoria Harbour!
	m.tint = IFC_SILVER
	m.flood = Vector2(0.95, 1.65)
	m.prism(M.chamfer_rect(35.0, 35.0, 4.0), 386.0, 398.0, "ifc_glass", "roof")
	for side in 4:
		var ang := side * PI * 0.5
		var n := Vector3(sin(ang), 0.0, -cos(ang))
		var r := Vector3(cos(ang), 0.0, sin(ang))
		for fx: float in [-13.0, -6.5, 0.0, 6.5, 13.0]:
			var h_fin := 415.8 - absf(fx) * 0.72
			var c_pos := n * 19.6 + r * fx
			var p0 := c_pos + Vector3(0, 382.0, 0)
			var p1 := c_pos * 0.94 + Vector3(0, h_fin, 0)
			m.tint = IFC_SILVER
			m.bar(p0, p1, 1.15, "silver_steel", 2.8)
			m.gbar(p0 + n * 0.9, p1 + n * 0.9, 0.75, IFC_CROWN, 3.8, 5.8, side * 0.25)

	# Luminous crown halo & aviation beacons visible across all of Hong Kong & Kowloon!
	m.pt(Vector3(0.0, 405.0, 0.0), 5.2, IFC_CROWN, 14.0)
	m.beacon(Vector3(-12.0, 416.8, -12.0), 0.95)
	m.beacon(Vector3( 12.0, 416.8,  12.0), 0.95)


# ===================================================================== 3. HSBC MAIN BUILDING (178.8 m)
static func hsbc_main(m: M) -> void:
	var lo := -2.5 - m.drop
	# Open sheltered ground-floor public atrium plaza (y = 0..12 m) with warm illuminated ceiling!
	m.tint = Color(0.32, 0.34, 0.38)
	m.prism(M.rect(64.0, 52.0), lo, 0.35, "granite", "granite")
	m.pool(Vector3(0.0, 0.45, 0.0), Vector3(26.0, 0.0, 0.0), Vector3(0.0, 0.0, 20.0), Color(1.0, 0.90, 0.72), 2.2)

	# 3 stepped structural bays (Norman Foster's signature stepped profile: West 122m, Center 152m, East 178.8m)
	var bays := [
		[-19.5, 19.0, 122.0],
		[  0.0, 19.0, 152.0],
		[ 19.5, 19.0, 178.8],
	]
	for b: Array in bays:
		var cx: float = b[0]
		var bw: float = b[1]
		var bh: float = b[2]
		# Suspended glass office volumes starting at y = 12 m (leaving the ground plaza open!)
		m.tint = HSBC_GLASS
		m.flood = Vector2(0.45, 1.05)
		m.prism(M.rect(bw - 1.2, 42.0, cx, 0.0), 12.0, bh - 4.0, "hsbc_glass", "roof", true)

	# Iconic external steel exoskeleton: 4 paired vertical steel mega-masts on BOTH North (-Z) and South (+Z) faces!
	var mast_xs := [-28.5, -9.5, 9.5, 28.5]
	var mast_hs := [124.0, 154.0, 180.5, 180.5]
	m.tint = HSBC_STEEL
	m.flood = Vector2(0.65, 1.15)
	for mi in 4:
		var mx: float = mast_xs[mi]
		var mh: float = mast_hs[mi]
		for sz: float in [-23.0, 23.0]:
			# Paired steel mast columns
			m.bar(Vector3(mx - 1.2, lo, sz), Vector3(mx - 1.2, mh, sz), 1.35, "steel")
			m.bar(Vector3(mx + 1.2, lo, sz), Vector3(mx + 1.2, mh, sz), 1.35, "steel")
			# Crisp blue-white architectural truss highlight along the steel masts
			m.gbar(Vector3(mx, 10.0, sz + signf(sz) * 1.1), Vector3(mx, mh - 2.0, sz + signf(sz) * 1.1), 0.55, Color(0.76, 0.90, 1.0), 2.4, 0.0)

	# SIGNATURE COAT-HANGER A-FRAME SUSPENSION TRUSSES glowing warm/cool along every 8-storey transfer level!
	var truss_ys := [36.0, 68.0, 100.0, 132.0, 162.0]
	for ti in truss_ys.size():
		var ty: float = truss_ys[ti]
		var col := Color(1.00, 0.78, 0.42) if ti % 2 == 0 else Color(0.55, 0.88, 1.00)
		for bi in 3:
			if ty > bays[bi][2] - 12.0:
				continue
			var x0: float = mast_xs[bi]
			var x1: float = mast_xs[bi + 1]
			var xm := (x0 + x1) * 0.5
			for sz: float in [-23.4, 23.4]:
				var n := Vector3(0.0, 0.0, signf(sz))
				var pl := Vector3(x0, ty, sz)
				var pr := Vector3(x1, ty, sz)
				var p_peak := Vector3(xm, ty + 11.0, sz)
				# Bold double-height steel A-frame truss + horizontal girder
				m.tint = HSBC_STEEL
				m.bar(pl, pr, 1.4, "steel")
				m.bar(pl, p_peak, 1.25, "steel")
				m.bar(pr, p_peak, 1.25, "steel")
				# Glowing truss edge illumination (unmistakable HSBC night look!)
				m.gbar(pl + n * 0.85, pr + n * 0.85, 0.65, col, 3.0, 5.8, ti * 0.2)
				m.gbar(pl + n * 0.85, p_peak + n * 0.85, 0.65, col, 3.4, 5.8, ti * 0.2 + 0.1)
				m.gbar(pr + n * 0.85, p_peak + n * 0.85, 0.65, col, 3.4, 5.8, ti * 0.2 + 0.1)

	# Signature rooftop maintenance crane booms!
	m.tint = BOC_SILVER
	m.bar(Vector3(16.0, 178.0, -8.0), Vector3(30.0, 192.0, -14.0), 0.75, "silver_steel")
	m.bar(Vector3(2.0, 152.0, 8.0), Vector3(-10.0, 165.0, 14.0), 0.75, "silver_steel")
	m.beacon(Vector3(24.0, 182.5, 0.0), 0.8)


# ===================================================================== 4. LIPPO CENTRE (172 m & 186 m Twin "Koala Tree" Towers)
static func lippo_centre(m: M) -> void:
	var lo := -2.5 - m.drop
	# Shared granite & reflective blue-glass podium
	m.tint = Color(0.44, 0.48, 0.54)
	m.flood = Vector2(0.35, 0.75)
	m.prism(M.chamfer_rect(90.0, 46.0, 5.0), lo, 22.0, "granite", "roof")

	# Two stepped octagonal blue-glass towers (Tower 1 = 172m East, Tower 2 = 186m West)
	var towers := [
		[-22.0, 186.0, 0.0],
		[ 22.0, 172.0, 0.4],
	]
	for tw: Array in towers:
		var cx: float = tw[0]
		var th: float = tw[1]
		var ph: float = tw[2]
		# Core octagonal deep-blue reflective glass shaft
		m.tint = LIPPO_BLUE
		m.flood = Vector2(0.35, 1.05)
		m.prism(M.ngon(8, 17.5, cx, 0.0, 0.5), 22.0, th - 10.0, "lippo_glass", "roof")
		m.prism(M.ngon(8, 13.5, cx, 0.0, 0.5), th - 10.0, th, "lippo_glass", "roof")

		# Signature cantilevered "koala" pods clinging outward in staggered 4-storey tiers!
		var pod_ys := [44.0, 76.0, 108.0, 140.0]
		for pi in pod_ys.size():
			var py: float = pod_ys[pi]
			if py + 16.0 > th:
				continue
			for k in 4:
				var ang := (pi * 0.25 + k * 0.5) * PI + ph
				var ox := cx + cos(ang) * 14.5
				var oz := sin(ang) * 14.5
				m.tint = Color(0.38, 0.62, 0.86) if pi % 2 == 0 else LIPPO_BLUE
				m.prism(M.ngon(8, 8.6, ox, oz, 0.5), py, py + 15.5, "lippo_glass", "roof", true)
				# Luminous turquoise/white architectural under-soffit rim on each cantilevered koala pod!
				if m.lod < 2:
					var rim := M.ngon(8, 8.8, ox, oz, 0.5)
					for ri in rim.size():
						var a := rim[ri]
						var b := rim[(ri + 1) % rim.size()]
						m.gbar(Vector3(a.x, py + 0.3, a.y), Vector3(b.x, py + 0.3, b.y), 0.45, Color(0.45, 0.85, 1.0), 2.4, 0.0)

		# Crown accent ring + beacon
		var cr := M.ngon(8, 13.9, cx, 0.0, 0.5)
		for ri in cr.size():
			var a := cr[ri]
			var b := cr[(ri + 1) % cr.size()]
			m.gbar(Vector3(a.x, th - 0.5, a.y), Vector3(b.x, th - 0.5, b.y), 0.75, Color(0.55, 0.90, 1.0), 3.4, 5.8, ph)
		m.beacon(Vector3(cx, th + 1.5, 0.0), 0.75)


# ===================================================================== 5. CENTRAL PLAZA (374.0 m Golden Triangular Spire)
static func central_plaza(m: M) -> void:
	var lo := -2.5 - m.drop
	# Sculpted granite & gold-glass podium
	m.tint = GRANITE
	m.flood = Vector2(0.40, 0.80)
	m.prism(M.chamfer_tri(36.0, 0.16), lo, 26.0, "granite", "roof")

	# Towering chamfered equilateral triangular shaft in warm golden-champagne reflective glass (26..278 m)
	m.tint = PLAZA_GOLD
	m.flood = Vector2(0.45, 1.15)
	m.prism(M.chamfer_tri(32.5, 0.16), 26.0, 276.0, "plaza_gold", "roof")

	# Stepped Art Deco triangular crown tower (276..309 m)
	m.tint = Color(0.92, 0.82, 0.54)
	m.flood = Vector2(0.85, 1.45)
	m.prism(M.chamfer_tri(25.5, 0.16), 276.0, 309.0, "plaza_gold", "roof")

	# Glowing stepped Art Deco golden pyramid lantern (309..338 m)!
	m.tint = PLAZA_GLOW
	m.flood = Vector2(1.2, 1.8)
	m.frustum(M.chamfer_tri(23.5, 0.16), 309.0, M.chamfer_tri(11.0, 0.16), 325.0, "plaza_gold", "gold_metal")
	m.frustum(M.chamfer_tri(10.5, 0.16), 325.0, M.chamfer_tri(2.2, 0.16), 338.0, "gold_metal", "gold_metal")

	# Glowing golden horizontal Art Deco ribs + vertical corner light lines!
	var tri_r := M.chamfer_tri(33.0, 0.16)
	for vi in range(0, tri_r.size(), 2):
		var p := tri_r[vi]
		m.gbar(Vector3(p.x, 30.0, p.y), Vector3(p.x, 276.0, p.y), 0.70, PLAZA_GLOW, 2.6, 0.0)
	for ring_spec: Array in [[276.0, 26.0], [292.0, 26.0], [309.0, 24.0], [325.0, 11.5]]:
		var ry: float = ring_spec[0]
		var rr: float = ring_spec[1]
		var rp := M.chamfer_tri(rr, 0.16)
		for i in rp.size():
			var a := rp[i]
			var b := rp[(i + 1) % rp.size()]
			m.gbar(Vector3(a.x, ry, a.y), Vector3(b.x, ry, b.y), 0.90, PLAZA_GLOW, 3.8, 5.8, ry * 0.01)

	# Iconic 36m illuminated neon time-bar spire mast (338..374 m) with colour-coded glowing bands!
	m.tint = PLAZA_GOLD
	m.bar(Vector3(0, 336.0, 0), Vector3(0, 374.0, 0), 1.6, "gold_metal")
	var band_cols := [PLAZA_GLOW, NEON_MAGENTA, NEON_CYAN, NEON_GOLD]
	for bi in 4:
		var y0 := 340.0 + bi * 8.0
		m.gbar(Vector3(0, y0, 0), Vector3(0, y0 + 6.5, 0), 1.9, band_cols[bi], 4.2, 5.8, bi * 0.25)
	m.pt(Vector3(0.0, 335.0, 0.0), 4.6, PLAZA_GLOW, 13.0)
	m.beacon(Vector3(0.0, 375.0, 0.0), 0.95)


# ===================================================================== 6. THE CENTER (346.0 m Neon-Rimmed Crown Tower)
static func the_center(m: M) -> void:
	var lo := -2.5 - m.drop
	# Two interpenetrating squares rotated 45 deg (signature 8-pointed star plan!)
	var star := func(r: float) -> PackedVector2Array:
		var o := PackedVector2Array()
		for i in 16:
			var a := TAU * i / 16.0
			var rad := r if i % 2 == 0 else r * 0.78
			o.append(Vector2(cos(a) * rad, sin(a) * rad))
		return o

	var steps := [
		[lo,    165.0, 27.5, NEON_CYAN],
		[165.0, 230.0, 23.0, NEON_MAGENTA],
		[230.0, 274.0, 18.0, NEON_GOLD],
		[274.0, 296.0, 12.5, NEON_VIOLET],
	]
	for si in steps.size():
		var st: Array = steps[si]
		var y0: float = st[0]
		var y1: float = st[1]
		var rad: float = st[2]
		var ncol: Color = st[3]
		m.tint = CENTER_GLASS
		m.flood = Vector2(0.4, 1.0)
		m.prism(star.call(rad), y0, y1, "center_glass", "roof")
		# THE CENTER'S LEGENDARY NEON HORIZONTAL EDGE BANDS wrapping every setback crown!
		for band_y: float in [y1 - 8.0, y1 - 1.0]:
			var sp: PackedVector2Array = star.call(rad + 0.45)
			for i in sp.size():
				var a := sp[i]
				var b := sp[(i + 1) % sp.size()]
				m.gbar(Vector3(a.x, band_y, a.y), Vector3(b.x, band_y, b.y), 0.75, ncol, 3.8, 5.8, si * 0.25)

	# Glowing vertical neon corner ribs climbing the upper tower
	var sp_mid: PackedVector2Array = star.call(23.5)
	for i in range(0, sp_mid.size(), 2):
		var p := sp_mid[i]
		m.gbar(Vector3(p.x, 120.0, p.y), Vector3(p.x, 230.0, p.y), 0.55, NEON_CYAN if i % 4 == 0 else NEON_MAGENTA, 3.0, 5.8, i * 0.12)

	# Open luminous steel & neon pyramid lattice spire (296..346 m)!
	var apex := Vector3(0.0, 346.0, 0.0)
	var base_pts := M.ngon(8, 11.5, 0.0, 0.0, 0.5)
	for i in 8:
		var p := Vector3(base_pts[i].x, 296.0, base_pts[i].y)
		var q := Vector3(base_pts[(i + 1) % 8].x, 296.0, base_pts[(i + 1) % 8].y)
		var col := NEON_CYAN if i % 2 == 0 else NEON_MAGENTA
		m.gbar(p, apex, 0.85, col, 4.0, 5.8, i * 0.15)
		m.gbar(p.lerp(apex, 0.45), q.lerp(apex, 0.45), 0.65, NEON_GOLD, 3.8, 5.8, i * 0.15)
	m.pt(Vector3(0.0, 316.0, 0.0), 4.4, NEON_CYAN, 13.0)
	m.beacon(apex + Vector3(0, 1.0, 0), 0.9)


# ===================================================================== 7. JARDINE HOUSE (178.5 m Porthole Tower)
static func jardine_house(m: M) -> void:
	var lo := -2.5 - m.drop
	# Crisp silver-white rectangular slab with iconic circular porthole windows!
	m.tint = Color(0.72, 0.74, 0.78)
	m.flood = Vector2(0.14, 0.26)
	m.prism(M.rect(34.0, 52.0), lo, 12.0, "granite", "roof")
	m.tint = Color(0.74, 0.77, 0.80)
	m.flood = Vector2(0.10, 0.24)
	m.prism(M.rect(33.0, 51.0), 12.0, 178.5, "jardine_port", "roof")
	# Crisp glowing roofline trim
	var rp := M.rect(33.6, 51.6)
	for i in 4:
		var a := rp[i]
		var b := rp[(i + 1) % 4]
		m.gbar(Vector3(a.x, 177.8, a.y), Vector3(b.x, 177.8, b.y), 0.70, Color(0.95, 0.97, 1.0), 2.8, 0.0)
	m.beacon(Vector3(0.0, 180.0, 0.0), 0.75)
