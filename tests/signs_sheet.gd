extends Node3D
## Rows of neon lettering, shown by tests/roadside_sheet.gd --neon.
const ROWS := [
	["script", "Midnight City", 1.0, Color("ff2a7f")], ["script", "Café Björk Señorita", 0.9, Color("ff7a1a")], ["script", "夜に駆ける", 1.0, Color("22c8ff")],
	["casual", "Starlite", 1.1, Color("ff3355")], ["casual", "Flamingo", 1.1, Color("ff5fb0")], ["casual", "Ice Cream", 1.0, Color("6affd8")],
	["sans", "VACANCY", 0.7, Color("ff2030")], ["deco", "MOTEL", 1.0, Color("20d0ff")], ["slab", "EAT", 1.3, Color("ff9020")],
	["italic", "Idéal Mental", 1.0, Color("a050ff")], ["deco", "COLOR TV", 0.6, Color("50ff90")], ["sans", "24 HRS & more", 0.6, Color("fff0c0")],
]

func show_rows(parent: Node3D, at: Vector3) -> void:
	var t0 := Time.get_ticks_msec()
	var left := [ROWS.size()]
	for i in ROWS.size():
		var r: Array = ROWS[i]
		var n := NeonText.create(r[1], r[0], r[2] * (1.05 if i in [0, 1, 2] else 1.2), r[3], i)
		n.position = at + Vector3((i % 3 - 1) * 6.4 - (1.5 if i < 3 and i % 3 == 0 else 0.0), 3.0 - (i / 3) * 2.1, 0)
		n.built.connect(func() -> void: left[0] -= 1)
		parent.add_child(n)
	while left[0] > 0:
		await parent.get_tree().process_frame
	print("NEON %d signs traced and painted in %d ms, in parallel" % [ROWS.size(), Time.get_ticks_msec() - t0])
