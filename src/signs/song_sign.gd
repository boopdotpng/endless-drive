extends Node3D
## The next song, in neon, by the road ahead. Listens to the sibling node "music".
##
## placed    true while a sign stands, or is being built, for the current song.
## unplaced  the song could not be shown in time (parked, no lanes, no room, or driven past unread).
##           Emitted at most once per song; the on-screen card takes over.
##
## The spot comes from the lanes ahead (the autopilot's path when it drives). Three forms: a pole sign beside the
## shoulder, a gantry over a wide one-way carriageway, and a mast over the kerb in town. Every candidate is
## checked against the lanes and, where collision exists, against the world; the check repeats as the car nears.
## CLI: --song=Title|Artist shows a made-up song two seconds in; --signlog prints what happens.

signal unplaced(title: String, artist: String)

enum {POLE, GANTRY, MAST}
const TOWN: Array[String] = ["city", "manhattan", "miami", "charlotte", "dubai"]
const TRY_FOR := 3.0           ## Seconds spent looking for a spot before giving up.
const READ_TIME := 1.8         ## Seconds in readable view that count as read.
const LEGIBLE := 62.0          ## Readable distance in title ems.

var placed := false
var form := POLE
var read := 0.0                ## Seconds the current sign has been readable so far.
var em := 1.6                  ## Title size, metres.
var music: Node
var inline := false            ## Build on the calling thread (faster-than-real-time tests).

var _title := ""
var _artist := ""
var _age := -1.0               ## Seconds since the song came on, -1 when nothing is pending.
var _told := true
var _card_shown := true
var _spot := {}                ## Chosen place: {at, face, posts, form, lift}
var _path := PackedVector3Array()
var _lanes: Array[Lane] = []
var _try := 0
var _task := -1                ## Worker building the sign,
var _plan := -1                ## or measuring the title.
var stat_us := 0               ## Worst main-thread time in one frame.
var _made := {}
var _root: Node3D
var _face: MeshInstance3D
var _steel: MeshInstance3D
var _posts: Array[MeshInstance3D] = []
var _face_mat: ShaderMaterial
var _steel_mat: ShaderMaterial
var _lamp: OmniLight3D
var _power := 0.0
var _appear := 0.0
var _check := 0.0
var _behind := 0.0
var _half := Vector2(4, 2)     ## Half size of the board.
var _slow := 0.0               ## Seconds spent (nearly) standing with a song waiting.
var _demo := ""
var _verbose := false
var _demo_t := 0.0
var _pace := 0.0               ## Speed the sign is planned for, m/s.

func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	Game.origin_shifted.connect(_on_shift)
	Game.mode_changed.connect(func(_m: String) -> void: _give_up(); _clear())
	Game.car_reset.connect(func() -> void: _check = 0.0)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--song="):
			_demo = a.trim_prefix("--song=")
		_verbose = _verbose or a == "--signlog"
	inline = DisplayServer.get_name() == "headless"
	_find_music.call_deferred()
	_plan = WorkerThreadPool.add_task(_lay_out, false, "song sign fonts")   ## Loads the fonts ahead of the first song.

func _find_music() -> void:
	music = get_node_or_null("../music")
	if music:
		music.song_changed.connect(announce)

## Also callable by hand.
func announce(title: String, artist: String) -> void:
	_clear()
	_title = title.strip_edges()
	_artist = artist.strip_edges()
	_told = _title == ""
	_card_shown = _told
	_age = 0.0 if _title != "" else -1.0
	_try = 0
	_path.clear()
	_slow = 0.0
	_made = {}
	if _title != "":
		var manual := music != null and "last_skip_msec" in music and (Time.get_ticks_msec() - int(music.last_skip_msec)) < 3500
		if manual:
			_card_shown = true
			_log("manual skip card: " + _title)
			unplaced.emit(_title, _artist)
		if inline:
			_lay_out()
		else:
			_plan = WorkerThreadPool.add_task(_lay_out, true, "song sign text")

func _give_up() -> void:
	if not _told:
		_told = true
		if not _card_shown:
			_card_shown = true
			_log("unplaced: " + _title)
			unplaced.emit(_title, _artist)
	_age = -1.0
	placed = false

func _finish_tasks() -> void:
	for id: int in [_task, _plan]:
		if id >= 0:
			WorkerThreadPool.wait_for_task_completion(id)
	_task = -1
	_plan = -1

func _clear() -> void:
	_finish_tasks()
	if _root:
		_root.queue_free()
	_root = null
	_face = null
	_steel = null
	_lamp = null
	_posts.clear()
	_spot = {}
	placed = false
	_power = 0.0
	_appear = 0.0
	_behind = 0.0
	read = 0.0

func _exit_tree() -> void:
	_finish_tasks()

func _on_shift(o: Vector3) -> void:
	if _root:
		_root.position += o
	if _spot.has("at"):
		_spot.at += o
	for i in _path.size():
		_path[i] += o

func _process(dt: float) -> void:
	if _demo != "":
		_demo_t += dt
		if _demo_t > 2.0:
			announce(_demo.get_slice("|", 0), _demo.get_slice("|", 1))
			_demo = ""
	if Game.car == null or Game.world == null:
		return
	if _age >= 0.0:
		_age += dt
	if _plan >= 0:
		if not WorkerThreadPool.is_task_completed(_plan):
			return
		WorkerThreadPool.wait_for_task_completion(_plan)
		_plan = -1
	if _task >= 0:
		if WorkerThreadPool.is_task_completed(_task):
			WorkerThreadPool.wait_for_task_completion(_task)
			_task = -1
			_raise()
		return
	if _root:
		_run(dt)
	elif _age >= 0.0 and not _told:
		# Parked or crawling: nobody will reach a sign.
		if Game.car.linear_velocity.length() < 3.0:
			_slow += dt
			if _slow > 0.35:
				_give_up()
		elif _timed_search():
			placed = true
			if inline:
				_build()
				_raise()
			else:
				_task = WorkerThreadPool.add_task(_build, true, "song sign")
		elif (_try >= 3 and _lanes.is_empty()) or _age - _slow > TRY_FOR + (6.0 if _made.has("steel") else 0.0):
			_give_up()

# ---------------------------------------------------------------- where

func _timed_search() -> bool:
	var t0 := Time.get_ticks_usec()
	var ok := _search()
	stat_us = maxi(stat_us, Time.get_ticks_usec() - t0)
	return ok

## One candidate per frame, so nothing hitches. True when _spot is good.
func _search() -> bool:
	var car := Game.car
	var k := _try % 10
	if k == 0 or _path.size() < 2:
		_pace = 0.0
		_lanes = Game.world.get_lanes(car.global_position, 480.0)
		_path = _road_ahead(430.0)
		# Plan for the speed the road invites when the car is still gathering pace.
		_pace = maxf(car.linear_velocity.length(), _limit_here() * 0.7)
		em = clampf(_pace * 0.098, 1.7, 1.75 if Game.mode in TOWN else 3.3)
	var v := _pace
	_try += 1
	if _path.size() < 2:
		return false
	var want: float = clampf(v * 6.6, 100.0, 310.0) * [1.0, 1.08, 0.93, 1.16, 0.86, 1.25, 0.8, 1.3, 0.72, 0.62][k]
	var i := 0
	var run := 0.0
	while i < _path.size() - 2 and run < want:
		run += _path[i].distance_to(_path[i + 1])
		i += 1
	if run < maxf(want * 0.8, minf(v * 3.2, 60.0)):
		return false
	if _view_time(i, v) < (3.2 if _try <= 10 else 2.3):
		return false
	return _try_at(i, v)

## Seconds during which the spot would be close enough to read and roughly straight ahead.
func _view_time(i: int, v: float) -> float:
	var at := _path[i]
	var metres := 0.0
	for j in range(1, i):
		var step := _path[j] - _path[j - 1]
		var to := at - _path[j]
		var d := to.length()
		if d < em * LEGIBLE and d > 8.0 and to.dot(step) > 0.86 * d * step.length():
			metres += step.length()
	return metres / maxf(v, 3.0)

## Speed limit of the lane the car is in.
func _limit_here() -> float:
	var p := Game.car.global_position
	var fwd := -Game.car.global_basis.z
	var best := 25.0
	var speed := 0.0
	for l in _lanes:
		for i in l.points.size() - 1:
			var a := l.points[i]
			if absf(a.x - p.x) > 60.0 or absf(a.z - p.z) > 60.0 or (l.points[i + 1] - a).dot(fwd) < 0.0:
				continue
			var d := Geometry3D.get_closest_point_to_segment(p, a, l.points[i + 1]).distance_squared_to(p)
			if d < best:
				best = d
				speed = l.speed
	return speed

## Points along the route: the autopilot's own, or the nearest lane followed straight on.
func _road_ahead(length: float) -> PackedVector3Array:
	var car := Game.car
	var pilot := get_node_or_null("../autopilot")
	if pilot and pilot.active and pilot.path.size() - pilot.at > 12:
		return pilot.path.slice(pilot.at, pilot.at + int(length / 3.0))
	var p := car.global_position
	var fwd := car.linear_velocity.normalized()
	var best := 1e9
	var lane: Lane
	var from := 0
	var by_id := {}
	for l in _lanes:
		by_id[l.id] = l
		for i in l.points.size() - 1:
			var gap := absf(l.points[i].x - p.x) + absf(l.points[i].z - p.z)
			if gap > 90.0:
				continue
			var d := Geometry3D.get_closest_point_to_segment(p, l.points[i], l.points[i + 1]).distance_to(p) + 14.0 * (1.0 - fwd.dot((l.points[i + 1] - l.points[i]).normalized()))
			if d < best:
				best = d
				lane = l
				from = i + 1
	var out := PackedVector3Array()
	if lane == null or best > 22.0:
		return out
	out.append(p)
	var left := length
	for hop in 60:
		for i in range(from, lane.points.size()):
			var q := lane.points[i]
			var step := out[out.size() - 1].distance_to(q)
			if step < 0.5:
				continue
			out.append(q)
			left -= step
			if left < 0.0:
				return out
		if out.size() < 2:
			return out
		var dir := (out[out.size() - 1] - out[out.size() - 2]).normalized()
		var turn := -2.0
		var pick: Lane
		for id in lane.next:
			var n: Lane = by_id.get(id)
			if n and n.points.size() > 1:
				var t := dir.dot((n.points[mini(3, n.points.size() - 1)] - n.points[0]).normalized())
				if t > turn:
					turn = t
					pick = n
		if pick == null:
			return out
		lane = pick
		from = 0
	return out

func _try_at(i: int, v: float) -> bool:
	var p := _path[i]
	var dir := (_path[mini(i + 1, _path.size() - 1)] - _path[maxi(i - 2, 0)])
	dir.y = 0.0
	dir = dir.normalized()
	var right := dir.cross(Vector3.UP)
	# Every lane passing here, as sideways offset from ours.
	var with_us: Array[Vector2] = [Vector2(0, 3.5)]   ## offset, width
	var others: Array[Vector2] = []
	var speed := v
	for l in _lanes:
		var pts := l.points
		var n := pts.size()
		if n < 2:
			continue
		var skip := 1
		var j := 0
		while j < n - 1:
			var gap := maxf(absf(pts[j].x - p.x), absf(pts[j].z - p.z))
			var span := absf(pts[j].x - pts[j + 1].x) + absf(pts[j].z - pts[j + 1].z)
			if gap < 34.0 + span and absf(pts[j].y - p.y) < 9.0:
				var c := Geometry3D.get_closest_point_to_segment(p, pts[j], pts[j + 1])
				var off := c - p
				var along := off.dot(dir)
				var side := off.dot(right)
				if absf(along) < 7.0 and absf(side) < 30.0:
					var d := pts[j + 1] - pts[j]
					d.y = 0.0
					var face := d.normalized().dot(dir)
					if face > 0.94:
						with_us.append(Vector2(side, l.width))
						if absf(side) < 1.0:
							speed = l.speed
					else:
						others.append(Vector2(side, l.width))
						if absf(face) < 0.8:
							return false          ## A junction: keep it clear.
			skip = clampi(int((gap - 40.0) / maxf(span, 1.0)), 1, 40)
			j += skip
	var lo := -1.75
	var hi := 1.75
	for pass_i in 6:   ## Grow over neighbours that touch.
		for o in with_us:
			if o.x > hi and o.x - o.y * 0.5 < hi + 1.0:
				hi = o.x + o.y * 0.5
			if o.x < lo and o.x + o.y * 0.5 > lo - 1.0:
				lo = o.x - o.y * 0.5
	var forms := [POLE, MAST]
	if speed > 23.0 and hi - lo > 6.5:
		forms = [GANTRY, POLE, MAST]
	elif Game.mode in TOWN:
		forms = [MAST, POLE]
	if _try <= 6:
		forms.resize(1)       ## The right form for the road first; make do later.
	# Turned to where the driver will be while reading it.
	var back := 0.0
	var b := i
	while b > 0 and back < em * LEGIBLE * 0.5:
		back += _path[b].distance_to(_path[b - 1])
		b -= 1
	var eye := _path[b]
	var size: Vector2 = _made.board * em
	for f: int in forms:
		var posts: Array[Vector3] = []
		var x := 0.0
		var y := 3.3
		match f:
			GANTRY:
				if hi - lo > 27.0:
					continue
				x = clampf(0.0, lo + size.x * 0.5, maxf(hi - size.x * 0.5, lo + size.x * 0.5))
				y = 6.4
				posts = [p + right * (hi + 2.2), p + right * (lo - 1.6)]
			MAST:
				# Over the kerb, or as far in as the house fronts push it.
				x = minf(hi + 0.8, _wall(p + Vector3.UP * (6.2 + size.y * 0.5), right) - size.x * 0.5 - 0.5)
				if x + size.x * 0.5 < hi or x < -2.0:
					continue
				y = 6.2
				posts = [p + right * (hi + 1.5)]
			POLE:
				x = hi + 2.6 + size.x * 0.5
				posts = [p + right * (x - size.x * 0.28), p + right * (x + size.x * 0.28)]
		var ok := true
		for post in posts:
			var s := (post - p).dot(right)
			for o in with_us + others:
				if absf(o.x - s) < o.y * 0.5 + 0.7:
					ok = false
		if f == POLE:
			for o in with_us + others:
				if o.x + o.y * 0.5 > hi + 2.0 and o.x - o.y * 0.5 < x + size.x * 0.5:
					ok = false
		if not ok:
			_log("form %d: a lane is in the way (%.1f .. %.1f)" % [f, lo, hi])
			continue
		var at := p + right * x
		var to_eye := eye - at
		to_eye.y = 0.0
		var face := to_eye.normalized()
		if f == GANTRY:
			face = (-dir * 3.0 + face).normalized()
		elif f == MAST:
			face = (-dir + face).normalized()
		if f == POLE:
			# Square to the board, which is turned to the driver, so no post crosses its face.
			var across := Vector3.UP.cross(face).normalized() * size.x * 0.28
			posts = [at + across, at - across]
		var spot := {"at": at, "face": face, "posts": posts, "form": f, "y": y, "size": size, "dir": dir, "right": right, "x": x, "gap": hi + 1.5}
		if _blocked(spot, eye):
			_log("form %d: blocked" % f)
			continue
		form = f
		_spot = spot
		return true
	return false

## Free width to the right at this height, 40 when nothing is there or collision is not loaded yet.
func _wall(p: Vector3, right: Vector3) -> float:
	var hit := _ray(p, p + right * 40.0)
	return 40.0 if hit.is_empty() else hit.position.distance_to(p)

func _ray(a: Vector3, b: Vector3) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(a, b, 1)
	return get_world_3d().direct_space_state.intersect_ray(q)

## Anything solid where the board or the posts go, or between the reading point and the board.
func _blocked(s: Dictionary, eye: Vector3) -> bool:
	var space := get_world_3d().direct_space_state
	var q := PhysicsShapeQueryParameters3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(s.size.x, s.size.y * 0.9, 1.0)
	q.shape = box
	q.collision_mask = 1
	var c: Vector3 = s.at + Vector3.UP * (s.y + s.size.y * 0.5)
	q.transform = Transform3D(Basis.looking_at(-s.face), c)
	var hit := space.intersect_shape(q, 1)
	if not hit.is_empty():
		_log("  board meets %s" % hit[0].collider)
		return true
	for i: int in s.posts.size():
		var post: Vector3 = s.posts[i]
		# A gantry's left leg may stand on the median barrier.
		var from := 4.5 if s.form == GANTRY and i == 1 else 1.6
		box = BoxShape3D.new()
		box.size = Vector3(0.7, s.y - from, 0.7)
		q.shape = box
		q.transform = Transform3D(Basis.IDENTITY, post + Vector3.UP * (from + box.size.y * 0.5))
		hit = space.intersect_shape(q, 1)
		if not hit.is_empty():
			_log("  post meets %s at %s" % [hit[0].collider, post - s.at])
			return true
	var sight := _ray(eye + Vector3.UP * 1.6, c + (eye - c).normalized() * 1.0)
	if not sight.is_empty():
		_log("  hidden by %s" % sight.collider)
	return not sight.is_empty()

# ---------------------------------------------------------------- what

## Worker: title broken into lines, artist, and the board they need, all in title ems.
func _lay_out() -> void:
	var most := 6.0 if Game.mode in TOWN else 7.6
	var lines := wrap_title(_title, "script", most)
	var width := 0.0
	for l in lines:
		width = maxf(width, NeonText.measure(l, "script"))
	var shrink := minf(1.0, most * 1.12 / width)
	width *= shrink
	var by := shorten(_artist, "sans", maxf(width, 4.5) / 0.36)
	var by_w := NeonText.measure(by, "sans") * 0.40 if by != "" else 0.0
	var fit := minf(1.0, maxf(width, 4.5) / maxf(by_w, 0.1))
	var w := maxf(maxf(width, by_w * fit), 3.2) + 1.5
	var h: float = 1.02 * shrink * lines.size() + (0.72 if by != "" else 0.0) + 0.95
	_made = {"lines": lines, "by": by, "shrink": shrink, "by_em": 0.40 * fit, "board": Vector2(w, h)}

## One or two lines no wider than most ems (a little over is allowed), dropping "(feat. ...)" and the like first.
static func wrap_title(s: String, style: String, most: float) -> PackedStringArray:
	if NeonText.measure(s, style) <= most:
		return [s]
	for round_i in 2:
		var best := PackedStringArray()
		var least := 1e9
		var cjk := RegEx.create_from_string("[\\x{3040}-\\x{30ff}\\x{3400}-\\x{9fff}\\x{ac00}-\\x{d7af}]").search(s) != null
		for i in range(1, s.length()):
			if s[i] != " " and not (cjk and s.unicode_at(i) > 0x2fff and s.unicode_at(i - 1) > 0x2fff):
				continue
			var a := s.left(i).strip_edges()
			var b := s.substr(i).strip_edges()
			if a.length() * 5 < b.length() or b.length() * 5 < a.length():
				continue
			var m := maxf(NeonText.measure(a, style), NeonText.measure(b, style))
			if m < least:
				least = m
				best = [a.trim_suffix(" -").trim_suffix(" –").trim_suffix(" —"), b.trim_prefix("- ").trim_prefix("– ").trim_prefix("— ")]
		if least <= most * 1.12:
			return best
		var trimmed := RegEx.create_from_string("\\s*([\\(\\[（].*|\\s[-–—]\\s.*)$").sub(s, "")
		if round_i == 1 or trimmed == s or trimmed.length() < 2:
			break
		s = trimmed
		if NeonText.measure(s, style) <= most:
			return [s]
	# Still too long: fill the first line, shorten the second.
	var cut := 0
	for i in range(1, s.length()):
		if s[i] == " " and NeonText.measure(s.left(i), style) <= most * 1.05:
			cut = i
	if cut == 0:
		return [shorten(s, style, most * 1.1)]
	return [s.left(cut), shorten(s.substr(cut + 1), style, most * 1.05)]

static func shorten(s: String, style: String, most: float) -> String:
	if NeonText.measure(s, style) <= most:
		return s
	var lo := 1
	var hi := s.length()
	while lo < hi:
		var mid := (lo + hi + 1) / 2
		if NeonText.measure(s.left(mid).strip_edges() + "…", style) <= most:
			lo = mid
		else:
			hi = mid - 1
	return s.left(lo).strip_edges(false, true).rstrip(",;:-") + "…"

static func round_rect(half: Vector2, r: float, at := Vector2.ZERO) -> PackedVector2Array:
	var out := PackedVector2Array()
	for c in 4:
		var mid := Vector2((half.x - r) * (1 if c < 2 else -1), (half.y - r) * (1 if c == 1 or c == 2 else -1))
		for i in 9:
			var a := -PI * 0.5 + c * PI * 0.5 + i * PI / 16.0
			out.append(at + mid + Vector2(cos(a), sin(a)) * r)
	out.append(out[0])
	return out

## Worker: texture, board and steel in local space (origin on the ground under the board, facing +Z).
func _build() -> void:
	var board: Vector2 = _made.board * em
	var y0: float = _spot.y
	var c := Vector2(0, y0 + board.y * 0.5)
	var strokes := []
	var lines: PackedStringArray = _made.lines
	var e: float = em * _made.shrink
	var y := y0 + board.y - 0.45 * em - 0.80 * e
	for l in lines:
		var t := NeonText.trace(l, "script")
		strokes.append_array(NeonText.place(t, Vector2(-t.width * 0.5 * e, y), e, 0.0, hash(_title), false))
		y -= 1.02 * e
	if _made.by != "":
		var t := NeonText.trace(_made.by, "sans")
		var s: float = _made.by_em * em
		var by := y0 + 0.62 * em
		strokes.append_array(NeonText.place(t, Vector2(-t.width * 0.5 * s, by), s, 1.0, 1, false))
	var edge := board * 0.5 - Vector2.ONE * 0.20 * em
	strokes.append(NeonText.tube(round_rect(edge, 0.42 * em, c), 0.5, 1.0, 0.9))
	_made.panel = NeonText.panel(strokes, Rect2(c - board * 0.5, board), clampf(46.0 / em, 14.0, 40.0), 0.24 * em)
	_made.steel = _steelwork(board, y0)

func _steelwork(board: Vector2, y0: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var dark := Color(0.20, 0.20, 0.23)
	var steel := Color(0.34, 0.35, 0.38)
	var w := board.x
	var h: float = board.y
	# Cabinet: shallow box with a lip round the face.
	_beam(st, Vector3(-w * 0.5, y0 + h * 0.5, -0.24), Vector3(w * 0.5, y0 + h * 0.5, -0.24), Vector2(h, 0.36), dark)
	for s: float in [-1.0, 1.0]:
		_beam(st, Vector3(-w * 0.5 - 0.06, y0 + h * (0.5 + 0.5 * s), -0.12), Vector3(w * 0.5 + 0.06, y0 + h * (0.5 + 0.5 * s), -0.12), Vector2(0.12, 0.40), steel)
		_beam(st, Vector3(w * 0.5 * s, y0, -0.12), Vector3(w * 0.5 * s, y0 + h, -0.12), Vector2(0.12, 0.40), steel)
	var inv: Basis = Basis.looking_at(-_spot.face).inverse()
	match int(_spot.form):
		GANTRY:
			# Box truss between the two legs.
			var a: Vector3 = inv * (_spot.posts[0] - _spot.at)
			var b: Vector3 = inv * (_spot.posts[1] - _spot.at)
			var ty := y0 + h * 0.5
			for dy: float in [-0.7, 0.7]:
				for dz: float in [-0.75, -1.6]:
					_beam(st, a + Vector3(0, ty + dy, dz), b + Vector3(0, ty + dy, dz), Vector2(0.13, 0.13), steel)
			var n := maxi(int(a.distance_to(b) / 1.4), 4)
			for i in n:
				var p := a.lerp(b, float(i) / n)
				var q := a.lerp(b, float(i + 1) / n)
				var up := 0.7 if i % 2 else -0.7
				for dz: float in [-0.75, -1.6]:
					_beam(st, p + Vector3(0, ty - up, dz), q + Vector3(0, ty + up, dz), Vector2(0.07, 0.07), steel)
				_beam(st, p + Vector3(0, ty + 0.7, -0.75), p + Vector3(0, ty + 0.7, -1.6), Vector2(0.06, 0.06), steel)
			for leg: Vector3 in [a, b]:
				_beam(st, leg + Vector3(0, ty - 1.0, -1.17), leg + Vector3(0, ty + 1.0, -1.17), Vector2(0.55, 1.1), dark)
		MAST:
			var a: Vector3 = inv * (_spot.posts[0] - _spot.at)
			_beam(st, a + Vector3(0, 0, -0.75), a + Vector3(0, y0 + h * 0.9, -0.75), Vector2(0.36, 0.36), dark)
			for k: float in [0.2, 0.8]:
				_beam(st, Vector3(-w * 0.44, y0 + h * k, -0.55), Vector3(w * 0.44, y0 + h * k, -0.55), Vector2(0.14, 0.16), steel)
			_beam(st, a + Vector3(0, y0 + h * 0.9, -0.75), Vector3(-w * 0.4, y0 + h * 0.8, -0.6), Vector2(0.07, 0.07), steel)
		POLE:
			for post: Vector3 in _spot.posts:
				var a: Vector3 = inv * (post - _spot.at)
				_beam(st, a + Vector3(0, y0 - 0.1, -0.5), a + Vector3(0, y0 + h + 0.5, -0.5), Vector2(0.26, 0.26), dark)
	return st.commit()

static func _beam(st: SurfaceTool, a: Vector3, b: Vector3, t: Vector2, col: Color) -> void:
	var d := (b - a).normalized()
	var u := Vector3.UP if absf(d.y) < 0.9 else Vector3.RIGHT
	var r := d.cross(u).normalized()
	u = r.cross(d)
	# t.x is measured along u, t.y along r.
	var o := [u * t.x * 0.5 + r * t.y * 0.5, u * t.x * 0.5 - r * t.y * 0.5, -u * t.x * 0.5 - r * t.y * 0.5, -u * t.x * 0.5 + r * t.y * 0.5]
	for i in 4:
		var p: Vector3 = o[i]
		var q: Vector3 = o[(i + 1) % 4]
		_quad(st, a + p, b + p, b + q, a + q, (p + q).normalized(), col)
	_quad(st, a + o[0], a + o[1], a + o[2], a + o[3], -d, col)
	_quad(st, b + o[0], b + o[1], b + o[2], b + o[3], d, col)

static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, col: Color) -> void:
	var flip := (b - a).cross(c - a).dot(n) > 0.0
	for p: Vector3 in ([a, c, b, a, d, c] if flip else [a, b, c, a, c, d]):
		st.set_normal(n)
		st.set_color(col)
		st.add_vertex(p)

# ---------------------------------------------------------------- live

func _raise() -> void:
	if _spot.is_empty():
		return
	# A busy machine can finish the lettering too late for the chosen spot: look further on.
	if (_spot.at - Game.car.global_position).dot(_spot.dir) < Game.car.linear_velocity.length() * 3.6:
		placed = false
		_spot = {}
		_path.clear()
		_try = 0
		if _age > 9.0:
			_give_up()
		return
	_root = Node3D.new()
	add_child(_root)
	_root.global_transform = Transform3D(Basis.looking_at(-_spot.face), _spot.at)
	_face = MeshInstance3D.new()
	NeonText.apply_panel(_face, _made.panel, 0.031 * em)
	_face.position.z = 0.0
	_face.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_face_mat = _face.material_override
	_face_mat.set_shader_parameter("energy", 4.6)
	_face_mat.set_shader_parameter("day_level", 0.8)
	_steel_mat = ShaderMaterial.new()
	_steel_mat.shader = load("res://src/signs/sign_steel.gdshader")
	_steel = MeshInstance3D.new()
	_steel.mesh = _made.steel
	_steel.material_override = _steel_mat
	_root.add_child(_steel)
	_root.add_child(_face)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_beam(st, Vector3(0, -0.5, 0), Vector3(0, 0.5, 0), Vector2.ONE, Color(0.20, 0.20, 0.23))
	var post_box := st.commit()
	for post: Vector3 in _spot.posts:
		var m := MeshInstance3D.new()
		m.mesh = post_box
		m.material_override = _steel_mat
		var l: Vector3 = _root.global_basis.inverse() * (post - _spot.at)
		m.set_meta("foot", l)
		_root.add_child(m)
		_posts.append(m)
	_stand()
	_lamp = OmniLight3D.new()
	_lamp.position = Vector3(0, _spot.y - 0.2, em * 2.0)
	_lamp.omni_range = 9.0 + em * 5.0
	_lamp.light_energy = 0.0
	_lamp.visible = false
	_lamp.light_specular = 0.4
	_root.add_child(_lamp)
	_half = _made.board * em * 0.5
	_log("form %d up, %.0f m ahead at %.0f km/h, search %.2f ms" % [form, _spot.at.distance_to(Game.car.global_position), Game.car.speed * 3.6, stat_us / 1000.0])
	_check = 0.4
	_made.erase("panel")
	_made.erase("steel")
	_drive_material()

## Posts reach the ground where it is known, and well below the road where it is not (slopes, water).
func _stand() -> void:
	for m in _posts:
		var l: Vector3 = m.get_meta("foot")
		var foot := _root.global_transform * l
		var z: float = {POLE: -0.5, GANTRY: -1.17, MAST: -0.75}[form]
		var top: float = _spot.y - 0.1 + (_made.board.y * em * 0.5 if form == GANTRY else 0.0)
		var hit := _ray(foot + Vector3.UP * 2.0, foot + Vector3.DOWN * 25.0)
		var low := -5.0 if hit.is_empty() else clampf(hit.position.y - foot.y - 0.6, -25.0, 1.5)
		var t := Vector3(0.26, top - low, 0.26)
		if form == GANTRY:
			t = Vector3(0.45, top - low, 0.55)
		elif form == MAST:
			t = Vector3(0.36, top - low, 0.36)
		m.scale = t
		m.position = Vector3(l.x, (top + low) * 0.5, l.z + z)

func _run(dt: float) -> void:
	var car := Game.car
	var to := _root.global_position - car.global_position
	var dist := to.length()
	var fwd := -car.global_basis.z
	var v := car.linear_velocity
	var ahead := to.dot(_spot.dir) > -1.0
	var limit := em * LEGIBLE
	_appear = move_toward(_appear, 1.0, dt / 0.9)
	# Wake the tubes about a second and a half before the letters can be read.
	if ahead and dist < limit * 1.12 + v.length() * 1.8:
		_power = move_toward(_power, 1.0, dt / 1.7)
	elif not ahead:
		_behind += dt
		if dist > 25.0:
			_power = move_toward(_power, 0.0, dt / 2.5)
	if _power > 0.8 and _in_view(to, dist, fwd, limit):
		read += dt
		if read > READ_TIME and not _told:
			_log("read at %.0f m" % dist)
			_told = true
	# Not going to be read: the car stopped, turned off or passed it. Hand over to the card.
	if not _told and (not ahead or (_age > 6.0 and v.length() < 2.0) or _age > 24.0 or dist > 520.0 or (_age > 4.0 and v.length() > 4.0 and v.dot(to) < 0.0)):
		_give_up()
	_check -= dt
	if _check <= 0.0 and ahead and dist < 170.0:
		_check = 0.5
		_stand()
		var eye := car.global_position if dist > 30.0 else _root.global_position + (_spot.face as Vector3) * 12.0
		if form == MAST and read < 0.5:
			var mid: Vector3 = _spot.posts[0] - _spot.right * _spot.gap + Vector3.UP * (_spot.y + _half.y)
			var x := _wall(mid, _spot.right) - _half.x - 0.5
			var shift := minf(x - _spot.x, 0.0)
			if shift < -0.05 and _spot.x + shift > -2.5:
				_spot.x += shift
				_spot.at += _spot.right * shift
				_root.position += _spot.right * shift
				for m in _posts:
					m.set_meta("foot", (m.get_meta("foot") as Vector3) - _root.global_basis.inverse() * (_spot.right * shift))
				_stand()
		if read < 0.5 and dist > 20.0 and _blocked(_spot, eye):
			# Lift clear of a bank or a wall; if that fails, bow out.
			_spot.y += 1.6
			_spot.lift = _spot.get("lift", 0.0) + 1.6
			if _spot.lift > 3.3 or _blocked(_spot, eye):
				_log("blocked at %.0f m" % dist)
				_give_up()
				_clear()
				return
			_face.position.y = _spot.lift
			_steel.position.y = _spot.lift
			_stand()
	if (_behind > 5.0 and dist > 60.0) or dist > 700.0:
		_clear()
		_age = -1.0
		return
	_drive_material()

## Can it be read right now? Judged from the camera in use, which in self-driving may be a trackside one.
func _in_view(to: Vector3, dist: float, fwd: Vector3, limit: float) -> bool:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return dist < limit and to.dot(_spot.dir) > 0.0 and fwd.dot(to / maxf(dist, 1.0)) > 0.8
	var c := _root.to_global(Vector3(0, _spot.y + _half.y, 0))
	var eye := cam.global_position - c
	var zoom := tan(deg_to_rad(31.0)) / tan(deg_to_rad(cam.fov * 0.5))
	return eye.length() < limit * zoom and eye.normalized().dot(_root.global_basis.z) > 0.45 and cam.is_position_in_frustum(c)

## For the cinema: true while the sign ahead still wants reading, so a view past the car's nose is worth holding.
func wants_view() -> bool:
	return _root != null and not _told and (_root.global_position - Game.car.global_position).length() < em * LEGIBLE * 1.3

func _log(what: String) -> void:
	if _verbose:
		print("SIGN %.1fs %s" % [_age, what])

func _drive_material() -> void:
	var tint: Color = music.tint if music and "tint" in music else Color(1.0, 0.15, 0.6)
	# Neon needs a hue: lift greys and dark covers a little.
	var c := Color.from_hsv(tint.h, clampf(tint.s, 0.35, 0.95), 1.0)
	var h := fposmod(c.h + 0.46, 1.0)
	if h > 0.18 and h < 0.45:
		h = 0.50           ## Cyan rather than green.
	var frame := Color.from_hsv(h, 0.80, 1.0)
	_face_mat.set_shader_parameter("color_a", c)
	_face_mat.set_shader_parameter("color_b", c.lerp(Color(1.0, 0.88, 0.72), 0.72))
	_face_mat.set_shader_parameter("color_c", frame)
	_face_mat.set_shader_parameter("power", _power)
	_face_mat.set_shader_parameter("appear", _appear)
	var lit := smoothstep(0.1, 1.0, _power)
	_steel_mat.set_shader_parameter("tint", c)
	_steel_mat.set_shader_parameter("face_y", _root.global_position.y + _spot.y + _half.y)
	_steel_mat.set_shader_parameter("glow", lit)
	_steel_mat.set_shader_parameter("appear", _appear)
	var near := 1.0 - smoothstep(70.0, 110.0, _root.global_position.distance_to(Game.car.global_position))
	_lamp.light_color = c
	_lamp.light_energy = 3.0 * lit * near * lerpf(0.15, 1.0, Game.night_amount())
	_lamp.visible = _lamp.light_energy > 0.02
