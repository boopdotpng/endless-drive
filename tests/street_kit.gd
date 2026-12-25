extends Node3D
## Verification & GPU Showcase Contact Sheet for Blender 5.0.1 Modular Street Kit.
##
## Run headless check:
##   tools/run.sh cpu res://tests/street_kit.tscn
## Run GPU showcase contact sheet (outputs /tmp/blender_street_kit_day.png & _night.png):
##   tools/run.sh gpu res://tests/street_kit.tscn

const MAX_TRIS := 450
const OUT_DAY := "/tmp/blender_street_kit_day.png"
const OUT_NIGHT := "/tmp/blender_street_kit_night.png"

const WALL_MOUNTED := {
	"awning_curved": 1.65,
	"awning_sloped": 1.65,
	"balcony_iron": 1.15,
	"fire_escape": 0.45,
}

var _env: WorldEnvironment
var _sun: DirectionalLight3D
var _fill: DirectionalLight3D
var _night_lights: Array[OmniLight3D] = []


func _wait_frames(n: int) -> void:
	for _i in n:
		await get_tree().process_frame


func _ready() -> void:
	var ok := true

	# 1. Verify all 12 Blender .glb meshes load cleanly & meet strict < 450 tri budget.
	print("=== STREET KIT MESH VERIFICATION ===")
	var total_tris := 0
	for kind: String in StreetDressing.KINDS:
		var m := StreetDressing.mesh(kind)
		var tris := StreetDressing.tri_count(kind)
		var surfs := m.get_surface_count() if m != null else 0
		var aabb := m.get_aabb() if m != null else AABB()
		var good := m != null and surfs > 0 and tris > 0 and tris <= MAX_TRIS
		total_tris += tris
		print("  %-18s  tris=%3d  surfs=%d  size=(%.2f, %.2f, %.2f)  [%s]" % [
			kind, tris, surfs, aabb.size.x, aabb.size.y, aabb.size.z, "OK" if good else "FAIL"
		])
		if not good:
			ok = false
	print("  TOTAL: %d assets, %d tris (avg %.1f)" % [StreetDressing.KINDS.size(), total_tris, float(total_tris) / StreetDressing.KINDS.size()])

	# 2. Verify populate_street_life & add_bollard_knockdown on a synthetic 2-lane avenue.
	var test_lanes := _build_test_lanes()
	var street_life := StreetDressing.populate_street_life(
		test_lanes,
		func(_x: float, _z: float) -> float: return 0.15,
		Rect2(-120.0, -120.0, 240.0, 240.0),
		1986
	)
	var counts: Dictionary = street_life.get_meta("counts", {})
	var placed: Array = street_life.get_meta("placed_records", [])
	var lane_overlaps := _check_lane_overlaps(test_lanes, placed)
	var prop_overlaps := _check_prop_overlaps(placed)
	var total_placed := placed.size()
	var kd := StreetDressing.add_bollard_knockdown(street_life)
	var scatter_ok := total_placed >= 10 and lane_overlaps == 0 and prop_overlaps == 0 and kd != null
	print("=== STREET LIFE SCATTER VERIFICATION ===")
	print("  placed=%d  counts=%s  lane_overlaps=%d  prop_overlaps=%d  knockdown=%s  [%s]" % [
		total_placed, str(counts), lane_overlaps, prop_overlaps, "OK" if kd != null else "FAIL",
		"OK" if scatter_ok else "FAIL"
	])
	if not scatter_ok:
		ok = false
	street_life.queue_free()

	# 3. Build 4x3 architectural showcase contact sheet for visual verification.
	if DisplayServer.get_name() == "headless":
		get_tree().quit(0 if ok else 1)
		return

	_build_showcase_stage()
	_apply_day_lighting()
	await _wait_frames(6)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OUT_DAY)
	print("SHOT ", OUT_DAY)

	_apply_night_lighting()
	await _wait_frames(6)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OUT_NIGHT)
	print("SHOT ", OUT_NIGHT)

	get_tree().quit(0 if ok else 1)


func _build_showcase_stage() -> void:
	# Stylized warm limestone & slate architectural plaza ground
	var floor_mi := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(64.0, 48.0)
	floor_mi.mesh = plane
	var floor_mat := StandardMaterial3D.new()
	floor_mat.albedo_color = Color(0.46, 0.45, 0.48)
	floor_mat.roughness = 0.86
	floor_mi.material_override = floor_mat
	add_child(floor_mi)

	# 4 columns x 3 rows contact-sheet layout
	var cols := 4
	var rows := 3
	var spacing_x := 4.85
	var spacing_z := 6.10

	var plinth_mat := StandardMaterial3D.new()
	plinth_mat.albedo_color = Color(0.68, 0.65, 0.60)
	plinth_mat.roughness = 0.80

	var wall_mat := StandardMaterial3D.new()
	wall_mat.albedo_color = Color(0.76, 0.66, 0.56)
	wall_mat.roughness = 0.84

	for idx in StreetDressing.KINDS.size():
		var kind: String = StreetDressing.KINDS[idx]
		var c := idx % cols
		var r := idx / cols
		var px := (c - (cols - 1) * 0.5) * spacing_x
		var pz := (r - (rows - 1) * 0.5) * spacing_z

		# Subtle architectural sidewalk tile pad under each asset
		var pad := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(3.85, 0.12, 3.35)
		pad.mesh = box
		pad.material_override = plinth_mat
		pad.position = Vector3(px, 0.06, pz)
		add_child(pad)

		# Wall-mounted assets get a warm plaster backdrop slab so brackets, awnings & balconies read clearly
		var mount_y := 0.12
		var asset_z := pz
		if WALL_MOUNTED.has(kind):
			var wall := MeshInstance3D.new()
			var wbox := BoxMesh.new()
			wbox.size = Vector3(3.60, 3.15, 0.24)
			wall.mesh = wbox
			wall.material_override = wall_mat
			wall.position = Vector3(px, 0.12 + 1.575, pz - 0.85)
			add_child(wall)
			mount_y = 0.12 + float(WALL_MOUNTED[kind])
			asset_z = pz - 0.72

		# Place asset via StreetDressing.place_batch (also exercises the MultiMesh pipeline!)
		# Rotate slightly (180 + 22 deg) so asset front (-Z) faces the camera (+Z) at a flattering 3/4 hero angle
		var yaw := PI if WALL_MOUNTED.has(kind) else (PI + 0.36)
		var scale_f := 1.45 if kind == "bollard_post" else 1.0
		var xf := Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * scale_f), Vector3(px, mount_y, asset_z))
		var batch := StreetDressing.place_batch(kind, [xf], PackedColorArray(), 200.0)
		add_child(batch)

		# Crisp 3D floor label in front of each pedestal (single line cleanly above plinth)
		var lbl := Label3D.new()
		lbl.text = "%s  (%d tris)" % [kind, StreetDressing.tri_count(kind)]
		lbl.font_size = 38
		lbl.pixel_size = 0.0055
		lbl.modulate = Color(0.98, 0.96, 0.90)
		lbl.outline_modulate = Color(0.08, 0.09, 0.14)
		lbl.outline_size = 10
		lbl.rotation_degrees = Vector3(-52.0, 0.0, 0.0)
		lbl.position = Vector3(px, 0.26, pz + 1.56)
		add_child(lbl)

	# Elevated 3/4 architectural contact-sheet camera capturing all 12 bays crisply
	var cam := Camera3D.new()
	cam.fov = 38.0
	cam.position = Vector3(0.0, 16.5, 22.0)
	add_child(cam)
	cam.look_at(Vector3(0.0, 0.8, 0.6), Vector3.UP)
	cam.current = true

	# WorldEnvironment + key/fill lights + warm sodium night lamps
	_env = WorldEnvironment.new()
	var e := Environment.new()
	var sky := Sky.new()
	var smat := ProceduralSkyMaterial.new()
	sky.sky_material = smat
	e.background_mode = Environment.BG_SKY
	e.sky = sky
	e.tonemap_mode = Environment.TONE_MAPPER_ACES
	e.glow_enabled = true
	e.glow_intensity = 0.55
	e.glow_bloom = 0.25
	e.glow_hdr_threshold = 1.05
	e.ssao_enabled = true
	e.ssao_radius = 0.9
	e.ssao_intensity = 1.4
	_env.environment = e
	add_child(_env)

	_sun = DirectionalLight3D.new()
	_sun.shadow_enabled = true
	_sun.shadow_blur = 1.5
	_sun.rotation_degrees = Vector3(-42.0, 32.0, 0.0)
	add_child(_sun)

	_fill = DirectionalLight3D.new()
	_fill.shadow_enabled = false
	_fill.rotation_degrees = Vector3(-28.0, -135.0, 0.0)
	add_child(_fill)

	# Sodium amber streetlamp pools for the night pass (STYLE.md Rule 2 & 6)
	for lx in [-6.0, 0.0, 6.0]:
		for lz in [-3.5, 4.5]:
			var l := OmniLight3D.new()
			l.light_color = Color(1.0, 0.64, 0.28)
			l.omni_range = 12.0
			l.omni_attenuation = 1.35
			l.position = Vector3(lx, 5.2, lz)
			l.light_energy = 0.0
			add_child(l)
			_night_lights.append(l)


func _apply_day_lighting() -> void:
	var e := _env.environment
	var smat := e.sky.sky_material as ProceduralSkyMaterial
	# Golden late-afternoon warm cream sun + cool blue-violet shadow fill (STYLE.md)
	smat.sky_top_color = Color(0.24, 0.42, 0.72)
	smat.sky_horizon_color = Color(0.86, 0.76, 0.66)
	smat.ground_bottom_color = Color(0.26, 0.24, 0.30)
	smat.ground_horizon_color = Color(0.62, 0.58, 0.56)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.ambient_light_energy = 0.75
	e.glow_intensity = 0.30

	_sun.light_color = Color(1.0, 0.92, 0.78)
	_sun.light_energy = 2.05
	_fill.light_color = Color(0.56, 0.66, 0.92)
	_fill.light_energy = 0.52
	for l in _night_lights:
		l.light_energy = 0.0


func _apply_night_lighting() -> void:
	var e := _env.environment
	var smat := e.sky.sky_material as ProceduralSkyMaterial
	# Deep navy twilight (never plain black) + sodium amber lamp pools + glowing kiosks/lightboxes
	smat.sky_top_color = Color(0.03, 0.05, 0.14)
	smat.sky_horizon_color = Color(0.11, 0.10, 0.24)
	smat.ground_bottom_color = Color(0.03, 0.04, 0.09)
	smat.ground_horizon_color = Color(0.08, 0.08, 0.16)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.ambient_light_energy = 0.65
	e.glow_intensity = 0.85

	_sun.light_color = Color(0.38, 0.48, 0.78)
	_sun.light_energy = 0.42
	_fill.light_color = Color(0.45, 0.32, 0.68)
	_fill.light_energy = 0.24
	for l in _night_lights:
		l.light_energy = 4.6


func _build_test_lanes() -> Array:
	var lanes: Array = []
	# Eastbound & Westbound 2-lane avenue along X = -90..90
	var east := Lane.new()
	east.id = 0
	east.width = 3.6
	east.right = -1
	east.points = PackedVector3Array([Vector3(-90, 0, 2.0), Vector3(0, 0, 2.0), Vector3(90, 0, 2.0)])
	lanes.append(east)

	var west := Lane.new()
	west.id = 1
	west.width = 3.6
	west.right = -1
	west.points = PackedVector3Array([Vector3(90, 0, -2.0), Vector3(0, 0, -2.0), Vector3(-90, 0, -2.0)])
	lanes.append(west)

	# Cross street along Z = -80..80
	var north := Lane.new()
	north.id = 2
	north.width = 3.4
	north.right = -1
	north.points = PackedVector3Array([Vector3(2.0, 0, 80), Vector3(2.0, 0, 0), Vector3(2.0, 0, -80)])
	lanes.append(north)
	return lanes


func _check_lane_overlaps(lanes: Array, placed: Array) -> int:
	var bad := 0
	for r: Array in placed:
		var px := float(r[0])
		var pz := float(r[1])
		var rad := float(r[2])
		for l: Lane in lanes:
			var hw := l.width * 0.5
			for i in l.points.size() - 1:
				var a := l.points[i]
				var b := l.points[i + 1]
				var d := sqrt(StreetDressing._dist_sq_point_seg_2d(px, pz, a.x, a.z, b.x, b.z))
				if d < hw + rad:
					bad += 1
					break
	return bad


func _check_prop_overlaps(placed: Array) -> int:
	var bad := 0
	for i in placed.size():
		var a: Array = placed[i]
		for j in range(i + 1, placed.size()):
			var b: Array = placed[j]
			var dx := float(a[0]) - float(b[0])
			var dz := float(a[1]) - float(b[1])
			var req := float(a[2]) + float(b[2])
			if dx * dx + dz * dz < req * req:
				bad += 1
	return bad
