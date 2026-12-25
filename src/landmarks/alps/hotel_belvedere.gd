class_name HotelBelvedere
## Hand-modeled iconic Hotel Belvedere (1882 Belle Epoque Swiss mountain hotel) perched inside
## the legendary Furka Pass hairpin at 2,257 m, plus the historic Rhone Glacier Eisgrotte pavilion.

const PLASTER := Color(0.86, 0.82, 0.74, 0.85)
const PLASTER_TRIM := Color(0.92, 0.90, 0.85, 0.78)
const GRANITE_BASE := Color(0.36, 0.37, 0.40, 0.90)
const SLATE_ROOF := Color(0.16, 0.18, 0.22, 0.72)
const SNOW_EAVE := Color(0.88, 0.91, 0.96, 0.50)
const SHUTTER_GREEN := Color(0.12, 0.27, 0.19, 0.80)
const TIMBER_DARK := Color(0.20, 0.13, 0.08, 0.88)
const SIGN_BG := Color(0.10, 0.12, 0.15, 0.75)

static func build(hero: Dictionary, concrete_mat: Material, window_mat: Material) -> Node3D:
	var root := Node3D.new()
	root.name = "hotel_belvedere_group"

	if hero.has("belvedere"):
		root.add_child(_build_hotel(hero.belvedere, concrete_mat, window_mat))
	if hero.has("eisgrotte"):
		root.add_child(_build_eisgrotte(hero.eisgrotte, concrete_mat, window_mat))
	return root

static func _build_hotel(rec: Dictionary, concrete_mat: Material, window_mat: Material) -> Node3D:
	var n := Node3D.new()
	n.name = "hotel_belvedere"
	# Align hotel's long axis (local X) along the hairpin pocket (-v) and narrow iconic prow (-X) facing the hairpin apex & Rhone Glacier!
	var yaw := float(rec.yaw)
	var u_dir := Vector3(cos(yaw), 0.0, -sin(yaw))
	var v_dir := Vector3(sin(yaw), 0.0, cos(yaw))
	# Centered cleanly inside the hairpin wedge with > 5.5 m clearance from incoming leg, apex, and outgoing leg
	n.position = Vector3(float(rec.x), float(rec.y), float(rec.z)) - u_dir * 1.6 - v_dir * 4.2
	n.rotation.y = yaw + PI * 0.5

	var solid := RouteMesh.new()
	var win := RouteMesh.new()

	# Iconic narrow Belle Epoque proportions (21.6 m long x 9.0 m wide x 13.8 m tall to eaves)
	var hw := 10.8
	var hd := 4.5
	var h_floors := 13.8

	# 1. Deep granite mountainside plinth stepping down -18 m into the steep Rhone Glacier slope
	_box(solid, Vector3(0.0, -9.0, 0.0), Vector3(hw + 0.6, 9.0, hd + 0.6), GRANITE_BASE)
	# Iconic prow stone terrace facing the hairpin apex & Rhone Glacier basin (-X end)
	_box(solid, Vector3(-hw - 1.6, -4.0, 0.0), Vector3(1.6, 4.1, hd + 0.3), GRANITE_BASE)
	_box(solid, Vector3(-hw - 3.0, 0.55, 0.0), Vector3(0.22, 0.55, hd + 0.2), GRANITE_BASE)
	_box(solid, Vector3(-hw - 1.5, 0.55, -hd - 0.1), Vector3(1.5, 0.55, 0.22), GRANITE_BASE)
	_box(solid, Vector3(-hw - 1.5, 0.55, hd + 0.1), Vector3(1.5, 0.55, 0.22), GRANITE_BASE)

	# 2. Main 4-story cream-plaster Belle Epoque hotel body
	_box(solid, Vector3(0.0, h_floors * 0.5, 0.0), Vector3(hw, h_floors * 0.5, hd), PLASTER)
	# Prominent corner stone quoins & horizontal stringcourse belt moldings between stories
	for fl_y: float in [3.4, 6.8, 10.2, h_floors - 0.15]:
		_box(solid, Vector3(0.0, fl_y, 0.0), Vector3(hw + 0.22, 0.18, hd + 0.22), PLASTER_TRIM)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			_box(solid, Vector3(sx * (hw - 0.05), h_floors * 0.5, sz * (hd - 0.05)), Vector3(0.42, h_floors * 0.5, 0.42), PLASTER_TRIM)

	# 3. Cantilevered timber Alpine balconies on 2nd & 3rd floors (both long facades)
	for side_z: float in [-1.0, 1.0]:
		for fl_y: float in [6.8, 10.2]:
			var bz := side_z * (hd + 0.55)
			_box(solid, Vector3(0.0, fl_y - 0.12, bz), Vector3(hw * 0.72, 0.14, 0.58), TIMBER_DARK)
			_box(solid, Vector3(0.0, fl_y + 0.88, side_z * (hd + 1.08)), Vector3(hw * 0.72, 0.09, 0.09), TIMBER_DARK)
			for p_i in range(-5, 6):
				_box(solid, Vector3(p_i * 1.45, fl_y + 0.42, side_z * (hd + 1.08)), Vector3(0.07, 0.44, 0.07), TIMBER_DARK)

	# 4. Tall recessed Belle Epoque windows with classic green wooden shutters & warm amber glow!
	var rng := RandomNumberGenerator.new()
	rng.seed = 1882
	var floor_ys := [1.8, 5.1, 8.5, 11.9]
	# Long facades (7 bays along X)
	for side_z: float in [-1.0, 1.0]:
		var fz := side_z * (hd + 0.06)
		for fi in floor_ys.size():
			var wy: float = floor_ys[fi]
			for bi in range(-3, 4):
				var wx := bi * 2.85
				var ww := 1.08 if fi == 0 else 0.90
				var wh := 1.92 if fi == 0 else 1.72
				_box(solid, Vector3(wx, wy - wh * 0.5 - 0.09, fz), Vector3(ww * 0.62, 0.09, 0.14), PLASTER_TRIM)
				_box(solid, Vector3(wx, wy + wh * 0.5 + 0.09, fz), Vector3(ww * 0.62, 0.11, 0.13), PLASTER_TRIM)
				for sh_s: float in [-1.0, 1.0]:
					_box(solid, Vector3(wx + sh_s * (ww * 0.5 + 0.25), wy, fz), Vector3(0.22, wh * 0.49, 0.06), SHUTTER_GREEN)
				var lit := rng.randf_range(0.55, 1.0) if (fi == 0 or rng.randf() < 0.72) else rng.randf_range(0.05, 0.16)
				var col := Color(1.0, rng.randf_range(0.68, 0.82), rng.randf_range(0.32, 0.46), lit)
				_window_quad(win, Vector3(wx, wy, side_z * (hd + 0.09)), Vector3(side_z, 0.0, 0.0), Vector3.UP, ww * 0.5, wh * 0.5, col)

	# Narrow end gables (3 bays along Z — iconic prow facing oncoming Furka Pass traffic!)
	for side_x: float in [-1.0, 1.0]:
		var fx := side_x * (hw + 0.06)
		for fi in floor_ys.size():
			var wy: float = floor_ys[fi]
			for bi: int in [-1, 0, 1]:
				var wz: float = float(bi) * 2.55
				var ww := 0.90
				var wh := 1.75
				_box(solid, Vector3(fx, wy - wh * 0.5 - 0.09, wz), Vector3(0.14, 0.09, ww * 0.62), PLASTER_TRIM)
				for sh_s: float in [-1.0, 1.0]:
					_box(solid, Vector3(fx, wy, wz + sh_s * (ww * 0.5 + 0.24)), Vector3(0.06, wh * 0.49, 0.20), SHUTTER_GREEN)
				var lit := rng.randf_range(0.65, 1.0) if (fi <= 1 or rng.randf() < 0.75) else 0.12
				var col := Color(1.0, rng.randf_range(0.68, 0.80), rng.randf_range(0.32, 0.45), lit)
				_window_quad(win, Vector3(side_x * (hw + 0.09), wy, wz), Vector3(0.0, 0.0, -side_x), Vector3.UP, ww * 0.5, wh * 0.5, col)

	# 5. Steep hipped/mansard dark-slate Swiss alpine roof with overhanging eaves & snow drifts
	var rw := hw + 1.15
	var rd := hd + 1.15
	var ry0 := h_floors
	var ry1 := h_floors + 4.4
	var ridge_hw := hw - 3.6
	var ridge_hd := 0.55
	var bot_ring := [Vector3(-rw, ry0, -rd), Vector3(rw, ry0, -rd), Vector3(rw, ry0, rd), Vector3(-rw, ry0, rd)]
	var top_ring := [Vector3(-ridge_hw, ry1, -ridge_hd), Vector3(ridge_hw, ry1, -ridge_hd), Vector3(ridge_hw, ry1, ridge_hd), Vector3(-ridge_hw, ry1, ridge_hd)]
	solid.hull(bot_ring, top_ring, SLATE_ROOF, true)
	# Crisp snow-dusted roof mantle slightly above slate
	var s_bot := [Vector3(-rw + 0.2, ry0 + 0.22, -rd + 0.2), Vector3(rw - 0.2, ry0 + 0.22, -rd + 0.2), Vector3(rw - 0.2, ry0 + 0.22, rd - 0.2), Vector3(-rw + 0.2, ry0 + 0.22, rd - 0.2)]
	var s_top := [Vector3(-ridge_hw, ry1 + 0.26, -ridge_hd), Vector3(ridge_hw, ry1 + 0.26, -ridge_hd), Vector3(ridge_hw, ry1 + 0.26, ridge_hd), Vector3(-ridge_hw, ry1 + 0.26, ridge_hd)]
	solid.hull(s_bot, s_top, SNOW_EAVE, true)

	# Central mansard dormer pediments + attic windows on both long facades
	for side_z: float in [-1.0, 1.0]:
		_box(solid, Vector3(0.0, ry0 + 1.4, side_z * (hd - 0.5)), Vector3(2.8, 1.5, 1.4), PLASTER)
		_box(solid, Vector3(0.0, ry0 + 3.0, side_z * (hd - 0.5)), Vector3(3.1, 0.25, 1.7), SLATE_ROOF)
		_window_quad(win, Vector3(0.0, ry0 + 1.4, side_z * (hd + 0.92)), Vector3(side_z, 0.0, 0.0), Vector3.UP, 0.75, 0.72, Color(1.0, 0.74, 0.38, 0.92))

	# Twin tall granite chimneys
	for cx: float in [-5.8, 5.8]:
		_box(solid, Vector3(cx, ry1 + 0.6, 0.0), Vector3(0.65, 1.8, 0.65), GRANITE_BASE)
		_box(solid, Vector3(cx, ry1 + 2.45, 0.0), Vector3(0.78, 0.14, 0.78), SNOW_EAVE)

	# 6. Classic heritage rooftop sign: "HOTEL BELVÉDÈRE" (both long sides AND iconic narrow prow facing oncoming traffic!)
	_box(solid, Vector3(0.0, ry1 + 1.15, 0.0), Vector3(6.8, 0.85, 0.22), SIGN_BG)
	for px: float in [-5.4, 0.0, 5.4]:
		_box(solid, Vector3(px, ry1 + 0.2, 0.0), Vector3(0.14, 0.7, 0.14), TIMBER_DARK)
	for face in 2:
		var lbl := Label3D.new()
		lbl.text = "HOTEL BELVÉDÈRE"
		lbl.font_size = 140
		lbl.pixel_size = 0.0082
		lbl.outline_size = 0
		lbl.modulate = Color(1.8, 1.50, 0.98)
		lbl.position = Vector3(0.0, ry1 + 1.15, 0.28 if face == 0 else -0.28)
		lbl.rotation.y = 0.0 if face == 0 else PI
		lbl.double_sided = false
		lbl.visibility_range_end = 1200.0
		n.add_child(lbl)
	# Iconic fascia sign on the narrow prow (-X) & rear (+X) gable eaves so drivers climbing Furka Pass read it immediately!
	for sx: float in [-1.0, 1.0]:
		_box(solid, Vector3(sx * (hw + 0.22), h_floors - 0.15, 0.0), Vector3(0.14, 0.52, hd - 0.4), SIGN_BG)
		var plbl := Label3D.new()
		plbl.text = "HOTEL BELVÉDÈRE"
		plbl.font_size = 110
		plbl.pixel_size = 0.0056
		plbl.outline_size = 0
		plbl.modulate = Color(1.9, 1.56, 1.02)
		plbl.position = Vector3(sx * (hw + 0.40), h_floors - 0.15, 0.0)
		plbl.rotation.y = -PI * 0.5 if sx < 0.0 else PI * 0.5
		plbl.double_sided = false
		plbl.visibility_range_end = 1000.0
		n.add_child(plbl)

	# 7. Warm entrance lantern glow pool on the hairpin prow terrace
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.72, 0.36)
	light.light_energy = 5.5
	light.omni_range = 28.0
	light.omni_attenuation = 1.4
	light.shadow_enabled = false
	light.position = Vector3(-hw - 1.8, 4.5, 0.0)
	n.add_child(light)

	var mesh := ArrayMesh.new()
	solid.add_to(mesh, concrete_mat)
	win.add_to(mesh, window_mat)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.visibility_range_end = 5500.0
	n.add_child(mi)

	# Collision box so the car never clips through Hotel Belvedere
	var sb := StaticBody3D.new()
	sb.collision_mask = 0
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(hw * 2.0, h_floors + 16.0, hd * 2.0)
	cs.shape = shape
	cs.position = Vector3(0.0, (h_floors - 16.0) * 0.5, 0.0)
	sb.add_child(cs)
	n.add_child(sb)
	return n

static func _build_eisgrotte(rec: Dictionary, concrete_mat: Material, window_mat: Material) -> Node3D:
	var n := Node3D.new()
	n.name = "rhone_eisgrotte"
	n.position = Vector3(float(rec.x), float(rec.y), float(rec.z))
	n.rotation.y = float(rec.yaw)

	var solid := RouteMesh.new()
	var win := RouteMesh.new()
	var hw := 8.5
	var hd := 5.2
	_box(solid, Vector3(0.0, -7.0, 0.0), Vector3(hw + 0.5, 7.0, hd + 0.5), GRANITE_BASE)
	_box(solid, Vector3(0.0, 2.4, 0.0), Vector3(hw, 2.4, hd), TIMBER_DARK)
	# Wide snow-covered Alpine gable roof
	_gable_roof(solid, Vector3(0.0, 4.8, 0.0), hw + 1.2, hd + 1.1, 3.2, SLATE_ROOF, SNOW_EAVE)
	for side_z: float in [-1.0, 1.0]:
		for bx: float in [-5.0, -1.7, 1.7, 5.0]:
			_window_quad(win, Vector3(bx, 2.4, side_z * (hd + 0.08)), Vector3(side_z, 0.0, 0.0), Vector3.UP, 0.95, 0.85, Color(1.0, 0.74, 0.36, 0.88))

	var lbl := Label3D.new()
	lbl.text = "RHONEGLETSCHER · EISGROTTE"
	lbl.font_size = 96
	lbl.pixel_size = 0.0055
	lbl.modulate = Color(1.4, 1.32, 1.15)
	lbl.position = Vector3(0.0, 5.6, hd + 0.3)
	lbl.visibility_range_end = 700.0
	n.add_child(lbl)

	var mesh := ArrayMesh.new()
	solid.add_to(mesh, concrete_mat)
	win.add_to(mesh, window_mat)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.visibility_range_end = 3600.0
	n.add_child(mi)
	return n

static func _box(m: RouteMesh, center: Vector3, ext: Vector3, col: Color) -> void:
	m.post(center - Vector3(0.0, ext.y, 0.0), ext.y * 2.0, Vector3(ext.x, 0.0, 0.0), Vector3(0.0, 0.0, ext.z), col)

static func _window_quad(m: RouteMesh, center: Vector3, right: Vector3, up: Vector3, hw: float, hh: float, col: Color) -> void:
	var p0 := center - right * hw - up * hh
	var p1 := center + right * hw - up * hh
	var p2 := center + right * hw + up * hh
	var p3 := center - right * hw + up * hh
	m.quad(p0, p3, p2, p1, col)

static func _gable_roof(m: RouteMesh, base: Vector3, hw: float, hd: float, h: float, roof_col: Color, snow_col: Color) -> void:
	var a0 := base + Vector3(-hw, 0.0, -hd)
	var a1 := base + Vector3(hw, 0.0, -hd)
	var b0 := base + Vector3(-hw, 0.0, hd)
	var b1 := base + Vector3(hw, 0.0, hd)
	var r0 := base + Vector3(-hw, h, 0.0)
	var r1 := base + Vector3(hw, h, 0.0)
	# Outward-facing slopes + gable end triangles
	m.quad(a0, a1, r1, r0, roof_col)
	m.quad(b1, b0, r0, r1, roof_col)
	m.tri(a0, r0, b0, TIMBER_DARK)
	m.tri(b1, r1, a1, TIMBER_DARK)
	# Snow layer resting cleanly on top of both roof slopes
	var s := Vector3.UP * 0.22
	m.quad(a0 + s, a1 + s, r1 + s, r0 + s, snow_col)
	m.quad(b1 + s, b0 + s, r0 + s, r1 + s, snow_col)
