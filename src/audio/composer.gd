extends RefCounted
## Writes and renders original music, one eight-bar section at a time, on a worker thread.
## Everything follows from the station and section numbers, so sections can be cached.
const RATE := 44100
const BARS := 8
const SONG := 9                  ## Sections per song.
const SONGS := 7

## prog entries are scale degrees of minor (0..6); each lasts len bars.
const STATIONS: Array[Dictionary] = [
	{"name": "Afterglow 88", "bpm": 88.0, "gain": 1.16, "progs": [[0, 5, 2, 6], [0, 3, 5, 6], [5, 6, 0, 0], [0, 2, 5, 3], [3, 5, 0, 6]], "len": 2, "roots": [45, 43, 48, 41, 46, 50, 44], "pad": "saw", "swing": 0.0},
	{"name": "Slow Water", "bpm": 60.0, "gain": 0.82, "progs": [[0, 5], [5, 2], [3, 0], [2, 6], [5, 3]], "len": 4, "roots": [50, 45, 48, 43, 52, 46, 41], "pad": "glass", "swing": 0.0},
	{"name": "Night Bus", "bpm": 172.0, "gain": 1.16, "progs": [[0, 5], [0, 3], [5, 6], [0, 6], [3, 5]], "len": 4, "roots": [41, 45, 43, 48, 40, 46, 42], "pad": "saw", "swing": 0.0},
	{"name": "Third Floor", "bpm": 76.0, "gain": 0.92, "progs": [[0, 3, 6, 2], [5, 4, 0, 0], [3, 6, 2, 5], [0, 5, 3, 4], [5, 6, 2, 0]], "len": 1, "roots": [48, 50, 45, 53, 47, 51, 46], "pad": "keys", "swing": 0.16},
]
const MINOR: Array[int] = [0, 2, 3, 5, 7, 8, 10]
## Layer flags per section of a song: p pad, b bass, d drums (D full), l lead, a arpeggio.
const FORM: Array[String] = ["pa", "pbd", "pbDa", "pbDl", "pal", "pbDa", "pbDal", "pbdl", "pa"]

var st: Dictionary
var station := 0
var _notes := {}
var _song := -1
var _carry_l := PackedFloat32Array()
var _carry_r := PackedFloat32Array()
var _combs: Array[PackedFloat32Array] = []
var _cp: Array[int] = [0, 0, 0, 0]
var _lp: Array[float] = [0.0, 0.0, 0.0, 0.0]
var _echo_l := PackedFloat32Array()
var _echo_r := PackedFloat32Array()
var _ep := 0

func _init(which: int) -> void:
	station = which
	st = STATIONS[which]
	for n: int in [2557, 3109, 3727, 4327]:
		var c := PackedFloat32Array()
		c.resize(n)
		_combs.append(c)
	var e := int(RATE * 60.0 / float(st.bpm) * (0.75 if station != 2 else 1.5))
	_echo_l.resize(e)
	_echo_r.resize(e)

static func count() -> int:
	return SONG * SONGS

func frames() -> int:
	return int(RATE * 60.0 / float(st.bpm) * 4.0 * BARS)

# --- Voices ---

static func hz(m: float) -> float:
	return 440.0 * pow(2.0, (m - 69.0) / 12.0)

static func _saw(p: float, d: float) -> float:
	var v := 2.0 * p - 1.0
	if p < d:
		var t := p / d
		v -= t + t - t * t - 1.0
	elif p > 1.0 - d:
		var t := (p - 1.0) / d
		v -= t * t + t + t + 1.0
	return v

## One rendered note; side 0 left, 1 right (slightly different detune).
func _note(kind: String, m: int, dur: float, side := 0) -> PackedFloat32Array:
	var key := "%s%d/%d/%d" % [kind, m, int(dur * 1000.0), side]
	if _notes.has(key):
		return _notes[key]
	var f := hz(m)
	var rel: float = {"saw": 0.9, "glass": 2.2, "keys": 0.5, "bass": 0.06, "sub": 0.09, "lead": 0.35, "pluck": 0.25, "bell": 1.6}.get(kind, 0.3)
	var n := int((dur + rel) * RATE)
	var x := PackedFloat32Array()
	x.resize(n)
	var d := f / RATE
	var p1 := 0.13 + 0.31 * side
	var p2 := 0.57 - 0.2 * side
	var p3 := 0.81
	var lo := 0.0
	var lo2 := 0.0
	var hold := dur * RATE
	var ir := 1.0 / (rel * RATE)
	var det := 0.0032 * (1.0 if side == 0 else -1.0)
	for i in n:
		var t := float(i) / RATE
		var r := 1.0 if i < hold else maxf(1.0 - (i - hold) * ir, 0.0)
		r *= r
		var v := 0.0
		match kind:
			"saw":
				p1 = fmod(p1 + d * (1.0 + det), 1.0)
				p2 = fmod(p2 + d * (1.0 - det * 1.7), 1.0)
				p3 = fmod(p3 + d * 0.5, 1.0)
				v = _saw(p1, d) + _saw(p2, d) + 0.5 * _saw(p3, d)
				var c := 0.12 + 0.12 * minf(t * 0.7, 1.0) + 0.04 * sin(t * 1.3 + side)
				lo += (v - lo) * c
				lo2 += (lo - lo2) * c
				v = lo2 * 0.42 * minf(t * 3.0, 1.0)
			"glass":
				p1 = fmod(p1 + d * (1.0 + det * 0.6), 1.0)
				p2 = fmod(p2 + d * 2.0 * (1.0 - det * 0.4), 1.0)
				p3 = fmod(p3 + d * 3.0, 1.0)
				v = sin(TAU * p1) * 0.6 + sin(TAU * p2) * (0.32 + 0.16 * sin(t * 0.9 + side * 2.0)) + sin(TAU * p3) * 0.14 * (1.0 + sin(t * 1.7 + side))
				v *= minf(t * 0.7, 1.0)
			"keys":
				p1 = fmod(p1 + d * (1.0 + det * 0.3 + 0.0012 * sin(t * 4.1)), 1.0)
				p2 = fmod(p2 + d * 14.0, 1.0)
				v = sin(TAU * p1 + 0.9 * exp(-t * 3.5) * sin(TAU * p1) + 0.12 * exp(-t * 14.0) * sin(TAU * p2)) * exp(-t * 0.9) * minf(t * 220.0, 1.0) * 0.8
			"bass":
				p1 = fmod(p1 + d, 1.0)
				p2 = fmod(p2 + d * 1.004, 1.0)
				v = _saw(p1, d) + 0.6 * _saw(p2, d)
				var c := 0.06 + 0.20 * exp(-t * 9.0)
				lo += (v - lo) * c
				lo2 += (lo - lo2) * c
				v = (lo2 * 0.7 + 0.35 * sin(TAU * p1)) * minf(t * 300.0, 1.0)
			"sub":
				p1 = fmod(p1 + d, 1.0)
				v = sin(TAU * p1)
				v = (v + 0.18 * v * v * v) * 0.8 * minf(t * 200.0, 1.0)
			"lead":
				var vib := 1.0 + 0.004 * sin(t * 33.0) * minf(t * 2.0, 1.0)
				p1 = fmod(p1 + d * vib * (1.0 + det), 1.0)
				p2 = fmod(p2 + d * vib * (1.0 - det), 1.0)
				v = (_saw(p1, d) - _saw(fmod(p1 + 0.35, 1.0), d)) * 0.5 + _saw(p2, d) * 0.4
				lo += (v - lo) * 0.28
				lo2 += (lo - lo2) * 0.28
				v = lo2 * 0.6 * minf(t * 40.0, 1.0)
			"pluck":
				p1 = fmod(p1 + d * (1.0 + det), 1.0)
				v = _saw(p1, d)
				var c := 0.05 + 0.45 * exp(-t * 11.0)
				lo += (v - lo) * c
				lo2 += (lo - lo2) * c
				v = lo2 * exp(-t * 4.0) * minf(t * 400.0, 1.0)
			"bell":
				p1 = fmod(p1 + d, 1.0)
				p2 = fmod(p2 + d * 3.5, 1.0)
				v = sin(TAU * p1 + 1.2 * exp(-t * 5.0) * sin(TAU * p2)) * exp(-t * 2.2) * minf(t * 300.0, 1.0) * 0.6
		x[i] = v * r
	_notes[key] = x
	return x

func _drum(kind: String) -> PackedFloat32Array:
	var key := "drum" + kind
	if _notes.has(key):
		return _notes[key]
	var secs: float = {"kick": 0.4, "snare": 0.35, "hat": 0.07, "open": 0.3, "rim": 0.09, "crash": 2.0}[kind]
	var n := int(secs * RATE)
	var r := RandomNumberGenerator.new()
	r.seed = hash(kind) + station
	var x := PackedFloat32Array()
	x.resize(n)
	var ph := 0.0
	var lo := 0.0
	var lo2 := 0.0
	var soft := station == 3
	for i in n:
		var t := float(i) / RATE
		var w := r.randf() * 2.0 - 1.0
		var v := 0.0
		match kind:
			"kick":
				ph += TAU * (46.0 + 110.0 * exp(-t * 38.0)) / RATE
				lo += (w - lo) * 0.2
				v = sin(ph) * exp(-t * (9.0 if station != 2 else 13.0)) * 0.8 + lo * exp(-t * 180.0) * 0.7
			"snare":
				ph += TAU * (178.0 + 60.0 * exp(-t * 50.0)) / RATE
				lo += (w - lo) * (0.35 if soft else 0.7)
				lo2 += (lo - lo2) * 0.08
				v = sin(ph) * exp(-t * 24.0) * 0.55 + (lo - lo2) * exp(-t * (15.0 if station != 0 else 11.0)) * 0.62
			"rim":
				ph += TAU * 1650.0 / RATE
				lo += (w - lo) * 0.3
				v = (sin(ph) * 0.4 + lo * 0.5) * exp(-t * 70.0)
			_:
				# Difference of two one-poles keeps the top end but not the fizz.
				lo += (w - lo) * (0.42 if soft else 0.75)
				lo2 += (lo - lo2) * 0.42
				v = (lo - lo2) * exp(-t * {"hat": 60.0, "open": 14.0, "crash": 2.6}[kind]) * 1.5
		x[i] = v * minf(i / 20.0, 1.0) * minf((n - i) / 300.0, 1.0)
	_notes[key] = x
	return x

# --- Mixing ---

var _l := PackedFloat32Array()
var _r := PackedFloat32Array()
var _sl := PackedFloat32Array()   ## Reverb send.
var _sr := PackedFloat32Array()
var _duck := PackedInt32Array()

func _put(x: PackedFloat32Array, at: int, gl: float, gr: float, send := 0.0, right: PackedFloat32Array = PackedFloat32Array()) -> void:
	var n := mini(x.size(), _l.size() - at)
	var y := right if not right.is_empty() else x
	if send > 0.0:
		for i in n:
			var a := x[i] * gl
			var b := y[i] * gr
			_l[at + i] += a
			_r[at + i] += b
			_sl[at + i] += a * send
			_sr[at + i] += b * send
	else:
		for i in n:
			_l[at + i] += x[i] * gl
			_r[at + i] += y[i] * gr

func _deg(root: int, d: int) -> int:
	return root + 12 * floori(d / 7.0) + MINOR[posmod(d, 7)]

## Renders a section. Call in order: tails, echo and reverb carry over from the one before.
func render(index: int) -> PackedVector2Array:
	var song := index / SONG
	var sec := index % SONG
	if song != _song:
		_song = song
		_notes.clear()
	var n := frames()
	var tail := RATE * 6
	_l.resize(n + tail)
	_r.resize(n + tail)
	_sl.resize(n + tail)
	_sr.resize(n + tail)
	_l.fill(0.0)
	_r.fill(0.0)
	_sl.fill(0.0)
	_sr.fill(0.0)
	_duck.clear()
	var rs := RandomNumberGenerator.new()
	rs.seed = 7919 * (station + 1) + song * 131
	var root: int = st.roots[song % 7]
	var progs: Array = st.progs
	var pa: Array = progs[(song + rs.randi_range(0, 2)) % progs.size()]
	var pb: Array = progs[(song + 2 + rs.randi_range(0, 1)) % progs.size()]
	var motif: Array[int] = []
	var rhythm: Array[int] = []
	for i in 8:
		motif.append(rs.randi_range(-1, 5))
		rhythm.append(rs.randi_range(0, 2))
	var arp_shape: Array[int] = [0, 2, 4, 7, 4, 2, 7, 4]
	if rs.randf() < 0.5:
		arp_shape = [0, 4, 7, 9, 7, 4, 2, 4]
	var pat := rs.randi_range(0, 2)
	var layers: String = FORM[sec]
	var prog: Array = pb if sec in [3, 4, 7] else pa
	var r := RandomNumberGenerator.new()
	r.seed = rs.seed + sec * 17
	var beat := RATE * 60.0 / float(st.bpm)
	var bar := beat * 4.0
	var cl: int = st.len
	var chords := BARS / cl
	for c in chords:
		var deg: int = prog[c % prog.size()]
		_chord(layers, root, deg, int(c * cl * bar), cl * 4.0 * 60.0 / float(st.bpm), r)
		_bass(layers, root, deg, c * cl * bar, cl, beat, pat, r)
		if layers.contains("a"):
			_arp(root, deg, c * cl * bar, cl, beat, arp_shape, r)
	if layers.contains("l"):
		_lead(root, prog, cl, beat, motif, rhythm, r)
	if layers.contains("d") or layers.contains("D"):
		_drums(layers.contains("D"), beat, pat, sec, r)
	return _finish(n, tail)

func _chord(layers: String, root: int, deg: int, at: int, secs: float, r: RandomNumberGenerator) -> void:
	if not layers.contains("p"):
		return
	var tones: Array[int] = [0, 2, 4]
	if station >= 2:
		tones.append(6)
	if station == 1:
		tones = [0, 4, 6, 8]
	var kind: String = st.pad
	var g: float = {"saw": 0.24 if station == 0 else 0.20, "glass": 0.20, "keys": 0.22}[kind]
	for i in tones.size():
		var m := _deg(root, deg + tones[i])
		# Close voicing around the middle of the keyboard.
		while m > 67:
			m -= 12
		while m < 52:
			m += 12
		var pan := 0.25 * (i - 1.5) / 1.5
		if kind == "keys":
			var hits := [0.0, 2.5] if r.randf() < 0.6 else [0.0, 1.5, 3.0]
			var b := RATE * 60.0 / float(st.bpm)
			for h: float in hits:
				var late := int(r.randf_range(0.004, 0.022) * RATE) + i * 260
				var len: float = 1.6 if h == 0.0 else 0.8
				_put(_note(kind, m, len, 0), at + int(h * b) + late, g * (1.0 - pan), g * (1.0 + pan), 0.25, _note(kind, m, len, 1))
		else:
			_put(_note(kind, m, secs * 0.98, 0), at, g * (1.0 - pan), g * (1.0 + pan), 0.55, _note(kind, m, secs * 0.98, 1))

func _bass(layers: String, root: int, deg: int, at: float, bars: int, beat: float, pat: int, r: RandomNumberGenerator) -> void:
	if not layers.contains("b"):
		if station == 1:
			_put(_note("sub", _deg(root - 12, deg), bars * 4.0 * beat / RATE * 0.9), int(at), 0.10, 0.10)
		return
	var m := _deg(root - 12, deg)
	while m < 29:
		m += 12
	while m > 43:
		m -= 12
	match station:
		0:
			for k in bars * 8:
				if pat == 1 and k % 8 in [3, 6]:
					continue
				var mm := m + (12 if (pat == 2 and k % 4 == 2) or (pat == 0 and k % 8 == 7) else 0)
				_put(_note("bass", mm, 0.20), int(at + k * beat * 0.5), 0.27, 0.27)
		1:
			_put(_note("sub", m, bars * 4.0 * beat / RATE * 0.9), int(at), 0.15, 0.15)
		2:
			var steps: Array = [[0.0, 1.4], [1.75, 0.6], [2.5, 1.3]] if pat != 1 else [[0.0, 2.6], [3.0, 0.8]]
			for b in bars:
				for s: Array in steps:
					var up := 7 if b % 4 == 3 and s[0] > 2.0 else 0
					_put(_note("sub", m + up, s[1] * beat / RATE), int(at + (b * 4.0 + s[0]) * beat), 0.22, 0.22)
		3:
			var steps: Array = [[0.0, 1.2], [1.5 + 0.16, 0.4], [2.5, 0.9]] if pat != 2 else [[0.0, 0.9], [2.0, 0.5], [2.75, 0.6]]
			for b in bars:
				for s: Array in steps:
					_put(_note("sub", m + (12 if s[0] > 2.6 and r.randf() < 0.4 else 0), s[1] * beat / RATE), int(at + (b * 4.0 + s[0]) * beat) + 300, 0.21, 0.21)

func _arp(root: int, deg: int, at: float, bars: int, beat: float, shape: Array[int], r: RandomNumberGenerator) -> void:
	var kind: String = ["pluck", "bell", "pluck", "bell"][station]
	var step: float = [0.25, 1.0, 0.5, 1.0][station]
	var g: float = [0.17, 0.15, 0.20, 0.11][station]
	var n := int(bars * 4.0 / step)
	for k in n:
		if station in [1, 3] and r.randf() < 0.45:
			continue
		if station == 2 and k % 8 in [2, 5]:
			continue
		var m := _deg(root + 12, deg + shape[k % 8])
		while m > 84:
			m -= 12
		var pan := 0.5 * sin(k * 1.9)
		var v := g * r.randf_range(0.7, 1.0) * (1.0 if k % 4 == 0 else 0.8)
		var len := 0.12 if kind == "pluck" else 0.4
		_put(_note(kind, m, len), int(at + k * step * beat), v * (1.0 - pan), v * (1.0 + pan), 0.5)

func _lead(root: int, prog: Array, cl: int, beat: float, motif: Array[int], rhythm: Array[int], r: RandomNumberGenerator) -> void:
	var kind: String = ["lead", "bell", "bell", "keys"][station]
	var g: float = [0.19, 0.17, 0.20, 0.24][station]
	var slow: float = [1.0, 1.0, 2.0, 1.0][station]
	var lens: Array[float] = [1.0, 1.5, 2.0]
	# A four-bar phrase stated twice; the second time it ends on a chord tone.
	for half in 2:
		var pos := 0.0
		var i := 0
		while pos < 15.0:
			var len: float = lens[rhythm[i % 8]] * slow
			var bar := half * 4 + int(pos / 4.0)
			var deg: int = prog[(bar / cl) % prog.size()]
			var d := motif[i % 8]
			if int(pos * 2.0) % 4 == 0:
				d = [0, 2, 4][posmod(d, 3)]
			if half == 1 and pos + len >= 15.0:
				d = 0
			if i % 5 != 4 and (station != 1 or i % 2 == 0):
				var m := _deg(root + 12, deg + d)
				while m > 81:
					m -= 12
				while m < 62:
					m += 12
				var at := int((half * 16.0 + pos) * beat) + int(r.randf_range(0.0, 0.012) * RATE)
				var dur := len * beat / RATE * 0.85
				_put(_note(kind, m, dur, 0), at, g, g * 0.92, 0.6, _note(kind, m, dur, 1))
			pos += len
			i += 1

func _hit(kind: String, at: float, g: float, pan := 0.0, send := 0.0) -> void:
	_put(_drum(kind), int(at), g * (1.0 - pan), g * (1.0 + pan), send)
	if kind == "kick" and g > 0.3:
		_duck.append(int(at))

func _drums(full: bool, beat: float, pat: int, sec: int, r: RandomNumberGenerator) -> void:
	if station == 1:
		return
	if full and sec == 2:
		_hit("crash", 0.0, 0.22, 0.2, 0.3)
	for b in BARS:
		var o := b * 4.0 * beat
		var fill := b == BARS - 1
		match station:
			0:
				for k in 4:
					if full or k % 2 == 0:
						_hit("kick", o + k * beat, 0.62)
				if full:
					_hit("snare", o + beat, 0.46, 0.0, 0.35)
					_hit("snare", o + 3.0 * beat, 0.46, 0.0, 0.35)
				for k in 8:
					_hit("open" if k == 7 and b % 2 == 1 else "hat", o + k * 0.5 * beat, 0.16 if k % 2 == 1 else 0.10, 0.25)
				if fill and full:
					for k in 3:
						_hit("snare", o + (3.25 + k * 0.25) * beat, 0.22 + 0.06 * k, 0.0, 0.3)
			2:
				# Broken two-step; half the ghosts change from bar to bar.
				var kicks: Array = [[0.0, 2.5], [0.0, 1.75, 2.5], [0.0, 2.75]][(pat + (1 if b % 4 == 3 else 0)) % 3]
				for k: float in kicks:
					_hit("kick", o + k * beat, 0.60 if full else 0.42)
				for k: float in [1.0, 3.0]:
					_hit("snare", o + k * beat, 0.44 if full else 0.24, 0.0, 0.15)
				if full:
					for k: float in [0.75, 1.75, 2.25, 3.75]:
						if r.randf() < 0.45:
							_hit("snare", o + k * beat, r.randf_range(0.07, 0.13), -0.1)
				for k in 8:
					_hit("open" if k == 5 and b % 4 == 1 else "hat", o + k * 0.5 * beat, r.randf_range(0.08, 0.15) * (1.2 if k % 2 == 0 else 1.0), 0.3)
				if fill:
					for k: float in [2.25, 2.75, 3.25, 3.5, 3.75]:
						_hit("snare", o + k * beat, 0.2, 0.15)
			3:
				var sw: float = st.swing
				var kicks: Array = [[0.0, 2.5], [0.0, 1.5 + sw, 2.5], [0.0, 2.0, 2.75]][pat]
				for k: float in kicks:
					_hit("kick", o + k * beat + r.randf_range(0.0, 400.0), 0.56)
				if full or b % 2 == 1:
					_hit("snare", o + beat + 500.0, 0.34, 0.0, 0.12)
				else:
					_hit("rim", o + beat + 500.0, 0.3)
				_hit("snare", o + 3.0 * beat + 500.0, 0.34, 0.0, 0.12)
				for k in 8:
					var late := sw * 0.5 * beat if k % 2 == 1 else 0.0
					_hit("hat", o + k * 0.5 * beat + late + r.randf_range(0.0, 300.0), r.randf_range(0.10, 0.17) * (1.0 if k % 2 == 0 else 0.7), 0.2)

func _finish(n: int, tail: int) -> PackedVector2Array:
	for i in _carry_l.size():
		_l[i] += _carry_l[i]
		_r[i] += _carry_r[i]
	_carry_l = _l.slice(n, n + tail)
	_carry_r = _r.slice(n, n + tail)
	# Send tails would need a second carry; they are short and masked, so the dry carry feeds the hall.
	var out := PackedVector2Array()
	out.resize(n)
	var c0 := _combs[0]
	var c1 := _combs[1]
	var c2 := _combs[2]
	var c3 := _combs[3]
	var fb := 0.80 if station != 1 else 0.88
	var wet: float = [0.5, 0.8, 0.4, 0.3][station]
	var ew: float = [0.22, 0.30, 0.18, 0.12][station]
	var g: float = st.gain
	var side := 1.0
	var next := 0
	var depth: float = [0.32, 0.0, 0.25, 0.22][station]
	# Old tape for the lo-fi station: band limit, gentle flutter of level, dust.
	var tape := station == 3
	var tl := 0.0
	var tr := 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 5 + _song
	var hiss := 0.0
	for i in n:
		if next < _duck.size() and i >= _duck[next]:
			next += 1
			side = 1.0 - depth
		side += (1.0 - side) * 0.00022
		var el := _echo_l[_ep]
		var er := _echo_r[_ep]
		var sl := _sl[i]
		var sr := _sr[i]
		# Ping-pong echo.
		_echo_l[_ep] = sr * 0.8 + er * 0.42
		_echo_r[_ep] = sl * 0.8 + el * 0.42
		_ep = _ep + 1 if _ep + 1 < _echo_l.size() else 0
		# Four crossed delay lines with damping.
		var a := c0[_cp[0]]
		var b := c1[_cp[1]]
		var c := c2[_cp[2]]
		var d := c3[_cp[3]]
		var inl := sl + el * 0.4
		var inr := sr + er * 0.4
		_lp[0] += ((a + b - c - d) * 0.5 - _lp[0]) * 0.45
		_lp[1] += ((a - b + c - d) * 0.5 - _lp[1]) * 0.45
		_lp[2] += ((a - b - c + d) * 0.5 - _lp[2]) * 0.45
		_lp[3] += ((a + b + c + d) * 0.5 - _lp[3]) * 0.45
		c0[_cp[0]] = inl + _lp[0] * fb
		c1[_cp[1]] = inr + _lp[1] * fb
		c2[_cp[2]] = inl - _lp[2] * fb
		c3[_cp[3]] = inr - _lp[3] * fb
		_cp[0] = _cp[0] + 1 if _cp[0] < 2556 else 0
		_cp[1] = _cp[1] + 1 if _cp[1] < 3108 else 0
		_cp[2] = _cp[2] + 1 if _cp[2] < 3726 else 0
		_cp[3] = _cp[3] + 1 if _cp[3] < 4326 else 0
		var x := _l[i] * side + (a + c) * wet * 0.35 + el * ew
		var y := _r[i] * side + (b + d) * wet * 0.35 + er * ew
		if tape:
			hiss += (rng.randf() - 0.5 - hiss) * 0.3
			var fl := 1.0 + 0.02 * sin(i * 0.00031) * sin(i * 0.00083)
			tl += (x * fl - tl) * 0.42
			tr += (y * fl - tr) * 0.42
			x = tl + hiss * 0.004
			y = tr + hiss * 0.004
		out[i] = Vector2(tanh(x * g), tanh(y * g)) * 0.89
	_combs[0] = c0
	_combs[1] = c1
	_combs[2] = c2
	_combs[3] = c3
	return out
