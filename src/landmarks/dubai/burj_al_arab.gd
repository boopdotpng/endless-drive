extends RefCounted
## Burj Al Arab. Local +X runs from the mast (seaward) to the fabric sail (landward); the origin is the OSM centre.
const Kit := preload("res://src/landmarks/dubai/dubai_kit.gd")
const APEX := Vector2(-65.6, -2.2)
const WHITE := Color(0.93, 0.93, 0.91, 0.14)
const LEG := 101.0        ## Wing length along the V at the widest height.
const HALF_ANGLE := 0.392

## Share of the plan depth that is left at a height: the sail's profile.
static func f(y: float) -> float:
	var t := clampf(y / 292.0, 0.0, 1.0)
	return maxf(sqrt(1.0 - pow(t, 1.85)), 0.09) * (0.93 + 0.07 * smoothstep(0.0, 70.0, y))

static func leg(side: float) -> Vector2: return Vector2(cos(HALF_ANGLE), sin(HALF_ANGLE) * side)
static func at(p: Vector2, y: float) -> Vector3: return Vector3(APEX.x + p.x, y, APEX.y + p.y)

static func build(b: Kit) -> void:
	b.rough = 0.5
	var n := b.pick(27, 12, 6)
	var top := 272.0
	# Two wings: slabs along the V, ending on the sail curve.
	for side: float in [-1.0, 1.0]:
		var d := leg(side)
		var out := Vector2(-d.y, d.x) * side
		b.style = "arab"
		for i in n:
			var y0 := top * i / n
			var y1 := top * (i + 1) / n
			var l0 := LEG * f(y0)
			var l1 := LEG * f(y1)
			var th := 9.0
			var a0 := PackedVector2Array([Vector2(3, 0), d * l0, d * l0 - out * th, Vector2(14, 0)])
			var a1 := PackedVector2Array([Vector2(3, 0), d * l1, d * l1 - out * th, Vector2(14, 0)])
			b.wall("glass", Kit.xf(a0, 1, 0, APEX), y0, Kit.xf(a1, 1, 0, APEX), y1)
			# The end wall is a white cheek.
			var e0 := d * (l0 + 0.4)
			var e1 := d * (l1 + 0.4)
			b.flat("solid", at(e0, y0), at(e0 - out * 9.6, y0), at(e1 - out * 9.6, y1), at(e1, y1), Vector3(d.x, 0.2, d.y), WHITE)
		# Exoskeleton: a bow outside the curve, and giant diagonals across the flank.
		var bow := PackedVector3Array()
		var bn := b.pick(30, 12, 7)
		for i in bn + 1:
			var y := 286.0 * i / bn
			bow.append(at(d * (LEG * f(y) + 5.5) + out * 3.2, y))
		b.path(bow, 1.9, b.pick(10, 6, 4), WHITE)
		for i in b.pick(7, 7, 0):
			var y := 20.0 + 36.0 * i
			b.tube(at(d * LEG * f(y) + out * 1.0, y), at(d * (LEG * f(y) + 5.5) + out * 3.2, y), 0.8, 0.8, 6, WHITE)
		for q: Array in [[4.0, 0.98, 92.0, 0.03], [92.0, 0.98, 172.0, 0.05], [172.0, 0.96, 246.0, 0.08]]:
			var g0 := at(d * LEG * f(q[0]) * q[1] + out * 3.4, q[0])
			var g1 := at(d * LEG * q[3] + out * 3.4, q[2])
			b.tube(g0, g1, 1.7, 1.7, b.pick(8, 6, 4), WHITE)
			b.tube(at(d * LEG * f(q[2]) * q[1] + out * 3.4, q[2]), g1, 1.3, 1.3, b.pick(8, 6, 4), WHITE)
		if b.lod == 0:
			for i in range(1, 38):
				var y := 7.0 * i
				b.flat("solid", at(d * 4.0 + out * 0.5, y), at(d * LEG * f(y) + out * 0.5, y), at(d * LEG * f(y) + out * 0.5, y + 0.9), at(d * 4.0 + out * 0.5, y + 0.9), Vector3(out.x, 0, out.y), WHITE)
	# Fabric atrium wall: twelve stretched panels, bulging landward, washed in rich golden-base to sapphire-aqua uplight.
	b.rough = 0.72
	var rows: Array[PackedVector3Array] = []
	var uvs: Array[PackedVector2Array] = []
	var nx := b.pick(20, 10, 4)
	var ny := b.pick(72, 24, 8)
	for i in ny + 1:
		var y := 18.0 + (top - 18.0) * i / ny
		var row := PackedVector3Array()
		var uv := PackedVector2Array()
		var fy := f(y)
		var crease := absf(sin(PI * 12.0 * i / ny)) if b.lod == 0 else 0.6
		for j in nx + 1:
			var s := 2.0 * j / nx - 1.0
			var half := sin(HALF_ANGLE) * LEG * fy
			var x := cos(HALF_ANGLE) * LEG * fy - 1.0 + (1.0 - s * s) * (13.5 * fy + 1.6 * crease)
			row.append(at(Vector2(x, half * s * 0.97), y))
			uv.append(Vector2(half * s, y))
		rows.append(row)
		uvs.append(uv)
	# Layered architectural sail lighting: warm amber-champagne near base rising into luminous twilight aqua-white.
	var bands := 3
	for k in bands:
		var i0 := (ny * k) / bands
		var i1 := (ny * (k + 1)) / bands
		var sub_rows: Array[PackedVector3Array] = []
		var sub_uvs: Array[PackedVector2Array] = []
		for i in range(i0, i1 + 1):
			sub_rows.append(rows[i])
			sub_uvs.append(uvs[i])
		var sail_cols: Array[Color] = [Color(1.0, 0.88, 0.72, 0.42), Color(0.76, 0.88, 1.0, 0.36), Color(0.56, 0.76, 1.0, 0.34)]
		var sail_col: Color = sail_cols[k]
		b.grid("solid", sub_rows, sub_uvs, at(Vector2(0, 0), 130), sail_col, false, 140.0)
	if b.lod == 0:
		for i in range(6, 73, 6):
			b.path(rows[i], 0.38, 5, Color(1.0, 0.90, 0.72, 0.62))
	# Mast: a tapering spine on the sea side, with braces back to the wings.
	b.rough = 0.45
	var mast := at(Vector2(-1.0, 0), 0)
	b.tube(mast, mast + Vector3.UP * 250, 5.2, 4.2, b.pick(16, 8, 5), WHITE)
	b.tube(mast + Vector3.UP * 250, mast + Vector3.UP * 296, 3.4, 1.8, b.pick(14, 8, 4), WHITE)
	b.tube(mast + Vector3.UP * 296, mast + Vector3.UP * 321, 1.4, 0.3, b.pick(10, 6, 3), WHITE)
	b.beacon(mast + Vector3.UP * 321, 2.0)
	# Curved crown members from the bows up to the mast, warmly illuminated.
	for side: float in [-1.0, 1.0]:
		var d := leg(side)
		b.tube(at(d * (LEG * f(270) + 5.0), 268), mast + Vector3.UP * 306, 1.7, 0.9, b.pick(8, 5, 3), Color(1.0, 0.90, 0.72, 0.66))
	b.glow(mast + Vector3.UP * 296, 2.8, Color(1.0, 0.86, 0.62))
	if b.lod == 2:
		b.box(at(Vector2(LEG * f(212) + 9.0, 0), 211), Vector3(11, 1.2, 11), WHITE)
		b.box(at(Vector2(-7.0, 0), 203), Vector3(7, 4, 30), WHITE)
		return
	# Helipad on the landward side of the top, propped off the wings.
	var hp := Vector2(LEG * f(212) * 0.92 + 12.0, 0)
	var disc := Kit.ellipse(12.4, 12.4, b.pick(36, 16, 8), APEX + hp)
	b.wall("solid", Kit.xf(disc, 0.72, 0, (APEX + hp) * 0.28), 208.6, disc, 211.2, WHITE)
	b.prism("solid", disc, 211.2, 212.0, WHITE, Color(0.20, 0.38, 0.30, 0.06))
	b.cap(Kit.xf(disc, 0.72, 0, (APEX + hp) * 0.28), 208.6, WHITE, false)
	var o := Kit.ellipse(8.2, 8.2, 28, APEX + hp)
	var i8 := Kit.ellipse(7.5, 7.5, 28, APEX + hp)
	b._ledge(i8, o, 212.06, Vector3.UP, Color(0.95, 0.95, 0.9, 0.2))
	for h: Array in [[-1.6, 0.0, 0.35, 2.4], [1.6, 0.0, 0.35, 2.4], [0.0, 0.0, 1.6, 0.35]]:
		b.box(at(hp + Vector2(h[0], h[1]), 212.05), Vector3(h[2], 0.04, h[3]), Color(0.95, 0.95, 0.9, 0.2))
	for side: float in [-1.0, 1.0]:
		for q: float in [-6.0, 6.0]:
			b.tube(at(leg(side) * (LEG * f(186) - 2.0), 186), at(hp + Vector2(q, side * 7.0), 209), 0.55, 0.55, 6, WHITE)
	if b.lod == 0:
		for i in 16:
			var a := TAU * i / 16.0
			b.glow(at(hp + Vector2(cos(a), sin(a)) * 12.3, 212.4), 0.25, Color(0.4, 1.0, 0.6))
	# Sky restaurant: a long pod across the mast, 27 m out on each side.
	var pod := Kit.round_rect(6.5, 30.0, 6.0, b.pick(6, 3, 1), APEX + Vector2(-5.0, 0))
	var small := Kit.round_rect(4.5, 26.0, 4.0, b.pick(6, 3, 1), APEX + Vector2(-4.0, 0))
	b.wall("solid", small, 196.5, pod, 200.0, WHITE)
	b.cap(small, 196.5, WHITE, false)
	b.style = "clear"
	b.up_base = -1000.0
	b.wall("glass", pod, 200.0, pod, 205.0)
	b.wall("solid", pod, 205.0, small, 207.5, WHITE)
	b.cap(small, 207.5, WHITE)
	# Island: a rounded triangle with a stepped breakwater, and the bridge to the shore.
	b.rough = 0.9
	var isl := PackedVector2Array()
	for i in 36:
		var a := TAU * i / 36.0
		var r := 82.0 + 14.0 * cos(3.0 * a)
		isl.append(Vector2(cos(a), sin(a)) * r + Vector2(-6, 0))
	b.wall("solid", Kit.grow(isl, 6.0), -9.0, isl, -0.6, Color(0.62, 0.58, 0.52, 0.02), 60.0)
	b.cap(isl, -0.6, Color(0.70, 0.64, 0.55, 0.03))
	b.box(Vector3(96 + 95, -1.0, 0), Vector3(108, 0.7, 5.0), Color(0.72, 0.68, 0.62, 0.05))
	if b.lod == 0:
		for i in 10:
			b.box(Vector3(100 + i * 21.0, -5.0, 0), Vector3(0.9, 3.6, 3.6), Color(0.7, 0.66, 0.6, 0.0))
			for z: float in [-5.0, 5.0]:
				b.glow(Vector3(95 + i * 21.0, 2.5, z), 0.3, Color(1.0, 0.8, 0.5))
		b.style = "clear"
		b.prism("glass", Kit.round_rect(16, 26, 8, 5, Vector2(42, -2)), 0.0, 14.0, Color(0, 0, 0, 0), Color(0.8, 0.8, 0.78, 0.05))
