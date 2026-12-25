class_name AlpsParts
## Swiss Alps (Furka Pass) highway architecture built per road chunk on worker threads:
## - Low Swiss granite curb walls + white stone bollards with subtle cat's-eye reflectors
## - Dramatic open-sided colonnaded stone/concrete avalanche galleries with warm 2000 K sodium lights
## - Classic Swiss granite stone-arch mountain bridges spanning alpine torrent gorges

const GRANITE := Color(0.46, 0.47, 0.50, 0.85)
const GRANITE_DARK := Color(0.32, 0.33, 0.36, 0.90)
const CONCRETE := Color(0.58, 0.57, 0.55, 0.80)
const BOLLARD := Color(0.84, 0.85, 0.86, 0.72)
const SNOW_CAP := Color(0.88, 0.91, 0.96, 0.55)
const POLE_ORANGE := Color(0.88, 0.34, 0.12, 0.65)
const SODIUM_GLOW := Color(1.0, 0.58, 0.20, 1.35)
const SODIUM_LIGHT := Color(1.0, 0.62, 0.24)
const CAT_AMBER := Color(1.0, 0.52, 0.12, 0.85)
const CAT_WHITE := Color(0.95, 0.96, 1.0, 0.80)

## Worker thread: strips generic RouteRoad steel/neon rails and builds authentic Swiss Alpine structures.
static func dress(d: RouteData, k: RouteRoad.Chunk, mats: Dictionary) -> RouteRoad.Chunk:
	var a := k.id * RouteRoad.LEN
	var b := mini(a + RouteRoad.LEN, d.count - 1)
	# Strip default RouteRoad concrete/glow surfaces (steel W-beams, teal/pink neon) while keeping pavement & gravel shoulders.
	for mesh: ArrayMesh in [k.near, k.far]:
		for i in range(mesh.get_surface_count() - 1, -1, -1):
			var m := mesh.surface_get_material(i)
			if m == mats.concrete or m == mats.glow:
				mesh.surface_remove(i)
	k.lamps.clear()
	k.lamp_colors.clear()
	k.signs.clear()

	var solid := RouteMesh.new()
	var far_solid := RouteMesh.new()
	var glow := RouteMesh.new()

	_bollards(d, k, a, b, solid, glow)
	for g: Dictionary in d.meta.get("galleries", []):
		if int(g.a) < b and int(g.b) > a:
			_gallery(d, k, g, a, b, solid, far_solid, glow)
	for br: Dictionary in d.meta.get("spans", []):
		if int(br.a) < b and int(br.b) > a:
			_stone_bridge(d, k, br, a, b, solid, far_solid, glow)
	_signs_and_lamps(d, k, a, b, solid, glow)
	if a == 0:
		_alpine_circle(d, k, d.meta.pads[0], 0, -1.0, solid, glow)
	if b == d.count - 1:
		_alpine_circle(d, k, d.meta.pads[1], b, 1.0, solid, glow)

	solid.add_to(k.near, mats.concrete)
	glow.add_to(k.near, mats.glow)
	far_solid.add_to(k.far, mats.concrete)
	return k

static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z).normalized()

## Low Swiss granite parapet curb + iconic stout white stone bollards (hop-safe height!).
static func _bollards(d: RouteData, k: RouteRoad.Chunk, a: int, b: int, solid: RouteMesh, glow: RouteMesh) -> void:
	for side: int in [-1, 1]:
		var bit := 1 if side < 0 else 2
		for i in range(a, b):
			if d.flags[i] & 12 != 0:     # skip bridges (4) and galleries (8)
				continue
			var on := d.flags[i] & bit != 0
			var r0 := d.right(i)
			var flat0 := _flat(r0)
			var f0 := _flat(d.tangent(i))
			var p0 := d.rel(i, k.ox, k.oz) + r0 * side * (d.half + d.shoulder(i, side) - 0.15)
			if on and d.flags[i + 1] & bit != 0 and d.flags[i + 1] & 12 == 0:
				var r1 := d.right(i + 1)
				var flat1 := _flat(r1)
				var p1 := d.rel(i + 1, k.ox, k.oz) + r1 * side * (d.half + d.shoulder(i + 1, side) - 0.15)
				# Low granite curb wall (0.34 m tall, grounded deep -0.65 m into the embankment)
				var ra := [p0 - flat0 * 0.22 - Vector3.UP * 0.65, p0 + flat0 * 0.22 - Vector3.UP * 0.65, p0 + flat0 * 0.20 + Vector3.UP * 0.34, p0 - flat0 * 0.20 + Vector3.UP * 0.34]
				var rb := [p1 - flat1 * 0.22 - Vector3.UP * 0.65, p1 + flat1 * 0.22 - Vector3.UP * 0.65, p1 + flat1 * 0.20 + Vector3.UP * 0.34, p1 - flat1 * 0.20 + Vector3.UP * 0.34]
				solid.hull(ra, rb, GRANITE, false)
				# Low hop-safe collision barrier
				RouteRoad.wall(k, p0, p1, -0.4, 0.55)
				# Iconic Swiss Furka Pass stone bollards every 2 stations (6 m)
				if i % 2 == 0:
					var bp := p0 + flat0 * side * 0.04
					solid.post(bp - Vector3.UP * 0.4, 0.72, flat0 * 0.15, f0 * 0.14, GRANITE_DARK)
					solid.post(bp + Vector3.UP * 0.32, 0.40, flat0 * 0.135, f0 * 0.125, BOLLARD)
					solid.post(bp + Vector3.UP * 0.72, 0.07, flat0 * 0.11, f0 * 0.10, GRANITE)
					if i % 4 == 0:
						glow.post(bp + Vector3.UP * 0.56 - flat0 * side * 0.14, 0.10, flat0 * 0.02, f0 * 0.05, CAT_WHITE if side > 0 else CAT_AMBER)
			elif not on and i % 10 == 0 and i > 14 and i < d.count - 14:
				# High-altitude Swiss orange-tipped snow guide poles along open shoulders
				var sp := p0 + flat0 * side * 0.22
				solid.post(sp - Vector3.UP * 0.25, 1.55, flat0 * 0.035, f0 * 0.035, BOLLARD)
				solid.post(sp + Vector3.UP * 1.30, 0.42, flat0 * 0.038, f0 * 0.038, POLE_ORANGE)
				glow.post(sp + Vector3.UP * 1.05 - flat0 * side * 0.04, 0.12, flat0 * 0.015, f0 * 0.035, CAT_WHITE if side > 0 else CAT_AMBER)

## Dramatic open-sided Swiss Alpine stone/concrete avalanche gallery (snow-shed) hugging the granite cliff!
static func _gallery(d: RouteData, k: RouteRoad.Chunk, g: Dictionary, a: int, b: int, solid: RouteMesh, far_solid: RouteMesh, glow: RouteMesh) -> void:
	var i0 := maxi(int(g.a), a)
	var i1 := mini(int(g.b), b)
	var cliff: float = float(g.cliff)       # -1 cliff on left, +1 cliff on right
	var view_side: float = -cliff           # open colonnade overlooks the alpine valley
	var c_off := d.half + 1.35              # cliff wall offset from centreline
	var v_off := d.half + 1.45              # valley colonnade offset from centreline
	var roof_c := 6.6                       # roof height on cliff side (slopes down over valley!)
	var roof_v := 5.3                       # roof height on valley side
	var roof_th := 0.85

	for i in range(i0, i1):
		var p0 := d.rel(i, k.ox, k.oz)
		var p1 := d.rel(i + 1, k.ox, k.oz)
		var r0 := _flat(d.right(i))
		var r1 := _flat(d.right(i + 1))
		var f0 := _flat(d.tangent(i))

		var c0 := p0 + r0 * cliff * c_off
		var c1 := p1 + r1 * cliff * c_off
		var v0 := p0 + r0 * view_side * v_off
		var v1 := p1 + r1 * view_side * v_off

		# Helper: always order hull ring left-to-right along r0 so normals face strictly outward for both cliff=-1 and cliff=+1!
		var h_ring := func(pL: Vector3, pR: Vector3, yL0: float, yR0: float, yR1: float, yL1: float) -> Array:
			return [pL + Vector3.UP * yL0, pR + Vector3.UP * yR0, pR + Vector3.UP * yR1, pL + Vector3.UP * yL1]

		# 1. Heavy granite/concrete cliffside retaining wall (back wall of snow-shed)
		var cw_a0 := c0 - r0 * 0.55
		var cw_b0 := c0 + r0 * 0.55
		var cw_a1 := c1 - r1 * 0.55
		var cw_b1 := c1 + r1 * 0.55
		var wa: Array = h_ring.call(cw_a0, cw_b0, -1.4, -1.4, roof_c + 0.5, roof_c + 0.5)
		var wb: Array = h_ring.call(cw_a1, cw_b1, -1.4, -1.4, roof_c + 0.5, roof_c + 0.5)
		solid.hull(wa, wb, GRANITE_DARK, i == int(g.a) or i == int(g.b) - 1)
		far_solid.hull(wa, wb, GRANITE_DARK, false)
		RouteRoad.wall(k, c0 - r0 * cliff * 0.55, c1 - r1 * cliff * 0.55, -0.5, 5.5)

		# 2. Sloped reinforced concrete avalanche roof slab (extends into cliff and cantilevers over valley!)
		var rc0 := c0 + r0 * cliff * 3.8
		var rc1 := c1 + r1 * cliff * 3.8
		var rv0 := v0 + r0 * view_side * 1.75
		var rv1 := v1 + r1 * view_side * 1.75
		var left_is_cliff := cliff < 0.0
		var rL0 := rc0 if left_is_cliff else rv0
		var rR0 := rv0 if left_is_cliff else rc0
		var rL1 := rc1 if left_is_cliff else rv1
		var rR1 := rv1 if left_is_cliff else rc1
		var yL_bot := roof_c + 0.2 if left_is_cliff else roof_v
		var yR_bot := roof_v if left_is_cliff else roof_c + 0.2
		var yL_top := roof_c + roof_th + 0.75 if left_is_cliff else roof_v + roof_th
		var yR_top := roof_v + roof_th if left_is_cliff else roof_c + roof_th + 0.75
		var ra: Array = h_ring.call(rL0, rR0, yL_bot, yR_bot, yR_top, yL_top)
		var rb: Array = h_ring.call(rL1, rR1, yL_bot, yR_bot, yR_top, yL_top)
		solid.hull(ra, rb, CONCRETE, i == int(g.a) or i == int(g.b) - 1)
		far_solid.hull(ra, rb, CONCRETE, false)

		# Snow-drift blanket atop the avalanche roof (catches golden alpenglow!)
		var syL_top := roof_c + roof_th + 1.35 if left_is_cliff else roof_v + roof_th + 0.34
		var syR_top := roof_v + roof_th + 0.34 if left_is_cliff else roof_c + roof_th + 1.35
		var sa: Array = h_ring.call(rL0, rR0, yL_top - 0.03, yR_top - 0.03, syR_top, syL_top)
		var sb: Array = h_ring.call(rL1, rR1, yL_top - 0.03, yR_top - 0.03, syR_top, syL_top)
		solid.hull(sa, sb, SNOW_CAP, i == int(g.a) or i == int(g.b) - 1)
		far_solid.hull(sa, sb, SNOW_CAP, false)

		# 3. Valley-side low granite parapet curb + edge girder beam at top of colonnade
		var pa: Array = h_ring.call(v0 - r0 * 0.34, v0 + r0 * 0.34, -1.8, -1.8, 0.85, 0.85)
		var pb: Array = h_ring.call(v1 - r1 * 0.34, v1 + r1 * 0.34, -1.8, -1.8, 0.85, 0.85)
		solid.hull(pa, pb, GRANITE, i == int(g.a) or i == int(g.b) - 1)
		far_solid.hull(pa, pb, GRANITE, false)
		RouteRoad.wall(k, v0 - r0 * view_side * 0.34, v1 - r1 * view_side * 0.34, -0.5, 1.2)

		# Longitudinal concrete fascia beam along top of valley colonnade
		var ba: Array = h_ring.call(v0 - r0 * 0.38, v0 + r0 * 0.38, roof_v - 0.55, roof_v - 0.55, roof_v + 0.15, roof_v + 0.15)
		var bb: Array = h_ring.call(v1 - r1 * 0.38, v1 + r1 * 0.38, roof_v - 0.55, roof_v - 0.55, roof_v + 0.15, roof_v + 0.15)
		solid.hull(ba, bb, CONCRETE, false)

		# 4. Rhythmic open-sided colonnade piers every 3 stations (9 m) + transverse ceiling ribs
		if (i - int(g.a)) % 3 == 0 or i == int(g.b) - 1:
			# Thick stone/concrete column with capital haunch
			solid.post(v0 - Vector3.UP * 0.4, roof_v + 0.1, r0 * 0.34, f0 * 0.48, CONCRETE)
			solid.post(v0 + Vector3.UP * (roof_v - 0.95), 0.55, r0 * 0.40, f0 * 0.72, GRANITE)
			far_solid.post(v0 - Vector3.UP * 0.4, roof_v + 0.1, r0 * 0.36, f0 * 0.50, CONCRETE)
			# Overhead transverse concrete rib across the ceiling
			var rib_c := c0 + Vector3.UP * (roof_c - 0.15)
			var rib_v := v0 + Vector3.UP * (roof_v - 0.25)
			solid.beam(rib_c, rib_v, f0 * 0.24, Vector3.UP * 0.28, GRANITE_DARK, false)

		# 5. Warm 2000 K sodium gallery lights mounted along the inner soffit every 4 stations (12 m)
		if (i - int(g.a)) % 4 == 2:
			var lp := p0 + r0 * cliff * (d.half * 0.35) + Vector3.UP * ((roof_c + roof_v) * 0.5 + 0.18)
			solid.post(lp, 0.14, r0 * 0.24, f0 * 0.58, GRANITE_DARK)
			glow.beam(lp - f0 * 0.48 - Vector3.UP * 0.03, lp + f0 * 0.48 - Vector3.UP * 0.03, r0 * 0.16, Vector3.UP * 0.04, SODIUM_GLOW, false)
			# Register real SpotLight3D pool inside gallery (lit automatically at dusk/night by RouteWorld!)
			k.lamps.append(Transform3D(Basis.IDENTITY, lp - Vector3.UP * 0.25))
			k.lamp_colors.append(SODIUM_LIGHT)

## Classic Swiss granite stone-arch mountain bridge spanning alpine torrent gorges.
static func _stone_bridge(d: RouteData, k: RouteRoad.Chunk, br: Dictionary, a: int, b: int, solid: RouteMesh, far_solid: RouteMesh, glow: RouteMesh) -> void:
	var first := int(br.a)
	var last := int(br.b)
	var i0 := maxi(first, a)
	var i1 := mini(last, b)
	var hw := d.half + 0.65
	var ground: Array = br.ground
	var span := maxf(float(last - first), 4.0)
	var mid := 0.5 * (first + last)

	for i in range(i0, i1):
		var p0 := d.rel(i, k.ox, k.oz)
		var p1 := d.rel(i + 1, k.ox, k.oz)
		var r0 := d.right(i)
		var r1 := d.right(i + 1)
		var flat0 := _flat(r0)
		var flat1 := _flat(r1)
		var f0 := _flat(d.tangent(i))

		# Granite arch spandrel & deck slab: parabolic underside vault curving down toward abutments!
		var u0 := clampf((float(i) - mid) / (span * 0.5), -1.0, 1.0)
		var u1 := clampf((float(i + 1) - mid) / (span * 0.5), -1.0, 1.0)
		var deep: float = clampf(float(br.get("deep", 9.0)), 4.5, 18.0)
		var arch_d0 := 0.95 + (deep * 0.62) * (u0 * u0)
		var arch_d1 := 0.95 + (deep * 0.62) * (u1 * u1)

		var da := [p0 - flat0 * hw - Vector3.UP * arch_d0, p0 + flat0 * hw - Vector3.UP * arch_d0, p0 + flat0 * hw - Vector3.UP * 0.04, p0 - flat0 * hw - Vector3.UP * 0.04]
		var db := [p1 - flat1 * hw - Vector3.UP * arch_d1, p1 + flat1 * hw - Vector3.UP * arch_d1, p1 + flat1 * hw - Vector3.UP * 0.04, p1 - flat1 * hw - Vector3.UP * 0.04]
		solid.hull(da, db, GRANITE, i == first or i == last - 1)
		far_solid.hull(da, db, GRANITE, false)

		# Heavy stone parapet walls with coping stones on both sides
		for side: float in [-1.0, 1.0]:
			var s0 := p0 + r0 * side * hw
			var s1 := p1 + r1 * side * hw
			var pa := [s0 - flat0 * 0.24 - Vector3.UP * 0.4, s0 + flat0 * 0.24 - Vector3.UP * 0.4, s0 + flat0 * 0.24 + Vector3.UP * 0.88, s0 - flat0 * 0.24 + Vector3.UP * 0.88]
			var pb := [s1 - flat1 * 0.24 - Vector3.UP * 0.4, s1 + flat1 * 0.24 - Vector3.UP * 0.4, s1 + flat1 * 0.24 + Vector3.UP * 0.88, s1 - flat1 * 0.24 + Vector3.UP * 0.88]
			solid.hull(pa, pb, GRANITE_DARK, i == first or i == last - 1)
			far_solid.hull(pa, pb, GRANITE_DARK, false)
			# Lighter granite coping cap
			var ca := [s0 - flat0 * 0.28 + Vector3.UP * 0.88, s0 + flat0 * 0.28 + Vector3.UP * 0.88, s0 + flat0 * 0.28 + Vector3.UP * 1.00, s0 - flat0 * 0.28 + Vector3.UP * 1.00]
			var cb := [s1 - flat1 * 0.28 + Vector3.UP * 0.88, s1 + flat1 * 0.28 + Vector3.UP * 0.88, s1 + flat1 * 0.28 + Vector3.UP * 1.00, s1 - flat1 * 0.28 + Vector3.UP * 1.00]
			solid.hull(ca, cb, BOLLARD, false)
			RouteRoad.wall(k, s0 - flat0 * side * 0.24, s1 - flat1 * side * 0.24, -0.3, 1.05)
			if i % 4 == 0:
				glow.post(s0 + Vector3.UP * 0.72 - flat0 * side * 0.26, 0.09, flat0 * 0.02, f0 * 0.05, CAT_AMBER)

		# Heavy stone abutments at both ends grounded deep into the gorge walls
		if i == first or i == last - 1:
			var gy: float = ground[clampi(i - first, 0, ground.size() - 1)]
			var bot := minf(gy - 8.0, p0.y - arch_d0 - 4.0)
			solid.post(Vector3(p0.x, bot, p0.z), p0.y - 0.1 - bot, flat0 * (hw + 0.35), f0 * 2.2, GRANITE_DARK)
			far_solid.post(Vector3(p0.x, bot, p0.z), p0.y - 0.1 - bot, flat0 * (hw + 0.35), f0 * 2.2, GRANITE_DARK)

static func _signs_and_lamps(d: RouteData, k: RouteRoad.Chunk, a: int, b: int, solid: RouteMesh, glow: RouteMesh) -> void:
	for s: Dictionary in d.meta.get("signs", []):
		var i := int(s.i)
		if i >= a and i < b:
			var r := d.right(i)
			var side := int(s.side)
			var flat := _flat(r) * side
			var pos := d.rel(i, k.ox, k.oz) + r * side * (d.half + d.shoulder(i, side) + 1.0)
			k.signs.append([Transform3D(Basis(-flat, Vector3.UP, (-flat).cross(Vector3.UP)), pos), s])
			# Warm Swiss pass lantern beside the pull-out sign
			var lpos := pos + _flat(d.tangent(i)) * 4.5
			_alpine_lamp(k, solid, glow, lpos, -flat, _flat(d.tangent(i)))

static func _alpine_lamp(k: RouteRoad.Chunk, solid: RouteMesh, glow: RouteMesh, base: Vector3, inward: Vector3, f: Vector3) -> void:
	var dark := Color(0.10, 0.11, 0.13, 0.6)
	solid.post(base - Vector3.UP * 2.0, 8.2, inward * 0.07, f * 0.07, dark)
	var top := base + Vector3.UP * 6.15
	solid.beam(top, top + inward * 1.8 + Vector3.UP * 0.25, f * 0.05, Vector3.UP * 0.05, dark)
	var head := top + inward * 1.8 + Vector3.UP * 0.22
	solid.beam(head - inward * 0.38, head + inward * 0.38, f * 0.14, Vector3.UP * 0.06, dark)
	glow.beam(head - inward * 0.30 - Vector3.UP * 0.06, head + inward * 0.30 - Vector3.UP * 0.06, f * 0.10, Vector3.UP * 0.02, SODIUM_GLOW)
	k.lamps.append(Transform3D(Basis.IDENTITY, head - Vector3.UP * 0.2))
	k.lamp_colors.append(SODIUM_LIGHT)

static func _alpine_circle(d: RouteData, k: RouteRoad.Chunk, pad: Dictionary, i: int, sgn: float, solid: RouteMesh, glow: RouteMesh) -> void:
	var c := Vector3(pad.x - k.ox, pad.y, pad.z - k.oz)
	var f := _flat(d.tangent(i) * sgn)
	var r := f.cross(Vector3.UP)
	var rad: float = pad.r
	var up := Vector3.UP
	# Granite stone curb around central island + stone cairn monument (no neon hoop!)
	for q in 24:
		var a0 := TAU * q / 24.0
		var a1 := TAU * (q + 1) / 24.0
		var k0 := c + (-f * cos(a0) + r * sin(a0)) * 8.05
		var k1 := c + (-f * cos(a1) + r * sin(a1)) * 8.05
		solid.quad(k0 + up * 0.24, k1 + up * 0.24, k1 - up * 0.2, k0 - up * 0.2, GRANITE)
	# Subtle warm sodium lamps around the turnaround
	for q in 3:
		var ang := PI * (0.5 + 0.5 * q)
		var e := c + (-f * cos(ang) + r * sin(ang)) * (rad + 2.0)
		var inward := (c - e).normalized()
		_alpine_lamp(k, solid, glow, e, inward, inward.cross(up))
