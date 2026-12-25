class_name TrafficTrack extends RefCounted
## A Lane resampled to even spacing so a position lookup is one index, plus its live occupants and conflict zones.

## One side of a place where two tracks touch. `other` is the same place seen from the crossing track.
class Zone extends RefCounted:
	var track: TrafficTrack
	var other: Zone
	var z0 := 0.0
	var z1 := 0.0
	var holds := 0        ## Vehicles on this side allowed into the zone.
	var since := 0.0      ## When the current wait on this side began.
	var asked := -99.0    ## Last time somebody on this side was refused.

var id := 0
var lane: Lane
var next_ids: Array = []  ## Snapshots, so the worker thread never reads a live Lane.
var left_id := -1
var right_id := -1
var pts := PackedVector3Array()
var dirs := PackedVector3Array()
var vlim := PackedFloat32Array() ## Curvature speed limit, already braked backwards.
var length := 1.0
var inv := 1.0
var last := 0             ## Index of the last segment.
var speed := 20.0
var vmin := 99.0          ## Slowest bend, used to keep long vehicles out of tight turns.
var aabb := AABB()
var width := 3.5
var rank := 0             ## Lanes to the right of this one.
var group := 1            ## Lanes side by side in this direction.
var cars: Array[TrafficVehicle] = []
var nexts: Array[TrafficTrack] = []
var prevs: Array[TrafficTrack] = []
var left: TrafficTrack
var right: TrafficTrack
var zones: Array[Zone] = []
var sibs: Array[TrafficTrack] = [] ## Tracks that fork from the same start...
var sib_end := PackedFloat32Array() ## ...and how far along this one they stay in contact.
var control: RoadControl  ## Light or sign at the end of this lane, if any.
var zips: Array[TrafficTrack] = [] ## Tracks too close alongside to share...
var zip_at := PackedVector4Array() ## ...from x to y along this one, which is z to w along the other.
var cells: Array[Vector2i] = [] ## Where the builder filed each segment.
var seen := 0
var stale := false
var near_i := -1

func pos_at(s: float) -> Vector3:
	var q := clampf(s * inv, 0.0, last + 0.9999)
	var i := int(q)
	return pts[i].lerp(pts[i + 1], q - i)

func dir_at(s: float) -> Vector3:
	var q := clampf(s * inv, 0.0, last + 0.9999)
	var i := int(q)
	return dirs[i].lerp(dirs[i + 1], q - i)

## Arc length closest to p, refined from a guess.
func project(p: Vector3, guess: float) -> float:
	var s := clampf(guess, 0.0, length)
	for k in 4:
		var e := (p - pos_at(s)).dot(dir_at(s))
		s = clampf(s + e, 0.0, length)
		if absf(e) < 0.05: break
	return s

func nearest_index(p: Vector3) -> int:
	var best := 0
	var bd := INF
	for i in last + 2:
		var d := p.distance_squared_to(pts[i])
		if d < bd:
			bd = d
			best = i
	return best

## Lanes between this one and the slow side of the road.
func from_slow(side: int) -> int:
	return rank if side > 0 else group - 1 - rank

func shift(offset: Vector3) -> void:
	pts = Transform3D(Basis.IDENTITY, offset) * pts
	aabb.position += offset

func unlink() -> void:
	stale = true
	for t in nexts: t.prevs.erase(self)
	for t in prevs: t.nexts.erase(self)
	if left and left.right == self: left.right = null
	if right and right.left == self: right.left = null
	for z in zones:
		if z.other:
			z.other.track.zones.erase(z.other)
			z.other.other = null
			z.other = null
	for t in sibs:
		var i := t.sibs.find(self)
		if i >= 0:
			t.sibs.remove_at(i)
			t.sib_end.remove_at(i)
	for t in zips:
		var i := t.zips.find(self)
		if i >= 0:
			t.zips.remove_at(i)
			t.zip_at.remove_at(i)
	zips.clear()
	zip_at.clear()
	nexts.clear(); prevs.clear(); zones.clear(); sibs.clear(); cars.clear()
	left = null; right = null
