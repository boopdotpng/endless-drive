extends RouteWorld
## California Highway 1 through Big Sur, Point Lobos to San Simeon.
## Adds warm 1986 coastal motels, cliffside diners and vintage gas stations off the shoulder via RoadsidePlacer,
## plus subtle distant coastal town glow far beyond the north and south ends.

var stops: RoadsidePlacer
var _cleared_lots: Array = []          ## [{inv: Transform3D (map space), hw: float, depth: float, center: Vector2, r: float}]

func _init() -> void:
	folder = "res://data/routes/pch"

func _ready() -> void:
	super()
	if data.count == 0:
		return
	stops = RoadsidePlacer.new()
	stops.name = "roadside_stops"
	stops.region = "california"
	stops.kinds = ["motel_l", "motel_two", "diner_googie", "diner_car", "gas"]
	stops.every_km = 0.28
	stops.min_gap = 1600.0
	stops.max_slope = 3.6
	stops.max_grade = 0.068
	stops.min_straight = 0.91
	stops.min_ground = 3.2
	stops.world_seed = 1986
	stops.ground = _ground_at
	stops.clear = _site_clear
	stops.claimed.connect(_on_stop_claimed)
	add_child(stops)
	# Faint coastal town glow far past Point Lobos (Monterey Bay) and San Simeon (Cambria), keeping Big Sur wild.
	var north := Vector2(data.x(0), data.z(0))
	var south := Vector2(data.x(data.count - 1), data.z(data.count - 1))
	add_child(DistantCity.many([
		["town", north.x - 1800.0, north.y - 9500.0, {"y": 14.0, "glow": 0.75, "seed": 19861}],
		["town", south.x + 4200.0, south.y + 8800.0, {"y": 12.0, "glow": 0.65, "seed": 19862}],
	], {"water_y": 0.0, "dome": 0.65}))

## Bilinear height from loaded fine terrain tiles (level 0 or 1); returns NAN until fine ground is loaded.
func _ground_at(sx: float, sz: float) -> float:
	var mx := sx + Game.origin_x
	var mz := sz + Game.origin_z
	var t := _finest(mx, mz)
	if t == null or t.empty or t.level > 1:
		return NAN
	var fx := (mx - t.ix * t.size) / t.cell
	var fz := (mz - t.iz * t.size) / t.cell
	var i := clampi(int(fx), 0, RouteTerrain.N - 1)
	var j := clampi(int(fz), 0, RouteTerrain.N - 1)
	fx = clampf(fx - i, 0.0, 1.0)
	fz = clampf(fz - j, 0.0, 1.0)
	var k := (j + 1) * RouteTerrain.W + i + 1
	var p := t.h[k]
	var q := t.h[k + RouteTerrain.W + 1]
	return p + (t.h[k + 1] - p) * fx + (q - t.h[k + 1]) * fz if fx > fz else p + (t.h[k + RouteTerrain.W] - p) * fz + (q - t.h[k + RouteTerrain.W]) * fx

## Refuse bridges, turning pads, guardrails blocking the driveway, and existing Big Sur road signs.
func _site_clear(at: Transform3D, size: Vector2) -> bool:
	var mx := at.origin.x + Game.origin_x
	var mz := at.origin.z + Game.origin_z
	var st := data.nearest(mx, mz, station)
	for br: Dictionary in data.meta.bridges:
		if st >= int(br.a) - 25 and st <= int(br.b) + 25:
			return false
	for pad: Dictionary in data.meta.pads:
		if Vector2(mx - float(pad.x), mz - float(pad.z)).length_squared() < 72.0 * 72.0:
			return false
	for s: Dictionary in data.meta.signs:
		if absi(st - int(s.i)) < 14:
			return false
	# Keep driveways clear of steel W-beam guardrails on the chosen side of the highway.
	var back := -at.basis.z
	var side_bit := 2 if back.dot(data.right(st)) > 0.0 else 1
	var half_span := maxi(int(size.x * 0.5 / data.step), 4)
	for i in range(maxi(st - half_span, 0), mini(st + half_span + 1, data.count)):
		if data.flags[i] & (4 | side_bit) != 0:
			return false
	return true

func _on_stop_claimed(at: Transform3D, size: Vector2) -> void:
	var map_at := Transform3D(at.basis, at.origin + Vector3(Game.origin_x, 0.0, Game.origin_z))
	var center3 := map_at * Vector3(0.0, 0.0, -size.y * 0.5)
	var lot := {
		"inv": map_at.affine_inverse(),
		"hw": size.x * 0.5 + 3.5,
		"depth": size.y + 3.5,
		"center": Vector2(center3.x, center3.z),
		"r": size.length() * 0.65 + 6.0,
	}
	_cleared_lots.append(lot)
	if _cleared_lots.size() > 64:
		_cleared_lots.pop_front()
	var tile_size: float = data.meta.tree_tile
	for id: Vector2i in _plants:
		var node: Node3D = _plants[id]
		if node != null and _tile_hits_lot(id, tile_size, lot):
			_prune_plants(node, lot)

func _plants_done(n: Node3D, id: Vector2i) -> void:
	if _plants.has(id) and not _cleared_lots.is_empty():
		var tile_size: float = data.meta.tree_tile
		for lot: Dictionary in _cleared_lots:
			if _tile_hits_lot(id, tile_size, lot):
				_prune_plants(n, lot)
	super(n, id)

static func _tile_hits_lot(id: Vector2i, tile_size: float, lot: Dictionary) -> bool:
	var c: Vector2 = lot.center
	var r: float = lot.r
	var x0 := id.x * tile_size
	var z0 := id.y * tile_size
	return c.x + r >= x0 and c.x - r <= x0 + tile_size and c.y + r >= z0 and c.y - r <= z0 + tile_size

func _prune_plants(tile_node: Node3D, lot: Dictionary) -> void:
	var ox := tile_node.position.x
	var oz := tile_node.position.z
	var inv: Transform3D = lot.inv
	var hw: float = lot.hw
	var depth: float = lot.depth
	_prune_branch(tile_node, ox, oz, inv, hw, depth)

func _prune_branch(node: Node, ox: float, oz: float, inv: Transform3D, hw: float, depth: float) -> void:
	if node is MultiMeshInstance3D:
		var mm := (node as MultiMeshInstance3D).multimesh
		if mm != null and mm.instance_count > 0:
			var buf := mm.buffer
			var stride := 16 if mm.use_custom_data else 12
			var changed := false
			for i in mm.instance_count:
				var o := i * stride
				var q := inv * Vector3(ox + buf[o + 3], buf[o + 7], oz + buf[o + 11])
				if absf(q.x) < hw and q.z < 5.5 and q.z > -depth:
					buf[o] = 0.0; buf[o + 1] = 0.0; buf[o + 2] = 0.0
					buf[o + 4] = 0.0; buf[o + 5] = 0.0; buf[o + 6] = 0.0
					buf[o + 7] = -500.0
					buf[o + 8] = 0.0; buf[o + 9] = 0.0; buf[o + 10] = 0.0
					changed = true
			if changed:
				mm.buffer = buf
	elif node.get("trunks") is Dictionary and node.get("state") is Dictionary:
		var trunks: Dictionary = node.get("trunks")
		var states: Dictionary = node.get("state")
		for k: Vector2i in trunks:
			var arr: PackedFloat32Array = trunks[k]
			var st: PackedByteArray = states[k]
			for i in st.size():
				var q := inv * Vector3(ox + arr[i * 4], arr[i * 4 + 1], oz + arr[i * 4 + 2])
				if absf(q.x) < hw and q.z < 5.5 and q.z > -depth:
					st[i] = 2
	for ch in node.get_children():
		_prune_branch(ch, ox, oz, inv, hw, depth)
