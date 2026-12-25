class_name LandmarkKit
extends RefCounted
## Shared helpers for RealCity world scripts and hand-made landmarks.
## Keeps default atmosphere flags, hillside foundation skirts, bridge deck alignment,
## and Plants species validation uniform across every city.

## Apply a city's default time-of-day and wetness unless overridden on the CLI
## (--time=, --wet=, --rain=). Pass NAN for either argument to leave it untouched.
static func apply_defaults(default_time: float = NAN, default_wet: float = NAN) -> void:
	var args := " ".join(OS.get_cmdline_user_args())
	if not is_nan(default_time) and not args.contains("--time="):
		Game.time_of_day = default_time
	if not is_nan(default_wet) and not args.contains("--wet=") and not args.contains("--rain="):
		Game.wetness = default_wet

## Convert a baked meta.decks entry into a (metres along model -Z, height) profile
## for hand-made bridge landmarks (Pont Alexandre III, Sydney Harbour Bridge, Tower Bridge, etc.).
static func bridge_deck(d: Dictionary, at: Vector2, heading_rad: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var u := Vector2(sin(heading_rad), -cos(heading_rad))
	for i in d.t.size():
		var q := Vector2(float(d.c[0]) + float(d.u[0]) * float(d.t[i]), float(d.c[1]) + float(d.u[1]) * float(d.t[i]))
		out.append(Vector2((q - at).dot(u), float(d.y[i])))
	if out.size() > 1 and out[0].x > out[1].x:
		out.reverse()
	return out

## Measure the lowest terrain point across a 3x3 grid over a landmark's footprint so hillside
## foundations extend cleanly below sloped ground without floating corners.
static func slope_drop(xform: Transform3D, ground_y: Callable, gy: float, foot: Vector2, min_drop := 1.5, pad := 2.0) -> float:
	if foot == Vector2.ZERO:
		return min_drop
	var low := gy
	for sx: float in [-0.5, 0.0, 0.5]:
		for sz: float in [-0.5, 0.0, 0.5]:
			var w := xform * Vector3(sx * foot.x, 0.0, sz * foot.y)
			low = minf(low, float(ground_y.call(w.x, w.z)))
	return maxf(min_drop, maxf(gy - low, 0.0) + pad)

## Verify every plant species name against Plants.SPECIES so typos fail loudly instead of crashing
## on a worker thread. Returns the filtered array (falling back to "live_oak" if empty).
static func validate_species(species: Array) -> Array:
	var out := []
	for s in species:
		var name := str(s)
		if Plants.SPECIES.has(name):
			out.append(name)
		else:
			push_error("LandmarkKit: unknown Plants.SPECIES key '%s'" % name)
	return out if not out.is_empty() else ["live_oak"]
