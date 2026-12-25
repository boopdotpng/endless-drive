extends RefCounted
## The old town: lamp-covered fronts of downtown, sign pylons, chapels, motels. Every name and picture here is invented.
## Street frame for all of them: the front stands on z = 0 and faces +z (heading = bearing of the model's -z, away from the street).
const Kit := preload("res://src/landmarks/vegas/vg_kit.gd")
const R := Vector3.RIGHT
const N := Vector3.BACK
const DARK := Color(0.10, 0.09, 0.11, 0.0)

## Shared bones of a downtown casino: body, soffit full of lamps over the pavement, open lit doors, marquee edge.
static func shell(k: Kit, w: float, h: float, depth: float, col: Color, lamp: Color, st := "plain", soffit := 4.4) -> void:
	k.height = h
	k.tint = col
	k.mass(st, Kit.rect(w * 0.5, depth * 0.5, Vector2(0, -depth * 0.5)), -1.5, h, 0)
	k.tint = Color.WHITE
	k.box(Vector3(0, 6.0, soffit * 0.5), Vector3(w * 0.5, 0.8, soffit * 0.5), DARK)
	# Soffit lamps: the whole ceiling over the pavement ripples warmly from the doors outwards.
	var pitch := 0.42
	k._bulb(Vector3(-w * 0.5, 5.18, soffit), Vector3(w * 0.5, 5.18, soffit), Vector3(w * 0.5, 5.18, 0.1), Vector3(-w * 0.5, 5.18, 0.1), Vector3.DOWN, [],
		[Vector2(0, 0), Vector2(roundf(w / pitch), 0), Vector2(roundf(w / pitch), roundf(soffit / pitch)), Vector2(0, roundf(soffit / pitch))], [0, w / pitch, w / pitch + 10.0, 10.0], lamp.lerp(Kit.WARM, 0.35), 6.5, "ripple", false, 0.0)
	k.field(Vector3(0, 6.0, soffit + 0.05), R, N, w, 1.5, lamp, "wave", 0.37, 6.5)
	# Open doors: a warm hall, lamps in its ceiling, the machines twinkling in rows.
	k.light_quad(Vector3(-w * 0.46, 0.1, 0.12), Vector3(w * 0.46, 0.1, 0.12), Vector3(w * 0.46, 4.4, 0.12), Vector3(-w * 0.46, 4.4, 0.12), N, Color(0.85, 0.40, 0.14), 0.7)
	k.field(Vector3(0, 3.95, 0.16), R, N, w * 0.92, 0.8, Kit.WARM, "ripple", 0.40, 3.5)
	k.field(Vector3(0, 1.35, 0.16), R, N, w * 0.92, 0.5, Kit.PINK, "sparkle", 0.25, 5.0)
	k.field(Vector3(0, 1.95, 0.16), R, N, w * 0.92, 0.5, Kit.CYAN, "sparkle", 0.25, 4.0)
	k.field(Vector3(0, 0.75, 0.16), R, N, w * 0.92, 0.5, Kit.GOLD, "sparkle", 0.25, 4.0)
	if k.lod == 0:
		for i in int(w / 3.2) + 1:
			k.box(Vector3(-w * 0.46 + i * 3.2, 2.3, 0.3), Vector3(0.18, 2.4, 0.22), Color(0.72, 0.55, 0.28, 0.3))
	k.spill(Vector3(0, 6.5, soffit), N, w, 5.0, lamp, 5.0, 30.0)

static func letterboard(k: Kit, c: Vector3, w: float, h: float, lines: Array, col := Color(0.80, 0.05, 0.05)) -> void:
	k.box(c - N * 0.3, Vector3(w * 0.5 + 0.2, h * 0.5 + 0.2, 0.28), DARK)
	k.light_quad(c + Vector3(-w * 0.5, -h * 0.5, 0.12), c + Vector3(w * 0.5, -h * 0.5, 0.12), c + Vector3(w * 0.5, h * 0.5, 0.12), c + Vector3(-w * 0.5, h * 0.5, 0.12), N, Color(1.0, 0.95, 0.84), 1.7)
	if k.lod < 2:
		var s := h / (lines.size() * 1.42)
		for i in lines.size():
			var t := minf(s, w * 0.92 / Kit.text_width(lines[i], 1.0))
			k.letters(lines[i], c + Vector3(0, h * 0.5 - (i + 1) * s * 1.36, 0.22), R, N, t, col if i % 2 == 0 else Color(0.02, 0.03, 0.10), "neon", 0.25, "steady", t * 0.17)
	k.frame(c + N * 0.24, R, N, w + 0.4, h + 0.4, Kit.GOLD, "chase", 0.32, 1, 7.0)

# ------------------------------------------------------------- downtown fronts
const FREMONT := ["f_nugget_rush", "f_prairie_star", "f_lucky_lantern", "f_silver_mule", "f_four_aces", "f_mint_julep", "f_boxcar", "f_comet_club", "f_gold_pan", "f_queen_of_night"]

static func fremont(k: Kit, id: String) -> void:
	match id:
		"f_nugget_rush": # Curved gold corner covered in lamp bands.
			shell(k, 40, 20, 34, Color(1.0, 0.86, 0.6), Kit.GOLD)
			for i in 9:
				var y := 7.6 + i * 1.35
				k.field(Vector3(0, y, 0.5 + 1.6 * sin(PI * i / 8.0)), R, N, 40, 0.95, Kit.GOLD if i % 2 == 0 else Color(1.0, 0.42, 0.10), "wave", 0.32, 5.5, "x", i * 4.0)
			k.box(Vector3(0, 13, 0.4), Vector3(20, 6.8, 0.5), Color(0.42, 0.28, 0.10, 0.2))
			k.letters("NUGGET RUSH", Vector3(0, 11.0, 2.7), R, N, 4.0, Kit.WHITE, "both", 9.0, "steady", 0.62, Kit.RED)
			k.burst(Vector3(0, 21.5, 1.2), R, N, 1.4, 6.0, 26, Kit.GOLD, Kit.WHITE, 0.34, 8.0)
		"f_prairie_star": # Frontier front with a huge star.
			shell(k, 34, 16, 34, Color(0.75, 0.5, 0.36), Kit.RED, "brick")
			for i in 5: # Stepped false front.
				var w := 34.0 - absf(i - 2) * 0.0 - i * 5.0
				k.box(Vector3(0, 16.0 + i * 1.6, 0.2), Vector3(w * 0.5, 0.8, 0.6), Color(0.52, 0.26, 0.14, 0.35))
				k.run(Vector3(-w * 0.5, 16.8 + i * 1.6, 0.9), Vector3(w * 0.5, 16.8 + i * 1.6, 0.9), N, Kit.GOLD, "chase", 0.36, 1, 7.0)
			k.letters("PRAIRIE STAR", Vector3(0, 9.0, 0.8), R, N, 3.2, Kit.GOLD, "both", 9.0, "steady", 0.5, Kit.RED)
			var star := PackedVector3Array()
			for ring: float in [5.4, 4.4, 3.4, 2.2]:
				star.clear()
				for i in 11:
					var a := PI / 2 + TAU * i / 10.0
					var q := ring * (1.0 if i % 2 == 0 else 0.42)
					star.append(Vector3(cos(a) * q, 24.5 + sin(a) * q, 1.0))
				k.neon_path(star, N, Kit.RED if int(ring * 10) % 20 == 14 else Kit.WHITE, 0.10, 7.0, "burst")
			k.box(Vector3(0, 21, 0.4), Vector3(0.5, 4, 0.3), DARK)
		"f_lucky_lantern": # Red and jade curved eaves and hanging lanterns.
			shell(k, 28, 18, 34, Color(0.8, 0.34, 0.28), Kit.RED)
			for t in 2:
				var y := 11.0 + t * 7.0
				var w := 15.0 - t * 2.5
				var last := Vector3.ZERO
				for i in 13:
					var s := i / 6.0 - 1.0
					var p := Vector3(s * w, y + 1.8 * pow(absf(s), 3.0), 1.4)
					if i > 0:
						k.flat("solid", last, p, p + Vector3(0, 1.4, -1.8), last + Vector3(0, 1.4, -1.8), N + Vector3.UP, Color(0.05, 0.42, 0.32, 0.42))
						k.run(last, p, N, Kit.GOLD, "chase", 0.30, 2, 7.0, i * 8.0)
					last = p
			k.script("Lucky Lantern", Vector3(0, 13.4, 0.7), R, N, 4.4, Kit.RED, 0.12, 9.0)
			for i in 7:
				var c := Vector3((i - 3) * 4.0, 8.9, 1.6)
				k.lathe(Kit.pts([0.2, c.y - 1.0, 0.85, c.y - 0.4, 0.85, c.y + 0.4, 0.2, c.y + 1.0]), 8, Vector2(c.x, c.z), Color(1.0, 0.12, 0.05, 0.60))
		"f_silver_mule": # Cool white and blue, vertical fins of light.
			shell(k, 30, 22, 34, Color(0.8, 0.84, 0.92), Color(0.85, 0.92, 1.0), "slab")
			for i in 25:
				var x := -14.4 + i * 1.2
				var h := 10.0 + 5.0 * sin(i * PI / 24.0)
				k.box(Vector3(x, 7.0 + h * 0.5, 0.7), Vector3(0.12, h * 0.5, 0.7), Color(0.5, 0.54, 0.6, 0.2))
				k.run(Vector3(x, 7.2, 1.45), Vector3(x, 7.0 + h, 1.45), N, Color(0.75, 0.88, 1.0) if i % 3 else Kit.BLUE, "wave", 0.30, 1, 7.0, i * 1.5)
			k.box(Vector3(0, 12.5, 1.8), Vector3(12, 2.3, 0.35), DARK)
			k.letters("SILVER MULE", Vector3(0, 11.2, 2.2), R, N, 2.7, Color(0.92, 0.96, 1.0), "both", 9.0, "steady", 0.44, Kit.BLUE)
			k.frame(Vector3(0, 12.5, 2.2), R, N, 24, 4.6, Kit.BLUE, "chase", 0.3, 2, 7.0)
		"f_four_aces": # Four giant cards fanned over the door, pips of our own.
			shell(k, 32, 18, 34, Color(0.42, 0.48, 0.62), Kit.WHITE)
			for i in 4:
				var a := (i - 1.5) * -0.24
				var keep := k.xf
				k.xf = keep * Transform3D(Basis(Vector3.BACK, a), Vector3((i - 1.5) * 5.0, 9.0 - absf(i - 1.5) * 0.7, 1.0 + i * 0.35))
				k.box(Vector3(0, 6.0, 0), Vector3(3.6, 5.6, 0.14), Color(0.92, 0.88, 0.80, 0.46))
				k.frame(Vector3(0, 6.0, 0.2), R, N, 7.2, 11.2, Kit.GOLD, "chase", 0.30, 1, 7.0)
				var col := Kit.RED if i % 2 == 0 else Color(0.30, 0.25, 1.0)
				k.letters("A", Vector3(-2.3, 9.4, 0.2), R, N, 1.5, col, "neon", 6.0)
				var o := Vector3(0, 5.6, 0.22)
				var shape: Array = [[0, -2, 1.7, 0.4, 1.3, 1.7, 0, 1.0, -1.3, 1.7, -1.7, 0.4, 0, -2], [0, -2.2, 1.6, 0, 0, 2.2, -1.6, 0, 0, -2.2], [0, 2.2, 1.8, -0.5, 0.5, -0.8, 0.8, -2, -0.8, -2, -0.5, -0.8, -1.8, -0.5, 0, 2.2], [0.8, -2, 0.3, -0.6, 1.9, -0.4, 1.2, 0.9, 0.8, 2.0, -0.8, 2.0, -1.2, 0.9, -1.9, -0.4, -0.3, -0.6, -0.8, -2, 0.8, -2]][i]
				for s: float in [1.0, 0.6]:
					var p := PackedVector3Array()
					for q in Kit.pts(shape):
						p.append(o + Vector3(q.x, q.y, 0) * s)
					k.neon_path(p, N, col, 0.10, 8.0)
				k.xf = keep
			k.letters("FOUR ROADS", Vector3(0, 7.6, 4.5), R, N, 1.6, Kit.WHITE, "neon", 7.0)
		"f_mint_julep": # Mint green waves.
			shell(k, 34, 26, 34, Color(0.62, 0.86, 0.74), Color(0.35, 1.0, 0.62))
			for i in 12:
				var last := Vector3.ZERO
				for j in 15:
					var x := -17.0 + j * 34.0 / 14.0
					var p := Vector3(x, 8.0 + i * 1.35 + 1.1 * sin(x * 0.30 + i * 0.35), 0.6)
					if j > 0:
						k.run(last, p, N, Color(0.30, 1.0, 0.60) if i % 3 else Kit.WHITE, "ripple", 0.36, 1, 6.0, j * 6.7 + i * 3.0)
					last = p
			k.box(Vector3(0, 14.4, 0.9), Vector3(13, 3.6, 0.3), DARK)
			k.script("Mint Julep", Vector3(0, 12.6, 1.3), R, N, 6.6, Color(0.45, 1.0, 0.7), 0.16, 9.0)
		"f_boxcar": # Railway theme: a lamp locomotive over the marquee.
			shell(k, 38, 15, 34, Color(0.70, 0.42, 0.26), Kit.GOLD, "brick")
			k.letters("BOXCAR JACK'S", Vector3(0, 8.4, 0.8), R, N, 2.8, Kit.WHITE, "both", 9.0, "steady", 0.44, Kit.GOLD)
			var y := 13.6
			k.neon_path([Vector3(-14, y + 1, 1), Vector3(13, y + 1, 1)], N, Kit.RED, 0.12, 7.0, "burst")
			for c: Array in [[-10.5, 1.5], [-6.5, 1.5], [-2.0, 2.2], [3.0, 2.2], [8.0, 1.3], [11.0, 1.3]]:
				var ring := PackedVector3Array()
				for i in 17:
					ring.append(Vector3(c[0] + cos(-TAU * i / 16.0) * c[1], y + c[1] + sin(-TAU * i / 16.0) * c[1], 1.1))
				k.neon_path(ring, N, Kit.GOLD, 0.10, 7.0, "burst")
				k.burst(Vector3(c[0], y + c[1], 1.0), R, N, 0.2, c[1] * 0.9, 8, Kit.GOLD, Kit.GOLD, 0.24, 5.0)
			k.neon_path([Vector3(-13, y + 2.6, 1), Vector3(-13, y + 9.4, 1), Vector3(-6, y + 9.4, 1), Vector3(-6, y + 7, 1), Vector3(9, y + 7, 1), Vector3(12, y + 5.2, 1), Vector3(12, y + 3.4, 1), Vector3(14.6, y + 0.4, 1), Vector3(-13, y + 0.4, 1)], N, Kit.WHITE, 0.13, 8.0)
			k.neon_path([Vector3(7, y + 7, 1), Vector3(6.2, y + 11, 1), Vector3(9.8, y + 11, 1), Vector3(9, y + 7, 1)], N, Kit.RED, 0.13, 8.0)
			for i in 5: # Smoke that lights along the plume.
				var ring := PackedVector3Array()
				for j in 13:
					ring.append(Vector3(6.0 - i * 4.0 + cos(TAU * j / 12.0) * (1.1 + i * 0.35), y + 12.8 + i * 0.7 + sin(TAU * j / 12.0) * (0.9 + i * 0.25), 1))
				k.neon_path(ring, N, Color(0.8, 0.86, 1.0), 0.09, 6.0, "ripple")
			k.box(Vector3(0, y + 5, 0.2), Vector3(15, 6.5, 0.3), DARK)
		"f_comet_club": # Space-age: comet with a tail across the whole front.
			shell(k, 32, 21, 34, Color(0.34, 0.32, 0.52), Kit.VIOLET, "darkgrid")
			k.box(Vector3(0, 14.4, 0.4), Vector3(16, 7.6, 0.4), Color(0.05, 0.04, 0.11, 0.0))
			k.field(Vector3(0, 14.4, 0.9), R, N, 32, 15, Color(0.35, 0.45, 1.0), "sparkle", 0.72, 4.0)
			for i in 9:
				var o := (i - 4) * 0.55
				k.run(Vector3(8.0, 17.0 + o * 0.5, 1.2), Vector3(-15.0, 11.0 + o * 2.3, 1.2), N, Kit.PINK if i % 2 else Kit.GOLD, "burst", 0.34, 1, 8.0)
			k.burst(Vector3(9.0, 17.2, 1.4), R, N, 0.6, 5.2, 22, Kit.WHITE, Kit.GOLD, 0.30, 9.0)
			k.script("Comet Club", Vector3(-1.5, 7.9, 1.6), R, N, 5.0, Kit.CYAN, 0.14, 9.0)
		"f_gold_pan": # Arcade of lamp arches.
			shell(k, 36, 17, 34, Color(0.9, 0.72, 0.42), Kit.GOLD)
			for i in 5:
				var x := (i - 2) * 7.2
				for q in 4:
					var rr := 3.3 - q * 0.62
					var last := Vector3.ZERO
					for j in 13:
						var a := PI * j / 12.0
						var p := Vector3(x + cos(a) * rr, 7.4 + sin(a) * rr * 1.5, 0.7 + q * 0.12)
						if j > 0:
							k.run(last, p, N, [Kit.GOLD, Kit.RED, Kit.GOLD, Kit.WHITE][q], "chase", 0.30, 1, 7.0, j * 2.8 + q * 2.0)
						last = p
			k.box(Vector3(0, 15.2, 0.9), Vector3(17, 1.9, 0.4), DARK)
			k.letters("THE GOLD PAN", Vector3(0, 14.1, 1.4), R, N, 2.3, Kit.GOLD, "both", 9.0, "steady", 0.38, Kit.RED)
			k.frame(Vector3(0, 15.2, 1.4), R, N, 34, 3.8, Kit.WHITE, "chase", 0.30, 1, 7.0)
		"f_queen_of_night": # Violet crown above a meter wall that listens to the music.
			shell(k, 36, 28, 34, Color(0.66, 0.44, 0.66), Kit.PINK)
			for i in 16:
				k.field(Vector3(-15.9 + i * 2.12, 12.6, 0.6), R, N, 1.7, 10.8, Kit.VIOLET, "meter", 0.90, 6.0, "v")
			k.box(Vector3(0, 12.6, 0.3), Vector3(18, 5.8, 0.2), DARK)
			k.script("Queen of the Night", Vector3(0, 19.4, 0.9), R, N, 5.0, Kit.PINK, 0.13, 9.0)
			var cr := PackedVector3Array()
			for i in 11:
				cr.append(Vector3(-8.0 + i * 1.6, 27.0 + (5.0 - absf(i - 5) * 0.35 if i % 2 == 1 else 0.6), 0.8))
			cr.append(Vector3(8, 25, 0.8))
			cr.append(Vector3(-8, 25, 0.8))
			cr.append(cr[0])
			k.neon_path(cr, N, Kit.GOLD, 0.15, 9.0)
			for i in 5:
				k.burst(Vector3(-6.4 + i * 3.2, 32.4 - absf(i - 2) * 0.7, 0.9), R, N, 0.1, 1.0, 10, Kit.WHITE, Kit.PINK, 0.24, 8.0)

## Waving neon rodeo rider's rival: "Dusty Rose", a lounge singer in a wide hat, 21 m, one arm swinging slowly.
## The arm has three neon positions; a ripple hands the light from one to the next, so nothing snaps on or off.
static func neon_figure(k: Kit) -> void:
	k.legs(-2.6, -1.6, 9, 0.9, Color(0.3, 0.3, 0.32, 0.2))
	k.legs(2.6, -1.6, 9, 0.9, Color(0.3, 0.3, 0.32, 0.2))
	var y := 9.0
	var line := func(a: Array, col: Color, rad := 0.11, preset := "steady", dz := 0.0) -> void:
		var p := PackedVector3Array()
		for q in Kit.pts(a):
			p.append(Vector3(q.x, y + q.y, 0.2 + dz))
		k.neon_path(p, N, col, rad, 8.0, preset)
	# Painted steel cut-out behind the tubes.
	var body := Kit.pts([-3.0, 0, 3.4, 0, 2.6, 3.4, 1.5, 6.4, 2.1, 8.6, 2.6, 10.4, 0.9, 11.4, 1.6, 13.0, 1.3, 14.4, 4.0, 14.7, 3.6, 15.3, 1.5, 15.4, 1.0, 17.0, -1.2, 17.0, -1.7, 15.4, -3.8, 15.0, -4.0, 14.4, -1.5, 14.4, -1.8, 13.0, -0.9, 11.4, -2.6, 10.4, -2.0, 8.4, -1.5, 6.4, -2.3, 3.4])
	var idx := Geometry2D.triangulate_polygon(body)
	for t in range(0, idx.size(), 3):
		var a := body[idx[t]]
		var b := body[idx[t + 1]]
		var c := body[idx[t + 2]]
		for s: float in [-1.0, 1.0]:
			k.flat("solid", Vector3(a.x, y + a.y, s * 0.1), Vector3(b.x, y + b.y, s * 0.1), Vector3(c.x, y + c.y, s * 0.1), Vector3(c.x, y + c.y, s * 0.1), Vector3(0, 0, s), Color(0.30, 0.05, 0.14, 0.28))
	# Dress, belt, fringe.
	line.call([-3.0, 0, -2.3, 3.4, -1.5, 6.4, -2.0, 8.4, -2.6, 10.4, -0.9, 11.4], Kit.PINK, 0.14)
	line.call([3.4, 0, 2.6, 3.4, 1.5, 6.4, 2.1, 8.6, 2.6, 10.4, 0.9, 11.4], Kit.PINK, 0.14)
	line.call([-3.0, 0, 3.4, 0], Kit.PINK, 0.14)
	line.call([-1.5, 6.4, 1.5, 6.4], Kit.GOLD, 0.16)
	line.call([-1.45, 6.9, 1.45, 6.9], Kit.GOLD, 0.10)
	for i in 6:
		line.call([-1.3 + i * 0.52, 6.1, -2.5 + i * 1.02, 0.4], Color(1.0, 0.4, 0.75), 0.07, "burst")
	line.call([-1.6, 10.6, 0.0, 8.8, 1.6, 10.6], Kit.WHITE, 0.09)
	# Face, hair, hat.
	line.call([-1.5, 14.3, -1.2, 12.6, 0.0, 11.7, 1.1, 12.6, 1.3, 14.3], Color(1.0, 0.72, 0.42), 0.10)
	line.call([-1.6, 14.2, -2.4, 12.4, -1.7, 10.9], Color(1.0, 0.42, 0.10), 0.10)
	line.call([1.4, 14.2, 2.2, 12.6, 1.6, 11.2], Color(1.0, 0.42, 0.10), 0.10)
	line.call([-0.7, 13.5, -0.35, 13.7, 0.0, 13.5], Kit.CYAN, 0.06)
	line.call([0.4, 13.5, 0.7, 13.7, 1.0, 13.5], Kit.CYAN, 0.06)
	line.call([-0.45, 12.6, 0.0, 12.35, 0.55, 12.65], Kit.RED, 0.08)
	line.call([-4.4, 15.1, -2.0, 14.3, 0.0, 14.2, 2.4, 14.4, 4.4, 15.4], Kit.WHITE, 0.14)
	line.call([-1.8, 14.5, -1.3, 16.8, -0.2, 16.5, 1.0, 17.1, 1.6, 14.6], Kit.WHITE, 0.14)
	line.call([-1.7, 15.1, 1.55, 15.2], Kit.RED, 0.12)
	# Resting arm with a microphone.
	line.call([-2.6, 10.2, -3.6, 8.0, -2.0, 9.6, -1.4, 11.0], Color(1.0, 0.72, 0.42), 0.10)
	line.call([-1.6, 11.0, -1.0, 11.6], Kit.CYAN, 0.16)
	# Waving arm, three stations of a 6 s swing.
	var sh := Vector2(2.5, 10.2)
	for i in 3:
		var a := 1.15 - i * 0.42
		var el := sh + Vector2.from_angle(0.15 + i * -0.10) * 2.6
		var ha := el + Vector2.from_angle(a + 0.35) * 3.4
		var p := PackedVector3Array([Vector3(sh.x, y + sh.y, 0.3), Vector3(el.x, y + el.y, 0.3), Vector3(ha.x, y + ha.y, 0.3)])
		pose(k, p, i, Color(1.0, 0.72, 0.42), 0.11)
	k.box(Vector3(0, y - 1.2, 0), Vector3(7.5, 1.3, 0.5), DARK)
	k.letters("DUSTY ROSE", Vector3(0, y - 1.95, 0.6), R, N, 1.5, Kit.GOLD, "bulb", 9.0)
	k.frame(Vector3(0, y - 1.2, 0.56), R, N, 15, 2.6, Kit.PINK, "chase", 0.3, 1, 7.0)
	k.spill(Vector3(0, y + 7, 0.5), N, 9, 16, Kit.PINK, 6.0, 34.0)

# ------------------------------------------------------------- pylons and roadside
static func board_both(k: Kit, f: Callable) -> void:
	var keep := k.xf
	f.call()
	k.xf = keep * Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO)
	f.call()
	k.xf = keep

static func pylon(k: Kit, id: String) -> void:
	match id:
		"pylon_starburst": # 58 m, space-age: spear, three starbursts, script, letter board.
			k.height = 58
			for x: float in [-3.4, 3.4]:
				k.legs(x, 0, 44, 1.1, Color(0.62, 0.62, 0.66, 0.35))
			k.tube(Vector3(0, 40, 0), Vector3(0, 58, 0), 0.6, 0.1, 6, Color(0.8, 0.8, 0.85, 0.4))
			for q: Array in [[Vector3(0, 44, 0), 13.0], [Vector3(-7.5, 33, 0), 7.0], [Vector3(7.8, 35, 0), 6.0]]:
				k.lathe(Kit.pts([0.1, q[0].y - 1.6, 1.6, q[0].y, 0.1, q[0].y + 1.6]), 10, Vector2(q[0].x, 0), Color(1.0, 0.5, 0.2, 0.7))
			board_both(k, func() -> void:
				k.burst(Vector3(0, 44, 0.9), R, N, 1.6, 13.0, 40, Kit.PINK, Kit.GOLD, 0.42, 9.0)
				k.burst(Vector3(-7.5, 33, 0.9), R, N, 1.2, 7.0, 26, Kit.CYAN, Kit.WHITE, 0.36, 8.0)
				k.burst(Vector3(7.8, 35, 0.9), R, N, 1.2, 6.0, 26, Kit.GOLD, Kit.WHITE, 0.36, 8.0)
				k.box(Vector3(0, 21.5, 0.3), Vector3(11.5, 3.8, 0.5), Color(0.05, 0.05, 0.13, 0.0))
				k.script("Starliner", Vector3(0, 20.2, 1.0), R, N, 6.6, Kit.WHITE, 0.19, 9.0)
				k.frame(Vector3(0, 21.5, 0.9), R, N, 23, 7.6, Kit.CYAN, "chase", 0.4, 2, 8.0)
				letterboard(k, Vector3(0, 12.4, 0.9), 18, 7.6, ["TONIGHT 8 & 11", "RITA VELASCO", "AND THE NOCTURNES", "NO COVER"]))
			k.spill(Vector3(0, 20, 1), N, 22, 30, Color(1.0, 0.6, 0.6), 7.0, 80.0)
			k.spill(Vector3(0, 20, -1), Vector3.FORWARD, 22, 30, Color(1.0, 0.6, 0.6), 7.0, 80.0)
		"pylon_domes": # 46 m, moorish curves: stacked onion shapes filled with ripples.
			k.height = 46
			k.legs(-4.2, 0, 14, 1.4, Color(0.7, 0.55, 0.36, 0.35))
			k.legs(4.2, 0, 14, 1.4, Color(0.7, 0.55, 0.36, 0.35))
			board_both(k, func() -> void:
				for q in 7:
					var s := 1.0 - q * 0.135
					var last := Vector3.ZERO
					var oni := [[-6.5, 20], [-8.6, 24], [-8.8, 28], [-7.0, 32.5], [-3.6, 36.4], [-1.0, 40.0], [0, 46], [1.0, 40.0], [3.6, 36.4], [7.0, 32.5], [8.8, 28], [8.6, 24], [6.5, 20], [-6.5, 20]]
					var ph := q * 5.0
					for i in oni.size():
						var p := Vector3(oni[i][0] * s, 27.0 + (oni[i][1] - 27.0) * s, 0.5 + q * 0.06)
						if i > 0:
							ph = k.run(last, p, N, [Kit.GOLD, Kit.RED, Kit.GOLD, Kit.BLUE, Kit.GOLD, Kit.PINK, Kit.WHITE][q], "wave", 0.40, 1, 8.0, ph)
						last = p
				k.box(Vector3(0, 16.6, 0.2), Vector3(11, 2.7, 0.5), Color(0.10, 0.03, 0.08, 0.0))
				k.letters("ZERZURA", Vector3(0, 14.9, 0.9), R, N, 3.4, Kit.GOLD, "both", 9.0, "steady", 0.55, Kit.RED)
				k.frame(Vector3(0, 16.6, 0.8), R, N, 22, 5.4, Kit.RED, "chase", 0.4, 1, 8.0)
				letterboard(k, Vector3(0, 9.4, 0.8), 16, 6.0, ["THE VEILED REVUE", "2 SHOWS NIGHTLY", "OASIS BUFFET 4.95"]))
			k.lathe(Kit.pts([0.1, 45.4, 0.9, 46.4, 0.1, 47.6]), 8, Vector2.ZERO, Color(1.0, 0.8, 0.3, 0.9))
			k.spill(Vector3(0, 18, 1), N, 18, 26, Kit.GOLD, 7.0, 70.0)
			k.spill(Vector3(0, 18, -1), Vector3.FORWARD, 18, 26, Kit.GOLD, 7.0, 70.0)
		"pylon_cascade": # 52 m curved blade, lamps falling like water.
			k.height = 52
			board_both(k, func() -> void:
				for i in 15:
					var s := i / 14.0
					var last := Vector3.ZERO
					for j in 9:
						var t := j / 8.0
						var p := Vector3(-3.0 + s * 6.0 + pow(t, 2.2) * (3.0 + s * 9.0), 2.0 + t * (50.0 - s * 13.0), 0.5)
						if j > 0:
							k.run(p, last, N, Kit.CYAN if i % 3 == 0 else (Kit.BLUE if i % 3 == 1 else Color(0.8, 0.9, 1.0)), "wave", 0.42, 1, 7.0, -t * 110.0 + i * 1.2)
						last = p
				k.box(Vector3(-1.5, 23, 0.7), Vector3(10.5, 3.0, 0.4), DARK)
				k.script("Tidewater", Vector3(-1.5, 22.0, 1.3), R, N, 5.6, Kit.WHITE, 0.17, 9.0)
				k.frame(Vector3(-1.5, 23, 1.2), R, N, 21, 6.0, Kit.CYAN, "chase", 0.4, 1, 8.0)
				letterboard(k, Vector3(-1.5, 14.6, 1.2), 15, 6.4, ["LEO MARCHETTI", "SINGS THE BLUES", "PRIME RIB 6.95"]))
			k.wall("solid", Kit.rect(3.6, 0.3), -1.5, Kit.rect(5.8, 0.3, Vector2(6.0, 0)), 38, Color(0.10, 0.14, 0.22, 0.1))
			k.spill(Vector3(0, 18, 1), N, 18, 26, Kit.CYAN, 7.0, 70.0)
			k.spill(Vector3(0, 18, -1), Vector3.FORWARD, 18, 26, Kit.CYAN, 7.0, 70.0)
		"pylon_paddle": # 34 m riverboat: turning-looking paddle wheel and smokestacks.
			k.height = 34
			for x: float in [-6.0, 6.0]:
				k.legs(x, 0, 30, 1.3, Color(0.85, 0.82, 0.78, 0.35))
				k.lathe(Kit.pts([0.7, 30, 1.7, 33.4, 1.2, 34]), 10, Vector2(x, 0), Color(0.75, 0.1, 0.1, 0.45))
			board_both(k, func() -> void:
				k.burst(Vector3(0, 23.5, 0.9), R, N, 1.2, 6.6, 16, Kit.RED, Kit.WHITE, 0.36, 9.0)
				for rr: float in [6.8, 5.4]:
					var last := Vector3.ZERO
					for i in 33:
						var p := Vector3(cos(TAU * i / 32.0) * rr, 23.5 + sin(TAU * i / 32.0) * rr, 1.0)
						if i > 0:
							k.run(last, p, N, Kit.GOLD, "chase", 0.36, 1, 8.0, i * TAU * rr / 32.0 / 0.36)
						last = p
				k.box(Vector3(0, 13.4, 0.3), Vector3(10.5, 2.2, 0.5), Color(0.12, 0.03, 0.03, 0.0))
				k.letters("DELTA BELLE", Vector3(0, 12.2, 0.95), R, N, 2.4, Kit.WHITE, "both", 9.0, "steady", 0.4, Kit.RED)
				letterboard(k, Vector3(0, 7.6, 0.9), 15, 5.2, ["CRAWFISH BOIL SUNDAY", "DIXIE FIVE AT 9"]))
			k.spill(Vector3(0, 14, 1), N, 18, 20, Kit.RED.lerp(Kit.GOLD, 0.5), 7.0, 60.0)
			k.spill(Vector3(0, 14, -1), Vector3.FORWARD, 18, 20, Kit.RED.lerp(Kit.GOLD, 0.5), 7.0, 60.0)

## Roadside greeting: two crossed boomerangs and an oval board, 9 m, our own shape and words.
static func welcome(k: Kit) -> void:
	k.height = 10
	for x: float in [-2.6, 2.6]:
		k.tube(Vector3(x * 1.3, -1.0, 0), Vector3(x, 8.4, 0), 0.16, 0.14, 8, Color(0.75, 0.75, 0.78, 0.35))
	var oval := Kit.ellipse(4.4, 1.9, 32)
	board_both(k, func() -> void:
		var o := Vector3(0, 5.0, 0.2)
		for i in 32:
			var a := oval[i]
			var b := oval[(i + 1) % 32]
			k.light_quad(o, o + Vector3(a.x, a.y, 0), o + Vector3(b.x, b.y, 0), o, N, Color(1.0, 0.95, 0.85), 1.5)
			k.run(o + Vector3(a.x, a.y, 0) * 1.05, o + Vector3(b.x, b.y, 0) * 1.05, N, Kit.GOLD, "chase", 0.24, 1, 9.0, i * 3.0)
		k.letters("STAY UP LATE IN", Vector3(0, 5.75, 0.26), R, N, 0.42, Color(0.05, 0.12, 0.5), "neon", 0.4, "steady", 0.07)
		k.script("Glorious", Vector3(0, 4.55, 0.26), R, N, 1.45, Color(0.85, 0.03, 0.06), 0.07, 0.6)
		k.letters("LAS VEGAS", Vector3(0, 3.62, 0.26), R, N, 0.62, Color(0.85, 0.03, 0.06), "neon", 0.6, "steady", 0.12)
		for s: float in [-1.0, 1.0]: # Boomerangs meeting above.
			var arm := PackedVector3Array([Vector3(s * 4.9, 6.0, 0.12), Vector3(s * 3.4, 8.2, 0.12), Vector3(s * -0.6, 9.4, 0.12)])
			k.neon_path(arm, N, Kit.CYAN if s > 0 else Kit.PINK, 0.12, 7.0)
			k.run(arm[0] + Vector3(0, 0.25, 0), arm[1] + Vector3(0, 0.28, 0), N, Kit.WHITE, "wave", 0.24, 1, 7.0)
			k.run(arm[1] + Vector3(0, 0.28, 0), arm[2] + Vector3(0, 0.28, 0), N, Kit.WHITE, "wave", 0.24, 1, 7.0, 11.0)
		k.burst(Vector3(0, 9.3, 0.2), R, N, 0.2, 1.3, 16, Kit.RED, Kit.GOLD, 0.2, 9.0))
	k.box(Vector3(0, 5.0, 0), Vector3(4.3, 1.4, 0.14), Color(0.8, 0.78, 0.72, 0.2))
	k.spill(Vector3(0, 5, 0.3), N, 8, 4, Kit.WARM, 6.0, 20.0)
	k.spill(Vector3(0, 5, -0.3), Vector3.FORWARD, 8, 4, Kit.WARM, 6.0, 20.0)

static func chapel(k: Kit, id: String) -> void:
	var white := Color(0.93, 0.91, 0.88, 0.42)
	var roof := Color(0.36, 0.38, 0.44, 0.15)
	var heart := func(c: Vector3, s: float, col: Color, rad: float, preset: String) -> void:
		var p := PackedVector3Array()
		for i in 25:
			var a := TAU * i / 24.0
			p.append(c + Vector3(pow(sin(a), 3.0) * 16.0, 13.0 * cos(a) - 5.0 * cos(2 * a) - 2.0 * cos(3 * a) - cos(4 * a), 0) / 16.0 * s)
		k.neon_path(p, N, col, rad, 8.0, preset)
	match id:
		"chapel_steeple":
			k.box(Vector3(0, 2.4, -8), Vector3(5, 3.6, 8), white)
			k.pediment(Vector2(-5.5, -16.4), Vector2(5.5, -16.4), 6.0, 4.4, 16.8, Vector2(0, 1), roof)
			k.prism("solid", Kit.rect(1.7, 1.7, Vector2(0, -1.0)), -1.0, 11.0, white, white)
			k.wall("solid", Kit.rect(2.0, 2.0, Vector2(0, -1)), 11.0, Kit.rect(0.05, 0.05, Vector2(0, -1)), 18.5, Color(0.86, 0.88, 0.94, 0.45))
			k.arch(Vector3(0, 0, 0.75), R, N, 1.9, 3.4, Kit.WARM, 3.0, 0.3, white)
			for x: float in [-3.4, 3.4]:
				k.arch(Vector3(x, 1.2, 0.05), R, N, 1.1, 2.8, Color(0.5, 0.6, 1.0), 2.2, 0.2, white)
			k.neon_path([Vector3(-5.5, 6.1, 0.55), Vector3(0, 10.5, 0.55), Vector3(5.5, 6.1, 0.55)], N, Kit.PINK, 0.08, 7.0)
			heart.call(Vector3(0, 8.8, 0.85), 1.1, Kit.RED, 0.07, "steady")
			k.legs(9.5, 2, 5.4, 0.3, white)
			letterboard(k, Vector3(9.5, 4.6, 2.4), 6.0, 2.8, ["CHAPEL OF THE", "SILVER BELLS", "OPEN ALL NIGHT"])
			k.spill(Vector3(9.5, 4.6, 2.6), N, 6, 3, Kit.WHITE, 6.0, 18.0)
		"chapel_drive_in": # Drive-through vows under a scalloped canopy.
			k.box(Vector3(-9, 2.0, -6), Vector3(6, 3.4, 6), Color(0.95, 0.74, 0.78, 0.42))
			k.box(Vector3(2, 5.2, -5), Vector3(8, 0.35, 5.4), white)
			for x: float in [-1.0, 8.6]:
				k.column(Vector2(x, 0), -0.5, 5.0, 0.24, white)
			var last := Vector3(-6, 6.2, 0.6)
			for i in 33:
				var x := -6.0 + i * 0.5
				var p := Vector3(x, 5.6 + absf(sin(i * PI / 8.0)) * 1.3, 0.6)
				if i > 0:
					k.run(last, p, N, Kit.PINK, "chase", 0.22, 1, 8.0, i * 3.4)
				last = p
			k.script("Two Hearts", Vector3(-9, 6.4, 0.3), R, N, 3.0, Kit.PINK, 0.08, 8.0)
			heart.call(Vector3(-10.4, 11.6, 0.3), 2.0, Kit.RED, 0.10, "ripple")
			heart.call(Vector3(-8.2, 11.0, 0.4), 1.6, Kit.PINK, 0.09, "ripple")
			k.box(Vector3(-9.3, 9.5, 0), Vector3(0.12, 3.0, 0.12), DARK)
			k.letters("DRIVE-UP VOWS", Vector3(2, 7.5, 0.6), R, N, 0.95, Kit.WHITE, "neon", 7.0)
			k.light_quad(Vector3(-5.6, 4.82, 0.2), Vector3(9.6, 4.82, 0.2), Vector3(9.6, 4.82, -10), Vector3(-5.6, 4.82, -10), Vector3.DOWN, Kit.WARM, 1.6)
			k.spill(Vector3(0, 6, 0.6), N, 16, 3, Kit.PINK, 7.0, 22.0)

static func motel_sign(k: Kit, id: String) -> void:
	match id:
		"motel_arrow":
			k.legs(-2.4, 0, 11, 0.4, Color(0.7, 0.72, 0.75, 0.3))
			k.legs(2.4, 0, 9, 0.4, Color(0.7, 0.72, 0.75, 0.3))
			board_both(k, func() -> void:
				k.box(Vector3(0, 7.4, 0.12), Vector3(4.2, 1.5, 0.2), Color(0.06, 0.24, 0.34, 0.1))
				k.script("Desert Moth", Vector3(0, 6.7, 0.4), R, N, 2.5, Kit.CYAN, 0.07, 8.0)
				k.letters("MOTEL", Vector3(0, 9.4, 0.3), R, N, 1.7, Kit.RED, "both", 8.0, "steady", 0.28, Kit.GOLD)
				var ph := 0.0
				var a := [Vector3(5.6, 11.6, 0.3), Vector3(6.2, 8.0, 0.3), Vector3(4.8, 4.6, 0.3), Vector3(-3.6, 3.4, 0.3)]
				for i in 3:
					ph = k.run(a[i], a[i + 1], N, Kit.GOLD, "chase", 0.24, 2, 9.0, ph)
				k.run(a[3], a[3] + Vector3(1.6, 1.3, 0), N, Kit.GOLD, "chase", 0.24, 1, 9.0)
				k.run(a[3], a[3] + Vector3(1.4, -1.1, 0), N, Kit.GOLD, "chase", 0.24, 1, 9.0)
				k.letters("VACANCY", Vector3(0.4, 4.9, 0.3), R, N, 0.7, Kit.GREEN, "neon", 7.0))
			k.spill(Vector3(0, 7, 0.4), N, 8, 6, Kit.GOLD, 6.0, 24.0)
		"motel_diver":
			k.legs(0, 0, 14, 0.5, Color(0.75, 0.5, 0.35, 0.3))
			board_both(k, func() -> void:
				k.box(Vector3(0, 5.6, 0.15), Vector3(3.8, 1.9, 0.2), Color(0.30, 0.08, 0.05, 0.1))
				k.letters("LAZY JACKAL", Vector3(0, 6.2, 0.4), R, N, 0.82, Kit.GOLD, "bulb", 8.0)
				k.letters("POOL  COLOR TV", Vector3(0, 4.7, 0.4), R, N, 0.62, Kit.CYAN, "neon", 7.0)
				k.frame(Vector3(0, 5.6, 0.4), R, N, 7.8, 4.0, Kit.RED, "chase", 0.24, 1, 8.0)
				# Diver in three stations; the light passes down from one to the next.
				for i in 3:
					var c := Vector3(-3.0 + i * 3.0, 13.6 - i * i * 0.75 + i * 0.5, 0.4)
					var a := -0.2 - i * 0.62
					var ring := []
					for j in 11:
						ring.append(Vector2(0.62 + cos(TAU * j / 10.0) * 0.24, 0.04 + sin(TAU * j / 10.0) * 0.24))
					for q: Array in [[Vector2(2.1, 0.0), Vector2(1.2, 0.16), Vector2(0.35, 0.20), Vector2(-0.5, 0.22), Vector2(-1.3, 0.12), Vector2(-2.3, 0.05)], [Vector2(2.1, 0.0), Vector2(1.2, -0.10), Vector2(0.35, -0.22), Vector2(-0.5, -0.16), Vector2(-1.3, -0.04), Vector2(-2.3, 0.05)], ring]:
						var p := PackedVector3Array()
						for v: Vector2 in q:
							var u := v.rotated(a)
							p.append(c + Vector3(u.x, u.y, 0))
						pose(k, p, i, Kit.PINK if q != ring else Kit.GOLD, 0.075)
				for i in 3:
					k.neon_path([Vector3(-1, 8.6 - i * 0.3, 0.4), Vector3(0.4, 8.9 - i * 0.3, 0.4), Vector3(1.8, 8.6 - i * 0.3, 0.4), Vector3(3.2, 8.9 - i * 0.3, 0.4), Vector3(4.4, 8.6 - i * 0.3, 0.4)], N, Kit.BLUE, 0.06, 7.0, "ripple"))
			k.spill(Vector3(0, 6, 0.4), N, 8, 5, Kit.RED, 6.0, 24.0)
		"motel_atomic":
			k.legs(-1.4, 0, 12, 0.35, Color(0.8, 0.8, 0.82, 0.3))
			board_both(k, func() -> void:
				for e in 3:
					var p := PackedVector3Array()
					for i in 25:
						p.append(Vector3(-1.4, 13.0, 0.4) + (Vector3(cos(TAU * i / 24.0) * 3.0, sin(TAU * i / 24.0) * 1.0, 0)).rotated(Vector3.BACK, e * PI / 3.0))
					k.neon_path(p, N, [Kit.PINK, Kit.CYAN, Kit.GOLD][e], 0.07, 8.0, "burst")
				k.burst(Vector3(-1.4, 13, 0.5), R, N, 0.1, 0.8, 10, Kit.WHITE, Kit.GOLD, 0.18, 9.0)
				for i in 5: # One letter per tile, climbing.
					var o := Vector3(-0.6 + i * 1.5, 7.6 + i * 0.35, 0.2)
					k.box(o, Vector3(0.68, 0.8, 0.15), [Color(0.7, 0.1, 0.1, 0.3), Color(0.08, 0.36, 0.5, 0.3), Color(0.7, 0.45, 0.05, 0.3)][i % 3])
					k.letters("MOTEL"[i], o + Vector3(0, -0.5, 0.2), R, N, 1.0, Kit.WHITE, "neon", 8.0)
				k.script("Half Life", Vector3(1.6, 5.4, 0.3), R, N, 2.2, Kit.GREEN, 0.07, 8.0)
				k.box(Vector3(1.6, 5.4, 0.0), Vector3(3.4, 1.7, 0.08), Color(0.05, 0.09, 0.07, 0.0))
				k.letters("NO", Vector3(0.0, 4.2, 0.3), R, N, 0.6, Color(0.25, 0.04, 0.03), "neon", 0.8)
				k.letters("VACANCY", Vector3(2.6, 4.2, 0.3), R, N, 0.6, Kit.RED, "neon", 7.0))
			k.spill(Vector3(1.6, 7, 0.4), N, 8, 8, Kit.WHITE, 6.0, 24.0)

## Round parking ramp: eight turns of fluorescent decks, a ribbon of lamps, a big P.
static func helix(k: Kit) -> void:
	k.height = 32
	var con := Color(0.62, 0.60, 0.56, 0.12)
	var turns := 8
	var per := k.pick(28, 14, 8)
	var m := turns * per
	k.lathe(Kit.pts([4.6, -1.5, 4.6, 31]), k.pick(16, 8, 6), Vector2.ZERO, con)
	for i in m:
		var a0 := TAU * i / per
		var a1 := TAU * (i + 1) / per
		var y0 := 28.0 * i / m
		var y1 := 28.0 * (i + 1) / m
		var d0 := Vector3(cos(a0), 0, sin(a0))
		var d1 := Vector3(cos(a1), 0, sin(a1))
		var p := [d0 * 5 + Vector3.UP * y0, d1 * 5 + Vector3.UP * y1, d1 * 14 + Vector3.UP * y1, d0 * 14 + Vector3.UP * y0]
		k.flat("solid", p[0], p[1], p[2], p[3], Vector3.UP, con)
		k.flat("solid", p[0] - Vector3.UP * 0.35, p[1] - Vector3.UP * 0.35, p[2] - Vector3.UP * 0.35, p[3] - Vector3.UP * 0.35, Vector3.DOWN, Color(0.62, 0.66, 0.58, 0.5))
		k.flat("solid", p[3] - Vector3.UP * 0.35, p[2] - Vector3.UP * 0.35, p[2] + Vector3.UP * 1.0, p[3] + Vector3.UP * 1.0, d0 + d1, Color(0.72, 0.70, 0.66, 0.2))
		var n := (d0 + d1).normalized()
		k.run(p[3] + n * 0.2 + Vector3.UP * 0.35, p[2] + n * 0.2 + Vector3.UP * 0.35, n, Kit.GOLD, "wave", 0.5, 1, 6.0, i * TAU * 14.0 / per / 0.5)
		if k.lod == 0 and i % 4 == 0:
			k.neon(d0 * 8 + Vector3.UP * (y0 + 2.9), d0 * 11 + Vector3.UP * (y0 + 2.9), Vector3.DOWN, Color(0.75, 1.0, 0.85), 0.07, 5.0)
	for i in k.pick(14, 7, 4):
		var d := Vector2.from_angle(TAU * i / k.pick(14, 7, 4))
		k.prism("solid", Kit.rect(0.4, 0.4, d * 13.4), -1.5, 29, con, con)
	k.prism("solid", Kit.ellipse(2.4, 2.4, 10), 31, 34, con, con)
	board_both(k, func() -> void:
		k.box(Vector3(0, 36.5, 0.2), Vector3(3.2, 3.4, 0.3), Color(0.04, 0.12, 0.42, 0.2))
		k.letters("P", Vector3(0, 34.3, 0.7), R, N, 4.4, Kit.WHITE, "bulb", 9.0)
		k.frame(Vector3(0, 36.5, 0.6), R, N, 6.4, 6.8, Kit.BLUE, "chase", 0.35, 1, 8.0))

## One station of a moving neon figure: every stroke shares a phase, so the whole pose swells and fades as one (preset "arm").
static func pose(k: Kit, p: PackedVector3Array, station: int, col: Color, rad: float) -> void:
	var ph := station * 8.7
	for j in p.size() - 1:
		var u := (p[j + 1] - p[j]).cross(N).normalized()
		k._bulb(p[j] - u * rad, p[j + 1] - u * rad, p[j + 1] + u * rad, p[j] + u * rad, N, [-u, -u, u, u], [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)], [ph, ph, ph, ph], col, 9.0, "arm", true, rad)
