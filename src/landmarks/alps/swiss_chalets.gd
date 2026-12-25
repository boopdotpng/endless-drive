class_name SwissChalets
## Hand-crafted Swiss Alpine chalet villages & pass landmarks along Furka Pass:
## - Realp village timber chalets + Pfarrkirche Heilig Kreuz alpine whitewashed church & onion spire
## - Gletsch historic timber railway station (Bahnhof Gletsch) & Grand Hotel chalets
## - Hotel Tiefenbach mountain inn (2,106 m)
## - Furka Pass Summit stone obelisk (2,429 m) & weathered timber alpine pass lodge
## Batched into per-cluster ArrayMeshes for crisp 120 fps performance.

const STONE := Color(0.42, 0.43, 0.45, 0.90)
const STUCCO := Color(0.88, 0.85, 0.78, 0.84)
const TIMBER_A := Color(0.24, 0.145, 0.085, 0.88)
const TIMBER_B := Color(0.18, 0.115, 0.072, 0.90)
const TIMBER_C := Color(0.32, 0.20, 0.115, 0.85)
const ROOF_SLATE := Color(0.16, 0.17, 0.20, 0.78)
const ROOF_COPPER := Color(0.18, 0.34, 0.29, 0.62)
const SNOW := Color(0.88, 0.91, 0.96, 0.52)
const SWISS_RED := Color(0.76, 0.12, 0.14, 0.75)

static func build(landmarks: Dictionary, concrete_mat: Material, window_mat: Material) -> Node3D:
	var root := Node3D.new()
	root.name = "swiss_chalets"

	var hero: Dictionary = landmarks.get("hero", {})
	var keepout: Array[Vector2] = []
	for hk: String in hero:
		var hr: Dictionary = hero[hk]
		keepout.append(Vector2(float(hr.x), float(hr.z)))
	if landmarks.has("summit"):
		var sp: Array = landmarks.summit.pos
		keepout.append(Vector2(float(sp[0]), float(sp[2])))

	var by_cluster := {}
	for ch: Dictionary in landmarks.get("chalets", []):
		var cp := Vector2(float(ch.x), float(ch.z))
		var too_close := false
		for kp in keepout:
			if cp.distance_to(kp) < 38.0:
				too_close = true
				break
		if too_close:
			continue
		var cl: String = ch.get("cluster", "realp")
		by_cluster.get_or_add(cl, []).append(ch)

	for cl: String in by_cluster:
		var list: Array = by_cluster[cl]
		if list.is_empty():
			continue
		var solid := RouteMesh.new()
		var win := RouteMesh.new()
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(cl) + 1986
		# Compute cluster centroid so mesh coordinates stay local & crisp
		var cx := 0.0
		var cz := 0.0
		for ch: Dictionary in list:
			cx += float(ch.x)
			cz += float(ch.z)
		cx /= list.size()
		cz /= list.size()
		for ch: Dictionary in list:
			_add_chalet(solid, win, ch, Vector2(cx, cz), rng)
		var mesh := ArrayMesh.new()
		solid.add_to(mesh, concrete_mat)
		win.add_to(mesh, window_mat)
		var mi := MeshInstance3D.new()
		mi.name = "village_" + cl
		mi.position = Vector3(cx, 0.0, cz)
		mi.mesh = mesh
		mi.visibility_range_end = 4200.0
		root.add_child(mi)

	if hero.has("church"):
		root.add_child(_build_church(hero.church, concrete_mat, window_mat))
	if hero.has("tiefenbach"):
		root.add_child(_build_mountain_inn(hero.tiefenbach, "HOTEL TIEFENBACH", concrete_mat, window_mat))
	if hero.has("gletsch_station"):
		root.add_child(_build_mountain_inn(hero.gletsch_station, "BAHNHOF GLETSCH", concrete_mat, window_mat))
	if landmarks.has("summit"):
		root.add_child(_build_summit_monument(landmarks.summit, concrete_mat, window_mat))
	return root

static func _add_chalet(solid: RouteMesh, win: RouteMesh, ch: Dictionary, origin: Vector2, rng: RandomNumberGenerator) -> void:
	var px := float(ch.x) - origin.x
	var py := float(ch.y)
	var pz := float(ch.z) - origin.y
	var yaw := float(ch.yaw)
	var w := clampf(float(ch.w), 6.0, 22.0)
	var d := clampf(float(ch.d), 5.5, 16.0)
	var is_hotel := str(ch.get("kind", "")) in ["hotel", "apartments"]
	var stories := rng.randi_range(3, 4) if is_hotel else rng.randi_range(2, 3)
	var h_stone := 2.4 if stories >= 3 else 1.9
	var h_wood := (stories - 1) * 2.65
	var h_roof := clampf(minf(w, d) * 0.34, 2.2, 4.6)

	var f := Vector3(sin(yaw), 0.0, cos(yaw))
	var r := Vector3(cos(yaw), 0.0, -sin(yaw))
	var hw := w * 0.5
	var hd := d * 0.5
	var base := Vector3(px, py, pz)

	var timber: Color = [TIMBER_A, TIMBER_B, TIMBER_C][rng.randi() % 3]
	var lower_col: Color = STUCCO if (is_hotel or rng.randf() < 0.48) else STONE
	var snow_amt: float = smoothstep(1600.0, 2150.0, py)

	# Deep stone foundation plinth (-9 m down into mountain slope so chalets NEVER float!)
	solid.post(base - Vector3.UP * 9.0, 9.0 + h_stone, r * (hw + 0.15), f * (hd + 0.15), STONE)
	# Lower story (whitewashed stucco or alpine stone)
	if lower_col == STUCCO:
		solid.post(base + Vector3.UP * 0.1, h_stone, r * hw, f * hd, STUCCO)
	# Upper weathered larch timber stories
	solid.post(base + Vector3.UP * h_stone, h_wood, r * (hw + 0.08), f * (hd + 0.08), timber)

	# Timber balcony along one sunlit gable face
	var b_y := py + h_stone + 0.15
	var b_p := Vector3(px, b_y, pz) + f * (hd + 0.65)
	solid.post(b_p, 0.16, r * (hw * 0.78), f * 0.65, TIMBER_B)
	solid.post(b_p + Vector3.UP * 0.78, 0.10, r * (hw * 0.78), f * 0.08, TIMBER_B)

	# Wide overhanging Swiss gabled roof (ridge along f if d >= w else along r)
	var roof_y := py + h_stone + h_wood
	var o_r := r * (hw + 0.95)
	var o_f := f * (hd + 0.95)
	var rc := Vector3(px, roof_y, pz)
	var a0 := rc - o_r - o_f
	var a1 := rc - o_r + o_f
	var b0 := rc + o_r - o_f
	var b1 := rc + o_r + o_f
	var g0 := rc - o_f + Vector3.UP * h_roof
	var g1 := rc + o_f + Vector3.UP * h_roof
	var roof_col: Color = SNOW if snow_amt > 0.45 else ROOF_SLATE
	solid.quad(a0, g0, g1, a1, roof_col)
	solid.quad(b1, g1, g0, b0, roof_col)
	solid.tri(a0, b0, g0, timber)
	solid.tri(b1, a1, g1, timber)
	# Snow cap on eaves above 1,550 m
	if snow_amt <= 0.45 and py > 1500.0:
		var sn := Vector3.UP * 0.16
		solid.quad(a0 + sn, g0 + sn, g1 + sn, a1 + sn, SNOW)
		solid.quad(b1 + sn, g1 + sn, g0 + sn, b0 + sn, SNOW)

	# Chimney
	solid.post(rc + r * (hw * 0.35) + Vector3.UP * (h_roof * 0.45), h_roof * 0.65 + 0.9, r * 0.38, f * 0.38, STONE)

	# Cozy warm amber windows on all 4 sides
	var cols_x := clampi(int(w / 3.2), 2, 5)
	var cols_z := clampi(int(d / 3.2), 2, 4)
	for st in stories:
		var wy := py + 1.2 + st * 2.55
		for sgn: float in [-1.0, 1.0]:
			for ci in cols_x:
				var u := lerpf(-hw + 1.3, hw - 1.3, (ci + 0.5) / cols_x)
				var lit := rng.randf_range(0.55, 1.0) if rng.randf() < 0.62 else 0.1
				var wcol := Color(1.0, rng.randf_range(0.66, 0.80), rng.randf_range(0.28, 0.42), lit)
				var wc := Vector3(px, wy, pz) + r * u + f * (sgn * (hd + 0.16))
				_win_quad(win, wc, r * sgn, Vector3.UP, 0.48, 0.58, wcol)
			for ci in cols_z:
				var u := lerpf(-hd + 1.3, hd - 1.3, (ci + 0.5) / cols_z)
				var lit := rng.randf_range(0.55, 1.0) if rng.randf() < 0.58 else 0.1
				var wcol := Color(1.0, rng.randf_range(0.66, 0.80), rng.randf_range(0.28, 0.42), lit)
				var wc := Vector3(px, wy, pz) + f * u + r * (sgn * (hw + 0.16))
				_win_quad(win, wc, -f * sgn, Vector3.UP, 0.48, 0.58, wcol)

## Iconic whitewashed Swiss Alpine church in Realp (Pfarrkirche Heilig Kreuz) with bell tower & spire!
static func _build_church(rec: Dictionary, concrete_mat: Material, window_mat: Material) -> Node3D:
	var n := Node3D.new()
	n.name = "pfarrkirche_realp"
	n.position = Vector3(float(rec.x), float(rec.y), float(rec.z))
	n.rotation.y = float(rec.yaw)

	var solid := RouteMesh.new()
	var win := RouteMesh.new()
	# Nave + foundation
	solid.post(Vector3(0.0, -6.0, 0.0), 6.0, Vector3(6.2, 0.0, 0.0), Vector3(0.0, 0.0, 10.5), STONE)
	solid.post(Vector3.ZERO, 8.2, Vector3(6.0, 0.0, 0.0), Vector3(0.0, 0.0, 10.2), STUCCO)
	# Steep snow-dusted nave roof
	var a0 := Vector3(-6.8, 8.2, -11.0)
	var a1 := Vector3(-6.8, 8.2, 11.0)
	var b0 := Vector3(6.8, 8.2, -11.0)
	var b1 := Vector3(6.8, 8.2, 11.0)
	var g0 := Vector3(0.0, 13.4, -11.0)
	var g1 := Vector3(0.0, 13.4, 11.0)
	solid.quad(a0, g0, g1, a1, ROOF_SLATE)
	solid.quad(b1, g1, g0, b0, ROOF_SLATE)
	solid.tri(a0, b0, g0, STUCCO)
	solid.tri(b1, a1, g1, STUCCO)

	# Tall slender whitewashed Swiss bell tower + dark copper steeple
	var tc := Vector3(5.6, 0.0, -7.8)
	solid.post(tc - Vector3.UP * 6.0, 24.5, Vector3(2.2, 0.0, 0.0), Vector3(0.0, 0.0, 2.2), STUCCO)
	# Belfry dark arched openings
	for sgn: float in [-1.0, 1.0]:
		_win_quad(win, tc + Vector3(0.0, 15.8, sgn * 2.24), Vector3(sgn, 0.0, 0.0), Vector3.UP, 0.65, 1.15, Color(1.0, 0.72, 0.34, 0.95))
		_win_quad(win, tc + Vector3(sgn * 2.24, 15.8, 0.0), Vector3(0.0, 0.0, -sgn), Vector3.UP, 0.65, 1.15, Color(1.0, 0.72, 0.34, 0.95))
	# Copper pyramid spire
	var sp0 := [tc + Vector3(-2.35, 18.5, -2.35), tc + Vector3(2.35, 18.5, -2.35), tc + Vector3(2.35, 18.5, 2.35), tc + Vector3(-2.35, 18.5, 2.35)]
	var sp1 := [tc + Vector3(-0.18, 29.5, -0.18), tc + Vector3(0.18, 29.5, -0.18), tc + Vector3(0.18, 29.5, 0.18), tc + Vector3(-0.18, 29.5, 0.18)]
	solid.hull(sp0, sp1, ROOF_COPPER, true)

	# Warm stained nave windows
	for side_x: float in [-1.0, 1.0]:
		for z_i: float in [-6.0, -2.0, 2.0, 6.0]:
			_win_quad(win, Vector3(side_x * 6.08, 4.4, z_i), Vector3(0.0, 0.0, -side_x), Vector3.UP, 0.62, 1.55, Color(1.0, 0.74, 0.36, 0.92))

	var mesh := ArrayMesh.new()
	solid.add_to(mesh, concrete_mat)
	win.add_to(mesh, window_mat)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.visibility_range_end = 5000.0
	n.add_child(mi)
	return n

static func _build_mountain_inn(rec: Dictionary, title: String, concrete_mat: Material, window_mat: Material) -> Node3D:
	var n := Node3D.new()
	n.name = title.to_lower().replace(" ", "_")
	n.position = Vector3(float(rec.x), float(rec.y), float(rec.z))
	n.rotation.y = float(rec.yaw)

	var solid := RouteMesh.new()
	var win := RouteMesh.new()
	var hw := clampf(float(rec.w) * 0.5, 5.5, 11.5)
	var hd := clampf(float(rec.d) * 0.5, 4.5, 8.5)
	solid.post(Vector3(0.0, -10.0, 0.0), 12.8, Vector3(hw + 0.3, 0.0, 0.0), Vector3(0.0, 0.0, hd + 0.3), STONE)
	solid.post(Vector3(0.0, 2.8, 0.0), 6.2, Vector3(hw, 0.0, 0.0), Vector3(0.0, 0.0, hd), STUCCO)
	# Snow-draped alpine chalet roof
	var a0 := Vector3(-hw - 1.1, 9.0, -hd - 1.1)
	var a1 := Vector3(-hw - 1.1, 9.0, hd + 1.1)
	var b0 := Vector3(hw + 1.1, 9.0, -hd - 1.1)
	var b1 := Vector3(hw + 1.1, 9.0, hd + 1.1)
	var g0 := Vector3(0.0, 12.8, -hd - 1.1)
	var g1 := Vector3(0.0, 12.8, hd + 1.1)
	solid.quad(a0, g0, g1, a1, SNOW)
	solid.quad(b1, g1, g0, b0, SNOW)
	solid.tri(a0, b0, g0, TIMBER_A)
	solid.tri(b1, a1, g1, TIMBER_A)
	for side_z: float in [-1.0, 1.0]:
		for fy: float in [4.5, 7.2]:
			for bx: float in [-hw * 0.55, 0.0, hw * 0.55]:
				_win_quad(win, Vector3(bx, fy, side_z * (hd + 0.08)), Vector3(side_z, 0.0, 0.0), Vector3.UP, 0.65, 0.78, Color(1.0, 0.72, 0.34, 0.9))

	var lbl := Label3D.new()
	lbl.text = title
	lbl.font_size = 96
	lbl.pixel_size = 0.0055
	lbl.modulate = Color(1.5, 1.32, 0.95)
	lbl.position = Vector3(0.0, 9.4, hd + 0.25)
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

## Furka Pass Summit (2,429 m): granite elevation obelisk, Swiss pass banner & weathered alpine timber shelter.
static func _build_summit_monument(summit: Dictionary, concrete_mat: Material, window_mat: Material) -> Node3D:
	var n := Node3D.new()
	n.name = "furka_summit_monument"
	var p: Array = summit.pos
	var tv: Array = summit.t
	var f := Vector3(float(tv[0]), 0.0, float(tv[1])).normalized()
	var r := Vector3(-f.z, 0.0, f.x)
	# Place cleanly beside the summit pull-out (10 m off centreline)
	n.position = Vector3(float(p[0]), float(p[1]), float(p[2])) + r * 10.5
	n.rotation.y = atan2(f.x, f.z)

	var solid := RouteMesh.new()
	var win := RouteMesh.new()
	# Stepped granite pass terrace & obelisk
	solid.post(Vector3(0.0, -5.0, 0.0), 5.6, Vector3(3.4, 0.0, 0.0), Vector3(0.0, 0.0, 3.4), STONE)
	var ob0 := [Vector3(-0.85, 0.6, -0.85), Vector3(0.85, 0.6, -0.85), Vector3(0.85, 0.6, 0.85), Vector3(-0.85, 0.6, 0.85)]
	var ob1 := [Vector3(-0.42, 5.2, -0.42), Vector3(0.42, 5.2, -0.42), Vector3(0.42, 5.2, 0.42), Vector3(-0.42, 5.2, 0.42)]
	solid.hull(ob0, ob1, STONE, true)
	# Swiss flag red crest plaque on obelisk
	solid.post(Vector3(0.0, 3.3, -0.58), 0.72, Vector3(0.36, 0.0, 0.0), Vector3(0.0, 0.0, 0.06), SWISS_RED)
	solid.post(Vector3(0.0, 3.3, 0.58), 0.72, Vector3(0.36, 0.0, 0.0), Vector3(0.0, 0.0, 0.06), SWISS_RED)

	# Cozy weathered timber summit pass hut beside the monument
	var hc := Vector3(7.5, 0.0, 0.0)
	solid.post(hc - Vector3.UP * 6.0, 6.6, Vector3(4.4, 0.0, 0.0), Vector3(0.0, 0.0, 3.6), STONE)
	solid.post(hc + Vector3.UP * 0.6, 3.4, Vector3(4.1, 0.0, 0.0), Vector3(0.0, 0.0, 3.3), TIMBER_A)
	solid.quad(hc + Vector3(-4.9, 4.0, -4.1), hc + Vector3(0.0, 6.6, -4.1), hc + Vector3(0.0, 6.6, 4.1), hc + Vector3(-4.9, 4.0, 4.1), SNOW)
	solid.quad(hc + Vector3(4.9, 4.0, 4.1), hc + Vector3(0.0, 6.6, 4.1), hc + Vector3(0.0, 6.6, -4.1), hc + Vector3(4.9, 4.0, -4.1), SNOW)
	_win_quad(win, hc + Vector3(-4.18, 2.3, -1.2), Vector3(0.0, 0.0, 1.0), Vector3.UP, 0.65, 0.65, Color(1.0, 0.72, 0.34, 0.95))
	_win_quad(win, hc + Vector3(-4.18, 2.3, 1.2), Vector3(0.0, 0.0, 1.0), Vector3.UP, 0.65, 0.65, Color(1.0, 0.72, 0.34, 0.95))

	for face in 2:
		var lbl := Label3D.new()
		lbl.text = "FURKAPASS\n2429 m ü. M."
		lbl.font_size = 110
		lbl.pixel_size = 0.0055
		lbl.modulate = Color(1.4, 1.36, 1.24)
		lbl.position = Vector3(0.0, 5.9, -0.2 if face == 0 else 0.2)
		lbl.rotation.y = 0.0 if face == 0 else PI
		lbl.visibility_range_end = 900.0
		n.add_child(lbl)

	var mesh := ArrayMesh.new()
	solid.add_to(mesh, concrete_mat)
	win.add_to(mesh, window_mat)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.visibility_range_end = 3600.0
	n.add_child(mi)
	return n

static func _win_quad(m: RouteMesh, center: Vector3, right: Vector3, up: Vector3, hw: float, hh: float, col: Color) -> void:
	m.quad(center - right * hw - up * hh, center - right * hw + up * hh, center + right * hw + up * hh, center + right * hw - up * hh, col)
