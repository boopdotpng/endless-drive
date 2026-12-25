extends RefCounted
## The highway's centreline: an endless chain of clothoid-in, arc, clothoid-out curves.
## Heading never strays more than MAX_HEADING from north, so the road always gains ground
## northward and can never cross itself. Every value is a pure function of (seed, index).

const Stream := preload("res://src/worlds/shared_gen/stream_world.gd")
const DS := 4.0               ## Metres per sample.
const N := 64                 ## Samples per chunk (256 m).
const EXT := 62               ## Extra samples each side, for decor that spans chunks.
const MAX_HEADING := 0.92     ## Radians (53 degrees).
const RAMP := 0.35            ## Share of a curve spent easing in, and again easing out.
const TYPES: Array[String] = ["canyon", "deck", "tunnel", "bridge", "docks", "outskirts"]
const HEIGHT := {"canyon": 6.0, "deck": 15.0, "tunnel": 5.0, "bridge": 26.0, "docks": 8.0, "outskirts": 2.6}
const LANES := {"canyon": 5, "deck": 4, "tunnel": 4, "bridge": 5, "docks": 4, "outskirts": 4}
const SECTION := 11           ## Mean chunks per section.

var sd := 0
var _state := {}              ## chunk -> [x, z, segment, sample in segment], doubles.
var _hi := 0
var _lo := 0
var _lock := Mutex.new()

class Samples:
	var p := PackedVector3Array()     ## Centre, relative to the chunk origin. Index 0 is sample -EXT.
	var r := PackedVector3Array()     ## Banked right vector (y holds the bank).
	var t := PackedVector3Array()
	var k := PackedFloat32Array()     ## Curvature, + turns right.
	var w := PackedFloat32Array()     ## Paved half width.
	func at(n: float, u: float, h := 0.0) -> Vector3:
		var f := clampf(n + EXT, 0.0, p.size() - 1.001)
		var i := int(f)
		var a := f - i
		return p[i].lerp(p[i + 1], a) + r[i].lerp(r[i + 1], a) * u + Vector3(0, h, 0)

func _init(s: int) -> void:
	sd = s
	_state[0] = [0.0, 0.0, 0, 0]

func _heading(i: int) -> float:
	return 0.0 if i == 0 else (Stream.h01(sd, i, 0, 11) * 2.0 - 1.0) * MAX_HEADING

## [straight samples, curve samples] for segment i.
func _seg(i: int) -> Vector2i:
	var dh := absf(_heading(i + 1) - _heading(i))
	var q := Stream.h01(sd, i, 1, 12)
	var radius := lerpf(430.0, 1500.0, q * q)
	var straight := maxf(Stream.h01(sd, i, 2, 13) * 700.0 - 380.0, 0.0)
	return Vector2i(int(straight / DS), maxi(int(ceil(dh * radius / (1.0 - RAMP) / DS)), 60))

## Heading (x) and curvature (y) at a fractional sample of segment i.
func _eval(i: int, g: Vector2i, n: float) -> Vector2:
	var a := _heading(i)
	var u := clampf((n - g.x) / g.y, 0.0, 1.0)
	var dh := _heading(i + 1) - a
	var pk := 1.0 / (1.0 - RAMP)
	var v := minf(u, 1.0 - u)
	var s := pk * v * v / (2.0 * RAMP) if v < RAMP else pk * (v - RAMP * 0.5)
	if u > 0.5:
		s = 1.0 - s
	return Vector2(a + dh * s, dh * pk * minf(v / RAMP, 1.0) / (g.y * DS))

func state(c: int) -> Array:
	_lock.lock()
	while _hi < c:
		_state[_hi + 1] = _walk(_state[_hi], N)
		_hi += 1
	while _lo > c:
		_state[_lo - 1] = _walk(_state[_lo], -N)
		_lo -= 1
	var st: Array = _state[c]
	_lock.unlock()
	return st

func _walk(st: Array, steps: int, out: Samples = null) -> Array:
	var x: float = st[0]
	var z: float = st[1]
	var i: int = st[2]
	var n: int = st[3]
	var g := _seg(i)
	var dir := signi(steps)
	for _q in absi(steps):
		if dir > 0 and n >= g.x + g.y:
			i += 1
			n = 0
			g = _seg(i)
		elif dir < 0 and n <= 0:
			i -= 1
			g = _seg(i)
			n = g.x + g.y
		var th := _eval(i, g, n + 0.5 * dir).x
		x += sin(th) * DS * dir
		z -= cos(th) * DS * dir
		n += dir
		if out:
			var e := _eval(i, g, n)
			out.p.append(Vector3(x - st[0], 0, z - st[1]))
			out.t.append(Vector3(sin(e.x), 0, -cos(e.x)))
			out.k.append(e.y)
	return [x, z, i, n]

## Thread-safe given a state from state().
func samples(c: int, st: Array) -> Samples:
	var back := Samples.new()
	_walk(st, -EXT, back)
	var o := Samples.new()
	for q in range(EXT - 1, -1, -1):
		o.p.append(back.p[q])
		o.t.append(back.t[q])
		o.k.append(back.k[q])
	var e := _eval(st[2], _seg(st[2]), st[3])
	o.p.append(Vector3.ZERO)
	o.t.append(Vector3(sin(e.x), 0, -cos(e.x)))
	o.k.append(e.y)
	_walk(st, N + EXT, o)
	for q in o.p.size():
		var n := c * N + q - EXT
		o.p[q].y = height(n)
		o.r.append(Vector3(-o.t[q].z, -clampf(o.k[q] * 20.0, -0.045, 0.045), o.t[q].x))
		o.w.append(half_width(n))
	return o

# --- Sections ----------------------------------------------------------------
func boundary(j: int) -> int:
	return 0 if j == 0 else j * SECTION + int(Stream.h01(sd, j, 3, 14) * 5.0) - 2

func section_index(c: int) -> int:
	var j := floori(float(c) / SECTION)
	while boundary(j + 1) <= c:
		j += 1
	while boundary(j) > c:
		j -= 1
	return j

## Each run of six sections shows all six kinds, shuffled, never the same twice in a row.
func section_type(j: int) -> String:
	var g := floori(j / 6.0)
	return _order(g)[j - g * 6]

func _order(g: int) -> Array[String]:
	var o := _shuffle(g)
	if g != 0 and o[0] == _shuffle(g - 1)[5]:
		o.append(o.pop_front())
		# The rotation moves the clash to the end, where the next group's own check sees the raw order.
		var a := o[5]
		o[5] = o[4]
		o[4] = a
	return o

func _shuffle(g: int) -> Array[String]:
	var o: Array[String] = TYPES.duplicate()
	if g == 0:
		return o
	for i in range(5, 0, -1):
		var k := Stream.hi(sd, g, i, 15) % (i + 1)
		var a := o[i]
		o[i] = o[k]
		o[k] = a
	return o

## Hand-made places, at fixed spots inside their sections. "" for ordinary road.
## Sections run 7 to 15 chunks, so the offsets below never collide.
const PIECES: Array[String] = ["interchange", "cable", "arch", "rockmouth", "toll", "refinery", "drivein", "crest"]
func piece(c: int) -> String:
	var j := section_index(c)
	var o := c - boundary(j)
	var len := boundary(j + 1) - boundary(j)
	match section_type(j):
		"outskirts":
			if o == len / 2: return "crest"
			if o == 1: return "drivein"
			if o == len - 2: return "toll"
		"docks":
			if o == len / 2: return "refinery"
		"canyon", "deck":
			if o == len / 2 and (section_type(j) == "canyon" or posmod(floori(j / 6.0), 2) == 1): return "interchange"
		"bridge":
			if o == len / 2 and is_arch(j): return "arch"
			if not is_arch(j) and o > 0 and o < len - 1 and posmod(c, 2) == 0: return "cable"
		"tunnel":
			if is_rock(j) and (o == 0 or o == len - 1): return "rockmouth"
	return ""

func is_arch(j: int) -> bool:
	return posmod(floori(j / 6.0), 2) == 1

## Tunnels beside open country go through a hill; those in town go under stacked housing.
func is_rock(j: int) -> bool:
	var wild := ["outskirts", "bridge", "docks"]
	return section_type(j - 1) in wild or section_type(j + 1) in wild

## 0..1 bump over the crest of an outskirts section, about 1.3 km long.
func crest(n: int) -> float:
	var j := section_index(floori(float(n) / N))
	if section_type(j) != "outskirts":
		return 0.0
	var mid := ((boundary(j) + (boundary(j + 1) - boundary(j)) / 2) + 0.5) * N
	var u := absf(n - mid) / 165.0
	return pow(cos(u * PI * 0.5), 2.0) if u < 1.0 else 0.0

func type_at(c: int) -> String:
	return section_type(section_index(c))

func lanes_at(c: int) -> int:
	return LANES[type_at(c)]

func height(n: int) -> float:
	var f := float(n) / N
	var j := section_index(floori(f))
	var h: float = HEIGHT[section_type(j)]
	# Blend over 480 m each side of a section boundary.
	var span := 480.0 / (N * DS)
	var b := boundary(j)
	var e := boundary(j + 1)
	if f - b < span:
		h = lerpf(HEIGHT[section_type(j - 1)], h, _ease(0.5 + 0.5 * (f - b) / span))
	elif e - f < span:
		h = lerpf(h, HEIGHT[section_type(j + 1)], _ease(0.5 - 0.5 * (e - f) / span))
	var s := n * DS
	return h + crest(n) * 24.0 + sin(s / 190.0 + sd % 7) * 1.1 + sin(s / 83.0) * 0.35

static func _ease(u: float) -> float:
	return u * u * u * (u * (u * 6.0 - 15.0) + 10.0)

const LANE_W := 3.7
const INNER := 2.1            ## Centre to the first lane: barrier plus inside shoulder.
const OUTER := 2.7            ## Outside shoulder.

## Fractional lane count: a section with a different count eases in over its first chunk.
func lane_count(n: int) -> float:
	var c := floori(float(n) / N)
	return lerpf(lanes_at(c - 1), lanes_at(c), smoothstep(0.0, 1.0, float(n - c * N) / N))

func half_width(n: int) -> float:
	var w := INNER + lane_count(n) * LANE_W + OUTER
	var c := floori(float(n) / N)
	if piece(c) == "toll":
		w += 3.4 * pow(sin(PI * float(n - c * N) / N), 2.0) # Room for the end booths.
	return w
