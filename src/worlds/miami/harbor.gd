extends RefCounted
## The port and the water's edge: cruise ships, gantry cranes, docks, pools, freighters on the horizon.

const Geo := preload("res://src/worlds/miami/geo.gd")
const Look := preload("res://src/worlds/miami/look.gd")
const Letters := preload("res://src/worlds/miami/letters.gd")
const Marks := preload("res://src/worlds/miami/landmarks.gd")

## White 1980s liner, 230 m, seven rows of lit portholes, raked funnel, strings of bulbs from bow to mast to stern.
static func liner(k: Geo, o: Vector3, d: Vector3, title: String) -> void:
	k.frame(o, d)
	var white := Color(0.74, 0.74, 0.72)
	var hull := PackedVector2Array([Vector2(0, 118), Vector2(7, 96), Vector2(13, 66), Vector2(14, 20), Vector2(14, -84), Vector2(11, -108), Vector2(-11, -108), Vector2(-14, -84), Vector2(-14, 20), Vector2(-13, 66), Vector2(-7, 96)])
	var f := k.s("prop")
	for i in hull.size():
		var a := hull[i]
		var b := hull[(i + 1) % hull.size()]
		var n := (b - a).normalized()
		var nn := k.dir(-n.y, n.x)
		if nn.dot(k.dir((a.x + b.x), (a.y + b.y) * 0.05)) < 0.0: nn = -nn
		var ka := 0.86 if a.y > 60 else 1.0
		var kb := 0.86 if b.y > 60 else 1.0
		f.flat(k.at(a.x * ka, -2, a.y * (0.95 if a.y > 90 else 1.0)), k.at(b.x * kb, -2, b.y * (0.95 if b.y > 90 else 1.0)), k.at(b.x, 13.0, b.y), k.at(a.x, 13.0, a.y), nn, Vector2(0.3, 0), white)
		f.flat(k.at(a.x * 1.004, 8.6, a.y), k.at(b.x * 1.004, 8.6, b.y), k.at(b.x * 1.004, 9.5, b.y), k.at(a.x * 1.004, 9.5, a.y), nn, Vector2(0.4, 0), Look.lin("d85a5a"))
	k.plate(hull, 13.0, Look.lin("b58a5c"), "prop")
	var g := k.s("glow")
	for sd: float in [-1.0, 1.0]:
		for r in 2:
			for i in 52: 
				if (i * 7 + r * 3) % 9 < 6: k.block(sd * 14.03 - 0.02, sd * 14.03 + 0.02, 4.0 + r * 2.6, 4.9 + r * 2.6, -82 + i * 1.95, -81.2 + i * 1.95, Color(1.0, 0.66, 0.34), "glow", false, Vector2(1.5, 0))
	var decks := [[13.0, 16.2, -98.0, 74.0, 13.0], [16.2, 19.4, -94.0, 68.0, 12.6], [19.4, 22.6, -88.0, 62.0, 12.2], [22.6, 25.8, -74.0, 57.0, 11.6], [25.8, 29.0, -52.0, 50.0, 10.6]]
	for q: Array in decks:
		k.block(-q[4], q[4], q[0], q[1], q[2], q[3], white, "prop", false, Vector2(0.35, 0))
		k.block(-q[4] - 1.1, q[4] + 1.1, q[1] - 0.18, q[1], q[2] - 2.0, q[3] + 1.5, white, "prop", false, Vector2(0.35, 0))
		for sd: float in [-1.0, 1.0]:
			var x: float = sd * (q[4] + 0.03)
			var n := int((q[3] - q[2]) / 3.4)
			for i in n:
				if (i * 5 + int(q[0])) % 11 < 8: k.block(x - 0.02, x + 0.02, q[0] + 0.7, q[0] + 2.2, q[2] + 1 + i * 3.4, q[2] + 3.2 + i * 3.4, Color(1.0, 0.70, 0.40) if (i * 3) % 5 > 0 else Color(1.0, 0.86, 0.62), "glow", false, Vector2(1.1, 0))
	k.block(-10.4, 10.4, 26.8, 28.3, 50.0, 50.3, Color(0.01, 0.015, 0.02), "prop", false, Vector2(0.05, 0))
	# Funnel, leaning aft, in a sunset stripe.
	for i in 6:
		var c: Color = [white, Look.lin("f2b04a"), Look.lin("ee7a52"), Look.lin("d94a6e"), Look.lin("7a3f8f"), Color(0.05, 0.05, 0.06)][i]
		k.block(-3.6, 3.6, 29.0 + i * 2.2, 31.2 + i * 2.2, -34.0 - i * 1.0, -20.0 - i * 1.0, c, "prop", false, Vector2(0.3, 0))
	k.column(0, 34, 29, 46, 0.5, 0.15, white, "prop", 6, Vector2(0.4, 0))
	Marks.spark(k, k.at(0, 46.5, 34), 0.5, Color(1.0, 0.9, 0.7), 1.6)
	# Bulb strings.
	var line := func(a: Vector3, b: Vector3, n: int) -> void:
		for i in n + 1:
			var t := float(i) / n
			Marks.spark(k, a.lerp(b, t) - Vector3.UP * sin(t * PI) * 3.0, 0.14, Color(1.0, 0.78, 0.46), 1.1)
	line.call(k.at(0, 16, 114), k.at(0, 46, 34), 30)
	line.call(k.at(0, 46, 34), k.at(0, 43, -30), 24)
	line.call(k.at(0, 43, -30), k.at(0, 17, -104), 28)
	for sd: float in [-1.0, 1.0]:
		var s := 3.0
		var w := Letters.width(title) * s
		Letters.write(k, title, k.at(sd * 14.1, 9.9, 46.0 + (w if sd > 0 else 0.0)), k.fn * -sd, Vector3.UP, s * 0.75, "neon_white", 0.09)
		k.halo(k.at(sd * 14.06, 3.0, -100), k.at(sd * 14.06, 3.0, 60), Vector3.UP * 10.0, Color(1.0, 0.74, 0.46), 0.30, 1.0)

## Ship-to-shore gantry, 1970s style, boom up. Front faces the water.
static func crane(k: Geo, o: Vector3, face: Vector3, up: bool) -> void:
	k.frame(o, face)
	var c := Look.lin("d98a3a")
	var t := Vector2(0.55, 0.2)
	for x: float in [-8.0, 8.0]:
		for z: float in [-9.0, 9.0]:
			k.s("prop").strut(k.at(x, 0.4, z), k.at(x, 34, z * 0.8), 1.3, t, c)
			k.block(x - 1.6, x + 1.6, 0, 1.4, z - 0.7, z + 0.7, c * 0.7, "prop", true, t)
		k.s("prop").strut(k.at(x, 12, -8.4), k.at(x, 12, 8.4), 1.0, t, c)
		k.s("prop").strut(k.at(x, 12, 8.4), k.at(x, 33, -7.2), 0.6, t, c)
		k.s("prop").strut(k.at(x, 34, 7.2), k.at(x * 0.3, 56, 3), 0.8, t, c)
		k.s("prop").strut(k.at(x, 34, -7.2), k.at(x * 0.3, 56, 3), 0.6, t, c)
	for z: float in [-7.4, 7.4]: k.s("prop").strut(k.at(-8, 34, z), k.at(8, 34, z), 1.1, t, c)
	for x: float in [-2.4, 2.4]:
		k.s("prop").strut(k.at(x, 35, -26), k.at(x, 35, 9), 1.0, t, c)
		var tip := k.at(x, 74, 24) if up else k.at(x, 35.5, 48)
		k.s("prop").strut(k.at(x, 35, 9), tip, 1.0, t, c)
		k.s("prop").strut(k.at(x * 0.6, 56, 3), k.at(x, 35, 9).lerp(tip, 0.7), 0.3, t, c)
	k.block(-3.5, 3.5, 36, 40, -24, -15, Color(0.6, 0.6, 0.58), "prop", false, t)
	Marks.spark(k, k.at(0, 57, 3), 0.8, Marks.RED, 1.8, fmod(o.x * 0.013 + 1000.0, 1.0))
	Marks.spark(k, k.at(0, 75, 24) if up else k.at(0, 37, 48), 0.6, Marks.RED, 1.4, fmod(o.x * 0.021 + 1000.0, 1.0))
	for x: float in [-6.0, 6.0]: Marks.spark(k, k.at(x, 33, 8.5), 0.7, Look.SODIUM, 2.6)
	k.pool(k.at(0, 0.3, 0), k.fu * 24, k.fn * 24, Look.SODIUM, 0.7)

static func dock(k: Geo, e: Dictionary) -> void:
	k.frame(Vector3.ZERO, Vector3.BACK)
	var y := 1.25
	var wood := Color(0.27, 0.22, 0.17)
	var f := k.s("stucco")
	var t: Array = e.t
	for i in range(0, t.size(), 3):
		f.flat(Vector3(t[i][0], y, t[i][1]), Vector3(t[i + 1][0], y, t[i + 1][1]), Vector3(t[i + 2][0], y, t[i + 2][1]), Vector3(t[i][0], y, t[i][1]), Vector3.UP, Geo.MATTE, wood)
	var r: Array = e.r
	for i in r.size():
		var a := Vector3(r[i][0], y, r[i][1])
		var b := Vector3(r[(i + 1) % r.size()][0], y, r[(i + 1) % r.size()][1])
		var l := a.distance_to(b)
		if l < 0.3: continue
		var n := (b - a).cross(Vector3.UP).normalized()
		f.flat(a, b, b - Vector3.UP * 0.3, a - Vector3.UP * 0.3, n, Geo.MATTE, wood * 0.8)
		f.flat(a, b, b - Vector3.UP * 0.3, a - Vector3.UP * 0.3, -n, Geo.MATTE, wood * 0.8)
		var m := int(l / 11.0)
		for j in m:
			var p := a.lerp(b, (j + 0.5) / m)
			k.s("stucco").strut(p + Vector3.UP * 0.8, p - Vector3.UP * 3.5, 0.28, Geo.MATTE, wood * 0.7)
			if j % 2 == 0:
				Marks.spark(k, p + Vector3.UP * 0.95, 0.11, Look.WARM, 0.8)
				k.pool(p + Vector3.UP * 0.03, Vector3(1.6, 0, 0), Vector3(0, 0, 1.6), Look.WARM, 0.3)

static func pool(k: Geo, t: Array, y: float) -> void:
	var f := k.s("poolwater")
	for i in range(0, t.size(), 3):
		f.flat(Vector3(t[i][0], y, t[i][1]), Vector3(t[i + 1][0], y, t[i + 1][1]), Vector3(t[i + 2][0], y, t[i + 2][1]), Vector3(t[i][0], y, t[i][1]), Vector3.UP, Vector2.ZERO, Color.WHITE)

## Freighters waiting offshore: a dark hull, a lit bridge, masthead lamps.
static func freighter(k: Geo, o: Vector3, d: Vector3, l: float) -> void:
	k.frame(o, d)
	var c := Color(0.035, 0.03, 0.035)
	k.block(-10, 10, -2, 9, -l * 0.5, l * 0.42, c, "prop")
	k.block(-7, 7, 9, 11, l * 0.42, l * 0.5, c, "prop")
	k.block(-9, 9, 9, 24, -l * 0.46, -l * 0.36, Color(0.3, 0.3, 0.3), "prop")
	for i in 4: k.block(-9.1, 9.1, 11 + i * 3.0, 12.3 + i * 3.0, -l * 0.455, -l * 0.365, Color(1.0, 0.66, 0.34), "glow", false, Vector2(0.9, 0))
	for i in 4:
		k.block(-0.5, 0.5, 9, 22, l * (-0.22 + i * 0.17), l * (-0.22 + i * 0.17) + 1.0, c, "prop")
		Marks.spark(k, k.at(0, 14, l * (-0.22 + i * 0.17)), 1.2, Look.SODIUM, 0.9)
	Marks.spark(k, k.at(0, 32, -l * 0.4), 1.6, Color(1, 0.95, 0.85), 1.6)
	Marks.spark(k, k.at(0, 26, l * 0.44), 1.6, Color(1, 0.95, 0.85), 1.4)
	Marks.spark(k, k.at(-10, 18, -l * 0.38), 1.2, Color(1, 0.08, 0.05), 1.2)
