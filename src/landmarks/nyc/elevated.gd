extends RefCounted
## Elevated railway over the uptown avenues, in 15.24 m modules laid along -Z. Track level is y = 7.6 at the module's origin.
## Columns run 14 m below y = 0 so that a level track can cross a dip. Columns stand 6.4 m either side of the axis.
const M := preload("res://src/landmarks/nyc/lm_mesh.gd")
const SPAN := 15.24
const PARTS := {"el_span": 15.24, "el_station": 15.24, "el_train": 15.6, "el_arch": 54.0}
const GREEN := Color(0.20, 0.27, 0.23)
const WARM := Color(1.0, 0.60, 0.27)

static func part(m: M, id: String) -> void:
	m.tint = GREEN
	match id:
		"el_span": _span(m, true)
		"el_station": _station(m)
		"el_train": _train(m)
		"el_arch": _arch(m)

static func _track(m: M, half: float) -> void:
	# Two tracks on open ties, guard rails and walkways. Light falls through the gaps on the street.
	m.tint = Color(0.13, 0.11, 0.09)
	var n := 24 if m.lod == 0 else 0
	for i in n:
		var z := lerpf(-half, half, (i + 0.5) / n)
		for x: float in [-2.0, 2.0]:
			m.box(Vector3(x, 7.72, z), Vector3(2.7, 0.2, 0.26), "steelwork", true)
	if n == 0:
		m.box(Vector3(0, 7.72, 0), Vector3(6.6, 0.16, half * 2), "steelwork", true)
	m.tint = Color(0.42, 0.36, 0.32)
	for x: float in [-2.72, -1.28, 1.28, 2.72]:
		if m.lod < 2:
			m.box(Vector3(x, 7.9, 0), Vector3(0.08, 0.16, half * 2), "metal")
	m.tint = GREEN
	for s: float in [-1.0, 1.0]:
		m.box(Vector3(s * 4.1, 7.72, 0), Vector3(1.1, 0.1, half * 2), "steelwork", true)
		if m.lod == 0:
			m.box(Vector3(s * 4.6, 8.8, 0), Vector3(0.06, 0.06, half * 2), "steelwork", true)
			m.box(Vector3(s * 4.6, 8.3, 0), Vector3(0.05, 0.05, half * 2), "steelwork", true)
			for i in 5:
				m.box(Vector3(s * 4.6, 8.25, lerpf(-half, half, i / 5.0)), Vector3(0.07, 1.1, 0.07), "steelwork")

static func _span(m: M, columns: bool) -> void:
	var h := SPAN / 2
	# One bent at the -Z end; the next module closes the other.
	if columns:
		for x: float in [-6.4, 6.4]:
			m.box(Vector3(x, -3.9, -h), Vector3(0.46, 20.2, 0.46), "steelwork")
			if m.lod == 0:
				for k: float in [-1.0, 1.0]:
					m.box(Vector3(x + k * 0.24, -3.9, -h), Vector3(0.05, 20.2, 0.62), "steelwork")
				m.box(Vector3(x, 0.35, -h), Vector3(0.95, 0.7, 0.95), "stone")
				m.bar(Vector3(x, 4.6, -h), Vector3(x - signf(x) * 1.7, 6.2, -h), 0.22)
				m.bar(Vector3(x, 4.6, -h), Vector3(x, 6.2, -h + 1.7), 0.22)
		m.box(Vector3(0, 6.65, -h), Vector3(13.6, 1.15, 0.5), "steelwork", true)
	# Lattice longitudinal girders under each rail pair and at the edges.
	for x: float in [-4.6, -2.0, 2.0, 4.6]:
		if m.lod == 0:
			m.box(Vector3(x, 7.45, 0), Vector3(0.36, 0.18, SPAN), "steelwork", true)
			m.box(Vector3(x, 6.25, 0), Vector3(0.36, 0.18, SPAN), "steelwork", true)
			for i in 10:
				var z0 := lerpf(-h, h, i / 10.0)
				var z1 := lerpf(-h, h, (i + 1) / 10.0)
				m.bar(Vector3(x, 6.25 if i % 2 == 0 else 7.45, z0), Vector3(x, 7.45 if i % 2 == 0 else 6.25, z1), 0.12)
		else:
			m.box(Vector3(x, 6.85, 0), Vector3(0.3, 1.3, SPAN), "steelwork", true)
	_track(m, h)
	if m.lod == 0:
		m.pt(Vector3(-5.6, 5.8, -h + 0.6), 0.2, Color(1.0, 0.6, 0.25), 9.0)

static func _station(m: M) -> void:
	_span(m, true)
	var h := SPAN / 2
	for s: float in [-1.0, 1.0]:
		var x := s * 5.6
		m.tint = Color(0.34, 0.31, 0.27)
		m.box(Vector3(x, 8.75, 0), Vector3(3.4, 0.25, SPAN), "stone", true)
		m.tint = GREEN
		# Windscreen, canopy and its row of incandescent lamps.
		m.box(Vector3(s * 7.2, 9.9, 0), Vector3(0.12, 2.1, SPAN), "steelwork")
		m.box(Vector3(s * 5.7, 12.0, 0), Vector3(3.8, 0.18, SPAN), "steelwork", true)
		for i in 3:
			var z := lerpf(-h, h, (i + 0.5) / 3)
			m.box(Vector3(s * 7.1, 10.4, z), Vector3(0.18, 3.2, 0.18), "steelwork")
			m.pt(Vector3(s * 5.6, 11.75, z), 0.16, WARM, 11.0)
			if m.lod < 2:
				m.gq(Vector3(s * 7.13, 9.7, z - 1.7), Vector3(s * 7.13, 9.7, z + 1.7), Vector3(s * 7.13, 10.7, z + 1.7), Vector3(s * 7.13, 10.7, z - 1.7), Vector3(-s, 0, 0), Color(0.05, 0.12, 0.25), 0.7)
				m.gq(Vector3(s * 7.27, 9.3, z - 1.7), Vector3(s * 7.27, 9.3, z + 1.7), Vector3(s * 7.27, 10.8, z + 1.7), Vector3(s * 7.27, 10.8, z - 1.7), Vector3(s, 0, 0), Color(1.0, 0.72, 0.38), 0.55)

static func _train(m: M) -> void: ## One car, on the right-hand track, 1986 dress: dull steel, tags, bright windows.
	m.tint = Color(0.45, 0.45, 0.44)
	var x := 2.0
	m.box(Vector3(x, 9.75, 0), Vector3(2.7, 2.7, 15.2), "metal", true)
	m.loft([M.ring(M.rect(2.7, 15.2, x), 11.1), M.ring(M.rect(1.5, 14.6, x), 11.6)], "metal")
	m.cap(M.rect(1.5, 14.6, x), 11.6, "metal")
	m.tint = Color(0.08, 0.08, 0.08)
	m.box(Vector3(x, 8.15, 0), Vector3(2.2, 0.5, 13), "steelwork", true)
	for s: float in [-1.0, 1.0]:
		for i in 10:
			var z := (i - 4.5) * 1.45
			m.gq(Vector3(x + s * 1.37, 9.9, z - 0.5), Vector3(x + s * 1.37, 9.9, z + 0.5), Vector3(x + s * 1.37, 10.75, z + 0.5), Vector3(x + s * 1.37, 10.75, z - 0.5), Vector3(s, 0, 0), Color(0.90, 1.0, 0.85), 2.4)
		if m.lod == 0:
			for i in 5:   # painted tags as loose colour shapes
				var z := (i - 2) * 2.7
				var c := [Color(0.75, 0.2, 0.4), Color(0.2, 0.5, 0.75), Color(0.85, 0.6, 0.1), Color(0.3, 0.6, 0.3), Color(0.55, 0.3, 0.7)][i] as Color
				m.gq(Vector3(x + s * 1.365, 8.6, z - 1.1), Vector3(x + s * 1.365, 8.8, z + 1.0), Vector3(x + s * 1.365, 9.6, z + 1.2), Vector3(x + s * 1.365, 9.5, z - 0.9), Vector3(s, 0, 0), c, 0.16)
	for s: float in [-1.0, 1.0]:
		m.pt(Vector3(x + s * 0.8, 9.0, -7.7), 0.13, Color(1.0, 0.95, 0.8), 12.0)
		m.pt(Vector3(x + s * 0.8, 9.0, 7.7), 0.10, Color(1.0, 0.05, 0.02), 9.0)

## Two-hinged steel arch that carries the line over the 125th Street valley.
static func _arch(m: M) -> void:
	var h := 27.0
	var n := 14 if m.lod == 0 else 8
	for x: float in [-6.0, 0.0, 6.0]:
		if x == 0.0 and m.lod > 0:
			continue
		var lo := []
		var hi := []
		for i in n + 1:
			var u := 2.0 * i / n - 1.0
			lo.append(Vector3(x, -9.5 + 14.0 * (1.0 - u * u), u * h))
			hi.append(Vector3(x, -9.5 + 14.6 * (1.0 - u * u) + 1.6 - 1.2 * absf(u), u * h))
		for i in n:
			m.bar(lo[i], lo[i + 1], 0.55)
			m.bar(hi[i], hi[i + 1], 0.5)
			m.bar(lo[i], hi[i + 1], 0.24)
			m.bar(hi[i], lo[i + 1], 0.24)
		for i in range(0, n + 1):
			m.bar(hi[i], Vector3(x, 6.3, (hi[i] as Vector3).z), 0.32)
	for i in range(0, n + 1, 2):
		var z := (2.0 * i / n - 1.0) * h
		m.box(Vector3(0, 6.5, z), Vector3(13, 0.7, 0.4), "steelwork", true)
	for x: float in [-4.6, 0.0, 4.6]:
		m.box(Vector3(x, 6.9, 0), Vector3(0.35, 1.2, h * 2), "steelwork", true)
	_track(m, h)
	m.tint = Color(0.55, 0.50, 0.43)
	for s: float in [-1.0, 1.0]:
		m.prism(M.rect(15, 5, 0, s * (h + 2.0)), -16, -8, "granite", "granite")
	for s: float in [-1.0, 1.0]:
		m.tint = Color(0.34, 0.31, 0.27)
		m.box(Vector3(s * 5.6, 8.75, 0), Vector3(3.4, 0.25, h * 2), "stone", true)
		m.tint = GREEN
		m.box(Vector3(s * 7.2, 9.9, 0), Vector3(0.12, 2.1, h * 2), "steelwork")
		m.box(Vector3(s * 5.7, 12.0, 0), Vector3(3.8, 0.18, h * 2), "steelwork", true)
		for i in 10:
			m.pt(Vector3(s * 5.6, 11.75, lerpf(-h, h, (i + 0.5) / 10)), 0.16, WARM, 11.0)
