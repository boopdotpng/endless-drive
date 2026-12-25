extends RefCounted
## Iconic City of London & Southwark Skyscrapers:
## - The Shard (309.6m tapered fractured glass pyramid on South Bank)
## - 30 St Mary Axe / The Gherkin (180m curved diagrid bullet tower)
## - 20 Fenchurch Street / Walkie-Talkie (160m top-heavy flaring tower + Sky Garden)
## - 122 Leadenhall Street / The Cheesegrater (225m sloped diagrid wedge)
const M := preload("res://src/landmarks/london/london_mesh.gd")

const ICE_GLASS := Color(0.72, 0.82, 0.92)
const SHARD_BRIGHT := Color(0.84, 0.91, 0.97)
const GHERKIN_DARK := Color(0.18, 0.24, 0.29)
const GHERKIN_LIGHT := Color(0.68, 0.78, 0.84)
const STEEL_DARK := Color(0.24, 0.27, 0.30)
const STEEL_SILVER := Color(0.72, 0.76, 0.80)
const WARM_CROWN := Color(1.0, 0.86, 0.62)
const COOL_CROWN := Color(0.78, 0.92, 1.0)

## The Shard (309.6m tall on South Bank, London Bridge).
static func the_shard(m: M) -> void:
	var lo := -2.5 - m.drop
	# 8 angled glass shards rising to staggered heights around an irregular base (~64m x 54m)
	# Each shard is a separate tapered glass fin that stops at a slightly different peak (260..309.6m), leaving the signature jagged open spire!
	var shard_specs := [
		[0.0,   309.6, 29.0, 3.6, 0.0],
		[45.0,  298.0, 27.0, 3.4, 0.4],
		[90.0,  305.0, 25.0, 3.2, 0.8],
		[135.0, 286.0, 28.0, 3.5, 0.2],
		[180.0, 309.0, 29.0, 3.6, 0.6],
		[225.0, 292.0, 27.0, 3.4, 0.3],
		[270.0, 302.0, 25.0, 3.2, 0.9],
		[315.0, 278.0, 28.0, 3.5, 0.5],
	]

	# Solid inner structural glass core rising to 255m (prevents seeing through gaps at lower levels)
	m.tint = ICE_GLASS
	m.flood = Vector2(0.35, 0.85)
	m.frustum(M.ngon(8, 25.5, 0.0, 0.0, 0.25), lo, M.ngon(8, 6.2, 0.0, 0.0, 0.25), 255.0, "shard_glass", "roof")

	# 8 outer fractured glass shards angling gracefully past the core to the jagged spire!
	for idx in shard_specs.size():
		var sp: Array = shard_specs[idx]
		var a0 := deg_to_rad(sp[0] - 20.0)
		var a1 := deg_to_rad(sp[0] + 20.0)
		var h: float = sp[1]
		var r0: float = sp[2]
		var r1: float = sp[3]
		var p0 := Vector3(cos(a0) * r0, lo, sin(a0) * r0)
		var p1 := Vector3(cos(a1) * r0, lo, sin(a1) * r0)
		var p2 := Vector3(cos(a1) * r1, h,  sin(a1) * r1)
		var p3 := Vector3(cos(a0) * r1, h,  sin(a0) * r1)
		var n := (p1 - p0).cross(p3 - p0).normalized()
		if n.dot(Vector3(cos(deg_to_rad(sp[0])), 0, sin(deg_to_rad(sp[0])))) < 0.0:
			n = -n
		m.tint = SHARD_BRIGHT if idx % 2 == 0 else ICE_GLASS
		m.flood = Vector2(0.25, 1.35)
		m.bq(p0, p1, p2, p3, n, "shard_glass")
		# Crisp silver edge fins highlighting the fractured shard silhouette!
		if m.lod < 2:
			m.tint = STEEL_SILVER
			m.bar(p0, p3, 0.55, "steel")
			m.bar(p1, p2, 0.55, "steel")
		# Glowing illuminated glass crown facets above y=245m (iconic night beacon of London!)
		var f_lo := (246.0 - lo) / (h - lo)
		var g0 := p0.lerp(p3, f_lo) + n * 0.15
		var g1 := p1.lerp(p2, f_lo) + n * 0.15
		m.gq(g0, g1, p2 + n * 0.15, p3 + n * 0.15, n, COOL_CROWN, 2.2, 6.0, sp[4])

	# Dramatic lit spire peak & aviation beacons visible across all of London!
	m.pt(Vector3(0.0, 295.0, 0.0), 4.5, COOL_CROWN, 13.0)
	m.beacon(Vector3(2.8, 310.2, 0.0), 0.9)
	m.beacon(Vector3(-2.8, 309.6, 0.0), 0.9)


## 30 St Mary Axe (The Gherkin) — 180m iconic diagrid cigar/bullet tower in the City of London.
static func gherkin(m: M) -> void:
	var lo := -2.5 - m.drop
	var segs := 18 if m.lod == 0 else (12 if m.lod == 1 else 8)
	# Authentic Gherkin radius profile: narrower base (24m), widest belly at y=68m (28.3m), smooth ogive dome to 180m!
	var profile := PackedVector2Array([
		Vector2(23.5, lo), Vector2(24.8, 18.0), Vector2(27.2, 42.0), Vector2(28.4, 68.0),
		Vector2(27.6, 94.0), Vector2(25.2, 118.0), Vector2(21.2, 140.0), Vector2(15.2, 159.0),
		Vector2(8.5, 172.0), Vector2(2.6, 178.5), Vector2(0.2, 180.0)
	])
	m.tint = GHERKIN_LIGHT
	m.flood = Vector2(0.35, 0.95)
	m.lathe(profile, segs, "gherkin_glass", 0.0, 0.0, true)

	# Signature helical dark-steel & warm-lit spiral sky-court bands wrapping up the tower!
	if m.lod < 2:
		var turns := 6
		var steps := 24 if m.lod == 0 else 14
		for k in turns:
			var a_base := TAU * k / turns
			var prev_a := Vector3.ZERO
			var prev_b := Vector3.ZERO
			for s in steps + 1:
				var f := float(s) / steps
				var yy := lerpf(4.0, 174.0, f)
				var rr := _sample_profile(profile, yy) + 0.35
				var ang1 := a_base + f * TAU * 0.55
				var ang2 := a_base - f * TAU * 0.55
				var pa := Vector3(cos(ang1) * rr, yy, sin(ang1) * rr)
				var pb := Vector3(cos(ang2) * rr, yy, sin(ang2) * rr)
				if s > 0:
					m.tint = GHERKIN_DARK
					m.bar(prev_a, pa, 0.85, "steel")
					m.bar(prev_b, pb, 0.65, "steel")
					# Glowing warm spiral atrium strips on alternating spirals
					if k % 2 == 0 and s < steps - 1:
						var n := Vector3(cos(ang1), 0.15, sin(ang1)).normalized()
						m.gline(prev_a + n * 0.35, pa + n * 0.35, 1.15, n, WARM_CROWN, 2.0)
				prev_a = pa
				prev_b = pb

	# Illuminated glass crown dome at the top (y=166..180m) + aviation beacon!
	m.pt(Vector3(0.0, 175.0, 0.0), 3.6, WARM_CROWN, 11.5)
	m.beacon(Vector3(0.0, 181.0, 0.0), 0.8)


static func _sample_profile(p: PackedVector2Array, y: float) -> float:
	for i in p.size() - 1:
		if y <= p[i + 1].y:
			var f := (y - p[i].y) / maxf(p[i + 1].y - p[i].y, 0.01)
			return lerpf(p[i].x, p[i + 1].x, f)
	return p[p.size() - 1].x


## 20 Fenchurch Street ("The Walkie-Talkie") — 160m top-heavy outward-flaring tower + glowing Sky Garden crown!
static func walkie_talkie(m: M) -> void:
	var lo := -2.5 - m.drop
	# Curved outward-flaring profile: noticeably narrower at street level, dramatic wide bulge near top!
	var levels := [
		[lo,    20.0, 23.0],
		[22.0,  20.5, 23.8],
		[50.0,  22.2, 25.6],
		[82.0,  24.8, 28.0],
		[114.0, 27.8, 30.8],
		[142.0, 29.8, 32.5],
	]
	var rings := []
	for lv: Array in levels:
		var y: float = lv[0]
		var hx: float = lv[1]
		var hz: float = lv[2]
		# Gently curved bowed north/south faces (12-point rounded rectangle!)
		var r := PackedVector3Array([
			Vector3(-hx, y, -hz * 0.85), Vector3(-hx * 0.5, y, -hz), Vector3(hx * 0.5, y, -hz), Vector3(hx, y, -hz * 0.85),
			Vector3(hx, y, -hz * 0.3), Vector3(hx, y, hz * 0.3),
			Vector3(hx, y, hz * 0.85), Vector3(hx * 0.5, y, hz), Vector3(-hx * 0.5, y, hz), Vector3(-hx, y, hz * 0.85),
			Vector3(-hx, y, hz * 0.3), Vector3(-hx, y, -hz * 0.3)
		])
		rings.append(r)

	m.tint = ICE_GLASS
	m.flood = Vector2(0.35, 0.85)
	m.loft(rings, "city_glass", false)

	# Glowing vaulted glass Sky Garden crown on top (y = 142..160m) — signature warm lantern of the City skyline!
	var crown_rings := [
		rings[rings.size() - 1],
		PackedVector3Array([
			Vector3(-29.0, 152.0, -26.5), Vector3(-14.5, 155.5, -31.0), Vector3(14.5, 155.5, -31.0), Vector3(29.0, 152.0, -26.5),
			Vector3(29.0, 152.0, -9.0), Vector3(29.0, 152.0, 9.0),
			Vector3(29.0, 152.0, 26.5), Vector3(14.5, 155.5, 31.0), Vector3(-14.5, 155.5, 31.0), Vector3(-29.0, 152.0, 26.5),
			Vector3(-29.0, 152.0, 9.0), Vector3(-29.0, 152.0, -9.0)
		]),
		PackedVector3Array([
			Vector3(-26.0, 159.5, -18.0), Vector3(-13.0, 160.5, -22.0), Vector3(13.0, 160.5, -22.0), Vector3(26.0, 159.5, -18.0),
			Vector3(26.0, 159.5, -6.0), Vector3(26.0, 159.5, 6.0),
			Vector3(26.0, 159.5, 18.0), Vector3(13.0, 160.5, 22.0), Vector3(-13.0, 160.5, 22.0), Vector3(-26.0, 159.5, 18.0),
			Vector3(-26.0, 159.5, 6.0), Vector3(-26.0, 159.5, -6.0)
		])
	]
	m.tint = Color(0.95, 0.90, 0.78)
	m.flood = Vector2(1.1, 1.4)
	m.loft(crown_rings, "sky_garden", false)
	m.cap(M.rect(52.0, 36.0, 0.0, 0.0), 159.8, "roof")

	# Signature white vertical louvre fin ribs along the east & west flared sides
	if m.lod < 2:
		m.tint = STEEL_SILVER
		for sz: float in [-24.0, -12.0, 0.0, 12.0, 24.0]:
			m.bar(Vector3(-20.4, 2.0, sz * 0.85), Vector3(-30.2, 152.0, sz), 0.75, "steel")
			m.bar(Vector3( 20.4, 2.0, sz * 0.85), Vector3( 30.2, 152.0, sz), 0.75, "steel")
	m.pt(Vector3(0.0, 155.0, 0.0), 3.4, WARM_CROWN, 11.0)
	m.beacon(Vector3(24.0, 161.2, 0.0), 0.75)
	m.beacon(Vector3(-24.0, 161.2, 0.0), 0.75)


## 122 Leadenhall Street ("The Cheesegrater") — 225m steeply tapered wedge with bold external steel diagrid mega-frame!
## Heading=179.7 (-Z is South so the iconic sloped glass facade faces South toward Leadenhall & Thames, vertical core on North +Z!).
static func cheesegrater(m: M) -> void:
	var lo := -2.5 - m.drop
	var hx := 26.0               # 52m wide E-W
	var z_back := 22.0           # Vertical North core face (+Z)
	var z_front0 := -22.0        # South street edge at base (-Z)
	var z_front1 := 14.5         # Tapered razor edge at top (y = 224.5m!)
	var h := 224.5

	# Tapered wedge body
	var p0 := PackedVector2Array([Vector2(-hx, z_front0), Vector2(hx, z_front0), Vector2(hx, z_back), Vector2(-hx, z_back)])
	var p1 := PackedVector2Array([Vector2(-hx, z_front1), Vector2(hx, z_front1), Vector2(hx, z_back), Vector2(-hx, z_back)])
	m.tint = ICE_GLASS
	m.flood = Vector2(0.35, 0.85)
	m.frustum(p0, lo, p1, h, "city_glass", "roof")

	# External North service core with glowing signature amber-yellow lift shafts!
	m.tint = STEEL_DARK
	m.prism(M.rect(30.0, 6.5, 0.0, z_back + 3.0), lo, h - 8.0, "steel", "roof")
	for lx: float in [-8.0, 0.0, 8.0]:
		m.gline(Vector3(lx, 12.0, z_back + 6.4), Vector3(lx, h - 16.0, z_back + 6.4), 1.4, Vector3(0, 0, 1), Color(1.0, 0.78, 0.22), 2.4)

	# Bold external structural steel mega-frame X-bracing (the unmistakable "Cheesegrater" exoskeleton!)
	var bays := 7
	m.tint = STEEL_SILVER
	m.flood = Vector2(0.6, 1.0)
	for b in bays:
		var f0 := float(b) / bays
		var f1 := float(b + 1) / bays
		var y0 := lerpf(16.0, h, f0)
		var y1 := lerpf(16.0, h, f1)
		var zf0 := lerpf(z_front0, z_front1, f0) - 0.55
		var zf1 := lerpf(z_front0, z_front1, f1) - 0.55
		# Sloped South face horizontal ring + massive X diagonals
		m.bar(Vector3(-hx - 0.5, y0, zf0), Vector3(hx + 0.5, y0, zf0), 1.15, "steel")
		if m.lod < 2:
			m.bar(Vector3(-hx - 0.5, y0, zf0), Vector3(0.0, y1, zf1), 1.05, "steel")
			m.bar(Vector3( hx + 0.5, y0, zf0), Vector3(0.0, y1, zf1), 1.05, "steel")
			m.bar(Vector3(0.0, y0, zf0), Vector3(-hx - 0.5, y1, zf1), 1.05, "steel")
			m.bar(Vector3(0.0, y0, zf0), Vector3( hx + 0.5, y1, zf1), 1.05, "steel")
		# East & West triangular wedge faces
		for sx: float in [-hx - 0.5, hx + 0.5]:
			m.bar(Vector3(sx, y0, zf0), Vector3(sx, y0, z_back + 0.5), 1.0, "steel")
			if m.lod < 2:
				m.bar(Vector3(sx, y0, zf0), Vector3(sx, y1, z_back + 0.5), 0.9, "steel")
				m.bar(Vector3(sx, y0, z_back + 0.5), Vector3(sx, y1, zf1), 0.9, "steel")

	# Vertical corner mega-columns + slanted front corner edges
	for sx: float in [-hx - 0.5, hx + 0.5]:
		m.bar(Vector3(sx, lo, z_front0 - 0.55), Vector3(sx, h, z_front1 - 0.55), 1.45, "steel")
		m.bar(Vector3(sx, lo, z_back + 0.55),   Vector3(sx, h, z_back + 0.55),   1.45, "steel")

	# Crisp top ridge light & aviation beacons!
	m.gline(Vector3(-hx, h + 0.5, (z_front1 + z_back) * 0.5), Vector3(hx, h + 0.5, (z_front1 + z_back) * 0.5), 0.9, Vector3.UP, COOL_CROWN, 2.5)
	m.beacon(Vector3(-hx + 2.0, h + 1.5, z_back), 0.85)
	m.beacon(Vector3( hx - 2.0, h + 1.5, z_back), 0.85)
