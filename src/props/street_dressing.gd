class_name StreetDressing
extends RefCounted
## Unified MultiMesh loader & sidewalk street-life scatterer for Endless Drive's
## Blender 5.0.1 modular stylized street & architecture kit (`res://assets/models/kit/*.glb`).
##
## Usage:
##   var m := StreetDressing.mesh("cafe_set")
##   var mm := StreetDressing.place_batch("bollard_post", xforms, colors, 140.0)
##   var life := StreetDressing.populate_street_life(lanes, ground_fn, bounds, 1986)
##   StreetDressing.add_bollard_knockdown(life)

const KIT_DIR := "res://assets/models/kit/"

const KINDS: Array[String] = [
	"cafe_set",
	"awning_curved",
	"awning_sloped",
	"balcony_iron",
	"rooftop_hvac",
	"rooftop_skylight",
	"fire_escape",
	"bus_shelter",
	"street_bench",
	"bollard_post",
	"planter_box",
	"vending_kiosk",
]

## Physical footprint clearance radius (m) for overlap-free sidewalk placement.
const PROP_RADIUS := {
	"cafe_set": 1.65,
	"bus_shelter": 2.30,
	"street_bench": 1.15,
	"bollard_post": 0.42,
	"planter_box": 0.92,
	"vending_kiosk": 0.95,
	"awning_curved": 1.80,
	"awning_sloped": 1.80,
	"balcony_iron": 1.60,
	"fire_escape": 1.50,
	"rooftop_hvac": 1.55,
	"rooftop_skylight": 1.65,
}

## Harmonized stylized instance color variations (kept near neutral so baked PBR + AO shine).
const CAFE_TINTS: Array[Color] = [
	Color(1.00, 0.98, 0.96),
	Color(0.95, 0.90, 0.85),
	Color(0.92, 0.96, 0.98),
	Color(1.00, 0.94, 0.88),
]

const PLANTER_TINTS: Array[Color] = [
	Color(1.00, 0.98, 0.95),
	Color(0.94, 0.92, 0.88),
	Color(0.98, 0.93, 0.87),
]

static var _mesh_cache: Dictionary = {}
static var _tri_cache: Dictionary = {}
static var _mutex: Mutex = Mutex.new()


## Preload and cache all 12 Blender `.glb` meshes on the main thread before WorkerThreadPool use.
static func preload_all() -> void:
	for k: String in KINDS:
		mesh(k)


## Load & return the cached combined ArrayMesh for a modular kit asset (e.g. `"cafe_set"`).
static func mesh(kind: String) -> Mesh:
	_mutex.lock()
	var cached: Mesh = _mesh_cache.get(kind)
	_mutex.unlock()
	if cached != null:
		return cached

	var path := KIT_DIR + kind + ".glb"
	if not ResourceLoader.exists(path):
		push_warning("StreetDressing: missing kit asset '%s'" % path)
		return null

	var res := ResourceLoader.load(path)
	if res == null:
		push_warning("StreetDressing: failed to load '%s'" % path)
		return null

	var extracted: ArrayMesh = null
	if res is PackedScene:
		var root: Node = (res as PackedScene).instantiate()
		if root != null:
			extracted = _extract_array_mesh(root)
			root.free()
	elif res is Mesh:
		extracted = _duplicate_as_array_mesh(res as Mesh)

	if extracted == null or extracted.get_surface_count() == 0:
		push_warning("StreetDressing: no mesh surfaces found in '%s'" % path)
		return null

	var tris := _count_mesh_tris(extracted)
	_mutex.lock()
	_mesh_cache[kind] = extracted
	_tri_cache[kind] = tris
	_mutex.unlock()
	return extracted


## Triangle count across all surfaces of a kit asset.
static func tri_count(kind: String) -> int:
	if not _tri_cache.has(kind):
		mesh(kind)
	return int(_tri_cache.get(kind, 0))


## Build a single batched MultiMeshInstance3D for `kind` with optional per-instance colors & visibility culling.
static func place_batch(
	kind: String,
	transforms: Array[Transform3D],
	colors: PackedColorArray = PackedColorArray(),
	vis_end: float = 160.0
) -> MultiMeshInstance3D:
	var m := mesh(kind)
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "Kit_" + kind
	if m == null or transforms.is_empty():
		return mmi

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var use_col := colors.size() > 0
	mm.use_colors = use_col
	mm.mesh = m
	mm.instance_count = transforms.size()

	for i in transforms.size():
		mm.set_instance_transform(i, transforms[i])
		if use_col:
			mm.set_instance_color(i, colors[i] if i < colors.size() else Color.WHITE)

	mmi.multimesh = mm
	mmi.visibility_range_end = vis_end
	mmi.visibility_range_end_margin = clampf(vis_end * 0.12, 6.0, 24.0)
	mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	mmi.cast_shadow = (
		GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if kind == "bollard_post"
		else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	)
	mmi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	return mmi


## Deterministically scatter sidewalk cafés, bus shelters, benches, bollards, planters, and kiosks
## along real sidewalk edges strictly clear of all drivable lanes and with zero prop-prop overlap.
##
## Parameters:
##   lanes     : Array of `Lane` (or Dictionaries with `points: PackedVector3Array`, `width: float`, `right: int`)
##   ground_fn : Callable taking `(x: float, z: float) -> float` (or `(Vector2) -> float`)
##   bounds    : Optional 2D Rect2 (x, z, w, d) clipping region; empty Rect2 uses all lanes
##   seed      : Deterministic RNG seed
##
## Returns a `Node3D` ("StreetLife") holding batched MultiMeshInstance3D children plus metadata:
##   `"bollard_mm"`, `"bollard_transforms"`, `"counts"`, `"placed_records"`
static func populate_street_life(
	lanes: Array,
	ground_fn: Callable,
	bounds: Rect2 = Rect2(),
	seed: int = 1986
) -> Node3D:
	var root := Node3D.new()
	root.name = "StreetLife"
	if lanes.is_empty():
		return root

	var rng := RandomNumberGenerator.new()
	rng.seed = seed

	var has_bounds := bounds.size.x > 0.0 and bounds.size.y > 0.0

	# 1. Index every drivable lane segment into a 12 m 2D spatial grid for exact road clearance checks.
	var seg_grid: Dictionary = {}
	var segments: Array = []  # [ax, az, bx, bz, half_w]
	var outer_lanes: Array = []

	for lane in lanes:
		var pts := _lane_points(lane)
		if pts.size() < 2:
			continue
		var hw := _lane_width(lane) * 0.5
		for i in pts.size() - 1:
			var a := pts[i]
			var b := pts[i + 1]
			var seg_idx := segments.size()
			segments.append([a.x, a.z, b.x, b.z, hw])
			var pad := hw + 4.0
			var x0 := floori((minf(a.x, b.x) - pad) / 12.0)
			var x1 := floori((maxf(a.x, b.x) + pad) / 12.0)
			var z0 := floori((minf(a.z, b.z) - pad) / 12.0)
			var z1 := floori((maxf(a.z, b.z) + pad) / 12.0)
			for cx in range(x0, x1 + 1):
				for cz in range(z0, z1 + 1):
					var ck := Vector2i(cx, cz)
					if not seg_grid.has(ck):
						seg_grid[ck] = []
					(seg_grid[ck] as Array).append(seg_idx)
		if _lane_right(lane) == -1:
			outer_lanes.append(lane)

	if outer_lanes.is_empty():
		outer_lanes = lanes

	# 2. Track placed props in a 6 m spatial grid for strict zero overlap.
	var placed_grid: Dictionary = {}
	var placed_records: Array = []  # [x, z, radius, kind]
	var batches: Dictionary = {}
	var batch_colors: Dictionary = {}
	for k: String in ["cafe_set", "bus_shelter", "street_bench", "bollard_post", "planter_box", "vending_kiosk"]:
		batches[k] = [] as Array[Transform3D]
		batch_colors[k] = [] as Array[Color]

	var is_clear_of_roads := func(px: float, pz: float, radius: float) -> bool:
		var margin := radius + 0.55
		var cx := floori(px / 12.0)
		var cz := floori(pz / 12.0)
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				var ck := Vector2i(cx + dx, cz + dz)
				if not seg_grid.has(ck):
					continue
				var ids: Array = seg_grid[ck]
				for idx: int in ids:
					var s: Array = segments[idx]
					var dist_sq := _dist_sq_point_seg_2d(px, pz, s[0], s[1], s[2], s[3])
					var req: float = float(s[4]) + margin
					if dist_sq < req * req:
						return false
		return true

	var is_clear_of_props := func(px: float, pz: float, radius: float) -> bool:
		var cx := floori(px / 6.0)
		var cz := floori(pz / 6.0)
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				var ck := Vector2i(cx + dx, cz + dz)
				if not placed_grid.has(ck):
					continue
				var ids: Array = placed_grid[ck]
				for idx: int in ids:
					var r: Array = placed_records[idx]
					var ddx := px - float(r[0])
					var ddz := pz - float(r[1])
					var req := radius + float(r[2]) + 0.35
					if ddx * ddx + ddz * ddz < req * req:
						return false
		return true

	var try_place := func(kind: String, px: float, pz: float, face_dir: Vector2, tint: Color, scale_f: float = 1.0) -> bool:
		if has_bounds and not bounds.has_point(Vector2(px, pz)):
			return false
		var rad := float(PROP_RADIUS.get(kind, 1.0)) * scale_f
		if not is_clear_of_roads.call(px, pz, rad):
			return false
		if not is_clear_of_props.call(px, pz, rad):
			return false

		var gy := _eval_ground(ground_fn, px, pz)
		# Local -Z faces `face_dir` (same convention as city_props.py yaw_of)
		var yaw := atan2(-face_dir.x, -face_dir.y)
		var b := Basis(Vector3.UP, yaw).scaled(Vector3.ONE * scale_f)
		var xf := Transform3D(b, Vector3(px, gy, pz))

		var rec_idx := placed_records.size()
		placed_records.append([px, pz, rad, kind])
		var ck := Vector2i(floori(px / 6.0), floori(pz / 6.0))
		if not placed_grid.has(ck):
			placed_grid[ck] = []
		(placed_grid[ck] as Array).append(rec_idx)

		(batches[kind] as Array[Transform3D]).append(xf)
		(batch_colors[kind] as Array[Color]).append(tint)
		return true

	# 3. Walk along outer curb edges and compose cohesive street-life vignettes.
	var shelter_accum := 0.0
	for lane in outer_lanes:
		var pts := _lane_points(lane)
		if pts.size() < 2:
			continue
		var hw := _lane_width(lane) * 0.5
		var along := 6.0
		var seg_start_dist := 0.0

		for i in pts.size() - 1:
			var a := Vector2(pts[i].x, pts[i].z)
			var b := Vector2(pts[i + 1].x, pts[i + 1].z)
			var delta := b - a
			var seg_len := delta.length()
			if seg_len < 1.5:
				continue
			var fwd := delta / seg_len
			# Right-hand sidewalk normal in XZ plane (Y up, travel along fwd)
			var right := Vector2(-fwd.y, fwd.x)
			var toward_road := -right

			while along < seg_start_dist + seg_len - 4.0:
				var t := (along - seg_start_dist) / seg_len
				var p_center := a + delta * t
				shelter_accum += 11.5
				var roll := rng.randf()

				if shelter_accum >= 78.0 and roll < 0.55:
					# Transit stop shelter facing the road, flanked by a bollard
					var p_sh := p_center + right * (hw + 3.05)
					if try_place.call("bus_shelter", p_sh.x, p_sh.y, toward_road, Color.WHITE, 1.0):
						shelter_accum = 0.0
						var p_bol := p_center + right * (hw + 1.05) + fwd * 2.8
						try_place.call("bollard_post", p_bol.x, p_bol.y, toward_road, Color.WHITE, 1.0)
				elif roll < 0.24:
					# Sidewalk café cluster (1-2 bistro sets slightly back from curb)
					var p_cafe := p_center + right * (hw + 2.65)
					var tint: Color = CAFE_TINTS[rng.randi() % CAFE_TINTS.size()]
					if try_place.call("cafe_set", p_cafe.x, p_cafe.y, toward_road.rotated(rng.randf_range(-0.25, 0.25)), tint, rng.randf_range(0.95, 1.06)):
						var p_cafe2 := p_cafe + fwd * 3.8
						try_place.call("cafe_set", p_cafe2.x, p_cafe2.y, toward_road.rotated(rng.randf_range(-0.25, 0.25)), tint, rng.randf_range(0.95, 1.05))
				elif roll < 0.48:
					# Boulevard park bench + flanking carved stone planter box
					var p_bn := p_center + right * (hw + 2.15)
					if try_place.call("street_bench", p_bn.x, p_bn.y, toward_road, Color.WHITE, 1.0):
						var p_pl := p_center + right * (hw + 1.95) + fwd * 2.5
						var ptint: Color = PLANTER_TINTS[rng.randi() % PLANTER_TINTS.size()]
						try_place.call("planter_box", p_pl.x, p_pl.y, toward_road, ptint, 1.0)
				elif roll < 0.72:
					# Rhythmic cast-iron & brass bollard run along curb edge (3 bollards spaced 2.4 m)
					for k in 3:
						var p_bol := p_center + right * (hw + 1.05) + fwd * ((k - 1) * 2.4)
						try_place.call("bollard_post", p_bol.x, p_bol.y, toward_road, Color.WHITE, 1.0)
				elif roll < 0.88:
					# Stone planter pair
					var p_pl := p_center + right * (hw + 1.80)
					var ptint: Color = PLANTER_TINTS[rng.randi() % PLANTER_TINTS.size()]
					try_place.call("planter_box", p_pl.x, p_pl.y, toward_road, ptint, rng.randf_range(0.92, 1.08))
				else:
					# Modern urban vending / newsstand kiosk facing sidewalk pedestrians
					var p_vk := p_center + right * (hw + 2.40)
					try_place.call("vending_kiosk", p_vk.x, p_vk.y, toward_road, Color.WHITE, 1.0)

				along += rng.randf_range(9.5, 14.5)

			seg_start_dist += seg_len

	# 4. Emit one batched MultiMeshInstance3D per non-empty prop kind.
	var counts: Dictionary = {}
	var bollard_mm: MultiMeshInstance3D = null
	var vis_ranges := {
		"cafe_set": 165.0,
		"bus_shelter": 220.0,
		"street_bench": 150.0,
		"bollard_post": 115.0,
		"planter_box": 155.0,
		"vending_kiosk": 175.0,
	}

	for kind: String in batches.keys():
		var xfs: Array[Transform3D] = batches[kind]
		counts[kind] = xfs.size()
		if xfs.is_empty():
			continue
		var cols := PackedColorArray(batch_colors[kind] as Array[Color])
		var mmi := place_batch(kind, xfs, cols, float(vis_ranges.get(kind, 160.0)))
		root.add_child(mmi)
		if kind == "bollard_post":
			bollard_mm = mmi

	root.set_meta("counts", counts)
	root.set_meta("bollard_mm", bollard_mm)
	root.set_meta("bollard_transforms", batches["bollard_post"])
	root.set_meta("placed_records", placed_records)
	return root


## Attach knockable cast-iron bollard physics compatible with Endless Drive's streetlamp knockdown system.
## If `bollard_mm` is omitted and `parent` came from `populate_street_life`, metadata is picked up automatically.
static func add_bollard_knockdown(
	parent: Node3D,
	bollard_mm: MultiMeshInstance3D = null,
	transforms: Array[Transform3D] = [],
	world_origin_offset: Vector2 = Vector2.ZERO
) -> Node:
	if parent == null:
		return null
	if bollard_mm == null and parent.has_meta("bollard_mm"):
		bollard_mm = parent.get_meta("bollard_mm")
	if transforms.is_empty() and parent.has_meta("bollard_transforms"):
		transforms = parent.get_meta("bollard_transforms")
	if bollard_mm == null or transforms.is_empty():
		return null

	var ctrl := BollardKnockdown.new()
	ctrl.name = "BollardKnockdown"
	ctrl.setup(bollard_mm, transforms, world_origin_offset)
	parent.add_child(ctrl)
	return ctrl


# ---------------------------------------------------------------------------
# Knockable Bollard Controller (mirrors real_city.gd knockable lamp poles)
# ---------------------------------------------------------------------------

class BollardKnockdown extends Node:
	const MAX_KNOCKED := 6
	const KNOCKED_LIFE := 6.5
	const SPARK_LIFE := 0.40
	const SPARK_COUNT := 10
	const CELL_SIZE := 16.0
	const HIT_RADIUS := 1.15

	var _mm: MultiMeshInstance3D = null
	var _grid: Dictionary = {}           # Vector2i -> Array of records [map_x, y, map_z, mm_idx, knocked, basis]
	var _knocked: Array[Dictionary] = []
	var _spark_mesh: QuadMesh = null
	var _origin_x := 0.0
	var _origin_z := 0.0

	func setup(mm: MultiMeshInstance3D, transforms: Array[Transform3D], origin_offset: Vector2) -> void:
		_mm = mm
		_origin_x = origin_offset.x
		_origin_z = origin_offset.y
		_grid.clear()
		for i in transforms.size():
			var xf := transforms[i]
			var mx := xf.origin.x + _origin_x
			var mz := xf.origin.z + _origin_z
			var ck := Vector2i(floori(mx / CELL_SIZE), floori(mz / CELL_SIZE))
			if not _grid.has(ck):
				_grid[ck] = []
			(_grid[ck] as Array).append([mx, xf.origin.y, mz, i, false, xf.basis])

	func _ready() -> void:
		var game := get_node_or_null("/root/Game")
		if game != null and game.has_signal("origin_shifted"):
			game.connect("origin_shifted", Callable(self, "_on_origin_shifted"))

	func _on_origin_shifted(dx: float, dz: float) -> void:
		_origin_x += dx
		_origin_z += dz
		for e in _knocked:
			var body: RigidBody3D = e.get("body")
			if is_instance_valid(body):
				body.global_position -= Vector3(dx, 0.0, dz)

	func _physics_process(dt: float) -> void:
		_step_knocked(dt)
		if not is_instance_valid(_mm) or _mm.multimesh == null:
			return
		var game := get_node_or_null("/root/Game")
		if game == null:
			return
		var car: Node3D = game.get("car")
		if car == null or not is_instance_valid(car):
			return

		var p := car.global_position
		var ox := float(game.get("origin_x")) if game.get("origin_x") != null else _origin_x
		var oz := float(game.get("origin_z")) if game.get("origin_z") != null else _origin_z
		var mx := p.x + ox
		var mz := p.z + oz
		var cx := floori(mx / CELL_SIZE)
		var cz := floori(mz / CELL_SIZE)
		var hit_r2 := HIT_RADIUS * HIT_RADIUS

		for dx in range(-1, 2):
			for dz in range(-1, 2):
				var ck := Vector2i(cx + dx, cz + dz)
				if not _grid.has(ck):
					continue
				var recs: Array = _grid[ck]
				for rec: Array in recs:
					if rec[4]:
						continue
					var ddx := float(rec[0]) - mx
					if absf(ddx) >= HIT_RADIUS:
						continue
					var ddz := float(rec[2]) - mz
					if absf(ddz) >= HIT_RADIUS:
						continue
					if ddx * ddx + ddz * ddz < hit_r2 and absf(p.y - float(rec[1])) < 1.8:
						_knock_bollard(rec, car, ox, oz)

	func _knock_bollard(rec: Array, car: Node3D, ox: float, oz: float) -> void:
		rec[4] = true
		var idx: int = rec[3]
		var basis: Basis = rec[5]
		if idx < _mm.multimesh.instance_count:
			_mm.multimesh.set_instance_transform(
				idx,
				Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO), Vector3(0.0, -500.0, 0.0))
			)

		while _knocked.size() >= MAX_KNOCKED:
			_free_knocked(0)

		var pos := Vector3(float(rec[0]) - ox, float(rec[1]) + 0.08, float(rec[2]) - oz)
		var body := RigidBody3D.new()
		body.name = "KnockedBollard"
		body.mass = 45.0
		body.collision_layer = 0
		body.collision_mask = 1
		body.linear_damp = 0.22
		body.angular_damp = 0.28
		var pm := PhysicsMaterial.new()
		pm.bounce = 0.35
		pm.friction = 0.50
		body.physics_material_override = pm

		var cs := CollisionShape3D.new()
		var cyl := CylinderShape3D.new()
		cyl.radius = 0.12
		cyl.height = 0.96
		cs.shape = cyl
		cs.position = Vector3(0.0, 0.48, 0.0)
		body.add_child(cs)

		var bmesh := StreetDressing.mesh("bollard_post")
		if bmesh != null:
			var mi := MeshInstance3D.new()
			mi.mesh = bmesh
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			body.add_child(mi)

		body.transform = Transform3D(basis, pos)
		get_parent().add_child(body)

		var v: Vector3 = car.get("linear_velocity") if car.get("linear_velocity") is Vector3 else Vector3.ZERO
		var fwd := Vector3(v.x, 0.0, v.z)
		var spd := fwd.length()
		var dir := fwd / maxf(spd, 0.001)
		var side := Vector3(-dir.z, 0.0, dir.x)
		var lat := clampf((pos - car.global_position).dot(side), -1.0, 1.0)
		body.linear_velocity = v * 1.25 + Vector3.UP * (2.6 + clampf(spd * 0.07, 0.0, 3.0)) + side * (lat * 2.4)
		body.angular_velocity = side * clampf(4.0 + spd * 0.25, 4.0, 14.0) + Vector3.UP * (lat * 4.5)

		if car is RigidBody3D:
			(car as RigidBody3D).linear_velocity *= 0.985

		var sparks := _spawn_sparks(pos + Vector3(0.0, 0.35, 0.0), dir, spd)
		_knocked.append({"body": body, "age": 0.0, "sparks": sparks[0], "spark_age": 0.0, "spark_vel": sparks[1]})

	func _spawn_sparks(at: Vector3, dir: Vector3, spd: float) -> Array:
		if _spark_mesh == null:
			_spark_mesh = QuadMesh.new()
			_spark_mesh.size = Vector2(0.09, 0.09)
			var sm := StandardMaterial3D.new()
			sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			sm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
			sm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			sm.albedo_color = Color(4.2, 3.1, 1.3, 1.0)
			sm.cull_mode = BaseMaterial3D.CULL_DISABLED
			_spark_mesh.material = sm
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = _spark_mesh
		mm.instance_count = SPARK_COUNT
		var vels := PackedVector3Array()
		for i in SPARK_COUNT:
			mm.set_instance_transform(i, Transform3D.IDENTITY)
			var a := randf() * TAU
			var r := randf_range(1.4, 4.4)
			vels.append(dir * (spd * 0.25) + Vector3(cos(a) * r, randf_range(1.8, 5.2), sin(a) * r))
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.position = at
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		get_parent().add_child(mi)
		return [mi, vels]

	func _step_knocked(dt: float) -> void:
		for i in range(_knocked.size() - 1, -1, -1):
			var e := _knocked[i]
			e["age"] = float(e["age"]) + dt
			var sp: MultiMeshInstance3D = e.get("sparks")
			if is_instance_valid(sp):
				var sa := float(e["spark_age"]) + dt
				e["spark_age"] = sa
				if sa >= SPARK_LIFE:
					sp.queue_free()
					e["sparks"] = null
				else:
					var sc := maxf(1.0 - sa / SPARK_LIFE, 0.01)
					var b := Basis.IDENTITY.scaled(Vector3.ONE * sc)
					var mm := sp.multimesh
					var vels: PackedVector3Array = e["spark_vel"]
					for j in vels.size():
						var vel := vels[j]
						mm.set_instance_transform(j, Transform3D(b, vel * sa + Vector3(0.0, -7.8 * sa * sa, 0.0)))
			if float(e["age"]) >= KNOCKED_LIFE:
				_free_knocked(i)

	func _free_knocked(i: int) -> void:
		var e := _knocked[i]
		var b: Node = e.get("body")
		if is_instance_valid(b):
			b.queue_free()
		var sp: Node = e.get("sparks")
		if is_instance_valid(sp):
			sp.queue_free()
		_knocked.remove_at(i)


# ---------------------------------------------------------------------------
# Internal Geometry & Lane Helpers
# ---------------------------------------------------------------------------

static func _extract_array_mesh(root: Node) -> ArrayMesh:
	var out := ArrayMesh.new()
	_collect_mesh_instances(root, Transform3D.IDENTITY, out)
	return out


static func _collect_mesh_instances(node: Node, parent_xf: Transform3D, out: ArrayMesh) -> void:
	var xf := parent_xf
	if node is Node3D:
		xf = parent_xf * (node as Node3D).transform
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		var src := mi.mesh
		if src != null:
			for s in src.get_surface_count():
				var arrays := src.surface_get_arrays(s)
				if arrays.is_empty():
					continue
				if xf != Transform3D.IDENTITY:
					var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
					for vi in verts.size():
						verts[vi] = xf * verts[vi]
					arrays[Mesh.ARRAY_VERTEX] = verts
					if arrays[Mesh.ARRAY_NORMAL] is PackedVector3Array:
						var norms: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
						var nb := xf.basis.inverse().transposed()
						for ni in norms.size():
							norms[ni] = (nb * norms[ni]).normalized()
						arrays[Mesh.ARRAY_NORMAL] = norms
				var mat := mi.get_active_material(s)
				if mat == null:
					mat = src.surface_get_material(s)
				var prim: Mesh.PrimitiveType = (
					(src as ArrayMesh).surface_get_primitive_type(s)
					if src is ArrayMesh
					else Mesh.PRIMITIVE_TRIANGLES
				)
				var dst_s := out.get_surface_count()
				out.add_surface_from_arrays(prim, arrays)
				if mat != null:
					# Ensure vertex-color AO + MultiMesh instance color tinting harmonize cleanly
					if mat is StandardMaterial3D:
						var sm := (mat as StandardMaterial3D).duplicate() as StandardMaterial3D
						sm.vertex_color_use_as_albedo = true
						out.surface_set_material(dst_s, sm)
					else:
						out.surface_set_material(dst_s, mat)
	for child in node.get_children():
		_collect_mesh_instances(child, xf, out)


static func _duplicate_as_array_mesh(src: Mesh) -> ArrayMesh:
	if src is ArrayMesh:
		return src as ArrayMesh
	var out := ArrayMesh.new()
	for s in src.get_surface_count():
		var prim: Mesh.PrimitiveType = (
			(src as ArrayMesh).surface_get_primitive_type(s)
			if src is ArrayMesh
			else Mesh.PRIMITIVE_TRIANGLES
		)
		out.add_surface_from_arrays(prim, src.surface_get_arrays(s))
		var mat := src.surface_get_material(s)
		if mat != null:
			out.surface_set_material(s, mat)
	return out


static func _count_mesh_tris(m: Mesh) -> int:
	var total := 0
	for s in m.get_surface_count():
		var arr := m.surface_get_arrays(s)
		if arr.is_empty():
			continue
		if arr[Mesh.ARRAY_INDEX] is PackedInt32Array and (arr[Mesh.ARRAY_INDEX] as PackedInt32Array).size() > 0:
			total += (arr[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
		elif arr[Mesh.ARRAY_VERTEX] is PackedVector3Array:
			total += (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
	return total


static func _lane_points(lane: Variant) -> PackedVector3Array:
	if lane is Dictionary:
		return lane.get("points", PackedVector3Array())
	var pts: Variant = lane.get("points")
	return pts if pts is PackedVector3Array else PackedVector3Array()


static func _lane_width(lane: Variant) -> float:
	if lane is Dictionary:
		return float(lane.get("width", 3.5))
	var w: Variant = lane.get("width")
	return float(w) if w != null else 3.5


static func _lane_right(lane: Variant) -> int:
	if lane is Dictionary:
		return int(lane.get("right", -1))
	var r: Variant = lane.get("right")
	return int(r) if r != null else -1


static func _eval_ground(ground_fn: Callable, x: float, z: float) -> float:
	if not ground_fn.is_valid():
		return 0.0
	if ground_fn.get_argument_count() == 1:
		return float(ground_fn.call(Vector2(x, z)))
	return float(ground_fn.call(x, z))


static func _dist_sq_point_seg_2d(px: float, pz: float, ax: float, az: float, bx: float, bz: float) -> float:
	var dx := bx - ax
	var dz := bz - az
	var len_sq := dx * dx + dz * dz
	if len_sq < 1e-6:
		return (px - ax) * (px - ax) + (pz - az) * (pz - az)
	var t := clampf(((px - ax) * dx + (pz - az) * dz) / len_sq, 0.0, 1.0)
	var qx := ax + dx * t
	var qz := az + dz * t
	return (px - qx) * (px - qx) + (pz - qz) * (pz - qz)
