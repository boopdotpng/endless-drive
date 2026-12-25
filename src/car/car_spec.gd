class_name CarSpec extends RefCounted
## One selectable car. Names are invented; "shape" tells CarVisual which body to build.
var id := ""
var title := ""
var blurb := ""
var shape := ""
var paint := Color.WHITE
var mass := 1350.0
var length := 4.4
var width := 1.84
var height := 1.22
var wheelbase := 2.6
var track := 1.6
var radius := 0.34
var com := Vector2(0.38, 0.02)    ## Height, and offset along z (+ is rearward).
var grip := Vector2(1.32, 1.25)   ## Front, rear.
var torque := 520.0               ## Nm.
var redline := 7600.0
var gears: Array[float] = [3.4, 2.15, 1.55, 1.18, 0.94, 0.76]
var final_drive := 3.7
var front_drive := 0.0            ## Share of torque to the front axle.
var downforce := 1.1
var drag := 0.42
var countersteer := 0.75
var cylinders := 6                ## Audio: 4, 5, 6, 8, 10; 2 means twin rotor.
var turbo := 0.0                  ## Audio: 0 none .. 1 loud.
var hybrid := false

static var _all: Array[CarSpec] = []

static func all() -> Array[CarSpec]:
	if _all.is_empty():
		var g5: Array[float] = [3.3, 2.0, 1.4, 1.05, 0.84]
		_all = [
			_make({id="wedge", title="Vanta", blurb="The house wedge. Balanced and happy sideways.", shape="wedge", paint=Color("1a1030"), turbo=0.4}),
			_make({id="tt", title="Halo", blurb="Round little all-wheel-drive coupe. Tidy and quick.", shape="tt", paint=Color("aab2ba"), mass=1410.0, length=4.1, height=1.34, wheelbase=2.45, track=1.53, torque=440.0, redline=7000.0, front_drive=0.45, cylinders=5, turbo=0.7, com=Vector2(0.42, -0.08)}),
			_make({id="r8", title="Decima", blurb="Mid-engined V10. Planted, then operatic.", shape="r8", paint=Color("c81e1e"), mass=1590.0, length=4.43, width=1.94, height=1.24, wheelbase=2.65, track=1.65, radius=0.35, torque=600.0, redline=8600.0, front_drive=0.3, cylinders=10, com=Vector2(0.36, 0.12), grip=Vector2(1.42, 1.42), downforce=1.6, final_drive=4.0}),
			_make({id="p1", title="Uno Papaya", blurb="Hybrid hypercar. Absurd in every gear.", shape="p1", paint=Color("ff8a00"), mass=1490.0, length=4.59, width=1.95, height=1.19, wheelbase=2.67, track=1.66, radius=0.35, torque=950.0, redline=8300.0, cylinders=8, turbo=1.0, hybrid=true, com=Vector2(0.32, 0.12), grip=Vector2(1.62, 1.66), downforce=3.0, drag=0.56, final_drive=3.1}),
			_make({id="miata", title="Mochi", blurb="Tiny, light, always smiling. Slow car, fast hands.", shape="miata", paint=Color("d3222a"), mass=1000.0, length=3.95, width=1.68, height=1.2, wheelbase=2.27, track=1.42, radius=0.3, torque=235.0, redline=7400.0, cylinders=4, gears=g5, final_drive=4.3, grip=Vector2(1.18, 1.08), drag=0.38, downforce=0.5}),
			_make({id="s2000", title="Nine Thousand", blurb="Nothing happens until 6. Then everything does.", shape="s2000", paint=Color("f2c811"), mass=1260.0, length=4.13, width=1.75, height=1.23, wheelbase=2.4, track=1.49, radius=0.32, torque=305.0, redline=9000.0, cylinders=4, final_drive=4.5, grip=Vector2(1.28, 1.2), downforce=0.7}),
			_make({id="supra", title="Kaiju", blurb="Straight six, big single turbo, long legs.", shape="supra", paint=Color("f06a10"), mass=1510.0, length=4.52, width=1.81, height=1.27, wheelbase=2.55, track=1.53, torque=680.0, redline=7200.0, cylinders=6, turbo=1.0, final_drive=3.4, grip=Vector2(1.32, 1.24)}),
			_make({id="rx7", title="Triangle", blurb="Twin rotor. Light, smooth, spits flames.", shape="rx7", paint=Color("f4f4f0"), mass=1270.0, length=4.29, width=1.76, height=1.23, wheelbase=2.43, track=1.47, radius=0.32, torque=420.0, redline=8400.0, cylinders=2, turbo=0.8, final_drive=4.1, grip=Vector2(1.3, 1.22)}),
			_make({id="r34", title="Midnight 34", blurb="Clever all-wheel drive. Slides, then drags you out.", shape="r34", paint=Color("1f4fd8"), mass=1560.0, length=4.6, width=1.79, height=1.36, wheelbase=2.67, track=1.48, torque=620.0, redline=8000.0, front_drive=0.25, cylinders=6, turbo=0.9, com=Vector2(0.42, -0.06), grip=Vector2(1.34, 1.28)}),
			_make({id="e30", title="Kasten", blurb="Boxy, upright, honest. The one that taught everybody.", shape="e30", paint=Color("e8e8e6"), mass=1200.0, length=4.35, width=1.68, height=1.37, wheelbase=2.56, track=1.42, radius=0.31, torque=300.0, redline=7600.0, cylinders=4, gears=g5, final_drive=4.2, com=Vector2(0.42, 0.0), grip=Vector2(1.2, 1.1), downforce=0.5}),
			_make({id="ae86", title="Tofu Run", blurb="Mountain pass delivery special. Never lift.", shape="ae86", paint=Color("f5f5f5"), mass=950.0, length=4.2, width=1.63, height=1.33, wheelbase=2.4, track=1.37, radius=0.3, torque=225.0, redline=7900.0, cylinders=4, gears=g5, final_drive=4.5, com=Vector2(0.42, 0.0), grip=Vector2(1.14, 1.08), drag=0.4, downforce=0.4}),
			_make({id="box80", title="Dad's Sedan", blurb="Beige, honest, 1982. Smells like summer and cassette tapes.", shape="box80", paint=Color("cdbb95"), mass=960.0, length=4.05, width=1.61, height=1.38, wheelbase=2.4, track=1.33, radius=0.29, torque=165.0, redline=6400.0, cylinders=4, gears=g5, final_drive=4.5, com=Vector2(0.43, 0.0), grip=Vector2(1.04, 0.97), drag=0.46, downforce=0.2}),
		]
	return _all

static func find(want: String) -> CarSpec:
	for s in all():
		if s.id == want:
			return s
	return all()[0]

static func _make(d: Dictionary) -> CarSpec:
	var s := CarSpec.new()
	for k in d:
		s.set(k, d[k])
	return s
