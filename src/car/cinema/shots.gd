extends RefCounted
## The shot library: where each camera sits, what it looks at and through which lens.
## Every pose is a pure function of a Ctx, so the director can test one seconds before using it.
## Offsets are metres in the travel frame: x to the shot's own side, y up, z behind the car.

class Ctx:
	var p := Vector3.ZERO          ## Car origin, with a little camera-car inertia.
	var car := Transform3D.IDENTITY
	var f := Vector3.FORWARD       ## Smoothed direction of travel, follows the slope.
	var r := Vector3.RIGHT
	var v := 0.0
	var t := 0.0                   ## Seconds into the shot.
	var s := 1.0                   ## Camera side: +1 right of the car, -1 left.
	var k := 1.0                   ## Reach: scales the distance, the lens compensates.
	var bend := 0.0                ## Curvature just ahead, + right.
	var anchor := Vector3.ZERO     ## Tripod position of static shots.
	var spec: CarSpec
	func at(x: float, y: float, z: float) -> Vector3:
		return p + r * (x * s) + Vector3.UP * y - f * z
	func on(x: float, y: float, z: float) -> Vector3:
		return car * Vector3(x, y, z)

class Pose:
	var pos := Vector3.ZERO
	var aim := Vector3.ZERO
	var fov := 40.0                ## Vertical degrees.
	var ndc := Vector2.ZERO        ## Where the aim point lands on screen, -1..1, y up.
	var up := Vector3.UP
	var roll := 0.0

## hold: seconds, shortest and longest. reach: distances to try, first that fits wins.
## sided: takes a side of the line. fixed: tripod. mount: bolted to the body. free: car need not be in frame.
## soft: how briskly the rig follows the car's heading (rad/s). hand: operator noise, in screen halves.
const S := {
	"low_rear": {hold = [6, 11], reach = [1.0, 0.8], sided = true, soft = 4.0, hand = 0.010},
	"lead": {hold = [6, 12], reach = [1.0, 0.8], sided = true, soft = 4.5, hand = 0.008},
	"lead_low": {hold = [5, 8], reach = [1.0], sided = true, soft = 6.0, hand = 0.011},
	"dolly": {hold = [6, 11], reach = [1.0, 0.78, 0.58, 0.45], sided = true, soft = 5.0, hand = 0.006},
	"wheel": {hold = [5, 7], reach = [1.0], sided = true, mount = true, soft = 9.0, hand = 0.012},
	"runner": {hold = [5, 8], reach = [1.0], sided = true, mount = true, soft = 9.0, hand = 0.010},
	"pan": {hold = [5, 12], reach = [1.0, 0.7, 0.5, 1.6], sided = true, fixed = true, soft = 5.0, hand = 0.012},
	"corner": {hold = [5, 11], reach = [1.0, 0.7, 0.5], sided = true, fixed = true, soft = 5.0, hand = 0.010},
	"whoosh": {hold = [5, 8], reach = [1.0, 0.8], sided = true, fixed = true, soft = 5.0, hand = 0.004},
	"crane": {hold = [8, 13], reach = [1.0, 0.7, 0.5], sided = true, soft = 2.6, hand = 0.004},
	"drone": {hold = [9, 14], reach = [1.0, 0.75, 0.55], sided = true, soft = 1.6, hand = 0.004},
	"orbit": {hold = [9, 14], reach = [1.0, 0.8, 0.65], sided = true, soft = 2.4, hand = 0.004},
	"skyline": {hold = [8, 14], reach = [1.0, 0.7, 0.45], sided = true, soft = 1.5, hand = 0.003},
	"dash": {hold = [5, 9], reach = [1.0], mount = true, free = true, soft = 9.0, hand = 0.010},
	"hood": {hold = [5, 8], reach = [1.0], mount = true, free = true, soft = 9.0, hand = 0.006},
	"vanish": {hold = [6, 12], reach = [1.0, 0.7], soft = 2.2, hand = 0.003},
	"tele_lead": {hold = [6, 11], reach = [1.0, 0.7, 0.5], sided = true, soft = 1.8, hand = 0.009},
	"tele_rear": {hold = [6, 11], reach = [1.0, 0.7], sided = true, soft = 1.8, hand = 0.009},
	"top": {hold = [5, 8], reach = [1.0, 0.75], soft = 1.2, hand = 0.004},
	"drift_out": {hold = [4, 7], reach = [1.0, 0.8], sided = true, soft = 5.0, hand = 0.014},
	"drift_nose": {hold = [4, 7], reach = [1.0, 0.8], sided = true, soft = 5.0, hand = 0.014},
	"drift_in": {hold = [4, 7], reach = [1.0, 0.8], sided = true, soft = 5.0, hand = 0.014},
	"safe": {hold = [2, 9], reach = [1.0], soft = 4.0, hand = 0.006},
}

## Shots that look down the road past the nose, so roadside signs can be read.
const FORWARD: Array[String] = ["low_rear", "dash", "hood", "vanish", "tele_rear", "crane", "skyline", "safe"]

## Vertical fov that makes `size` metres fill the frame height at distance d.
static func lens(size: float, d: float, lo := 6.5, hi := 60.0) -> float:
	return clampf(rad_to_deg(2.0 * atan(size * 0.5 / maxf(d, 0.1))), lo, hi)

static var _cabins := {}

## Eye height and z for a camera on the dashboard, from the body tables.
static func cabin(spec: CarSpec) -> Vector2:
	if not _cabins.has(spec.shape):
		var e := Vector2(spec.height - 0.27, 0.45)
		var kit: GDScript = load("res://src/car/visual/shapes.gd")
		var g: Dictionary = kit.table(spec.shape).get("g", {}) if kit else {}
		if g.has("base") and g.has("yf"):
			e = Vector2(g.yf - 0.22, g.roof[0] - 0.16)  ## Just ahead of the header, which would block the view.
		_cabins[spec.shape] = e
	return _cabins[spec.shape]

## Leave room ahead of the car: it sits on the third it is travelling away from.
static func lead_room(c: Ctx, o: Pose, amount := 0.3) -> float:
	var d := c.p - o.pos
	var right := Vector3(-d.z, 0, d.x).normalized()
	return -amount * c.f.dot(right)

static func pose(id: String, c: Ctx, o: Pose) -> void:
	var body := c.p + Vector3.UP * 0.6
	var t := c.t
	o.aim = body
	o.up = Vector3.UP
	o.roll = 0.0
	var turn := clampf(c.bend * 6.0, -0.17, 0.17)   ## Room into the coming bend.
	match id:
		"low_rear":
			o.pos = c.at((1.75 - 0.07 * t) * c.k, 0.5 + 0.015 * t, (6.4 - 0.13 * t) * c.k)
			o.fov = 43.0
			o.ndc = Vector2(-turn, -0.2)
		"lead":
			o.pos = c.at((3.3 - 0.06 * t) * c.k, 0.95, (-7.6 + 0.12 * t) * c.k)
			o.fov = 33.0
			o.ndc = Vector2(lead_room(c, o, 0.45), -0.14)
		"lead_low":
			o.pos = c.at(1.55, 0.34, -4.9 + 0.09 * t)
			o.fov = 52.0
			o.ndc = Vector2(lead_room(c, o, 0.6), -0.2)
			o.roll = -0.035 * c.s
		"dolly":
			var d := 8.4 * c.k
			o.pos = c.at(d, 0.95, 2.6 - 0.45 * t)
			o.fov = lens(5.4, d)
			o.ndc = Vector2(lead_room(c, o, 0.3), -0.2)
		"wheel":
			var w := c.spec.width * 0.5
			var z := c.spec.wheelbase * 0.5
			o.pos = c.on(c.s * (w + 1.0), 0.33, z + 1.3 - 0.03 * t)
			o.aim = c.on(c.s * (w - 0.1), 0.36, z)
			o.fov = 44.0
			o.ndc = Vector2(-0.34 * c.s, -0.16)
			o.up = Vector3.UP.lerp(c.car.basis.y, 0.35)
		"runner":
			var w := c.spec.width * 0.5
			o.pos = c.on(c.s * (w + 0.5), 0.5, c.spec.wheelbase * 0.5 + 0.35 + 0.03 * t)
			o.aim = c.on(c.s * (w - 0.05), 0.5, -c.spec.wheelbase * 0.5)
			o.fov = 54.0
			o.ndc = Vector2(-0.3 * c.s, -0.16)
			o.up = Vector3.UP.lerp(c.car.basis.y, 0.35)
		"pan", "corner":
			o.pos = c.anchor
			o.fov = lens(5.6, o.pos.distance_to(body), 7.0, 40.0)
			o.ndc = Vector2(lead_room(c, o, 0.28), -0.16)
		"whoosh":
			o.pos = c.anchor
			o.fov = lens(9.0, o.pos.distance_to(body), 24.0, 64.0)
			o.ndc = Vector2(lead_room(c, o, 0.2), -0.12)
		"crane":
			var u := smoothstep(0.0, 11.0, t)
			o.pos = c.at(lerpf(2.6, 5.5 * c.k, u), lerpf(0.55, 13.0 * c.k, u), lerpf(6.8, 6.8 + 8.0 * c.k, u))
			o.fov = lerpf(44.0, 50.0, u)
			o.ndc = Vector2(-turn * 0.6, lerpf(-0.2, -0.42, u))
		"drone":
			o.pos = c.at((6.5 - 0.5 * t) * c.k, (12.5 + 0.2 * t) * c.k, 23.0 * c.k)
			o.fov = 42.0
			o.ndc = Vector2(-turn, -0.46)
		"orbit":
			var a := 0.75 + 0.13 * t          ## 0 is dead astern.
			var d := 7.6 * c.k
			o.pos = c.at(sin(a) * d, 0.8 + 0.07 * t, cos(a) * d)
			o.fov = lens(5.3, d)
			o.ndc = Vector2(lead_room(c, o, 0.2), -0.16)
		"skyline":
			o.pos = c.at((15.0 + 0.3 * t) * c.k, 4.6 * c.k + 0.12 * t, 22.0 * c.k)
			o.fov = 48.0
			o.ndc = Vector2(lead_room(c, o, 0.5), -0.52)
		"dash":
			var e := cabin(c.spec)
			o.pos = c.on(0.05, e.x, e.y)
			o.aim = c.on(-0.7, e.x - 1.0, -9.0) + c.r * c.bend * 45.0
			o.fov = 62.0
			o.up = Vector3.UP.lerp(c.car.basis.y, 0.5)
		"hood":
			o.pos = c.on(0.42, c.spec.height - 0.06, -0.55)
			o.aim = c.on(0.2, 0.75, -9.0) + c.r * c.bend * 45.0
			o.fov = 50.0
			o.ndc = Vector2(0, 0.05)
			o.up = Vector3.UP.lerp(c.car.basis.y, 0.35)
		"vanish":
			var d := (15.0 + 0.35 * t) * c.k
			o.pos = c.at(0.0, 1.25, d)
			o.fov = lens(6.4, d)
			o.ndc = Vector2(-turn * 0.8, -0.24)
		"tele_lead":
			var d := (44.0 - 0.9 * t) * c.k
			o.pos = c.at(2.6, 1.5, -d)
			o.fov = lens(5.0, d)
			o.ndc = Vector2(0.2 * c.s, -0.16)
		"tele_rear":
			var d := (36.0 + 0.7 * t) * c.k
			o.pos = c.at(2.0, 1.7, d)
			o.fov = lens(5.2, d)
			o.ndc = Vector2(-turn - 0.16 * c.s, -0.2)
		"top":
			o.pos = c.at(0.0, 21.0 * c.k, 3.0)
			o.fov = 42.0
			o.up = c.f.rotated(Vector3.UP, 0.5 - 0.07 * t)
			o.aim = c.p
			o.ndc = Vector2(0.0, -0.2)
		"drift_out":
			o.pos = c.at(4.0 * c.k, 0.42, (-5.4 + 0.4 * t) * c.k)
			o.fov = lens(4.8, 6.6 * c.k)
			o.ndc = Vector2(lead_room(c, o, 0.18), -0.18)
			o.roll = 0.05 * c.s
		"drift_nose":
			o.pos = c.at(2.2 * c.k, 0.5, (-7.4 + 0.25 * t) * c.k)
			o.fov = lens(4.6, 7.4 * c.k)
			o.ndc = Vector2(0.14 * c.s, -0.18)
			o.roll = -0.04 * c.s
		"drift_in":
			o.pos = c.at(2.7 * c.k, 0.42, (5.4 - 0.12 * t) * c.k)
			o.fov = 45.0
			o.ndc = Vector2(lead_room(c, o, 0.4), -0.2)
			o.roll = -0.035 * c.s
		_:
			o.pos = c.at(0.9, 1.35, 6.2)
			o.fov = 50.0
			o.ndc = Vector2(-turn * 0.7, -0.2)

## How much a shot suits the moment. `m` comes from the director's _read_scene().
static func weight(id: String, m: Dictionary) -> float:
	var v: float = m.v
	var fast := smoothstep(9.0, 24.0, v)
	var open: float = m.open
	var straight: float = m.straight        ## 1 when the next 100 m hardly bend.
	var roof: float = m.roof
	var night: float = m.night
	match id:
		"low_rear": return 1.0 + 0.4 * night
		"lead": return 1.2 + 0.3 * night
		"lead_low": return 0.8 * smoothstep(4.0, 12.0, v)
		"dolly": return 1.0 + 0.4 * (1.0 - open)
		"wheel": return (0.5 + 0.5 * m.wet) * smoothstep(7.0, 14.0, v)
		"runner": return 0.7 * smoothstep(7.0, 14.0, v)
		"pan": return 1.3 * smoothstep(6.0, 13.0, v)
		"corner": return (2.2 if m.corner else 0.0) * smoothstep(5.0, 9.0, v)
		"whoosh": return (0.5 + 0.6 * m.wet) * smoothstep(8.0, 15.0, v) * (0.35 + 0.65 * straight)
		"crane": return 1.0 * (1.0 - roof)
		"drone": return (0.6 + 0.6 * open) * (1.0 - roof)
		"orbit": return (1.5 - 0.8 * fast) * (1.0 - 0.7 * roof)
		"skyline": return (0.7 + 0.8 * m.golden + 0.4 * night) * (0.45 + open) * (1.0 - roof)
		"dash": return 0.4 + 0.3 * night
		"hood": return 0.35 + 0.35 * fast
		"vanish": return straight * (0.5 + 2.4 * roof + 0.4 * (1.0 - open))
		"tele_lead": return straight * (0.6 + 0.7 * night) * smoothstep(5.0, 10.0, v)
		"tele_rear": return straight * (0.6 + 0.4 * m.golden) * smoothstep(5.0, 10.0, v)
		"top": return 0.15 * (1.0 - roof)
	return 0.0

## Same, while the car is sideways.
static func drift_weight(id: String) -> float:
	return {"drift_out": 3.0, "drift_in": 2.0, "drift_nose": 2.4, "wheel": 1.0, "top": 0.8, "lead": 0.8, "orbit": 0.5, "low_rear": 0.7}.get(id, 0.0)
