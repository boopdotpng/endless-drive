class_name TrafficTypes
## The fleet. All makes and liveries are invented. Sizes in metres; origin is the front axle on the ground.
const LIST: Array[Dictionary] = [
	{"kind": &"compact", "length": 3.9, "width": 1.74, "height": 1.52, "overhang": 0.75, "wheelbase": 2.5, "mass": 1150.0, "accel": 2.0, "pace": 1.0, "city": 20.0, "road": 14.0,
		"colors": [Color(0.76, 0.14, 0.12), Color(0.16, 0.30, 0.44), Color(0.86, 0.84, 0.78), Color(0.78, 0.56, 0.18), Color(0.16, 0.38, 0.33), Color(0.68, 0.70, 0.73), Color(0.44, 0.12, 0.16)]},
	{"kind": &"sedan", "length": 4.75, "width": 1.86, "height": 1.44, "overhang": 0.88, "wheelbase": 2.85, "mass": 1550.0, "accel": 2.2, "pace": 1.02, "city": 26.0, "road": 32.0,
		"colors": [Color(0.06, 0.065, 0.08), Color(0.64, 0.66, 0.69), Color(0.87, 0.86, 0.83), Color(0.09, 0.16, 0.32), Color(0.40, 0.07, 0.10), Color(0.24, 0.26, 0.29), Color(0.12, 0.24, 0.18), Color(0.46, 0.38, 0.28)]},
	{"kind": &"taxi", "length": 4.8, "width": 1.88, "height": 1.68, "overhang": 0.88, "wheelbase": 2.9, "mass": 1650.0, "accel": 2.2, "pace": 1.03, "city": 26.0, "road": 6.0,
		"colors": [Color(0.96, 0.66, 0.05), Color(0.93, 0.58, 0.04)]},
	{"kind": &"van", "length": 5.3, "width": 1.98, "height": 2.25, "overhang": 0.95, "wheelbase": 3.3, "mass": 2200.0, "accel": 1.8, "pace": 0.96, "city": 12.0, "road": 12.0,
		"colors": [Color(0.84, 0.84, 0.82), Color(0.20, 0.23, 0.27), Color(0.20, 0.36, 0.48), Color(0.56, 0.54, 0.50), Color(0.76, 0.72, 0.62), Color(0.16, 0.28, 0.24)]},
	{"kind": &"box_truck", "length": 7.4, "width": 2.36, "height": 3.2, "overhang": 1.15, "wheelbase": 4.2, "mass": 5000.0, "accel": 1.4, "pace": 0.92, "city": 8.0, "road": 9.0,
		"colors": [Color(0.82, 0.82, 0.80), Color(0.14, 0.42, 0.44), Color(0.66, 0.22, 0.10), Color(0.16, 0.26, 0.46), Color(0.74, 0.66, 0.52)]},
	{"kind": &"bus", "length": 12.0, "width": 2.55, "height": 3.15, "overhang": 2.6, "wheelbase": 5.9, "mass": 11000.0, "accel": 1.2, "pace": 0.92, "city": 6.0, "road": 3.0,
		"colors": [Color(0.10, 0.36, 0.46), Color(0.80, 0.81, 0.83), Color(0.14, 0.24, 0.44), Color(0.46, 0.12, 0.20)]},
	{"kind": &"semi", "length": 16.9, "width": 2.55, "height": 3.95, "overhang": 1.4, "wheelbase": 3.8, "mass": 18000.0, "accel": 1.0, "pace": 0.88, "city": 0.0, "road": 10.0, "trailer": true,
		"colors": [Color(0.58, 0.08, 0.07), Color(0.10, 0.22, 0.42), Color(0.74, 0.75, 0.77), Color(0.08, 0.085, 0.10), Color(0.12, 0.32, 0.22)]},
	{"kind": &"wedge", "length": 4.6, "width": 1.98, "height": 1.14, "overhang": 0.95, "wheelbase": 2.7, "mass": 1450.0, "accel": 3.0, "pace": 1.12, "city": 6.0, "road": 9.0,
		"colors": [Color(0.74, 0.08, 0.07), Color(0.68, 0.70, 0.74), Color(0.05, 0.055, 0.07), Color(0.88, 0.87, 0.84), Color(0.32, 0.06, 0.22), Color(0.10, 0.20, 0.42)]},
]

static func pick(speed: float, vmin: float, passing_lane := false) -> int:
	var key := "road" if speed > 17.0 else "city"
	var total := 0.0
	for s in LIST: total += s[key]
	var r := randf() * total
	for i in LIST.size():
		r -= LIST[i][key]
		if r <= 0.0:
			if LIST[i].length > 8.0 and vmin < 6.0: return 1
			# Big things keep right on wide roads.
			if LIST[i].length > 7.0 and passing_lane: return randi() % 2
			return i
	return 1
