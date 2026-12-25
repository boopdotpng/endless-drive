extends RefCounted
## Recipes for the driving sounds. No engine on purpose: this sits under the player's music.
const D := preload("res://src/audio/dsp.gd")
const LOOPS: Array[String] = ["road", "wind", "skid", "scrub", "spray", "rain", "tunnel", "scrape"]
const SHOTS: Array[String] = ["thump", "bump", "slam", "shunt", "chirp", "clank", "whoosh_l", "whoosh_r"]

static func make(id: String) -> AudioStreamWAV:
	if id.begins_with("whoosh"):
		return D.wav(samples("whoosh"), false, false, -0.45 if id.ends_with("l") else 0.45)
	return D.wav(samples(id), id in LOOPS)

static func samples(id: String) -> PackedFloat32Array:
	var n := D.RATE * 4
	match id:
		"road":
			# Low tire hum with a little grain.
			var a := D.filter(D.filter(D.noise(n, 1), "low", 170.0), "high", 38.0)
			var b := D.filter(D.noise(n, 2), "band", 620.0, 0.6)
			var g := D.drift(n, 3, 3, 40)
			for i in n:
				a[i] = a[i] * (1.0 + 0.18 * g[i]) + b[i] * 0.06
			return D.normalize(a, 0.6)
		"wind":
			var a := D.filter(D.noise(n, 11), "band", 420.0, 0.5)
			var b := D.filter(D.noise(n, 12), "band", 1500.0, 0.7)
			var g := D.drift(n, 13, 1, 9)
			for i in n:
				a[i] = a[i] * (0.75 + 0.25 * g[i]) + b[i] * (0.14 + 0.08 * g[i])
			return D.normalize(D.filter(a, "low", 3200.0), 0.6)
		"skid":
			# Rubber: a soft wandering howl buried in band noise, kept well below a screech.
			var x := D.filter(D.noise(n, 21), "band", 760.0, 2.2)
			var y := D.filter(D.noise(n, 22), "band", 1250.0, 3.0)
			var g := D.drift(n, 23, 2, 14)
			var f := D.drift(n, 24, 9, 60)
			# Whole number of cycles over the loop, so the phase closes.
			var w := TAU * roundf(690.0 * 4.0) / n
			for i in n:
				var p := w * i + g[i] * 5.0 + f[i] * 0.9
				var tone := sin(p) + 0.35 * sin(p * 2.0 + f[i])
				x[i] = x[i] * (0.9 + 0.3 * f[i]) + y[i] * 0.35 + tone * 0.085 * (0.7 + 0.3 * g[i])
			return D.normalize(D.filter(x, "low", 3000.0), 0.6)
		"scrub":
			# Low flutter of a tire being dragged sideways.
			var x := D.filter(D.noise(n, 31), "band", 230.0, 1.0)
			var f := D.drift(n, 33, 60, 150, 8)
			for i in n:
				x[i] *= 0.7 + 0.45 * f[i]
			return D.normalize(x, 0.6)
		"spray":
			var x := D.filter(D.filter(D.noise(n, 41), "high", 1400.0), "low", 6500.0)
			var g := D.drift(n, 43, 4, 40)
			for i in n:
				x[i] *= 1.0 + 0.2 * g[i]
			return D.normalize(x, 0.5)
		"rain":
			var x := D.filter(D.noise(n, 51), "band", 3800.0, 0.5)
			for i in n:
				x[i] *= 0.30
			var r := RandomNumberGenerator.new()
			r.seed = 52
			# Drops on glass and roof, wrapped round the seam.
			for k in 700:
				var at := r.randi_range(0, n - 1)
				var hz := r.randf_range(900.0, 3200.0)
				var amp := pow(r.randf(), 3.0) * 0.5
				var len := r.randi_range(120, 500)
				var w := TAU * hz / D.RATE
				for i in len:
					x[(at + i) % n] += sin(w * i) * amp * exp(-6.0 * i / len) * minf(i / 12.0, 1.0)
			return D.normalize(D.filter(x, "low", 7000.0), 0.55)
		"tunnel":
			var x := D.filter(D.noise(n, 61), "band", 92.0, 2.5)
			var y := D.filter(D.noise(n, 62), "band", 210.0, 3.0)
			var z := D.filter(D.noise(n, 64), "band", 315.0, 2.8)
			var g := D.drift(n, 63, 1, 6)
			for i in n:
				x[i] = x[i] * (0.9 + 0.2 * g[i]) + y[i] * 0.34 + z[i] * 0.18
			return D.normalize(x, 0.6)
		"scrape":
			# Warm muted metallic guardrail graze: textured band noise with faint damped ring, low-passed to sit under music.
			var x := D.filter(D.noise(n, 71), "band", 960.0, 0.95)
			var y := D.filter(D.noise(n, 73), "band", 1620.0, 1.8)
			var g := D.drift(n, 72, 22, 110, 8)
			var f := D.drift(n, 74, 6, 32, 6)
			for i in n:
				x[i] = (x[i] * (0.62 + 0.46 * maxf(g[i], -0.6)) + y[i] * (0.24 + 0.14 * f[i]))
			return D.normalize(D.filter(x, "low", 2150.0), 0.45)
	var dur := 0.35 if id == "thump" else (0.50 if id == "bump" else (0.44 if id == "slam" else (0.34 if id == "shunt" else (0.18 if id == "chirp" else (0.24 if id == "clank" else 1.35)))))
	var m := int(D.RATE * dur)
	var x := D.noise(m, 80 + id.length())
	if id == "whoosh":
		# Soft, cabin-muffled Doppler air-pressure swell: warm low-mid air rush, gentle pitch glide, no harsh hiss.
		var body := D.filter(D.filter(x, "low", 220.0, 0.65, false), "high", 48.0, 0.707, false)
		var rush := D.filter(D.noise(m, 91), "high", 95.0, 0.707, false)
		var lp1 := 0.0
		var lp2 := 0.0
		for i in m:
			var u := float(i) / m
			# Smooth downward Doppler cutoff glide (420 Hz approach -> 125 Hz departure).
			var fc := lerpf(420.0, 125.0, smoothstep(0.15, 0.85, u))
			var a := 1.0 - exp(-TAU * fc / D.RATE)
			lp1 += (rush[i] - lp1) * a
			lp2 += (lp1 - lp2) * a
			# Gentle cubic fade-in/out peaking softly near u = 0.43.
			var s_env := sin(PI * pow(u, 0.82))
			var e := s_env * s_env * s_env
			x[i] = (body[i] * 0.55 + lp2 * 1.15) * e
		return D.normalize(D.filter(x, "low", 460.0, 0.707, false), 0.45)
	if id == "slam":
		# Deep, muted low-passed wall thud: weighty sub-chassis drop, zero harsh crunch, sits tastefully under music.
		var rumble := D.filter(D.filter(x, "low", 230.0, 0.707, false), "high", 32.0, 0.707, false)
		var knock := D.filter(D.noise(m, 102), "band", 190.0, 0.9, false)
		var ph := 0.0
		for i in m:
			var tt := float(i) / D.RATE
			var hz := 34.0 + 28.0 * exp(-tt * 22.0)
			ph += TAU * hz / D.RATE
			var atk := minf(tt / 0.0045, 1.0)
			var tail := minf((m - i) / 900.0, 1.0)
			var env := atk * exp(-tt * 9.5) * tail
			var k_env := atk * exp(-tt * 24.0) * tail
			x[i] = (sin(ph) * 0.92 + rumble[i] * 0.85) * env + knock[i] * 0.42 * k_env
		return D.normalize(D.filter(x, "low", 340.0, 0.707, false), 0.56)
	if id == "shunt":
		# Weighty traffic-to-traffic shunt: firm low-mid body thump with soft muffled panel resonance.
		var panel := D.filter(D.noise(m, 111), "band", 360.0, 0.85, false)
		var low := D.filter(x, "low", 210.0, 0.707, false)
		var ph := 0.0
		for i in m:
			var tt := float(i) / D.RATE
			ph += TAU * (48.0 + 34.0 * exp(-tt * 30.0)) / D.RATE
			var atk := minf(tt / 0.0035, 1.0)
			var tail := minf((m - i) / 700.0, 1.0)
			var env := atk * exp(-tt * 12.5) * tail
			var p_env := atk * exp(-tt * 22.0) * tail
			x[i] = (sin(ph) * 0.85 + low[i] * 0.65) * env + panel[i] * 0.55 * p_env
		return D.normalize(D.filter(x, "low", 680.0, 0.707, false), 0.52)
	if id == "chirp":
		# Brief understated tire chirp when a traffic car is shunted sideways.
		var rub := D.filter(x, "band", 780.0, 3.0, false)
		var ph := 0.0
		for i in m:
			var u := float(i) / m
			var tt := float(i) / D.RATE
			var hz := lerpf(700.0, 860.0, smoothstep(0.0, 0.65, u))
			ph += TAU * hz / D.RATE
			var env := sin(PI * pow(u, 0.7)) * exp(-tt * 5.0)
			x[i] = (rub[i] * 0.75 + sin(ph) * 0.16) * env
		return D.normalize(D.filter(x, "low", 1500.0, 0.707, false), 0.36)
	if id == "clank":
		# Subtle muted hollow metallic clank/pop for knockable bollards and small road sign posts.
		var pop := D.filter(x, "band", 310.0, 1.1, false)
		var ph1 := 0.0
		var ph2 := 0.0
		var ph3 := 0.0
		for i in m:
			var tt := float(i) / D.RATE
			ph1 += TAU * (145.0 + 40.0 * exp(-tt * 45.0)) / D.RATE
			ph2 += TAU * 490.0 / D.RATE
			ph3 += TAU * 860.0 / D.RATE
			var atk := minf(tt / 0.0025, 1.0)
			var tail := minf((m - i) / 600.0, 1.0)
			var e1 := atk * exp(-tt * 17.0) * tail
			var e2 := atk * exp(-tt * 26.0) * tail
			x[i] = (sin(ph1) * 0.72 + pop[i] * 0.55) * e1 + (sin(ph2) * 0.24 + sin(ph3) * 0.11) * e2
		return D.normalize(D.filter(x, "low", 1400.0, 0.707, false), 0.46)
	var body := 62.0 if id == "thump" else 95.0
	var tick := D.filter(x, "low", 500.0 if id == "thump" else 1400.0, 0.707, false)
	var ph := 0.0
	for i in m:
		var tt := float(i) / D.RATE
		ph += TAU * body * (1.0 + 0.8 * exp(-tt * 40.0)) / D.RATE
		var env := minf(tt * 400.0, 1.0) * exp(-tt * (16.0 if id == "thump" else 13.0)) * minf((m - i) / 800.0, 1.0)
		x[i] = (sin(ph) + tick[i] * (0.5 if id == "thump" else 0.9)) * env
	return D.normalize(x, 0.6)
