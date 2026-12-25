extends RefCounted
## Small offline synthesis helpers. Everything here runs on worker threads.
const RATE := 44100

## Biquad band / low / high pass run around a loop until it is periodic, so the seam is inaudible.
static func filter(x: PackedFloat32Array, kind: String, hz: float, q := 0.707, circular := true) -> PackedFloat32Array:
	var w := TAU * hz / RATE
	var c := cos(w)
	var al := sin(w) / (2.0 * q)
	var b0 := al
	var b1 := 0.0
	var b2 := -al
	if kind == "low":
		b1 = 1.0 - c
		b0 = b1 * 0.5
		b2 = b0
	elif kind == "high":
		b1 = -(1.0 + c)
		b0 = -b1 * 0.5
		b2 = b0
	var a0 := 1.0 + al
	var a1 := -2.0 * c / a0
	var a2 := (1.0 - al) / a0
	b0 /= a0
	b1 /= a0
	b2 /= a0
	var n := x.size()
	var y := PackedFloat32Array()
	y.resize(n)
	var s1 := 0.0
	var s2 := 0.0
	if circular:
		for i in range(maxi(0, n - 22050), n):
			var v := x[i]
			var o := b0 * v + s1
			s1 = b1 * v - a1 * o + s2
			s2 = b2 * v - a2 * o
	for i in n:
		var v := x[i]
		var o := b0 * v + s1
		s1 = b1 * v - a1 * o + s2
		s2 = b2 * v - a2 * o
		y[i] = o
	return y

static func noise(n: int, seed_: int) -> PackedFloat32Array:
	var r := RandomNumberGenerator.new()
	r.seed = seed_
	var x := PackedFloat32Array()
	x.resize(n)
	for i in n:
		x[i] = r.randf() * 2.0 - 1.0
	return x

static func normalize(x: PackedFloat32Array, peak := 0.7) -> PackedFloat32Array:
	var m := 1e-9
	var dc := 0.0
	for v in x:
		dc += v
	dc /= x.size()
	for v in x:
		m = maxf(m, absf(v - dc))
	var g := peak / m
	for i in x.size():
		x[i] = (x[i] - dc) * g
	return x

## Sum of a few whole-cycle sines: a slow random curve that repeats exactly with the loop. About -1..1.
static func drift(n: int, seed_: int, lo: int, hi: int, count := 6) -> PackedFloat32Array:
	var r := RandomNumberGenerator.new()
	r.seed = seed_
	var x := PackedFloat32Array()
	x.resize(n)
	for k in count:
		var w := TAU * r.randi_range(lo, hi) / n
		var p := r.randf() * TAU
		var a := 1.0 / sqrt(count * 0.5) * 0.6
		for i in n:
			x[i] += sin(w * i + p) * a
	return x

## Mono samples to a stereo stream; the right side is the same loop half a turn later.
static func wav(x: PackedFloat32Array, loop: bool, wide := true, pan := 0.0) -> AudioStreamWAV:
	var gl := minf(1.0, 1.0 - pan)
	var gr := minf(1.0, 1.0 + pan)
	var n := x.size()
	var b := PackedByteArray()
	b.resize(n * 4)
	var h := n / 2 if wide and loop else 0
	for i in n:
		b.encode_s16(i * 4, int(clampf(x[i], -1.0, 1.0) * gl * 32767.0))
		b.encode_s16(i * 4 + 2, int(clampf(x[(i + h) % n], -1.0, 1.0) * gr * 32767.0))
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = RATE
	s.stereo = true
	s.data = b
	if loop:
		s.loop_mode = AudioStreamWAV.LOOP_FORWARD
		s.loop_end = n
	return s
