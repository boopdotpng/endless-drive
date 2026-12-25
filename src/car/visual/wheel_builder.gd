extends RefCounted
## Wheel and caliper meshes. The outer face points to +X; left wheels turn half a circle.
const Kit := preload("res://src/car/visual/mesh_kit.gd")
const STYLES: Array[String] = ["Five", "Split ten", "Lattice", "Deep eight", "Six", "Turbine", "Steelie"]

static func lathe(k: Kit, prof: PackedVector2Array, n: int, flat := false) -> void:
	var pts := PackedVector3Array()
	var nrm := PackedVector3Array()
	var tris := PackedInt32Array()
	# Profile: x along the axle, y radius, walked from the outer face towards -x over the outside.
	for i in prof.size() - 1:
		var d := (prof[i + 1] - prof[i]).normalized()
		var na := Vector2(d.y, -d.x)
		var nb := na
		if not flat:
			if i > 0:
				var e := (prof[i] - prof[i - 1]).normalized()
				if e.dot(d) > 0.5:
					na = (na + Vector2(e.y, -e.x)).normalized()
			if i < prof.size() - 2:
				var e := (prof[i + 2] - prof[i + 1]).normalized()
				if e.dot(d) > 0.5:
					nb = (nb + Vector2(e.y, -e.x)).normalized()
		var base := pts.size()
		for j in n + 1:
			var a := TAU * j / n
			var c := cos(a)
			var s := sin(a)
			pts.append(Vector3(prof[i].x, prof[i].y * c, prof[i].y * s))
			nrm.append(Vector3(na.x, na.y * c, na.y * s))
			pts.append(Vector3(prof[i + 1].x, prof[i + 1].y * c, prof[i + 1].y * s))
			nrm.append(Vector3(nb.x, nb.y * c, nb.y * s))
			if j < n:
				var q := base + j * 2
				tris.append_array([q, q + 1, q + 3, q, q + 3, q + 2])
	k.soup(Kit.TRIM, pts, nrm, tris, false)

static func spoke(k: Kit, a0: float, a1: float, r0: float, r1: float, w0: float, w1: float, x0: float, x1: float, depth := 0.035) -> void:
	var pts := PackedVector3Array()
	var nrm := PackedVector3Array()
	var tris := PackedInt32Array()
	var n := 6
	for face in 3:
		var base := pts.size()
		for i in n + 1:
			var f := float(i) / n
			var a := lerpf(a0, a1, f)
			var r := lerpf(r0, r1, f)
			var w := lerpf(w0, w1, f) + 0.006 * pow(2.0 * f - 1.0, 4.0)
			var x := lerpf(x0, x1, f) + 0.012 * sin(f * PI)
			var rad := Vector3(0, cos(a), sin(a))
			var tan := Vector3(0, -sin(a), cos(a))
			var c := rad * r + Vector3(x, 0, 0)
			var s := 1.0 if face < 2 else -1.0
			var p0 := c - tan * w * 0.8 if face == 0 else c + tan * w * 0.8 * s
			var p1 := c + tan * w * 0.8 if face == 0 else c + tan * w * s - Vector3(depth, 0, 0)
			var nn := Vector3(1, 0, 0) - rad * (x1 - x0) / maxf(r1 - r0, 0.01) if face == 0 else tan * s + Vector3(0.25, 0, 0)
			pts.append(p0)
			pts.append(p1)
			nrm.append(nn.normalized())
			nrm.append(nn.normalized())
			if i < n:
				var q := base + i * 2
				tris.append_array([q, q + 1, q + 3, q, q + 3, q + 2])
	k.soup(Kit.TRIM, pts, nrm, tris, false)

static func build(style: int, radius: float, width: float, rim: Color) -> Kit:
	var k := Kit.new()
	var h := width * 0.5
	var rr := radius * (0.735 if style != 6 else 0.62)
	k.style(Color(0.014, 0.014, 0.015), 0.82)
	lathe(k, PackedVector2Array([Vector2(h - 0.022, rr - 0.004), Vector2(h - 0.004, rr + 0.012), Vector2(h + 0.003, lerpf(rr, radius, 0.45)), Vector2(h - 0.004, radius - 0.022), Vector2(h - 0.014, radius - 0.007), Vector2(h - 0.03, radius)]), 48)
	lathe(k, PackedVector2Array([Vector2(-h + 0.03, radius), Vector2(-h + 0.014, radius - 0.007), Vector2(-h + 0.004, radius - 0.022), Vector2(-h - 0.003, lerpf(rr, radius, 0.45)), Vector2(-h + 0.022, rr - 0.01)]), 40)
	var tread := PackedVector2Array([Vector2(h - 0.03, radius)])
	for i in 3:
		var x := lerpf(h - 0.03, -h + 0.03, (i + 1) / 4.0)
		tread.append_array([Vector2(x + 0.006, radius), Vector2(x + 0.005, radius - 0.007), Vector2(x - 0.005, radius - 0.007), Vector2(x - 0.006, radius)])
	tread.append(Vector2(-h + 0.03, radius))
	lathe(k, tread, 48, true)
	if style == 6:
		_steelie(k, h, rr, rim)
		return k
	# Rim barrel and lip.
	var bright := Color(minf(rim.r * 1.25 + 0.08, 0.9), minf(rim.g * 1.25 + 0.08, 0.9), minf(rim.b * 1.25 + 0.08, 0.9))
	k.style(bright, 0.16, 1.0)
	lathe(k, PackedVector2Array([Vector2(h - 0.045, rr - 0.030), Vector2(h - 0.016, rr - 0.014), Vector2(h - 0.008, rr - 0.004), Vector2(h - 0.012, rr + 0.007), Vector2(h - 0.024, rr + 0.006)]), 48)
	k.style(rim * 0.45, 0.4, 0.9)
	lathe(k, PackedVector2Array([Vector2(-h + 0.01, rr - 0.012), Vector2(h - 0.045, rr - 0.030)]), 40)
	k.style(Color(0.01, 0.01, 0.01), 0.9)
	lathe(k, PackedVector2Array([Vector2(-h + 0.035, 0.0), Vector2(-h + 0.035, rr - 0.012)]), 24)
	# Brake disc with hat.
	k.style(Color(0.32, 0.32, 0.33), 0.32, 1.0)
	var dx := -0.012
	lathe(k, PackedVector2Array([Vector2(dx, rr * 0.45), Vector2(dx, rr * 0.80)]), 40)
	k.style(Color(0.12, 0.12, 0.125), 0.5, 0.9)
	lathe(k, PackedVector2Array([Vector2(dx, rr * 0.80), Vector2(dx - 0.024, rr * 0.80)]), 32)
	k.style(Color(0.05, 0.05, 0.05), 0.6, 0.6)
	lathe(k, PackedVector2Array([Vector2(dx + 0.022, 0.0), Vector2(dx + 0.022, rr * 0.42), Vector2(dx, rr * 0.45)]), 24)
	for i in 20:
		var a := i * TAU / 20.0
		var r := rr * (0.55 if i % 2 == 0 else 0.69)
		k.box(Kit.TRIM, Vector3(dx, cos(a) * r, sin(a) * r), Vector3(0.001, 0.005, 0.005))
	# Spokes.
	k.style(rim, 0.24, 0.95)
	var tip := rr - 0.022
	var face := h - 0.034
	var r0 := 0.045
	match style:
		0:
			for i in 5:
				var a := i * TAU / 5.0
				spoke(k, a, a, r0, tip, 0.030, 0.024, face - 0.022, face)
		1:
			for i in 10:
				var a := i * TAU / 10.0
				spoke(k, a, a - 0.10, r0, tip, 0.013, 0.008, face - 0.03, face, 0.03)
				spoke(k, a, a + 0.10, r0, tip, 0.013, 0.008, face - 0.03, face, 0.03)
		2:
			for i in 14:
				var a := i * TAU / 14.0
				spoke(k, a, a + 0.42, r0 + 0.01, tip, 0.0075, 0.006, face - 0.032, face - 0.004, 0.022)
				spoke(k, a, a - 0.42, r0 + 0.01, tip, 0.0075, 0.006, face - 0.034, face - 0.006, 0.022)
		3:
			for i in 8:
				var a := i * TAU / 8.0
				spoke(k, a, a, r0, tip - 0.006, 0.020, 0.015, face - 0.045, face - 0.040, 0.03)
		4:
			for i in 6:
				var a := i * TAU / 6.0
				spoke(k, a, a - 0.07, r0, tip, 0.020, 0.011, face - 0.026, face)
				spoke(k, a, a + 0.07, r0, tip, 0.020, 0.011, face - 0.026, face)
		_:
			for i in 18:
				var a := i * TAU / 18.0
				spoke(k, a, a + 0.24, r0 + 0.02, tip, 0.012, 0.022, face - 0.012, face - 0.004, 0.02)
			k.style(rim * 0.7, 0.3, 0.95)
			lathe(k, PackedVector2Array([Vector2(face - 0.004, 0.085), Vector2(face - 0.022, 0.13)]), 30)
			k.style(rim, 0.24, 0.95)
	# Hub and nuts.
	var hx := face - (0.045 if style == 3 else 0.022)
	lathe(k, PackedVector2Array([Vector2(hx + 0.010, 0.030), Vector2(hx + 0.010, 0.050), Vector2(hx + 0.004, 0.058), Vector2(hx - 0.02, 0.062)]), 24)
	k.style(Color(0.02, 0.02, 0.022), 0.3, 0.3)
	lathe(k, PackedVector2Array([Vector2(hx + 0.017, 0.0), Vector2(hx + 0.016, 0.025), Vector2(hx + 0.010, 0.030)]), 20)
	k.style(Color(0.2, 0.2, 0.21), 0.3, 1.0)
	for i in 5:
		var a := i * TAU / 5.0 + TAU / 10.0
		k.box(Kit.TRIM, Vector3(hx + 0.010, cos(a) * 0.043, sin(a) * 0.043), Vector3(0.006, 0.006, 0.006), false, Basis(Vector3.RIGHT, a))
	return k

## Pressed steel wheel: round holes, trim ring, small bright hubcap.
static func _steelie(k: Kit, h: float, rr: float, rim: Color) -> void:
	k.style(Color(0.7, 0.7, 0.7), 0.15, 1.0)
	lathe(k, PackedVector2Array([Vector2(h - 0.032, rr - 0.028), Vector2(h - 0.014, rr - 0.010), Vector2(h - 0.010, rr), Vector2(h - 0.02, rr + 0.008)]), 48)
	k.style(rim, 0.42, 0.55)
	lathe(k, PackedVector2Array([Vector2(h - 0.030, 0.05), Vector2(h - 0.034, 0.075), Vector2(h - 0.052, rr * 0.62), Vector2(h - 0.050, rr * 0.80), Vector2(h - 0.032, rr - 0.028)]), 48)
	k.style(Color(0.004, 0.004, 0.004), 0.95)
	for i in 10:
		var a := i * TAU / 10.0
		var c := Vector3(h - 0.0475, cos(a) * rr * 0.72, sin(a) * rr * 0.72)
		var pts := PackedVector3Array([c])
		var nn := PackedVector3Array([Vector3.RIGHT])
		var tt := PackedInt32Array()
		for j in 10:
			var q := j * TAU / 10.0
			pts.append(c + Vector3(0, cos(q), sin(q)) * 0.0135)
			nn.append(Vector3.RIGHT)
			tt.append_array([0, 1 + j, 1 + (j + 1) % 10])
		k.soup(Kit.TRIM, pts, nn, tt, false)
	k.style(Color(0.78, 0.78, 0.79), 0.10, 1.0)
	lathe(k, PackedVector2Array([Vector2(h - 0.006, 0.0), Vector2(h - 0.008, 0.025), Vector2(h - 0.014, 0.045), Vector2(h - 0.024, 0.058), Vector2(h - 0.034, 0.062)]), 28)
	k.style(Color(0.01, 0.01, 0.01), 0.9)
	lathe(k, PackedVector2Array([Vector2(-h + 0.035, 0.0), Vector2(-h + 0.035, rr - 0.012)]), 24)

static func caliper(radius: float, c: Color) -> Kit:
	var k := Kit.new()
	var rr := radius * 0.735
	k.style(c, 0.35, 0.1)
	var path := PackedVector3Array()
	for i in 7:
		var a := lerpf(-0.42, 0.42, i / 6.0)
		path.append(Vector3(0.0, sin(a) * rr * 0.68, cos(a) * rr * 0.68))
	k.sweep(Kit.TRIM, path, PackedVector2Array([Vector2(-0.03, -0.028), Vector2(0.03, -0.028), Vector2(0.036, -0.02), Vector2(0.036, 0.024), Vector2(0.028, 0.032), Vector2(-0.028, 0.032), Vector2(-0.036, 0.024), Vector2(-0.036, -0.02)]), Vector3.RIGHT)
	return k
