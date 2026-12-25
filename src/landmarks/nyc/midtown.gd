extends RefCounted
## Midtown and Flatiron-district landmarks. One static function per id; plan axes: +X east-southeast, -Z uptown.
const M := preload("res://src/landmarks/nyc/lm_mesh.gd")
const LIME := Color(0.76, 0.72, 0.63)
const BUFF := Color(0.68, 0.58, 0.45)
const WHITE := Color(1.0, 0.93, 0.80)
const WARM := Color(1.0, 0.60, 0.27)
const GREENTUBE := Color(0.78, 1.0, 0.88)

static func R(w: float, d: float, x := 0.0, z := 0.0) -> PackedVector2Array: return M.rect(w, d, x, z)

## Shaft with corner piers and cornice; returns nothing. Shorthand for stepped towers.
static func step(m: M, p: PackedVector2Array, y0: float, y1: float, s: String, lip := 0.5) -> void:
	m.prism(p, y0, y1, s)
	if lip > 0.0 and m.lod < 2:
		m.cornice(p, y1 - 1.2, 1.7, lip)

static func empire(m: M) -> void:
	m.tint = LIME
	m.prism(R(129, 57.4), -2, 7.0, "shop", "")
	m.base(R(129, 57.4), 7.0, 8.6)
	m.prism(R(129, 57.4), 7.0, 25.0, "esb")
	m.cornice(R(129, 57.4), 24.2, 1.4, 0.5)
	m.ribs(R(129, 57.4), 7.4, 24, 5.7, 0.95, 0.3)
	# Entrance on Fifth Avenue (-X): tall portal with a lit transom.
	if m.lod < 2:
		m.box(Vector3(-64.8, 9, 0), Vector3(1.2, 18, 14), "stone")
		for i in 3:
			m.gq(Vector3(-65.5, 1, -4.6 + i * 3.3), Vector3(-65.5, 1, -2.0 + i * 3.3), Vector3(-65.5, 13.5, -2.0 + i * 3.3), Vector3(-65.5, 13.5, -4.6 + i * 3.3), Vector3.LEFT, WARM, 1.6)
	# Wings step back towards the shaft.
	var tiers := [[R(98, 50), 25, 78], [R(86, 46.5), 78, 93], [R(74, 43.6), 93, 112], [M.notch(64, 42.4, 3.0, 5.0), 112, 119]]
	for t: Array in tiers:
		step(m, t[0], t[1], t[2], "esb", 0.35)
	if m.lod == 0:
		m.ribs(R(98, 50), 25, 78, 2.85, 0.8, 0.35)
		m.ribs(R(86, 46.5), 78, 93, 2.85, 0.8, 0.35)
		m.ribs(R(74, 43.6), 93, 112, 2.85, 0.8, 0.35)
	# Main shaft: corners notched, a shallow recess down the middle of each face.
	m.prism(M.notch(56.9, 40.6, 5.7, 2.6), 112, 270, "esb")
	if m.lod < 2:
		for sz: float in [-1.0, 1.0]:
			m.ribs(PackedVector2Array([Vector2(-22.8, sz * 20.3), Vector2(22.8, sz * 20.3), Vector2(22.8, sz * 20.2), Vector2(-22.8, sz * 20.2)]), 119, 270, 2.85, 0.85, 0.4)
		for sx: float in [-1.0, 1.0]:
			m.ribs(PackedVector2Array([Vector2(sx * 28.45, -17.1), Vector2(sx * 28.45, 17.1), Vector2(sx * 28.35, 17.1), Vector2(sx * 28.35, -17.1)]), 119, 270, 2.85, 0.85, 0.4)
	# Floodlit from the 72nd floor up: warm champagne-white Art Deco crown illumination.
	m.flood = Vector2(1.15, 0.70)
	step(m, M.notch(50.5, 36.0, 4.6, 2.4), 270, 299, "esb_lit", 0.3)
	m.flood = Vector2(1.45, 0.95)
	step(m, M.notch(43.0, 31.0, 4.0, 2.4), 299, 316, "esb_lit", 0.3)
	m.flood = Vector2(1.55, 1.15)
	step(m, R(35.5, 26.0), 316, 320.4, "stone", 0.0)
	m.cornice(R(35.5, 26.0), 320, 1.6, 0.25)
	if m.lod < 2:
		for i in 6:
			for s: float in [-1.0, 1.0]:
				m.pt(Vector3(-15 + i * 6, 322.5, s * 12.6), 0.25, WHITE, 8.0)
	# Mooring mast: base block, winged shaft, glazed lantern, dome.
	m.flood = Vector2(1.3, 1.1)
	m.prism(M.cham(17.5, 17.5, 3.0), 320, 331, "stone")
	m.flood = Vector2(1.25, 1.1)
	m.lathe(PackedVector2Array([Vector2(6.2, 331), Vector2(5.4, 336), Vector2(5.2, 362)]), 16 if m.lod == 0 else 8, "metal")
	for a in 4:
		var d := Vector2(cos(TAU * a / 4 + PI / 4), sin(TAU * a / 4 + PI / 4))
		var q := Vector2(-d.y, d.x)
		# Aluminium wings, tapering in steps.
		for w: Array in [[331.0, 347.0, 8.4], [347.0, 356.0, 7.2], [356.0, 362.0, 6.3]]:
			var o := d * float(w[2])
			m.prism(PackedVector2Array([o + q * 1.3, o - q * 1.3, -q * 1.3, q * 1.3]), w[0], w[1], "metal", "metal")
		if m.lod < 2:
			var e := Vector2(cos(TAU * a / 4), sin(TAU * a / 4))
			var r := Vector3(-e.y, 0, e.x)
			var c := Vector3(e.x * 5.5, 334, e.y * 5.5)
			m.gq(c - r * 1.5, c + r * 1.5, c + r * 1.4 + Vector3(0, 27, 0), c - r * 1.4 + Vector3(0, 27, 0), Vector3(e.x, 0, e.y), WHITE, 1.5)
	m.flood = Vector2(1.5, 1.3)
	m.lathe(PackedVector2Array([Vector2(5.2, 362), Vector2(6.0, 363), Vector2(6.0, 365), Vector2(5.3, 365.2), Vector2(5.3, 369.5), Vector2(5.9, 369.7), Vector2(5.7, 371), Vector2(4.6, 374.5), Vector2(2.6, 379), Vector2(1.7, 381)]), 16 if m.lod == 0 else 8, "metal")
	var k := 16 if m.lod == 0 else 8
	for i in k:
		var a0 := TAU * (i + 0.12) / k
		var a1 := TAU * (i + 0.88) / k
		m.gq(Vector3(cos(a0) * 5.45, 365.4, sin(a0) * 5.45), Vector3(cos(a1) * 5.45, 365.4, sin(a1) * 5.45), Vector3(cos(a1) * 5.45, 369.3, sin(a1) * 5.45), Vector3(cos(a0) * 5.45, 369.3, sin(a0) * 5.45), Vector3(cos(a0), 0, sin(a0)), WHITE, 3.2)
	# Television mast as it stood in the eighties.
	m.flood = Vector2(0.35, 0.1)
	m.tint = Color(0.62, 0.6, 0.58)
	m.lathe(PackedVector2Array([Vector2(1.7, 381), Vector2(1.5, 394), Vector2(1.0, 394.2), Vector2(0.95, 415), Vector2(0.6, 415.2), Vector2(0.5, 433), Vector2(0.18, 433.2), Vector2(0.1, 448.7)]), 8 if m.lod == 0 else 4, "steelwork", 0, 0, false)
	if m.lod == 0:
		for i in 12:
			var y := 383.0 + i * 4.0
			for a in 4:
				var d := Vector3(cos(TAU * a / 4), 0, sin(TAU * a / 4))
				m.bar(Vector3(0, y, 0) + d * 1.2, Vector3(0, y, 0) + d * 2.7, 0.22)
	m.beacon(Vector3(0, 449.5, 0), 0.9)
	for y: float in [394.0, 415.0, 433.0]:
		m.beacon_steady(Vector3(1.2, y, 0), 0.4)
		m.beacon_steady(Vector3(-1.2, y, 0), 0.4)

static func chrysler(m: M) -> void:
	var brick := Color(0.80, 0.78, 0.73)
	m.tint = Color(0.13, 0.13, 0.14)
	var base := PackedVector2Array([Vector2(-28, -29), Vector2(33.5, -29), Vector2(33.5, 5), Vector2(27, 31), Vector2(-28, 31)])
	m.prism(base, -2, 9, "shop", "")
	m.base(base, 9, 7.4)
	m.tint = brick
	m.prism(base, 9, 21, "chrysler")
	# Upper base with light courts on both side streets.
	var h := PackedVector2Array([Vector2(-28, -29), Vector2(-8, -29), Vector2(-8, -17), Vector2(10, -17), Vector2(10, -29), Vector2(33, -29), Vector2(28, 31), Vector2(10, 31), Vector2(10, 17), Vector2(-8, 17), Vector2(-8, 31), Vector2(-28, 31)])
	step(m, h, 21, 62, "chrysler", 0.4)
	step(m, M.notch(50, 46, 6, 6, 1), 62, 84, "chrysler", 0.4)
	step(m, M.notch(41, 41, 3.0, 3.0, 1), 84, 105, "chrysler_v", 0.4)
	m.xf = Transform3D(Basis(), Vector3(1, 0, 0))
	# The tower: plain corners, dark vertical window bands up the middle of each face.
	m.prism(R(33.5, 33.5), 105, 212, "chrysler")
	for a in 4:
		m.xf = Transform3D(Basis(Vector3.UP, TAU * a / 4), Vector3(1, 0, 0))
		m.wall(Vector2(-8.3, 17.0), Vector2(8.3, 17.0), 105, 224, Vector2(0, 1), "chrysler_v")
		if m.lod < 2:
			m.piers(Vector2(-8.3, 17.0), Vector2(8.3, 17.0), 105, 224, Vector2(0, 1), 2.75, 0.75, 0.45, "stone")
			m.tint = Color(0.35, 0.35, 0.36)
			# Wheel frieze and winged caps at the 31st floor.
			m.box(Vector3(0, 116, 17.0), Vector3(33.9, 1.1, 0.6), "stone")
			m.box(Vector3(0, 121.5, 17.0), Vector3(33.9, 1.1, 0.6), "stone")
			m.tint = Color(0.78, 0.79, 0.8)
			if m.lod == 0:
				for i in 6:
					var c := Vector3(-15 + i * 6, 118.8, 17.1)
					for j in 8:
						var u := TAU * j / 8
						var w := TAU * (j + 1) / 8
						m.bq(c, c + Vector3(cos(u) * 1.5, sin(u) * 1.5, 0), c + Vector3(cos(w) * 1.5, sin(w) * 1.5, 0), c, Vector3(0, 0, 1), "metal")
			var o := Vector3(17.4, 0, 17.4)
			m.lathe(PackedVector2Array([Vector2(1.7, 117), Vector2(1.9, 119), Vector2(1.2, 120.5), Vector2(1.5, 121), Vector2(0.5, 122.6)]), 8, "nickel", o.x, o.z)
			for s: float in [0.0, 1.0]:
				var w := Vector3(-1, 0, 0) if s == 0.0 else Vector3(0, 0, -1)
				var nn := Vector3(0, 0, 1) if s == 0.0 else Vector3(1, 0, 0)
				m.bq(o + Vector3(0, 118.4, 0) + nn * 0.9, o + w * 6.0 + Vector3(0, 121.2, 0) + nn * 0.3, o + w * 5.0 + Vector3(0, 118.6, 0) + nn * 0.3, o + Vector3(0, 117.2, 0) + nn * 0.9, nn, "nickel")
			m.tint = brick
	m.xf = Transform3D(Basis(), Vector3(1, 0, 0))
	m.flood = Vector2(0.1, 0.5)
	m.prism(M.notch(31.5, 31.5, 2.2, 2.2), 212, 224, "chrysler")
	m.flood = Vector2.ZERO
	# Eagles: a pair at every corner of the 61st floor, looking out along the diagonal.
	m.tint = Color(0.82, 0.83, 0.85)
	m.flood = Vector2(0.35, 0.35)
	if m.lod < 2:
		for a in 4:
			for s: float in [-1.0, 1.0]:
				var ang := TAU * a / 4 + PI / 4 + s * 0.30
				var d := Vector3(cos(ang), 0, sin(ang))
				var p := Vector3(cos(TAU * a / 4 + PI / 4), 0, sin(TAU * a / 4 + PI / 4)) * 20.6 + Vector3(-sin(TAU * a / 4 + PI / 4), 0, cos(TAU * a / 4 + PI / 4)) * s * 1.7
				var r := d.cross(Vector3.UP)
				var ring := func(t: float, y: float, w: float, hh: float) -> PackedVector3Array:
					var c := p + d * t + Vector3(0, 212.5 + y, 0)
					return PackedVector3Array([c - r * w - Vector3(0, hh, 0), c + r * w - Vector3(0, hh, 0), c + r * w * 0.8 + Vector3(0, hh, 0), c - r * w * 0.8 + Vector3(0, hh, 0)])
				m.loft([ring.call(-2.0, 0.0, 1.0, 1.0), ring.call(1.2, 0.5, 0.85, 0.85), ring.call(2.8, 1.0, 0.65, 0.6), ring.call(3.8, 1.1, 0.7, 0.62), ring.call(4.6, 0.7, 0.3, 0.25), ring.call(4.9, 0.1, 0.06, 0.05)], "nickel")
				m.obox(p + d * 0.2 + Vector3(0, 213.6, 0), r * 1.9, Vector3(0, 0.15, 0), d * 1.1, "nickel")
	# Crown: seven nested arches on each axis. Every arch carries a ring of tall triangular windows, like rays.
	var hw := [14.0, 12.7, 11.1, 9.3, 7.4, 5.4, 3.5]
	var sp := [222.0, 227.5, 233.0, 239.0, 246.0, 253.5, 261.5]
	var ap := [240.0, 248.0, 255.5, 262.5, 269.5, 276.0, 282.0]
	var dp := [14.9, 13.6, 12.0, 10.2, 8.3, 6.3, 4.3]
	var seg := 18 if m.lod == 0 else (12 if m.lod == 1 else 6)
	for i in 7:
		var prof := PackedVector2Array()
		for j in seg + 1:
			var a := PI * j / seg
			prof.append(Vector2(cos(a) * hw[i], sp[i] + pow(sin(a), 0.92) * (ap[i] - sp[i])))
		var low: float = 222.0 if i == 0 else sp[i - 1] - 1.0
		for ax in 2:
			m.xf = Transform3D(Basis(Vector3.UP, PI / 2 * ax), Vector3(1, 0, 0))
			m.flood = Vector2(0.28, 0.68)
			var ra := PackedVector3Array([Vector3(prof[0].x, low, 0)])
			for q in prof:
				ra.append(Vector3(q.x, q.y, 0))
			ra.append(Vector3(prof[seg].x, low, 0))
			for j in ra.size() - 1:        # barrel roof
				var a := ra[j]
				var b := ra[j + 1]
				var n := Vector3(b.y - a.y, a.x - b.x, 0).normalized()
				var z := Vector3(0, 0, dp[i])
				m.bq(a - z, b - z, b + z, a + z, n if n.dot(Vector3(a.x + b.x, 2.0, 0)) > 0.0 else -n, "nickel")
			for s: float in [-1.0, 1.0]:
				var n := Vector3(0, 0, s)
				var f := Vector3(0, 0, s * dp[i])
				var c := Vector3(0, low, 0) + f
				for j in ra.size() - 1:
					m.bq(c, ra[j] + f, ra[j + 1] + f, c, n, "nickel")
				if m.lod == 0:             # raised rim
					for j in seg:
						var u := Vector3(prof[j].x, prof[j].y, 0)
						var v := Vector3(prof[j + 1].x, prof[j + 1].y, 0)
						var o := Vector3(0, low, 0)
						m.bq(u + f * 1.02, v + f * 1.02, v.lerp(o, 0.05) + f * 1.02, u.lerp(o, 0.05) + f * 1.02, n, "nickel")
				if i == 0:                 # brick and windows fill the lowest arch
					for k: Array in [[7.0, 234.0], [11.6, 229.5]]:
						m.tint = brick
						m.flood = Vector2(0.1, 0.2)
						var w: float = k[0]
						m.wall(Vector2(-w, s * (dp[0] + 0.1 - w * 0.004)), Vector2(w, s * (dp[0] + 0.1 - w * 0.004)), 222, k[1], Vector2(0, s), "chrysler_v")
						m.tint = Color(0.82, 0.83, 0.85)
				var cnt: int = [11, 11, 9, 9, 7, 5, 3][i]
				var ln: float = [4.6, 5.2, 5.2, 5.0, 4.7, 4.2, 3.6][i]
				if m.lod == 2 and i % 2 == 1:
					continue
				var z: float = s * (dp[i] + 0.12)
				for j in cnt:
					var u := PI * (j + 0.5) / cnt
					var top := Vector3(cos(u) * hw[i] * 0.95, sp[i] + pow(sin(u), 0.92) * (ap[i] - sp[i]) * 0.95, z)
					# Rays lean out from a point low on the axis.
					var dir := (top - Vector3(0, sp[i] - 5.0, z)).normalized()
					var side := dir.cross(Vector3(0, 0, 1)).normalized()
					var b0 := top - dir * ln + side * ln * 0.24
					var b1 := top - dir * ln - side * ln * 0.24
					if m.lod == 0:
						m.gq(b0, b1, top, top, n, Color(0.62, 0.72, 0.78), 0.10)
						var nz := n * 0.06
						m.gline(b0 + nz, top + nz, 0.36, n, WHITE, 5.5)
						m.gline(top + nz, b1 + nz, 0.36, n, WHITE, 5.5)
						m.gline(b1 + nz, b0 + nz, 0.22, n, WHITE, 3.0)
					else:
						m.gq(b0, b1, top, top, n, WHITE, 1.9 if m.lod == 1 else 2.6)
	m.xf = Transform3D(Basis(), Vector3(1, 0, 0))
	m.flood = Vector2(0.75, 0.48)
	m.lathe(PackedVector2Array([Vector2(3.2, 278), Vector2(2.4, 283), Vector2(1.5, 289), Vector2(0.95, 296), Vector2(0.5, 306), Vector2(0.12, 318.9)]), 8, "nickel", 0, 0, false)
	m.beacon(Vector3(0, 319.4, 0), 0.6)
	if m.lod == 2:
		m.pt(Vector3(0, 250, 0), 5.0, WHITE, 1.6)
	m.xf = Transform3D.IDENTITY

static func flatiron(m: M) -> void:
	m.tint = Color(0.78, 0.71, 0.60)
	# Rounded prow at the north tip. Plan from the city footprint.
	var p := PackedVector2Array([Vector2(-9.5, 21.5), Vector2(17.5, 21.5), Vector2(18.2, 18.5), Vector2(-1.6, -31.0), Vector2(-3.2, -33.0), Vector2(-5.4, -33.0), Vector2(-7.0, -31.0), Vector2(-9.6, 18)])
	m.prism(p, -1, 5.2, "shop", "")
	m.base(p, 5.2, 4.6)
	m.tint = Color(0.70, 0.64, 0.54)
	for i in 6 if m.lod == 0 else 0:
		m.cornice(p, 5.6 + i * 1.85, 0.9, 0.16)
	m.prism(p, 5.2, 17.5, "hotel", "")
	m.cornice(p, 16.8, 1.0, 0.7)
	m.tint = Color(0.78, 0.71, 0.60)
	m.prism(p, 17.5, 70, "hotel", "")
	if m.lod == 0:
		# Three rows of shallow oriels along both long sides.
		for e: Array in [[p[2], p[3]], [p[6], p[7]]]:
			var a: Vector2 = e[0]
			var b: Vector2 = e[1]
			var d := (b - a).normalized()
			var n := Vector2(d.y, -d.x)
			if n.dot((a + b) / 2 - Vector2(0, 0)) < 0.0:
				n = -n
			for i in 3:
				var c := a.lerp(b, 0.25 + 0.25 * i)
				m.prism(PackedVector2Array([c - d * 3.2, c - d * 1.7 + n * 1.1, c + d * 1.7 + n * 1.1, c + d * 3.2]), 21, 66, "hotel", "stone", true)
	m.cornice(p, 69.4, 1.3, 0.9)
	m.flood = Vector2(0.38, 0.16)
	m.prism(p, 70, 83.5, "gothic")
	m.flood = Vector2(0.28, 0.22)
	m.dentils(p, 84.0, 1.5, 1.9, 1.6)
	m.dentils(p, 69.4, 1.2, 0.7, 0.8)
	m.ribs(p, 70.6, 83, 3.3, 0.8, 0.3)
	m.cornice(p, 83.0, 1.0, 1.1)
	m.cornice(p, 84.0, 1.6, 2.3)
	m.flood = Vector2.ZERO
	m.prism(M.grow(p, 0.2), 83.5, 87.3, "stone")
	m.prism(M.scaled(p, 0.55, 0.6, Vector2(2, 5)), 87.3, 91.5, "hotel")
	# Glazed cowcatcher shop at the prow.
	m.tint = Color(0.25, 0.24, 0.23)
	m.prism(PackedVector2Array([Vector2(-7.6, -31), Vector2(-1.4, -31), Vector2(-2.6, -37.6), Vector2(-6.2, -37.6)]), -0.5, 4.6, "lobby")
	if m.lod < 2:
		m.gline(Vector3(-6.2, 4.0, -37.7), Vector3(-2.6, 4.0, -37.7), 0.18, Vector3.FORWARD, Color(1, 0.12, 0.10), 4.0)

static func met_life(m: M) -> void:
	m.tint = Color(0.80, 0.78, 0.72)
	var s := R(25.9, 22.9)
	m.prism(s, -1, 9, "stone", "")
	if m.lod < 2:
		for a in 4:
			m.xf = Transform3D(Basis(Vector3.UP, TAU * a / 4), Vector3.ZERO)
			var d := 11.5 if a % 2 == 0 else 13.0
			for i in 3:
				m.arch_window(Vector3(-6.5 + i * 6.5, 0.5, d), Vector3.RIGHT, 3.8, 7.6, WARM, 1.1, 0.4)
		m.xf = Transform3D.IDENTITY
	m.prism(s, 9, 122, "office30")
	m.ribs(s, 14, 118, 25.9, 2.6, 0.5)
	m.cornice(s, 12.5, 1.0, 0.6)
	# Four clock faces, eight metres across, on the 25th to 27th floors.
	for a in 4:
		m.xf = Transform3D(Basis(Vector3.UP, TAU * a / 4), Vector3.ZERO)
		var z := 11.6 if a % 2 == 0 else 13.1
		_clock(m, Vector3(0, 105.5, z), Vector3.RIGHT, 4.05, Color(1.0, 0.90, 0.66), 2.6)
		if m.lod < 2:
			m.box(Vector3(0, 111.0, z), Vector3(11.5, 0.8, 0.9), "stone")
			m.box(Vector3(0, 100.0, z), Vector3(11.5, 0.8, 0.9), "stone")
			m.box(Vector3(-5.6, 105.5, z), Vector3(0.8, 11, 0.8), "stone")
			m.box(Vector3(5.6, 105.5, z), Vector3(0.8, 11, 0.8), "stone")
	m.xf = Transform3D.IDENTITY
	m.cornice(s, 121.4, 1.2, 1.0)
	m.dentils(s, 121.4, 1.3, 0.8, 1.0)
	m.ribs(s, 13.5, 99, 2.6, 0.35, 0.18)
	# Loggia: five arches a side, softly lit.
	m.flood = Vector2(0.75, 0.55)
	m.prism(R(24.2, 21.4), 122, 134.5, "stone")
	for a in 4:
		m.xf = Transform3D(Basis(Vector3.UP, TAU * a / 4), Vector3.ZERO)
		for i in 5:
			m.arch_window(Vector3((i - 2) * 4.1, 123.2, 10.75 if a % 2 == 0 else 12.15), Vector3.RIGHT, 2.7, 8.6, WARM, 1.5, 0.25)
	m.xf = Transform3D.IDENTITY
	m.cornice(R(24.2, 21.4), 133.8, 1.6, 1.9)
	m.flood = Vector2(0.8, 0.55)
	step(m, R(19.6, 17.0), 135, 150, "office30", 0.9)
	# Pyramid with rows of dormers.
	m.flood = Vector2(1.05, 0.7)
	m.frustum(R(18.6, 16.0), 150, R(6.4, 6.0), 184, "stone", "stone")
	if m.lod < 2:
		for a in 4:
			m.xf = Transform3D(Basis(Vector3.UP, TAU * a / 4), Vector3.ZERO)
			for r in 4:
				var y := 153.5 + r * 7.0
				var t := (y - 150) / 34.0
				var zz := lerpf(8.0 if a % 2 == 0 else 9.3, 3.0, t)
				for i in 4 - r:
					var x := (i - (3 - r) / 2.0) * 3.4
					m.gq(Vector3(x - 0.55, y, zz + 0.18), Vector3(x + 0.55, y, zz + 0.18), Vector3(x + 0.55, y + 2.2, zz + 0.12), Vector3(x - 0.55, y + 2.2, zz + 0.12), Vector3(0, 0, 1), WARM, 1.8)
	m.xf = Transform3D.IDENTITY
	m.flood = Vector2(1.2, 1.0)
	m.prism(M.cham(7.2, 7.2, 1.6), 184, 186, "stone", "stone")
	m.tint = Color(0.92, 0.70, 0.32)
	for i in 8:
		var a := TAU * (i + 0.5) / 8
		m.column(Vector2(cos(a), sin(a)) * 2.7, 186, 194, 0.32, 6, "gold")
	m.lathe(PackedVector2Array([Vector2(3.4, 194), Vector2(3.5, 195), Vector2(3.0, 198), Vector2(1.9, 200.5), Vector2(0.9, 202), Vector2(0.9, 206), Vector2(0.25, 208), Vector2(0.1, 213.4)]), 8, "gold")
	m.pt(Vector3(0, 190, 0), 1.8, WARM, 12.0)
	m.pt(Vector3(0, 209, 0), 0.7, Color(1.0, 0.85, 0.6), 14.0)

static func _clock(m: M, c: Vector3, right: Vector3, r: float, col: Color, e: float) -> void:
	var n := Vector3.UP.cross(right).normalized() * -1.0
	n = right.cross(Vector3.UP).normalized() * 1.0
	if n.dot(Vector3(c.x, 0, c.z)) < 0.0:
		n = -n
	var k := 20 if m.lod == 0 else (12 if m.lod == 1 else 6)
	var p := func(a: float, q: float, o: float) -> Vector3: return c + (right * sin(a) + Vector3.UP * cos(a)) * r * q + n * o
	for i in k:
		var a := TAU * i / k
		var b := TAU * (i + 1) / k
		m.gq(p.call(a, 0.0, 0.05), p.call(a, 0.94, 0.05), p.call(b, 0.94, 0.05), p.call(b, 0.0, 0.05), n, col, e)
		if m.lod == 0:
			m.bq(p.call(a, 0.94, 0.3), p.call(a, 1.1, 0.3), p.call(b, 1.1, 0.3), p.call(b, 0.94, 0.3), n, "stone")
	if m.lod > 1:
		return
	var ink := Color(0.015, 0.012, 0.01)
	for i in 12:
		var a := TAU * i / 12
		m.gline(p.call(a, 0.76, 0.09), p.call(a, 0.90, 0.09), r * 0.055, n, ink, 1.0)
	# Ten past ten reads as a clock from any distance.
	m.gline(p.call(TAU * 10.17 / 12, 0.0, 0.12), p.call(TAU * 10.17 / 12, 0.5, 0.12), r * 0.10, n, ink, 1.0)
	m.gline(p.call(TAU * 2.0 / 12, 0.0, 0.12), p.call(TAU * 2.0 / 12, 0.8, 0.12), r * 0.07, n, ink, 1.0)

static func ny_life(m: M) -> void:
	m.tint = LIME
	var b := R(126, 60)
	m.prism(b, -2, 10, "arcade", "")
	m.base(b, 10, 6.6)
	step(m, b, 10, 58, "gothic", 0.7)
	m.ribs(b, 10, 58, 4.4, 0.95, 0.4)
	m.ribs(R(84, 54), 58, 78, 4.4, 0.9, 0.35)
	m.roof_stuff(Vector2(-50, 12), 58)
	step(m, M.notch(108, 54, 12, 5), 58, 78, "gothic", 0.5)
	step(m, M.notch(74, 50, 10, 6), 78, 98, "gothic", 0.5)
	step(m, M.notch(46, 42, 4, 4), 98, 138, "gothic", 0.6)
	m.ribs(R(38, 42), 98, 138, 4.2, 0.9, 0.4)
	m.flood = Vector2(0.9, 0.45)
	step(m, M.cham(37, 34, 4), 138, 148, "gothic", 0.6)
	if m.lod < 2:
		for sx: float in [-1.0, 1.0]:
			for sz: float in [-1.0, 1.0]:
				m.lathe(PackedVector2Array([Vector2(1.9, 138), Vector2(1.9, 150), Vector2(0.1, 157)]), 8, "stone", sx * 17.5, sz * 16, false)
	# Gilded pyramid.
	m.tint = Color(0.92, 0.70, 0.32)
	m.flood = Vector2(1.5, 0.9)
	m.frustum(M.cham(30, 28, 4.5), 148, M.cham(7, 6.6, 1.5), 177, "gold", "gold")
	if m.lod < 2:
		for a in 4:
			m.xf = Transform3D(Basis(Vector3.UP, TAU * a / 4), Vector3.ZERO)
			for r in 3:
				for i in 3 - r:
					var y := 152.0 + r * 7.0
					var z := lerpf(14.5, 3.4, (y - 148) / 29.0)
					var x := (i - (2 - r) / 2.0) * 5.4
					m.gq(Vector3(x - 0.7, y, z + 0.25), Vector3(x + 0.7, y, z + 0.25), Vector3(x + 0.7, y + 2.6, z + 0.2), Vector3(x - 0.7, y + 2.6, z + 0.2), Vector3(0, 0, 1), WARM, 2.0)
		m.xf = Transform3D.IDENTITY
	m.lathe(PackedVector2Array([Vector2(2.6, 177), Vector2(2.6, 182.5), Vector2(0.2, 187.5)]), 8, "gold", 0, 0, false)
	m.pt(Vector3(0, 180, 0), 1.6, WARM, 10.0)
	m.beacon(Vector3(0, 188, 0), 0.5)

static func global_wings(m: M) -> void: ## Slab over the terminal. The airline name is invented.
	m.tint = Color(0.62, 0.60, 0.56)
	m.prism(R(90, 80, 0, -5), -2, 12, "shop", "")
	m.prism(R(90, 80, 0, -5), 12, 41, "ribbon")
	m.cornice(R(90, 80, 0, -5), 40, 2, 0.5)
	# Lengthened octagon.
	var p := PackedVector2Array([Vector2(-47.5, -10), Vector2(-30, -20.5), Vector2(30, -20.5), Vector2(47.5, -10), Vector2(47.5, 10), Vector2(30, 20.5), Vector2(-30, 20.5), Vector2(-47.5, 10)])
	var core := M.scaled(p, 0.94, 0.88)
	m.tint = Color(0.72, 0.69, 0.63)
	var y := 41.0
	for t: Array in [[41, 45, 1], [45, 113, 0], [113, 119, 1], [119, 205, 0], [205, 211, 1], [211, 236, 0], [236, 246.3, 2]]:
		if t[2] == 1:
			var keep := m.tint
			m.tint = Color(0.16, 0.15, 0.14)
			m.prism(core, t[0], t[1], "louver", "")
			m.tint = keep
			m.cap(p, t[0], "stone")
			m.cap(p, t[1], "stone", false)
			m.ribs(M.grow(p, -1.2), t[0], t[1], 9.0, 1.3, 1.0)
		else:
			m.prism(p, t[0], t[1], "precast" if t[2] == 0 else "stone")
		y = t[1]
	m.ribs(p, 45, 113, 5.5, 0.5, 0.3)
	m.ribs(p, 119, 205, 5.5, 0.5, 0.3)
	for s: float in [-1.0, 1.0]:
		m.text_c("AEROLUX", Vector3(0, 238.4, s * 20.8), Vector3(s, 0, 0), 5.6, 1.15, Vector3(0, 0, s), Color(0.86, 0.94, 1.0), 4.0)
		var n := Vector3(s * 0.5145, 0, 0.8575).normalized()
		m.text_c("A", Vector3(s * 38.9, 238.2, 15.6), Vector3(n.z, 0, -n.x), 5.8, 1.1, n, Color(0.86, 0.94, 1.0), 4.0)
	m.prism(R(34, 16), 246.3, 250, "stone")
	for x: float in [-47, 47]:
		m.beacon(Vector3(x, 247.5, 0), 0.7)

static func grand_central(m: M) -> void:
	m.tint = Color(0.74, 0.69, 0.60)
	# Front faces south (+Z) down Park Avenue. Lower wings, tall concourse behind.
	m.prism(R(92, 66, 0, -10), -1, 22, "office30")
	m.tint = Color(0.60, 0.55, 0.47)
	m.prism(R(86, 20, 0, 33.4), -1, 8, "shop", "")
	m.base(R(86, 20, 0, 33.4), 8, 7.8)
	m.tint = Color(0.74, 0.69, 0.60)
	m.flood = Vector2(0.34, 0.24)
	m.prism(R(86, 14, 0, 36.5), 8, 33, "block")
	m.cornice(R(86, 14, 0, 36.5), 31.5, 2.0, 1.3)
	m.dentils(R(86, 14, 0, 36.5), 31.5, 1.6, 1.0, 1.0)
	m.base(R(92, 66, 0, -10), 8, 6.0)
	m.prism(R(66, 40, 0, 10), 22, 38, "stone")
	m.tint = Color(0.36, 0.52, 0.45)
	m.flood = Vector2(0.2, 0.1)
	m.loft([M.ring(R(66, 40, 0, 10), 38), M.ring(R(52, 26, 0, 10), 44)], "copper")
	m.cap(R(52, 26, 0, 10), 44, "copper")
	m.tint = Color(0.78, 0.73, 0.64)
	m.flood = Vector2(0.45, 0.45)
	# Three great arched windows between paired columns.
	for i in 3:
		m.arch_window(Vector3((i - 1) * 19.0, 9.5, 43.55), Vector3.RIGHT, 10.4, 19.0, Color(1.0, 0.50, 0.17), 1.0, 0.8)
		if m.lod == 0:
			for j in 4:
				var x := (i - 1) * 19.0 - 3.9 + j * 2.6
				m.box(Vector3(x, 17.0, 43.75), Vector3(0.24, 14.5, 0.2), "metal")
			for j in 3:
				m.box(Vector3((i - 1) * 19.0, 13.0 + j * 4.0, 43.75), Vector3(10.2, 0.24, 0.2), "metal")
	for x: float in [-30.5, -27.6, -11.0, -8.0, 8.0, 11.0, 27.6, 30.5]:
		m.column(Vector2(x, 45.0), 10, 30.5, 0.95, 12)
	if m.lod < 2:
		m.box(Vector3(0, 9.0, 44.6), Vector3(68, 1.2, 3.0), "block")
	# Clock and sculpture group on the parapet.
	m.prism(R(20, 4, 0, 42), 33, 35, "stone", "stone")
	_clock(m, Vector3(0, 36.6, 44.3), Vector3.RIGHT, 1.9, Color(1.0, 0.86, 0.55), 2.4)
	if m.lod < 2:
		m.lathe(PackedVector2Array([Vector2(3.0, 34), Vector2(2.6, 39), Vector2(1.3, 41), Vector2(1.6, 43), Vector2(1.0, 46), Vector2(1.1, 47.4), Vector2(0.1, 48.6)]), 8, "stone", 0, 41.6)
		for s: float in [-1.0, 1.0]:
			m.lathe(PackedVector2Array([Vector2(2.9, 35), Vector2(2.2, 38), Vector2(1.5, 40.4), Vector2(0.9, 41), Vector2(0.9, 42), Vector2(0.1, 42.6)]), 7, "stone", s * 5.5, 41.8)
	# The road deck that wraps the building at first-floor level.
	m.flood = Vector2.ZERO
	if m.lod == 0:
		for i in 14:
			m.pt(Vector3(-39 + i * 6, 7.2, 44.4), 0.22, WARM, 9.0)

static func citicorp(m: M) -> void:
	var w := 47.9
	m.tint = Color(0.80, 0.82, 0.84)
	# Four legs at the middle of each side and a core; the tower floats 35 m up.
	for d: Vector2 in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
		var c := d * (w / 2 - 3.7)
		m.prism(R(7.4, 7.4, c.x, c.y), -1, 35, "stone", "")
	m.prism(R(16, 16), -1, 35, "stone", "")
	m.prism(R(w, w), 34.4, 35, "stone", "", true)
	m.prism(R(w, w), 35, 232, "citi", "")
	# Soffit lights over the plaza.
	if m.lod < 2:
		for i in 5:
			for j in 5:
				if absi(i - 2) + absi(j - 2) > 1:
					m.gq(Vector3(-19 + i * 9.5, 34.3, -19 + j * 9.5), Vector3(-17.4 + i * 9.5, 34.3, -19 + j * 9.5), Vector3(-17.4 + i * 9.5, 34.3, -17.4 + j * 9.5), Vector3(-19 + i * 9.5, 34.3, -17.4 + j * 9.5), Vector3.DOWN, WHITE, 3.5)
	# Wedge crown: 45 degrees, facing south, flat strip at the back.
	var h := w / 2
	var y0 := 232.0
	var y1 := 278.9
	var zt := -h + (w - (y1 - y0))
	m.tint = Color(0.84, 0.85, 0.87)
	m.flood = Vector2(0.55, 0.75)
	m.bq(Vector3(-h, y0, h), Vector3(h, y0, h), Vector3(h, y1, zt), Vector3(-h, y1, zt), Vector3(0, 1, 1).normalized(), "metal")
	m.flood = Vector2(0.35, 0.5)
	m.bq(Vector3(-h, y0, -h), Vector3(h, y0, -h), Vector3(h, y1, -h), Vector3(-h, y1, -h), Vector3.FORWARD, "metal")
	m.bq(Vector3(-h, y1, -h), Vector3(h, y1, -h), Vector3(h, y1, zt), Vector3(-h, y1, zt), Vector3.UP, "metal")
	for s: float in [-1.0, 1.0]:
		m.bq(Vector3(s * h, y0, h), Vector3(s * h, y0, -h), Vector3(s * h, y1, -h), Vector3(s * h, y1, zt), Vector3(s, 0, 0), "metal")
	m.flood = Vector2.ZERO
	# Low market building and the faceted church under the corner.
	m.tint = Color(0.60, 0.61, 0.62)
	m.prism(PackedVector2Array([Vector2(-26, 5), Vector2(-26, -37), Vector2(82, -37), Vector2(82, -6), Vector2(54, -6), Vector2(54, 24), Vector2(27, 24), Vector2(27, 5)]), -1, 10, "shop", "")
	m.prism(PackedVector2Array([Vector2(26, -37), Vector2(82, -37), Vector2(82, -6), Vector2(54, -6), Vector2(54, 24), Vector2(27, 24)]), 10, 24, "citi")
	m.tint = Color(0.55, 0.45, 0.38)
	var ch := PackedVector2Array([Vector2(-41, -16), Vector2(-41, -36), Vector2(-24, -36), Vector2(-24, -20)])
	m.loft([M.ring(ch, -1), M.ring(ch, 13), M.ring(M.scaled(ch, 0.25, 0.7, Vector2(-31, -27)), 24)], "stone")
	m.gline(Vector3(-41.1, 8, -26), Vector3(-41.1, 20, -26), 0.6, Vector3.LEFT, WARM, 2.2)
	m.beacon(Vector3(-h + 1, y1 + 1, -h + 1))
	m.beacon(Vector3(h - 1, y1 + 1, -h + 1))

static func rockefeller(m: M) -> void:
	m.tint = Color(0.74, 0.70, 0.62)
	m.prism(R(162, 57), -2, 8, "shop", "")
	m.prism(R(162, 57), 8, 18, "rock")
	m.base(R(162, 57), 8, 8.1)
	m.ribs(R(56, 57, -52), 18, 66, 5.5, 0.9, 0.35)
	m.roof_stuff(Vector2(-58, 10), 66)
	m.prism(R(56, 57, -52), 18, 66, "rock")          # western block over the studios
	m.prism(R(20, 44, -70), 66, 74, "rock")
	# The slab, stepping down in thin leaves on the long sides and towards the plaza.
	m.tint = Color(0.79, 0.75, 0.67)
	var steps := [[-46.0, 60.0, 16.8, 40.0], [-44.0, 57.0, 15.6, 119.0], [-42.0, 52.0, 14.6, 190.0], [-39.0, 47.0, 13.6, 232.0], [-34.0, 40.0, 12.6, 259.0]]
	var y := 18.0
	for i in steps.size():
		var s: Array = steps[i]
		var p := R(s[1] - s[0], s[2] * 2, (s[0] + s[1]) / 2)
		m.flood = Vector2(0.0, 0.0) if i < 4 else Vector2(0.10, 0.40)
		m.prism(p, y, s[3], "rock")
		m.cornice(p, s[3] - 0.6, 1.2, 0.15)
		if m.lod == 0:
			m.ribs(p, y, s[3], 2.75, 0.8, 0.35)
		y = s[3]
	# Broad pilaster-like leaves on the north and south faces.
	m.flood = Vector2.ZERO
	if m.lod < 2:
		for sz: float in [-1.0, 1.0]:
			for l: Array in [[-24.0, 14.0, 16.9, 208.0], [10.0, 12.0, 16.3, 160.0], [-38.0, 9.0, 16.3, 160.0], [28.0, 14.0, 16.0, 135.0]]:
				m.prism(R(l[1], 3.0, l[0] + l[1] / 2, sz * (float(l[2]) - 1.5)), 18, l[3], "rock")
	m.flood = Vector2(0.4, 0.4)
	m.prism(R(40, 14, 2), 259, 264, "stone")
	m.flood = Vector2.ZERO
	# Rooftop letters on the narrow ends; an invented network.
	for s: float in [-1.0, 1.0]:
		m.text_c("WAVE", Vector3(40.4 if s > 0.0 else -34.4, 248.5, 0), Vector3(0, 0, -s), 7.0, 1.0, Vector3(s, 0, 0), Color(1.0, 0.16, 0.08), 5.0)
	# Entrance: three portals under a carved lunette facing the plaza (+X).
	if m.lod < 2:
		for i in 3:
			m.gq(Vector3(81.2, 0.5, -11 + i * 8.0), Vector3(81.2, 0.5, -5 + i * 8.0), Vector3(81.2, 9.0, -5 + i * 8.0), Vector3(81.2, 9.0, -11 + i * 8.0), Vector3.RIGHT, WARM, 2.0)
		m.flood = Vector2(0.9, 0.6)
		m.box(Vector3(81.0, 13.2, 0), Vector3(0.6, 7.0, 26), "stone")
	m.beacon(Vector3(-30, 265, 0))
	m.beacon(Vector3(36, 265, 0))

static func un(m: M) -> void:
	# Marble ends north and south, green glass east and west.
	m.tint = Color(0.80, 0.79, 0.74)
	var p := R(21.9, 87.5)
	m.prism(p, -1, 6, "lobby", "")
	var y := 6.0
	for t: Array in [[6, 24, 0], [24, 27, 1], [27, 64, 0], [64, 67, 1], [67, 108, 0], [108, 111, 1], [111, 147, 0], [147, 154, 1]]:
		m.tint = Color(0.36, 0.56, 0.52)
		for s: float in [-1.0, 1.0]:
			m.wall(Vector2(s * 10.95, -43.3), Vector2(s * 10.95, 43.3), t[0], t[1], Vector2(s, 0), "un_glass" if t[2] == 0 else "louver")
	m.tint = Color(0.80, 0.79, 0.74)
	for s: float in [-1.0, 1.0]:
		m.wall(Vector2(-11, s * 43.75), Vector2(11, s * 43.75), 6, 154, Vector2(0, s), "stone")
		for sx: float in [-1.0, 1.0]:
			m.box(Vector3(sx * 11.0, 80, s * 43.4), Vector3(0.5, 148, 0.7), "stone")
	m.cap(p, 153.5)
	if m.lod == 0:
		for s: float in [-1.0, 1.0]:
			m.piers(Vector2(s * 10.95, -42.7), Vector2(s * 10.95, 42.7), 6, 154, Vector2(s, 0), 3.66, 0.14, 0.2, "metal")
	m.beacon(Vector3(0, 155, -42))
	m.beacon(Vector3(0, 155, 42))

static func waldorf(m: M) -> void:
	m.tint = Color(0.62, 0.59, 0.54)
	var b := R(123, 61)
	m.prism(b, -2, 10, "arcade", "")
	m.base(b, 10, 6.1)
	m.ribs(b, 10, 50, 9.9, 1.3, 0.3)
	step(m, b, 10, 50, "hotel", 0.4)
	step(m, M.notch(112, 58, 14, 8), 50, 68, "hotel", 0.4)
	step(m, R(84, 46), 68, 84, "hotel", 0.4)
	m.tint = Color(0.66, 0.62, 0.56)
	step(m, M.notch(58, 42, 4, 4), 84, 148, "hotel", 0.4)
	m.ribs(R(50, 42), 84, 148, 3.3, 0.85, 0.35)
	m.roof_stuff(Vector2(48, 0), 68)
	# Twin towers, one towards each side street, with bronze lanterns.
	for s: float in [-1.0, 1.0]:
		var z := s * 12.6
		m.tint = Color(0.66, 0.62, 0.56)
		m.flood = Vector2(0.05, 0.6)
		step(m, M.cham(17.5, 15.0, 2.6, 0, z), 148, 169, "hotel", 0.3)
		m.flood = Vector2(0.9, 0.7)
		m.tint = Color(0.42, 0.55, 0.46)
		m.lathe(PackedVector2Array([Vector2(7.4, 169), Vector2(7.0, 174), Vector2(5.6, 174.4), Vector2(5.3, 180), Vector2(4.2, 180.4), Vector2(3.9, 184.5), Vector2(3.2, 187), Vector2(1.6, 189), Vector2(0.35, 190.4)]), 8, "copper", 0, z, false)
		for i in 8:
			var a := TAU * i / 8
			var d := Vector3(cos(a), 0, sin(a))
			var r := Vector3(-d.z, 0, d.x)
			var c := Vector3(0, 174.8, z) + d * 5.25
			m.gq(c - r * 0.8, c + r * 0.8, c + r * 0.7 + Vector3(0, 5, 0) - d * 0.25, c - r * 0.7 + Vector3(0, 5, 0) - d * 0.25, d, WARM, 3.0)
		m.pt(Vector3(0, 191.0, z), 0.7, Color(1.0, 0.8, 0.5), 10.0)
	m.flood = Vector2(0.8, 0.5)
	if m.lod < 2: # Park Avenue entrance (-X)
		m.box(Vector3(-62.2, 12, 0), Vector3(1.4, 16, 20), "stone")
		for i in 3:
			m.gq(Vector3(-63, 1, -6 + i * 4.4), Vector3(-63, 1, -3 + i * 4.4), Vector3(-63, 7, -3 + i * 4.4), Vector3(-63, 7, -6 + i * 4.4), Vector3.LEFT, WARM, 2.4)

static func seagram(m: M) -> void:
	m.tint = Color(0.20, 0.13, 0.08)
	var front := R(26, 42.5, -19.5)
	m.prism(front, 7.6, 157, "bronze", "", true)
	m.prism(R(10, 25.5, -2), 7.6, 157, "bronze", "")
	m.prism(R(20, 25.5, -19.5), -1, 7.6, "lobby", "")
	for x: float in [-31.5, -23.3, -15.2]:
		for i in 6:
			m.prism(R(0.95, 0.95, x, -20.3 + i * 8.12), -1, 7.6, "stone", "")
	m.cap(R(36, 42.5, -14.5), 157)
	m.flood = Vector2(0.15, 0.3)
	m.prism(R(31, 31, -14), 150, 157.6, "louver")
	m.flood = Vector2.ZERO
	m.prism(R(25, 60, 15), -1, 40, "bronze")
	if m.lod == 0:
		m.ribs(front, 7.6, 157, 1.42, 0.14, 0.2, "steelwork")
	# Lit soffit and the pale plaza in front (-X, Park Avenue).
	m.gq(Vector3(-32.3, 7.5, -21), Vector3(-7, 7.5, -21), Vector3(-7, 7.5, 21), Vector3(-32.3, 7.5, 21), Vector3.DOWN, WARM, 1.3)
	m.beacon(Vector3(-20, 159, 0), 0.5)

static func lever(m: M) -> void:
	m.tint = Color(0.32, 0.58, 0.55)
	var pod := R(58, 60, -2)
	m.prism(pod, 5.0, 11.5, "lever", "", true)
	m.prism(R(20, 14, -2, -18), -1, 5.0, "lobby", "")
	for i in 7:
		for j in 2:
			m.prism(R(0.8, 0.8, -29.5 + i * 9.1, -28.5 + j * 57), -1, 5, "metal", "")
	m.tint = Color(0.30, 0.31, 0.30)
	m.cap(pod, 11.6, "roof")
	m.tint = Color(0.32, 0.58, 0.55)
	m.prism(R(54, 16.3, -3, -20.5), 15.0, 88, "lever", "", true)
	m.prism(R(50, 12, -3, -20.5), 11.5, 15, "lobby", "")
	if m.lod == 0:
		m.ribs(R(54, 16.3, -3, -20.5), 15.0, 88, 1.42, 0.1, 0.14, "metal")
		m.ribs(pod, 5.2, 11.5, 1.42, 0.1, 0.14, "metal")
	m.tint = Color(0.24, 0.40, 0.38)
	m.prism(R(54, 16.3, -3, -20.5), 88, 93.6, "louver")
	m.beacon(Vector3(-3, 94.5, -20), 0.5)

static func plaza(m: M) -> void:
	m.tint = Color(0.82, 0.79, 0.71)
	var p := PackedVector2Array([Vector2(-48, 29), Vector2(-48, 0), Vector2(-34, 0), Vector2(-34, -21), Vector2(-37, -21), Vector2(-37, -33), Vector2(40, -33), Vector2(42, 29), Vector2(38, 32), Vector2(-42, 32)])
	m.flood = Vector2(0.36, 0.18)
	m.prism(p, -1, 14, "arcade", "")
	m.cornice(p, 13.4, 0.9, 0.8)
	m.flood = Vector2(0.20, 0.08)
	m.prism(p, 14, 52, "hotel", "")
	m.cornice(p, 40, 0.9, 0.8)
	m.cornice(p, 51.4, 1.2, 1.4)
	m.dentils(p, 51.4, 1.4, 1.0, 1.0)
	m.base(p, 5.4, 5.5)
	m.ribs(p, 14, 40, 6.6, 0.9, 0.3)
	# Copper-green mansard, dormers and corner turrets.
	m.tint = Color(0.32, 0.46, 0.40)
	m.flood = Vector2(0.30, 0.22)
	var top := M.grow(p, -6.0)
	m.loft([M.ring(M.grow(p, -0.6), 52), M.ring(M.grow(p, -3.2), 64), M.ring(top, 70)], "copper")
	m.cap(top, 70, "copper")
	if m.lod < 2:
		for i in p.size():
			var a := p[i]
			var b := p[(i + 1) % p.size()]
			var l := a.distance_to(b)
			var n := M.out_normal(p, i)
			for j in int(l / 6.0):
				var c := a.lerp(b, (j + 0.5) / int(l / 6.0)) - n * 1.6
				var d := (b - a) / l
				m.tint = Color(0.82, 0.79, 0.71)
				m.prism(PackedVector2Array([c - d * 1.2 - n * 2, c + d * 1.2 - n * 2, c + d * 1.2 + n * 0.6, c - d * 1.2 + n * 0.6]), 53, 57.5, "stone", "stone")
				if (i * 7 + j * 3) % 5 < 3:
					var q := c + n * 0.68
					m.gq(Vector3(q.x - d.x * 0.7, 53.8, q.y - d.y * 0.7), Vector3(q.x + d.x * 0.7, 53.8, q.y + d.y * 0.7), Vector3(q.x + d.x * 0.7, 56.6, q.y + d.y * 0.7), Vector3(q.x - d.x * 0.7, 56.6, q.y - d.y * 0.7), Vector3(n.x, 0, n.y), WARM, 1.3)
	for c: Vector2 in [Vector2(39, -30), Vector2(39, 28.5), Vector2(-44, 28.5)]:
		m.tint = Color(0.82, 0.79, 0.71)
		m.flood = Vector2(0.3, 0.3)
		m.lathe(PackedVector2Array([Vector2(4.4, 14), Vector2(4.4, 57)]), 10, "hotel", c.x, c.y, false)
		m.tint = Color(0.32, 0.46, 0.40)
		m.lathe(PackedVector2Array([Vector2(4.9, 57), Vector2(4.6, 60), Vector2(3.0, 67), Vector2(1.0, 72), Vector2(0.1, 77)]), 10, "copper", c.x, c.y, false)
	m.prism(R(26, 14, 10, -2), 70, 78, "copper", "copper")
	# Entrance on the plaza side (+X): lit canopy and flags.
	if m.lod < 2:
		for i in 5:
			m.arch_window(Vector3(41.4 + 0.15, 0.8, -12.0 + i * 6.0), Vector3(0, 0, -1), 3.4, 6.5, WARM, 2.0, 0.3)
		m.box(Vector3(44, 7.6, 0), Vector3(5, 0.5, 14), "metal", true)
		m.gline(Vector3(46.55, 7.6, -7), Vector3(46.55, 7.6, 7), 0.3, Vector3.RIGHT, WHITE, 4.0)
		for i in 5:
			var z := -12.0 + i * 6.0
			m.bar(Vector3(41.5, 15.5, z), Vector3(46.5, 20.0, z), 0.12, "metal")
			m.tint = [Color(0.75, 0.12, 0.12), Color(0.9, 0.9, 0.86), Color(0.12, 0.2, 0.5), Color(0.9, 0.7, 0.2), Color(0.1, 0.4, 0.25)][i]
			m.bq(Vector3(43.4, 17.2, z), Vector3(46.4, 19.9, z), Vector3(46.4, 16.9, z + 0.3), Vector3(43.4, 14.2, z + 0.3), Vector3(0, 0, 1), "stone")
			m.bq(Vector3(43.4, 17.2, z), Vector3(46.4, 19.9, z), Vector3(46.4, 16.9, z + 0.3), Vector3(43.4, 14.2, z + 0.3), Vector3(0, 0, -1), "stone")
