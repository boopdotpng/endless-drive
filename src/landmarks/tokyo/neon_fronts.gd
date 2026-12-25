extends RefCounted
## Narrow commercial buildings stacked with backlit signs: Akihabara, Kabukicho, station fronts. Repeatable by seed.
## Street front is -Z, footprint centred on the origin. All shop names are invented.
const M := preload("res://src/landmarks/tokyo/tk_mesh.gd")
const ELECTRIC := ["電気の森", "真空管", "無線部品", "音響館", "ビデオ", "テレビ", "カメラ", "計算機", "オーディオ", "ラヂオ街", "電子パーツ", "免税", "家電", "マイコン", "時計"]
const NIGHT := ["喫茶ルナ", "酒場", "麻雀", "サウナ", "寿司", "焼鳥", "カラオケ", "スナック夢", "ビリヤード", "居酒屋", "純喫茶", "ダンス", "映画", "焼肉", "中華"]
const PAPER: Array[Color] = [Color(1.0, 0.93, 0.78), Color(0.98, 0.78, 0.28), Color(0.86, 0.14, 0.10), Color(0.10, 0.28, 0.68), Color(0.96, 0.94, 0.90), Color(0.08, 0.48, 0.34), Color(0.92, 0.42, 0.14)]
const INK: Array[Color] = [Color(0.68, 0.06, 0.05), Color(0.48, 0.05, 0.04), Color(1.0, 0.94, 0.80), Color(1.0, 0.96, 0.88), Color(0.06, 0.12, 0.42), Color(1.0, 0.98, 0.86), Color(0.22, 0.05, 0.02)]
const TUBES: Array[Color] = [Color(1.0, 0.14, 0.10), Color(1.0, 0.28, 0.56), Color(0.22, 0.70, 1.0), Color(0.32, 0.94, 0.60), Color(1.0, 0.72, 0.22)]

## kind "electric" or "night"; sides also dresses the two flanks for corner plots.
static func stack(m: M, w: float, d: float, h: float, sd: int, kind := "electric", corner := 0) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = sd
	var words: Array = ELECTRIC if kind == "electric" else NIGHT
	m.seed = rng.randf_range(0.05, 0.95)
	m.tint = [Color(0.62, 0.60, 0.56), Color(0.50, 0.48, 0.46), Color(0.68, 0.66, 0.62), Color(0.44, 0.38, 0.34)][rng.randi() % 4]
	var fl := 3.6
	var body := M.rect(w, d)
	m.prism(body, -1, 4.2, "shop", "")
	m.prism(body, 4.2, h, "zakkyo", "roof")
	m.tint = Color(0.4, 0.4, 0.4)
	m.prism(M.rect(w * 0.4, d * 0.4, w * 0.1, d * 0.1), h, h + 3.2, "louver")
	if m.lod < 2:
		m.lathe(PackedVector2Array([Vector2(1.1, h + 0.6), Vector2(1.1, h + 2.6), Vector2(0.2, h + 3.0)]), 8, "metal", -w * 0.28, d * 0.2)
	var faces := [[Vector3(0, 0, -1), w, d / 2]]
	if corner != 0:
		faces.append([Vector3(corner, 0, 0), d, w / 2])
	for fc: Array in faces:
		dress(m, rng, words, fc[0], fc[1], fc[2], h, fl)

static func dress(m: M, rng: RandomNumberGenerator, words: Array, n: Vector3, w: float, off: float, h: float, fl: float) -> void:
	var r := Vector3.UP.cross(n).normalized()        # reader's left to right
	var o := n * off
	var i := rng.randi() % PAPER.size()
	# Fascia over the shopfront, with a warm-fluorescent eave wash and slender awning trim.
	m.sign_box(words[rng.randi() % words.size()], o + n * 0.5 + Vector3.UP * 4.9, r, w * 0.98, 1.7, n, PAPER[i], 1.28, INK[i], 0.45 if INK[i].get_luminance() < 0.5 else 2.2, false, false, 0.5)
	if m.lod < 2:
		m.gq(o - r * w * 0.46 + n * 0.62 + Vector3.UP * 3.95, o + r * w * 0.46 + n * 0.62 + Vector3.UP * 3.95, o + r * w * 0.46 + n * 0.08 + Vector3.UP * 3.95, o - r * w * 0.46 + n * 0.08 + Vector3.UP * 3.95, Vector3.DOWN, Color(1.0, 0.86, 0.64) if words == NIGHT else Color(0.84, 0.98, 0.92), 3.4)
		m.gline(o - r * w * 0.48 + n * 0.68 + Vector3.UP * 4.02, o + r * w * 0.48 + n * 0.68 + Vector3.UP * 4.02, 0.08, n, TUBES[(i + 1) % 5], 2.8)
	# Big painted panel or tube sign somewhere on the upper floors.
	var y := 8.2
	while y < h - 3.0:
		var pick := rng.randf()
		var rows := 1 if pick < 0.6 else 2
		var ph := minf(fl * rows - 0.7, h - y)
		if pick < 0.72:
			i = rng.randi() % PAPER.size()
			var dark := rng.randf() < 0.35
			var pw := w * rng.randf_range(0.55, 0.9)
			var c := o + n * 0.35 + Vector3.UP * (y + ph / 2) + r * (w - pw) * rng.randf_range(-0.45, 0.45)
			var t: Color = TUBES[rng.randi() % TUBES.size()]
			m.sign_box(words[rng.randi() % words.size()], c, r, pw, ph, n, Color(0.02, 0.02, 0.03) if dark else PAPER[i], 0.28 if dark else rng.randf_range(0.65, 1.15), t if dark else INK[i], 4.2 if dark else (0.38 if INK[i].get_luminance() < 0.5 else 2.1), false, false, 0.35)
			if dark and m.lod == 0:
				for e: float in [-1.0, 1.0]:
					m.gline(c - r * pw * 0.48 + Vector3.UP * e * ph * 0.44 + n * 0.06, c + r * pw * 0.48 + Vector3.UP * e * ph * 0.44 + n * 0.06, 0.08, n, TUBES[(i + 2) % 5], 3.5)
		y += fl * rows
	# Blade signs up one or both edges: one slab per tenant, or one tall name.
	for sg: float in ([-1.0, 1.0] if w > 11.0 else [1.0 if rng.randf() < 0.5 else -1.0]):
		var bw := rng.randf_range(1.0, 1.5)
		var c := o + r * sg * (w / 2 - 0.35) + n * (0.45 + bw / 2)
		if rng.randf() < 0.45:
			var word: String = words[rng.randi() % words.size()]
			var bh := minf(word.length() * bw * 1.15, h - 7.0)
			i = rng.randi() % PAPER.size()
			var top := rng.randf_range(7.0 + bh, h) if h > 7.0 + bh else h
			m.sign_box(word, c + Vector3.UP * (top - bh / 2) + r * 0.17, n * -1.0, bw, bh, r, PAPER[i], 1.4, INK[i], 0.5 if INK[i].get_luminance() < 0.5 else 2.0, true, true, 0.3)
		else:
			var yy := 7.0
			while yy < h - 2.0:
				i = rng.randi() % PAPER.size()
				var word: String = words[rng.randi() % words.size()]
				m.sign_box(word if m.lod == 0 else "", c + Vector3.UP * (yy + 1.2) + r * 0.17, n * -1.0, bw, 2.3, r, PAPER[i], 1.25, INK[i], 0.5 if INK[i].get_luminance() < 0.5 else 2.0, word.length() > 2, true, 0.3)
				yy += 2.55
	# Rooftop board on a steel frame.
	if h > 18.0 or rng.randf() < 0.4:
		var bh := minf(w * 0.42, 7.5)
		var t: Color = TUBES[rng.randi() % TUBES.size()]
		var c := o - n * 1.2 + Vector3.UP * (h + 1.6 + bh / 2)
		m.sign_box(words[rng.randi() % words.size()], c, r, w * 0.92, bh, n, Color(0.03, 0.03, 0.05), 0.4, t, 5.0, false, false, 0.5, 0.0, 4.0 if rng.randf() < 0.3 else 0.0)
		if m.lod == 0:
			m.tint = Color(0.3, 0.3, 0.3)
			for k in 4:
				var x := w * (k - 1.5) * 0.28
				m.bar(o + r * x - n * 1.6 + Vector3.UP * h, o + r * x - n * 1.6 + Vector3.UP * (h + 1.6 + bh), 0.18, "steelwork")
				m.bar(o + r * x - n * 4.0 + Vector3.UP * h, o + r * x - n * 1.6 + Vector3.UP * (h + bh), 0.14, "steelwork")
			for e: float in [-1.0, 1.0]:
				m.gline(c - r * w * 0.44 + Vector3.UP * e * bh * 0.45 + n * 0.08, c + r * w * 0.44 + Vector3.UP * e * bh * 0.45 + n * 0.08, 0.1, n, TUBES[(i + 3) % 5], 3.5, 3.0)

## Two real corners of the electric quarter and the big radio-parts hall.
static func akiba_hall(m: M) -> void:
	stack(m, 49, 24, 38, 11, "electric", 1)
static func akiba_corner_a(m: M) -> void: stack(m, 21, 46, 31, 24, "electric", -1)
static func akiba_corner_b(m: M) -> void: stack(m, 20, 27, 34, 37, "electric", 1)
static func akiba_corner_c(m: M) -> void: stack(m, 35, 18, 29, 52, "electric", 1)
static func night_corner_a(m: M) -> void: stack(m, 20, 17, 43.4, 61, "night", 1)
static func night_corner_b(m: M) -> void: stack(m, 20, 14, 38, 75, "night", -1)
