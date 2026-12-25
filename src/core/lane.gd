class_name Lane extends RefCounted
## One drivable lane centerline, points in travel direction, in scene space.
var id := 0
var points := PackedVector3Array()
var width := 3.5
var speed := 25.0            ## Cruise speed, m/s.
var next: Array[int] = []    ## Lane ids reachable from the end.
var left := -1               ## Same-direction neighbour id, or -1.
var right := -1
