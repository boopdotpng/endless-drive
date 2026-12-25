extends RefCounted
## Single-stroke deco capitals drawn for this game, meant to be bent from glass tube.
## Each glyph is [width, strokes]; a stroke is a list of points in a box one unit tall.

static var _g := {}

static func _arc(cx: float, cy: float, rx: float, ry: float, a0: float, a1: float, n := 8) -> Array:
	var p := []
	for i in n + 1:
		var a := deg_to_rad(lerpf(a0, a1, float(i) / n))
		p.append(Vector2(cx + cos(a) * rx, cy + sin(a) * ry))
	return p

## Low waists and round bowls, after 1930s showcard lettering. Call once on the main thread.
static func warm() -> void:
	if not _g.is_empty():
		return
	var v := func(a: Array) -> Array:
		var o := []
		for i in range(0, a.size(), 2):
			o.append(Vector2(a[i], a[i + 1]))
		return o
	_g[" "] = [0.4, []]
	_g["A"] = [0.72, [v.call([0, 0, 0.36, 1, 0.72, 0]), v.call([0.12, 0.3, 0.6, 0.3])]]
	_g["B"] = [0.56, [v.call([0, 0, 0, 1, 0.28, 1]) + _arc(0.28, 0.79, 0.2, 0.21, 90, -90), v.call([0, 0.58, 0.28, 0.58]) + _arc(0.28, 0.29, 0.28, 0.29, 90, -90) + v.call([0.28, 0, 0, 0])]]
	_g["C"] = [0.74, [_arc(0.5, 0.5, 0.5, 0.5, 52, 308, 14)]]
	_g["D"] = [0.66, [v.call([0, 0, 0, 1, 0.18, 1]) + _arc(0.18, 0.5, 0.48, 0.5, 90, -90, 12) + v.call([0.18, 0, 0, 0])]]
	_g["E"] = [0.46, [v.call([0.46, 1, 0, 1, 0, 0, 0.46, 0]), v.call([0, 0.6, 0.36, 0.6])]]
	_g["F"] = [0.44, [v.call([0.44, 1, 0, 1, 0, 0]), v.call([0, 0.6, 0.34, 0.6])]]
	_g["G"] = [0.92, [_arc(0.5, 0.5, 0.5, 0.5, 45, 350, 15) + v.call([0.92, 0.42, 0.58, 0.42])]]
	_g["H"] = [0.6, [v.call([0, 0, 0, 1]), v.call([0.6, 0, 0.6, 1]), v.call([0, 0.6, 0.6, 0.6])]]
	_g["I"] = [0.06, [v.call([0.03, 0, 0.03, 1])]]
	_g["J"] = [0.4, [v.call([0.4, 1, 0.4, 0.2]) + _arc(0.2, 0.2, 0.2, 0.2, 0, -160, 6)]]
	_g["K"] = [0.58, [v.call([0, 0, 0, 1]), v.call([0.54, 1, 0, 0.42]), v.call([0.16, 0.58, 0.58, 0])]]
	_g["L"] = [0.44, [v.call([0, 1, 0, 0, 0.44, 0])]]
	_g["M"] = [0.84, [v.call([0, 0, 0.1, 1, 0.42, 0.25, 0.74, 1, 0.84, 0])]]
	_g["N"] = [0.66, [v.call([0, 0, 0, 1, 0.66, 0, 0.66, 1])]]
	_g["O"] = [1.0, [_arc(0.5, 0.5, 0.5, 0.5, 90, 450, 18)]]
	_g["P"] = [0.54, [v.call([0, 0, 0, 1, 0.27, 1]) + _arc(0.27, 0.73, 0.27, 0.27, 90, -90) + v.call([0.27, 0.46, 0, 0.46])]]
	_g["Q"] = [1.0, [_arc(0.5, 0.5, 0.5, 0.5, 90, 450, 18), v.call([0.62, 0.28, 0.98, -0.04])]]
	_g["R"] = [0.56, [v.call([0, 0, 0, 1, 0.27, 1]) + _arc(0.27, 0.74, 0.26, 0.26, 90, -90) + v.call([0.27, 0.48, 0, 0.48]), v.call([0.24, 0.48, 0.56, 0])]]
	_g["S"] = [0.5, [_arc(0.25, 0.76, 0.22, 0.24, 30, 270, 8) + _arc(0.25, 0.26, 0.25, 0.26, 90, -150, 9)]]
	_g["T"] = [0.6, [v.call([0, 1, 0.6, 1]), v.call([0.3, 1, 0.3, 0])]]
	_g["U"] = [0.6, [v.call([0, 1, 0, 0.3]) + _arc(0.3, 0.3, 0.3, 0.3, 180, 360, 8) + v.call([0.6, 0.3, 0.6, 1])]]
	_g["V"] = [0.68, [v.call([0, 1, 0.34, 0, 0.68, 1])]]
	_g["W"] = [1.0, [v.call([0, 1, 0.26, 0, 0.5, 0.8, 0.74, 0, 1, 1])]]
	_g["X"] = [0.64, [v.call([0, 0, 0.6, 1]), v.call([0.04, 1, 0.64, 0])]]
	_g["Y"] = [0.64, [v.call([0, 1, 0.32, 0.46, 0.64, 1]), v.call([0.32, 0.46, 0.32, 0])]]
	_g["Z"] = [0.6, [v.call([0.02, 1, 0.58, 1, 0, 0, 0.6, 0])]]
	_g["*"] = [0.6, [v.call([0.3, 0.15, 0.3, 0.85]), v.call([0, 0.32, 0.6, 0.68]), v.call([0, 0.68, 0.6, 0.32])]]

static func width(t: String, gap := 0.26) -> float:
	var w := -gap
	for ch in t:
		w += _g[ch][0] + gap
	return w

## Lay text out from `o` (its lower left) along x and y (unit vectors) at height h.
static func write(k: Object, t: String, o: Vector3, x: Vector3, y: Vector3, h: float, mat: String, r := 0.04, gap := 0.26) -> void:
	var at := 0.0
	for ch in t:
		for st: Array in _g[ch][1]:
			var pts := PackedVector3Array()
			for q: Vector2 in st:
				pts.append(o + (x * (at + q.x) + y * q.y) * h)
			k.tube(pts, mat, r)
		at += _g[ch][0] + gap

## Stacked letters, each centred on x, reading down from the top.
static func stack(k: Object, t: String, top: Vector3, x: Vector3, h: float, pitch: float, mat: String, r := 0.04) -> void:
	for i in t.length():
		var g: Array = _g[t[i]]
		var s: float = minf(1.0, 0.9 / maxf(g[0], 0.01))
		var o: Vector3 = top - Vector3.UP * (pitch * i + h) - x * g[0] * h * s * 0.5
		for st: Array in g[1]:
			var pts := PackedVector3Array()
			for q: Vector2 in st:
				pts.append(o + (x * q.x * s + Vector3.UP * q.y) * h)
			k.tube(pts, mat, r)
