class_name NeonText extends MeshInstance3D
## Any string as bent glass tube. The glyph outlines are thinned to their centre line, the way a tube bender
## follows a lettering, and stored as a distance field, so one opaque quad draws tube, glow and panel.
##
##   add_child(NeonText.create("Starlite", "script", 0.9, Color.HOT_PINK))   # shows up when its worker is done
##
## The pure functions (trace, paint, word) are thread-safe and cached. Styles: see STYLES.
## Kana and kanji in any style come from the round Hiragino of "jp"; other unknown letters from the system's fallback.
## src/landmarks/tokyo/tk_mesh.gd also calls _fill, _flatten and _centre_lines: keep their signatures.

signal built

const STYLES := {
	"script": {"fonts": ["Snell Roundhand", "Apple Chancery", "Segoe Script", "Georgia"], "weight": 700},
	"jp": {"fonts": ["Hiragino Maru Gothic ProN", "Hiragino Sans", "Yu Gothic", "Noto Sans CJK JP"], "weight": 400, "spacing": 0.04},
	"casual": {"fonts": ["SignPainter", "Brush Script MT", "Comic Sans MS"], "weight": 400},
	"italic": {"fonts": ["Bodoni 72", "Didot", "Georgia"], "weight": 400, "italic": true},
	"sans": {"fonts": ["Avenir Next", "Helvetica Neue", "Arial"], "weight": 500, "spacing": 0.10},
	"deco": {"fonts": ["Futura", "Avenir Next", "Arial"], "weight": 500, "spacing": 0.12},
	"slab": {"fonts": ["Rockwell", "American Typewriter", "Georgia"], "weight": 400, "spacing": 0.10},
}
const EM := 112.0            ## Pixels per em while thinning.
const LAYER := Vector2i(512, 64)
const LAYERS := 144
const WORD_EM := 40.0        ## Pixels per em in the shared word texture.
const WORD_RANGE := 0.20     ## Em covered by the distance channel there.
const WORD_PAD := 0.25

static var _mutex := Mutex.new()
static var _fonts := {}
static var _traces := {}
static var _words := {}
static var _array: Texture2DArray
static var _luts: Array[PackedByteArray] = []

var text := ""
var style := "script"
var em := 1.0
var color := Color(1.0, 0.1, 0.5)
var seed_value := 0
var faulty := true           ## Allow a tired or dead letter.
var _task := -1
var _result := {}

static func create(s: String, style_name := "script", em_m := 1.0, c := Color(1.0, 0.1, 0.5), seed_v := 0, faults := true) -> NeonText:
	var n := NeonText.new()
	n.text = s
	n.style = style_name
	n.em = em_m
	n.color = c
	n.seed_value = seed_v
	n.faulty = faults
	return n

func _ready() -> void:
	cast_shadow = SHADOW_CASTING_SETTING_OFF
	_task = WorkerThreadPool.add_task(_work, false, "neon text")

func _work() -> void:
	var t := trace(text, style)
	var strokes := place(t, Vector2(-t.width * 0.5, -0.35) * em, em, 0.0, seed_value, faulty)
	_result = panel(strokes, Rect2(-Vector2(t.width * 0.5 + 0.35, 0.85) * em, Vector2(t.width + 0.7, 1.7) * em), 52.0 / em, 0.22 * em)

func _process(_dt: float) -> void:
	if _task >= 0 and WorkerThreadPool.is_task_completed(_task):
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		apply_panel(self, _result, 0.024 * em)
		material_override.set_shader_parameter("color_a", color)
		material_override.set_shader_parameter("contour", 0.19 * em)
		set_process(false)
		built.emit()

func _exit_tree() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1

# ---------------------------------------------------------------- panels

## Distance texture plus rectangle for a set of strokes, all in metres. Worker-safe.
static func panel(strokes: Array, rect: Rect2, px_per_m: float, reach: float) -> Dictionary:
	var size := Vector2i(ceili(rect.size.x * px_per_m), ceili(rect.size.y * px_per_m))
	var img := paint(strokes, rect.position, size, px_per_m, reach)
	img.generate_mipmaps()
	return {"texture": ImageTexture.create_from_image(img), "rect": Rect2(rect.position, Vector2(size) / px_per_m), "reach": reach}

## Puts a panel on a MeshInstance3D facing +Z, with its own material.
static func apply_panel(mi: MeshInstance3D, p: Dictionary, tube_radius: float) -> void:
	var q := QuadMesh.new()
	var r: Rect2 = p.rect
	q.size = r.size
	q.center_offset = Vector3(r.get_center().x, r.get_center().y, 0)
	mi.mesh = q
	var m := ShaderMaterial.new()
	m.shader = load("res://src/signs/neon_text.gdshader")
	m.set_shader_parameter("field", p.texture)
	m.set_shader_parameter("size", r.size)
	m.set_shader_parameter("reach", p.reach)
	m.set_shader_parameter("radius", tube_radius)
	mi.material_override = m

## Strokes ready for paint(): traced letters moved and scaled, with a health and an ignition phase per letter.
static func place(t: Dictionary, at: Vector2, scale_by: float, slot: float, seed_v: int, faults: bool) -> Array:
	var out := []
	var letters: PackedVector2Array = t.letters
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([seed_v, t.text])
	var health := PackedFloat32Array()
	var phase := PackedFloat32Array()
	for i in letters.size():
		health.append(1.0)
		phase.append(rng.randf())
	if faults and letters.size() > 3 and rng.randf() < 0.55:
		health[rng.randi() % letters.size()] = 0.0 if rng.randf() < 0.35 else 0.55
	for line: PackedVector2Array in t.strokes:
		var pts := PackedVector2Array()
		var h := PackedFloat32Array()
		var ph := PackedFloat32Array()
		for p in line:
			var k := 0
			while k < letters.size() - 1 and p.x > letters[k].y:
				k += 1
			pts.append(at + p * scale_by)
			h.append(health[k] if letters.size() else 1.0)
			ph.append(phase[k] if letters.size() else 0.0)
		out.append({"pts": pts, "health": h, "phase": ph, "slot": slot})
	return out

## A plain tube: border lines, underlines, arrows.
static func tube(pts: PackedVector2Array, slot := 0.0, health := 1.0, phase := 0.5) -> Dictionary:
	var h := PackedFloat32Array()
	h.resize(pts.size())
	h.fill(health)
	var ph := PackedFloat32Array()
	ph.resize(pts.size())
	ph.fill(phase)
	return {"pts": pts, "health": h, "phase": ph, "slot": slot}

## R distance to the nearest tube (0 on it, 1 at reach), G health, B phase, A colour slot.
static func paint(strokes: Array, origin: Vector2, size: Vector2i, px: float, reach: float) -> Image:
	var w := size.x
	var h := size.y
	var r := reach * px
	var r2 := r * r
	var best := PackedFloat32Array()
	best.resize(w * h)
	best.fill(r2)
	var out := PackedByteArray()
	out.resize(w * h * 4)
	out.fill(255)
	for s: Dictionary in strokes:
		var pts: PackedVector2Array = s.pts
		var hs: PackedFloat32Array = s.health
		var ps: PackedFloat32Array = s.phase
		var slot := int(float(s.slot) * 255.0)
		for i in maxi(pts.size() - 1, 1):
			var a := (pts[i] - origin) * px
			var b := (pts[mini(i + 1, pts.size() - 1)] - origin) * px
			a.y = h - a.y
			b.y = h - b.y
			var x0 := maxi(int(minf(a.x, b.x) - r), 0)
			var x1 := mini(int(maxf(a.x, b.x) + r) + 1, w - 1)
			var y0 := maxi(int(minf(a.y, b.y) - r), 0)
			var y1 := mini(int(maxf(a.y, b.y) + r) + 1, h - 1)
			var dx := b.x - a.x
			var dy := b.y - a.y
			var inv := 1.0 / maxf(dx * dx + dy * dy, 1e-6)
			var health := int(hs[i] * 255.0)
			var phase := int(ps[i] * 255.0)
			for y in range(y0, y1 + 1):
				var py := y + 0.5 - a.y
				var row := y * w
				for x in range(x0, x1 + 1):
					var qx := x + 0.5 - a.x
					var t := clampf((qx * dx + py * dy) * inv, 0.0, 1.0)
					var ex := qx - dx * t
					var ey := py - dy * t
					var d := ex * ex + ey * ey
					var k := row + x
					if d < best[k]:
						best[k] = d
						k *= 4
						out[k + 1] = health
						out[k + 2] = phase
						out[k + 3] = slot
	var norm := 255.0 / r
	for k in w * h:
		out[k * 4] = int(sqrt(best[k]) * norm + 0.5)
	return Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, out)

# ---------------------------------------------------------------- shared words (roadside kit)

## The texture array every shared word lives in. Call from any thread.
static func words_texture() -> Texture2DArray:
	_mutex.lock()
	if _array == null:
		var blank := Image.create_empty(LAYER.x, LAYER.y, true, Image.FORMAT_RGBA8)
		blank.fill(Color(1, 1, 1, 1))
		var imgs: Array[Image] = []
		for i in LAYERS:
			imgs.append(blank)
		_array = Texture2DArray.new()
		_array.create_from_images(imgs)
	var a := _array
	_mutex.unlock()
	return a

## Draws a word into the shared array once. {layer, u1, size (em), letters: [Vector2 u ranges]}.
## Capped at LAYERS distinct words; beyond that an earlier word is reused.
static func word(s: String, style_name: String) -> Dictionary:
	var key := style_name + "|" + s
	var tex := words_texture()
	_mutex.lock()
	var got: Dictionary = _words.get(key, {})
	_mutex.unlock()
	if not got.is_empty():
		return got
	var t := trace(s, style_name)
	var squeeze := minf(1.0, (LAYER.x / WORD_EM - 2.0 * WORD_PAD) / maxf(t.width, 0.01))
	var size := Vector2(minf(t.width * squeeze + 2.0 * WORD_PAD, LAYER.x / WORD_EM), LAYER.y / WORD_EM)
	# Baseline sits so capitals (0..0.72 em) and descenders both fit in 1.6 em.
	var strokes := place(t, Vector2(WORD_PAD, 0.46), 1.0, 0.0, 0, false)
	for st: Dictionary in strokes:
		var pts: PackedVector2Array = st.pts
		for i in pts.size():
			pts[i].x = WORD_PAD + (pts[i].x - WORD_PAD) * squeeze
		st.pts = pts
	var img := paint(strokes, Vector2.ZERO, LAYER, WORD_EM, WORD_RANGE)
	img.generate_mipmaps()
	var letters := []
	for l: Vector2 in t.letters:
		letters.append((l * squeeze + Vector2.ONE * WORD_PAD) * WORD_EM / LAYER.x)
	_mutex.lock()
	if _words.has(key):
		got = _words[key]
	elif _words.size() >= LAYERS:
		got = _words.values()[hash(key) % LAYERS]
	else:
		got = {"layer": _words.size(), "u1": size.x * WORD_EM / LAYER.x, "size": size, "letters": letters}
		_words[key] = got
		tex.update_layer(img, got.layer)
	_mutex.unlock()
	return got

# ---------------------------------------------------------------- tracing

static func font(style_name: String) -> Font:
	var jp: Font = font("jp") if style_name != "jp" else null
	_mutex.lock()
	if not _fonts.has(style_name):
		var s: Dictionary = STYLES[style_name]
		var f := SystemFont.new()
		f.font_names = PackedStringArray(s.fonts)
		f.font_weight = s.weight
		f.font_italic = s.get("italic", false)
		f.allow_system_fallback = true
		if jp:
			f.fallbacks = [jp]
		_fonts[style_name] = f
	var out: Font = _fonts[style_name]
	_mutex.unlock()
	return out

## Width of a string in em, without tracing it.
static func measure(s: String, style_name: String) -> float:
	return _shape(s, style_name).width / EM

## Centre lines of a string in em units, y up from the baseline:
## {strokes: [PackedVector2Array], letters: [Vector2(x0, x1)], width, text}.
static func trace(s: String, style_name := "script") -> Dictionary:
	var key := style_name + "|" + s
	_mutex.lock()
	var got: Dictionary = _traces.get(key, {})
	_mutex.unlock()
	if not got.is_empty():
		return got
	got = _trace(s, style_name)
	_mutex.lock()
	if _traces.size() > 400:
		_traces.clear()
	_traces[key] = got
	_mutex.unlock()
	return got

static func _shape(s: String, style_name: String) -> Dictionary:
	var ts := TextServerManager.get_primary_interface()
	var gap: float = STYLES[style_name].get("spacing", 0.0) * EM
	var sh := ts.create_shaped_text()
	ts.shaped_text_add_string(sh, s, font(style_name).get_rids(), int(EM))
	ts.shaped_text_shape(sh)
	var x := 0.0
	var out := []
	for g: Dictionary in ts.shaped_text_get_glyphs(sh):
		for r in maxi(int(g.get("repeat", 1)), 1):
			out.append({"font": g.font_rid, "size": g.font_size, "index": g.index, "at": Vector2(x, 0) + Vector2(g.offset), "adv": float(g.advance)})
			x += float(g.advance) + (gap if float(g.advance) > 0.0 else 0.0)
	ts.free_rid(sh)
	return {"glyphs": out, "width": maxf(x - gap, 1.0)}

static func _trace(s: String, style_name: String) -> Dictionary:
	var ts := TextServerManager.get_primary_interface()
	var shaped := _shape(s, style_name)
	var pad := int(EM * 0.5)
	var w := int(shaped.width) + pad * 2
	var up := int(EM * 1.35)
	var h := up + int(EM * 0.6)
	var mask := PackedByteArray()
	mask.resize(w * h)
	var letters := PackedVector2Array()
	for g: Dictionary in shaped.glyphs:
		if not (g.font as RID).is_valid() or g.index == 0:
			continue
		var c: Dictionary = ts.font_get_glyph_contours(g.font, g.size, g.index)
		if c.is_empty() or c.points.is_empty():
			continue
		mask = _fill(mask, w, h, _flatten(c), Vector2(pad + g.at.x, up + g.at.y))
		if g.adv > 0.0:
			letters.append(Vector2(g.at.x, g.at.x + g.adv) / EM)
	var strokes := []
	for line in _centre_lines(mask, w, h):
		var pts := PackedVector2Array()
		for p: Vector2 in line:
			pts.append(Vector2(p.x + 0.5 - pad, up - p.y - 0.5) / EM)
		strokes.append(pts)
	return {"strokes": strokes, "letters": letters, "width": shaped.width / EM, "text": s}

static func _flatten(c: Dictionary) -> Array:
	var pts: PackedVector3Array = c.points
	var out := []
	var from := 0
	for last: int in c.contours:
		var n := last - from + 1
		var ring := PackedVector2Array()
		# Expand implied on-curve points, then walk.
		var e: Array[Vector3] = []
		for i in n:
			var a := pts[from + i]
			var b := pts[from + (i + 1) % n]
			e.append(a)
			if a.z == 0.0 and b.z == 0.0:
				e.append(Vector3((a.x + b.x) * 0.5, (a.y + b.y) * 0.5, 1))
		var start := 0
		while start < e.size() - 1 and e[start].z != 1.0:
			start += 1
		var m := e.size()
		var i := 0
		while i < m:
			var a := e[(start + i) % m]
			var b := e[(start + i + 1) % m]
			var pa := Vector2(a.x, a.y)
			var pb := Vector2(b.x, b.y)
			if b.z == 1.0:
				ring.append(pa)
				i += 1
			elif b.z == 0.0:
				var d := e[(start + i + 2) % m]
				for k in 6:
					var t := k / 6.0
					ring.append(pa.lerp(pb, t).lerp(pb.lerp(Vector2(d.x, d.y), t), t))
				i += 2
			else:
				var c2 := e[(start + i + 2) % m]
				var d := e[(start + i + 3) % m]
				for k in 8:
					ring.append(pa.bezier_interpolate(pb, Vector2(c2.x, c2.y), Vector2(d.x, d.y), k / 8.0))
				i += 3
		out.append(ring)
		from = last + 1
	return out

## Nonzero scanline fill. The outline itself is inked too, so no hairline gets lost.
static func _fill(mask: PackedByteArray, w: int, h: int, rings: Array, at: Vector2) -> PackedByteArray:
	var rows := {}
	for ring: PackedVector2Array in rings:
		var n := ring.size()
		for i in n:
			var a := Vector2(at.x + ring[i].x, at.y + ring[i].y)
			var b := Vector2(at.x + ring[(i + 1) % n].x, at.y + ring[(i + 1) % n].y)
			var dir := 1
			if a.y > b.y:
				var t := a
				a = b
				b = t
				dir = -1
			for y in range(maxi(ceili(a.y - 0.5), 0), mini(ceili(b.y - 0.5), h)):
				var x := a.x + (y + 0.5 - a.y) * (b.x - a.x) / (b.y - a.y)
				if not rows.has(y):
					rows[y] = []
				rows[y].append(Vector2(x, dir))
			var steps := int(a.distance_to(b)) + 1
			for k in steps:
				var p := a.lerp(b, float(k) / steps)
				var px := int(p.x)
				var py := int(p.y)
				if px >= 0 and px < w and py >= 0 and py < h:
					mask[py * w + px] = 1
	for y: int in rows:
		var xs: Array = rows[y]
		xs.sort()
		var wind := 0
		for i in xs.size() - 1:
			wind += int(xs[i].y)
			if wind != 0:
				for x in range(maxi(int(xs[i].x), 0), mini(int(xs[i + 1].x) + 1, w)):
					mask[y * w + x] = 1
	return mask

static func _tables() -> void:
	_mutex.lock()
	if _luts.is_empty():
		var l0 := PackedByteArray()
		var l1 := PackedByteArray()
		var l2 := PackedByteArray()
		for c in 256:
			var n: Array[int] = []
			var b := 0
			for i in 8:
				n.append((c >> i) & 1)
				b += n[i]
			var a := 0
			var yokoi := 0
			for i in 8:
				if n[i] == 0 and n[(i + 1) % 8] == 1:
					a += 1
			for i: int in [0, 2, 4, 6]:
				yokoi += (1 - n[i]) - (1 - n[i]) * (1 - n[i + 1]) * (1 - n[(i + 2) % 8])
			var ok := a == 1 and b >= 2 and b <= 6
			# Order: N NE E SE S SW W NW.
			l0.append(1 if ok and n[0] * n[2] * n[4] == 0 and n[2] * n[4] * n[6] == 0 else 0)
			l1.append(1 if ok and n[0] * n[2] * n[6] == 0 and n[0] * n[4] * n[6] == 0 else 0)
			l2.append(1 if yokoi == 1 and b >= 2 else 0)
		_luts = [l0, l1, l2]
	_mutex.unlock()

static func _centre_lines(mask: PackedByteArray, w: int, h: int) -> Array:
	_tables()
	var off := PackedInt32Array([-w, -w + 1, 1, w + 1, w, w - 1, -1, -w - 1])
	var o0 := off[0]
	var o1 := off[1]
	var o3 := off[3]
	var o4 := off[4]
	var o5 := off[5]
	var o7 := off[7]
	# Border stays empty so neighbours never wrap.
	for x in w:
		mask[x] = 0
		mask[(h - 1) * w + x] = 0
	for y in h:
		mask[y * w] = 0
		mask[y * w + w - 1] = 0
	var ink := PackedInt32Array()
	var solid := mask.duplicate()
	var depth := PackedFloat32Array()   ## Chamfer distance to the outline.
	depth.resize(w * h)
	for k in range(w + 1, w * (h - 1) - 1):
		if mask[k]:
			ink.append(k)
			depth[k] = minf(minf(depth[k - 1], depth[k - w]) + 1.0, minf(depth[k - w - 1], depth[k - w + 1]) + 1.41)
	for j in range(ink.size() - 1, -1, -1):
		var k := ink[j]
		depth[k] = minf(depth[k], minf(minf(depth[k + 1], depth[k + w]) + 1.0, minf(depth[k + w + 1], depth[k + w - 1]) + 1.41))
	# Zhang-Suen thinning over a shrinking frontier.
	var front := ink
	var idle := 0
	var step := 0
	var queued := PackedByteArray()
	queued.resize(w * h)
	while idle < 2 and step < 200:
		var lut := _luts[step % 2]
		step += 1
		var gone := PackedInt32Array()
		for k in front:
			if lut[mask[k + o0] | mask[k + o1] << 1 | mask[k + 1] << 2 | mask[k + o3] << 3 | mask[k + o4] << 4 | mask[k + o5] << 5 | mask[k - 1] << 6 | mask[k + o7] << 7]:
				gone.append(k)
		idle = 0 if gone.size() else idle + 1
		for k in gone:
			mask[k] = 0
		var after := PackedInt32Array()
		for k in front:
			if mask[k] and depth[k] <= step * 0.5 + 2.5:
				queued[k] = 1
				after.append(k)
		for k in gone:
			for o in off:
				var q := k + o
				if mask[q] and not queued[q]:
					queued[q] = 1
					after.append(q)
		for k in after:
			queued[k] = 0
		front = after
	var bones := PackedInt32Array()
	for k in ink:
		if mask[k]:
			if _luts[2][mask[k + o0] | mask[k + o1] << 1 | mask[k + 1] << 2 | mask[k + o3] << 3 | mask[k + o4] << 4 | mask[k + o5] << 5 | mask[k - 1] << 6 | mask[k + o7] << 7]:
				mask[k] = 0
			else:
				bones.append(k)
	return _walk(mask, solid, depth, bones, off, w)

## Pixel skeleton to smooth polylines: split at junctions, drop spurs, join the straightest pairs.
static func _walk(mask: PackedByteArray, solid: PackedByteArray, depth: PackedFloat32Array, bones: PackedInt32Array, off: PackedInt32Array, w: int) -> Array:
	var node_of := {}
	var nodes := []   ## {at: Vector2, r: float, px: [int], edges: [int], tip: bool}
	var degree := {}
	for k in bones:
		var n := 0
		for o in off:
			n += mask[k + o]
		degree[k] = n
	for k in bones:
		if degree[k] == 2 or node_of.has(k):
			continue
		var id := nodes.size()
		var group := [k]
		node_of[k] = id
		if degree[k] > 2:
			var i := 0
			while i < group.size():
				for o in off:
					var q: int = group[i] + o
					if mask[q] and not node_of.has(q) and degree[q] > 2:
						node_of[q] = id
						group.append(q)
				i += 1
		var at := Vector2.ZERO
		var r := 0.0
		for g: int in group:
			at += Vector2(g % w, g / w)
			r = maxf(r, depth[g])
		nodes.append({"at": at / group.size(), "r": r, "px": group, "edges": [], "tip": degree[k] <= 1})
	var used := {}
	var edges := []   ## {a, b, pts, dead}
	for id in nodes.size():
		for g: int in nodes[id].px:
			for o in off:
				var q := g + o
				if not mask[q] or used.has(q) or node_of.get(q, -1) == id:
					continue
				var pts := PackedVector2Array([nodes[id].at])
				var prev := g
				var cur := q
				var end := -1
				while true:
					if node_of.has(cur):
						end = node_of[cur]
						break
					used[cur] = true
					pts.append(Vector2(cur % w, cur / w))
					var nxt := -1
					for o2 in off:
						var c := cur + o2
						if not mask[c] or c == prev:
							continue
						if node_of.has(c) and (node_of[c] != id or pts.size() > 3):
							nxt = c
							break
						if not used.has(c) and not node_of.has(c):
							nxt = c
					if nxt < 0:
						break
					prev = cur
					cur = nxt
				if end < 0 or (end == id and pts.size() < 8) or (end < id and pts.size() == 1):
					continue
				pts.append(nodes[end].at)
				nodes[id].edges.append(edges.size())
				nodes[end].edges.append(edges.size())
				edges.append({"a": id, "b": end, "pts": pts, "dead": false})
	# Spurs: short branches that only reach towards a corner of the stroke.
	var order := range(edges.size())
	order.sort_custom(func(i: int, j: int) -> bool: return edges[i].pts.size() < edges[j].pts.size())
	for i: int in order:
		var e: Dictionary = edges[i]
		var a: Dictionary = nodes[e.a]
		var b: Dictionary = nodes[e.b]
		if a.tip == b.tip:
			continue
		var j: Dictionary = b if a.tip else a
		if j.edges.size() >= 3 and e.pts.size() < j.r * 1.2 + 1.5:
			e.dead = true
			a.edges.erase(i)
			b.edges.erase(i)
	# Pair edges at each junction by straightness.
	var link := {}   ## Vector2i(edge, end 0/1) -> same
	for id in nodes.size():
		var uniq := {}
		for i: int in nodes[id].edges:
			if edges[i].a == id:
				uniq[Vector2i(i, 0)] = true
			if edges[i].b == id:
				uniq[Vector2i(i, 1)] = true
		var ends := uniq.keys()
		var pairs := []
		for i in ends.size():
			for j in range(i + 1, ends.size()):
				pairs.append([_heading(edges, ends[i]).dot(_heading(edges, ends[j])), ends[i], ends[j]])
		pairs.sort_custom(func(p: Array, q: Array) -> bool: return p[0] < q[0])
		for p: Array in pairs:
			if link.has(p[1]) or link.has(p[2]) or (p[0] > -0.35 and ends.size() > 2):
				continue
			link[p[1]] = p[2]
			link[p[2]] = p[1]
	var lines := []
	var seen := {}
	for pass_i in 2:   ## Open chains first, then closed ones.
		for i in edges.size():
			if edges[i].dead or seen.has(i):
				continue
			for side in 2:
				if seen.has(i) or (pass_i == 0 and link.has(Vector2i(i, side))):
					continue
				var pts := PackedVector2Array()
				var at := Vector2i(i, side)
				var free := Vector2i(int(nodes[edges[i].b if side else edges[i].a].tip), 0)
				while not seen.has(at.x):
					seen[at.x] = true
					var piece: PackedVector2Array = edges[at.x].pts.duplicate()
					if at.y == 1:
						piece.reverse()
					if pts.size():
						piece = piece.slice(1)
					pts.append_array(piece)
					var out := Vector2i(at.x, 1 - at.y)
					free.y = int(nodes[edges[at.x].b if out.y else edges[at.x].a].tip)
					if not link.has(out):
						break
					at = link[out]
				lines.append([pts, free])
	for k in bones:   ## Rings without any junction (o, 0).
		if used.has(k) or node_of.has(k):
			continue
		var pts := PackedVector2Array()
		var cur := k
		while cur >= 0:
			used[cur] = true
			pts.append(Vector2(cur % w, cur / w))
			var nxt := -1
			for o in off:
				if mask[cur + o] and not used.has(cur + o) and not node_of.has(cur + o):
					nxt = cur + o
			cur = nxt
		if pts.size() > 5:
			pts.append(pts[0])
			lines.append([pts, Vector2i.ZERO])
	for n: Dictionary in nodes:   ## Lone dots.
		if n.tip and degree[n.px[0]] == 0:
			lines.append([PackedVector2Array([n.at - Vector2(n.r * 0.5 + 1.0, 0), n.at + Vector2(n.r * 0.5 + 1.0, 0)]), Vector2i.ZERO])
	var out := []
	for l: Array in lines:
		out.append(_smooth(l[0], l[1], solid, depth, w))
	return out

static func _heading(edges: Array, e: Vector2i) -> Vector2:
	var pts: PackedVector2Array = edges[e.x].pts
	var n := pts.size()
	var k := mini(9, n - 1)
	return (pts[k] - pts[0]).normalized() if e.y == 0 else (pts[n - 1 - k] - pts[n - 1]).normalized()

static func _smooth(p: PackedVector2Array, free: Vector2i, solid: PackedByteArray, depth: PackedFloat32Array, w: int) -> PackedVector2Array:
	var n := p.size()
	var ring := n > 6 and p[0].distance_to(p[n - 1]) < 2.0
	for pass_i in 9:
		var q := p.duplicate()
		for i in range(1, n - 1):
			q[i] = p[i] * 0.4 + (p[i - 1] + p[i + 1]) * 0.3
		if ring:
			q[0] = p[0] * 0.4 + (p[1] + p[n - 2]) * 0.3
			q[n - 1] = q[0]
		p = q
	# Free ends: thinning veers into a corner of the stroke at the very end, so cut that bit and run on straight.
	for side in 2:
		if ring or free[side] == 0 or p.size() < 3:
			continue
		if side == 0:
			p.reverse()
		var tip := p[p.size() - 1]
		var room := 0.0
		for i in range(maxi(p.size() - 14, 0), p.size()):
			room = maxf(room, depth[int(p[i].y + 0.5) * w + int(p[i].x + 0.5)])
		var cut := mini(int(room * 1.1), int(p.size() * 0.35))
		p = p.slice(0, p.size() - cut)
		var last := p[p.size() - 1]
		var dir := (last - p[maxi(p.size() - 10, 0)]).normalized()
		var most := last.distance_to(tip) + room * 1.2
		var far := 0.0
		while far < most:
			var c := last + dir * (far + 1.0)
			var k := int(c.y + 0.5) * w + int(c.x + 0.5)
			if k < 0 or k >= solid.size() or not solid[k]:
				break
			far += 1.0
		if far > 2.5:
			p.append(last + dir * (far - 2.0))
		if side == 0:
			p.reverse()
	n = p.size()
	# Thin out to about three pixels a segment, keeping curves.
	var out := PackedVector2Array([p[0]])
	for i in range(1, n - 1):
		if out[out.size() - 1].distance_to(p[i]) >= 3.0:
			out.append(p[i])
	out.append(p[n - 1])
	return out
