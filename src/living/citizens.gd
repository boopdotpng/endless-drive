class_name Citizens extends Node3D
## Stylized PS2/Dreamcast sidewalk citizens, rain umbrellas, dogs, and regional wildlife.
## Attached automatically as a child of living_world.gd.
## Ultra-fast MultiMesh + GPU vertex-shader animation (< 0.15 ms GPU, max 6 draw calls).

const CITIZEN_SHADER := preload("res://src/living/shaders/citizen.gdshader")
const WILDLIFE_SHADER := preload("res://src/living/shaders/wildlife.gdshader")

const MODEL_PATHS := {
	"walker": "res://assets/models/citizens/walker.glb",
	"umbrella": "res://assets/models/citizens/umbrella.glb",
	"seated": "res://assets/models/citizens/seated.glb",
	"dog": "res://assets/models/citizens/dog.glb",
	"bird": "res://assets/models/citizens/bird.glb",
	"deer": "res://assets/models/citizens/deer.glb",
}

const CITY_MODES := [
	"manhattan", "london", "paris", "tokyo", "hong_kong", "sf",
	"miami", "miami_city", "dubai", "vegas", "valley", "charlotte",
	"riviera", "cape_town", "rio", "sydney", "city",
]

const SEAGULL_MODES := [
	"sf", "sydney", "cape_town", "rio", "riviera", "pch",
	"miami", "miami_city", "keys", "london", "tokyo", "hong_kong", "manhattan",
]

const PIGEON_MODES := [
	"london", "paris", "manhattan", "tokyo", "sf", "city",
]

const DEER_MODES := [
	"blue_ridge", "alps", "pch",
]

const TARGET_WALKERS := 56
const TARGET_SEATED := 12
const TARGET_DOGS := 10
const TARGET_SEAGULLS := 16
const TARGET_PIGEONS := 10
const TARGET_DEER := 5

const SPAWN_RADIUS := 175.0
const DESPAWN_RADIUS := 205.0
const LANE_CLEARANCE := 0.85
const SIDESTEP_TRIGGER := 6.5
const SIDESTEP_RELEASE := 9.8
const SIDESTEP_DIST := 2.25
const RAIN_UMBRELLA_THRESHOLD := 0.15
const GRID_CELL := 16.0

## Regional fashion color-blocking palettes (coat/jacket colors, linear-friendly rich stylized sRGB).
const PALETTES := {
	"euro": [
		Color(0.68, 0.54, 0.36), # camel trench
		Color(0.15, 0.21, 0.34), # midnight navy
		Color(0.48, 0.16, 0.20), # claret burgundy
		Color(0.26, 0.27, 0.30), # charcoal wool
		Color(0.20, 0.32, 0.24), # forest olive
		Color(0.84, 0.80, 0.72), # cream cashmere
		Color(0.42, 0.32, 0.26), # espresso tweed
	],
	"neon_east": [
		Color(0.18, 0.19, 0.23), # ink charcoal
		Color(0.86, 0.86, 0.88), # crisp chalk
		Color(0.26, 0.34, 0.46), # slate indigo
		Color(0.82, 0.24, 0.22), # vermilion jacket
		Color(0.70, 0.56, 0.40), # warm camel
		Color(0.18, 0.52, 0.60), # cyber teal
		Color(0.76, 0.52, 0.58), # dusty rose
	],
	"coastal": [
		Color(0.88, 0.44, 0.36), # coral linen
		Color(0.92, 0.90, 0.85), # sunlit ivory
		Color(0.42, 0.70, 0.85), # sky chambray
		Color(0.88, 0.68, 0.28), # ochre sun
		Color(0.36, 0.72, 0.64), # seafoam mint
		Color(0.76, 0.38, 0.28), # terracotta
		Color(0.24, 0.36, 0.54), # marina blue
	],
	"alpine": [
		Color(0.80, 0.18, 0.18), # swiss red puffer
		Color(0.16, 0.24, 0.40), # alpine navy
		Color(0.24, 0.56, 0.64), # glacier teal
		Color(0.84, 0.62, 0.20), # mountain ochre
		Color(0.88, 0.86, 0.80), # cream fleece
	],
	"metro": [
		Color(0.22, 0.24, 0.30), # slate charcoal
		Color(0.68, 0.54, 0.36), # camel coat
		Color(0.54, 0.18, 0.22), # oxblood
		Color(0.18, 0.28, 0.44), # metro navy
		Color(0.78, 0.58, 0.22), # mustard parka
		Color(0.24, 0.40, 0.32), # pine jacket
		Color(0.84, 0.82, 0.78), # winter ivory
		Color(0.44, 0.24, 0.42), # plum wool
	],
}

const UMBRELLA_PALETTES := {
	"neon_east": [
		Color(0.94, 0.96, 0.99), # frosted clear Tokyo vinyl (sum > 2.42)
		Color(0.92, 0.95, 0.98), # frosted clear Tokyo vinyl
		Color(0.95, 0.95, 0.97), # frosted clear Tokyo vinyl
		Color(0.88, 0.22, 0.26), # vermilion
		Color(0.92, 0.70, 0.24), # amber
		Color(0.24, 0.66, 0.86), # sky cyan
		Color(0.88, 0.46, 0.62), # sakura rose
	],
	"euro": [
		Color(0.14, 0.18, 0.30), # classic navy
		Color(0.46, 0.14, 0.18), # claret
		Color(0.16, 0.28, 0.22), # british racing green
		Color(0.84, 0.78, 0.66), # warm cream
		Color(0.22, 0.22, 0.25), # charcoal
	],
	"default": [
		Color(0.86, 0.24, 0.24), # crimson
		Color(0.90, 0.68, 0.20), # golden yellow
		Color(0.18, 0.30, 0.50), # cobalt
		Color(0.20, 0.58, 0.56), # teal
		Color(0.90, 0.88, 0.82), # ivory
		Color(0.94, 0.96, 0.99), # clear vinyl
	],
}

const DOG_COATS := [
	Color(0.78, 0.56, 0.30), # golden retriever
	Color(0.84, 0.62, 0.34), # shiba amber
	Color(0.32, 0.24, 0.20), # chocolate terrier
	Color(0.88, 0.84, 0.76), # cream poodle/spitz
	Color(0.22, 0.22, 0.24), # charcoal scottie
	Color(0.68, 0.42, 0.26), # russet corgi
]

const DEER_COATS := [
	Color(0.50, 0.33, 0.21), # rich woodland russet
	Color(0.42, 0.29, 0.19), # twilight umber fawn
	Color(0.56, 0.39, 0.25), # autumn tawny
]

var _mesh_cache := {}              ## key -> Mesh (owned by Citizens instance; zero exit leaks!)

var _mode := ""
var _has_city_citizens := false
var _has_seagulls := false
var _has_pigeons := false
var _has_deer := false

var _walkers_mm: MultiMeshInstance3D
var _umbrellas_mm: MultiMeshInstance3D
var _seated_mm: MultiMeshInstance3D
var _dogs_mm: MultiMeshInstance3D
var _birds_mm: MultiMeshInstance3D
var _deer_mm: MultiMeshInstance3D

var _walkers: Array[Dictionary] = []
var _seated: Array[Dictionary] = []
var _dogs: Array[Dictionary] = []
var _seagulls: Array[Dictionary] = []
var _pigeons: Array[Dictionary] = []
var _deer: Array[Dictionary] = []

## Spatial hash of nearby road lane segments for O(1) strict lane-clearance verification.
var _lane_grid := {}               ## Vector2i -> Array[Dictionary]
var _lane_segs: Array[Dictionary] = []
var _lane_scan_at := Vector2(INF, INF)
var _lane_scan_clock := 0.0
var _spawn_clock := 0.0
var _umbrella_scale := 0.0
var _rng := RandomNumberGenerator.new()

func _ready() -> void:
	name = "Citizens"
	CityMaterials.ensure_globals()
	_rng.seed = 0xc1712e4
	_build_multimeshes()
	Game.mode_changed.connect(_on_mode_changed)
	Game.origin_shifted.connect(_on_origin_shifted)
	Game.car_reset.connect(_on_car_reset)
	if Game.mode != "":
		_on_mode_changed(Game.mode)

# ------------------------------------------------------------------ public inspection API (for tests)

func walker_count() -> int: return _walkers.size()
func seated_count() -> int: return _seated.size()
func dog_count() -> int: return _dogs.size()
func seagull_count() -> int: return _seagulls.size()
func pigeon_count() -> int: return _pigeons.size()
func deer_count() -> int: return _deer.size()
func umbrella_count() -> int:
	return _umbrellas_mm.multimesh.instance_count if (_umbrellas_mm and _umbrellas_mm.visible) else 0

func loaded_model_keys() -> Array[String]:
	var out: Array[String] = []
	for k: String in MODEL_PATHS:
		if _mesh_cache.has(k) and _mesh_cache[k] != null:
			out.append(k)
	return out

func get_cached_mesh(key: String) -> Mesh:
	return _mesh_cache.get(key, null)

## Returns true if `pos` is strictly at least `lane.width * 0.5 + margin` away from every nearby driving lane.
func is_point_clear_of_lanes(pos: Vector3, margin := LANE_CLEARANCE) -> bool:
	if _lane_grid.is_empty():
		return true
	var cx := floori(pos.x / GRID_CELL)
	var cz := floori(pos.z / GRID_CELL)
	for ix in range(cx - 1, cx + 2):
		for iz in range(cz - 1, cz + 2):
			var bucket: Variant = _lane_grid.get(Vector2i(ix, iz))
			if bucket == null:
				continue
			for seg: Dictionary in bucket:
				if absf(float(seg.y) - pos.y) > 3.5:
					continue
				var d := _dist_point_seg_xz(pos.x, pos.z, float(seg.ax), float(seg.az), float(seg.bx), float(seg.bz))
				if d < float(seg.hw) + margin:
					return false
	return true

## Force an immediate lane refresh & spawn pass (helpful for deterministic tests).
func force_populate() -> void:
	_lane_scan_at = Vector2(INF, INF)
	_lane_scan_clock = 0.0
	_spawn_clock = 0.0
	if _has_city_citizens or _has_pigeons:
		_refresh_lane_grid()
	if _has_city_citizens:
		_populate_city_citizens()
	if _has_seagulls:
		_populate_seagulls()
	if _has_pigeons:
		_populate_pigeons()
	if _has_deer:
		_populate_deer()
	_sync_all_multimeshes()

# ------------------------------------------------------------------ lifecycle

func _on_mode_changed(mode: String) -> void:
	_mode = mode
	_rng.seed = hash(mode) ^ 0xc1712e4
	_has_city_citizens = mode in CITY_MODES
	_has_seagulls = mode in SEAGULL_MODES
	_has_pigeons = mode in PIGEON_MODES
	_has_deer = mode in DEER_MODES

	_walkers.clear()
	_seated.clear()
	_dogs.clear()
	_seagulls.clear()
	_pigeons.clear()
	_deer.clear()
	_lane_grid.clear()
	_lane_segs.clear()
	_lane_scan_at = Vector2(INF, INF)
	_lane_scan_clock = 0.0
	_spawn_clock = 0.0
	_umbrella_scale = 1.0 if Game.rain > RAIN_UMBRELLA_THRESHOLD else 0.0

	if _has_seagulls:
		_populate_seagulls()
	_sync_all_multimeshes()

func _on_origin_shifted(offset: Vector3) -> void:
	for w: Dictionary in _walkers:
		w.a += offset
		w.b += offset
		w.pos += offset
	for s: Dictionary in _seated:
		s.pos += offset
	for d: Dictionary in _dogs:
		d.pos += offset
	for g: Dictionary in _seagulls:
		g.center += offset
		g.pos += offset
	for p: Dictionary in _pigeons:
		p.pos += offset
		p.home += offset
	for r: Dictionary in _deer:
		r.pos += offset
		r.home += offset
	for seg: Dictionary in _lane_segs:
		seg.ax = float(seg.ax) + offset.x
		seg.az = float(seg.az) + offset.z
		seg.bx = float(seg.bx) + offset.x
		seg.bz = float(seg.bz) + offset.z
	if not _lane_segs.is_empty():
		_rebuild_grid_from_segs()
	_lane_scan_at = Vector2(INF, INF)
	_sync_all_multimeshes()

func _on_car_reset() -> void:
	_lane_scan_at = Vector2(INF, INF)
	_spawn_clock = 0.0

# ------------------------------------------------------------------ MultiMesh setup & GLB loading

func _build_multimeshes() -> void:
	var walker_mesh := _get_mesh("walker")
	var umb_mesh := _get_mesh("umbrella")
	var seated_mesh := _get_mesh("seated")
	var dog_mesh := _get_mesh("dog")
	var bird_mesh := _get_mesh("bird")
	var deer_mesh := _get_mesh("deer")

	var mat_citizen := ShaderMaterial.new()
	mat_citizen.shader = CITIZEN_SHADER
	mat_citizen.set_shader_parameter("is_umbrella", false)

	var mat_umbrella := ShaderMaterial.new()
	mat_umbrella.shader = CITIZEN_SHADER
	mat_umbrella.set_shader_parameter("is_umbrella", true)

	var mat_dog := ShaderMaterial.new()
	mat_dog.shader = WILDLIFE_SHADER
	mat_dog.set_shader_parameter("wildlife_kind", 0)

	var mat_bird := ShaderMaterial.new()
	mat_bird.shader = WILDLIFE_SHADER
	mat_bird.set_shader_parameter("wildlife_kind", 1)

	var mat_deer := ShaderMaterial.new()
	mat_deer.shader = WILDLIFE_SHADER
	mat_deer.set_shader_parameter("wildlife_kind", 2)

	if walker_mesh and walker_mesh.get_surface_count() > 0:
		walker_mesh.surface_set_material(0, mat_citizen)
	if umb_mesh and umb_mesh.get_surface_count() > 0:
		umb_mesh.surface_set_material(0, mat_umbrella)
	if seated_mesh and seated_mesh.get_surface_count() > 0:
		seated_mesh.surface_set_material(0, mat_citizen)
	if dog_mesh and dog_mesh.get_surface_count() > 0:
		dog_mesh.surface_set_material(0, mat_dog)
	if bird_mesh and bird_mesh.get_surface_count() > 0:
		bird_mesh.surface_set_material(0, mat_bird)
	if deer_mesh and deer_mesh.get_surface_count() > 0:
		deer_mesh.surface_set_material(0, mat_deer)

	_walkers_mm = _make_mmi("CitizenWalkers", walker_mesh, true)
	_umbrellas_mm = _make_mmi("CitizenUmbrellas", umb_mesh, true)
	_seated_mm = _make_mmi("CitizenSeated", seated_mesh, true)
	_dogs_mm = _make_mmi("SidewalkDogs", dog_mesh, true)
	_birds_mm = _make_mmi("RegionalBirds", bird_mesh, false)
	_deer_mm = _make_mmi("TwilightDeer", deer_mesh, true)

func _make_mmi(node_name: String, mesh: Mesh, shadows: bool) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	if mesh != null:
		mm.mesh = mesh
	mm.instance_count = 0

	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	# Leave visibility_range_end = 0.0: instances are streamed around Game.car, which may be
	# up to 3 km horizontally or 2.4 km vertically (Swiss Alps / Blue Ridge) from scene origin!
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.ignore_occlusion_culling = true
	mmi.custom_aabb = AABB(Vector3(-4000.0, -500.0, -4000.0), Vector3(8000.0, 4500.0, 8000.0))
	mmi.extra_cull_margin = 4000.0
	mmi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	mmi.visible = false
	add_child(mmi)
	return mmi

func _get_mesh(key: String) -> Mesh:
	if _mesh_cache.has(key):
		return _mesh_cache[key]
	var path: String = MODEL_PATHS.get(key, "")
	if path == "" or not ResourceLoader.exists(path):
		push_warning("Citizens: missing model resource " + path)
		_mesh_cache[key] = null
		return null
	var packed := load(path) as PackedScene
	if packed == null:
		push_warning("Citizens: failed to load PackedScene " + path)
		_mesh_cache[key] = null
		return null
	var root := packed.instantiate()
	var found := _find_mesh(root)
	var mesh_copy: Mesh = found.duplicate() if found != null else null
	root.free()
	_mesh_cache[key] = mesh_copy
	return mesh_copy

static func _find_mesh(node: Node) -> Mesh:
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		return (node as MeshInstance3D).mesh
	for child in node.get_children():
		var m := _find_mesh(child)
		if m != null:
			return m
	return null

# ------------------------------------------------------------------ main frame tick

func _process(dt: float) -> void:
	var in_passage := Game.world != null and Game.world.own_space
	if in_passage or Game.world == null or Game.car == null:
		_set_all_visible(false)
		return

	var clamp_dt := minf(dt, 0.05)
	var car_pos := Game.car.global_position
	var car_vel := Game.car.linear_velocity
	var car_xz := Vector2(car_pos.x, car_pos.z)

	# Smooth rain umbrella open/close factor (snaps quickly so rain toggles feel lively).
	var want_umb := 1.0 if Game.rain > RAIN_UMBRELLA_THRESHOLD else 0.0
	_umbrella_scale = move_toward(_umbrella_scale, want_umb, clamp_dt * 4.5)

	# Refresh lane spatial grid periodically as car moves.
	if _has_city_citizens or _has_pigeons:
		_lane_scan_clock -= clamp_dt
		if _lane_scan_clock <= 0.0 or car_xz.distance_to(_lane_scan_at) > 26.0:
			_lane_scan_clock = 0.85
			_refresh_lane_grid()

	# Periodic despawn + respawn pass to keep sidewalks & wildlife lively around the car.
	_spawn_clock -= clamp_dt
	if _spawn_clock <= 0.0:
		_spawn_clock = 0.45 if (_walkers.size() < 20 and _has_city_citizens) else 0.90
		if _has_city_citizens:
			_prune_city(car_pos)
			_populate_city_citizens()
		if _has_seagulls and _seagulls.size() < TARGET_SEAGULLS:
			_populate_seagulls()
		if _has_pigeons:
			_prune_pigeons(car_pos)
			_populate_pigeons()
		if _has_deer:
			_prune_deer(car_pos)
			_populate_deer()

	# Step simulation
	if _has_city_citizens:
		_step_walkers_and_dogs(clamp_dt, car_pos, car_vel)
	if _has_seagulls:
		_step_seagulls(clamp_dt, car_pos)
	if _has_pigeons:
		_step_pigeons(clamp_dt, car_pos)
	if _has_deer:
		_step_deer(clamp_dt, car_pos)

	_sync_all_multimeshes()

func _set_all_visible(v: bool) -> void:
	for mmi: MultiMeshInstance3D in [_walkers_mm, _umbrellas_mm, _seated_mm, _dogs_mm, _birds_mm, _deer_mm]:
		if mmi:
			mmi.visible = v

# ------------------------------------------------------------------ lane spatial grid

func _refresh_lane_grid() -> void:
	if Game.world == null or Game.car == null:
		return
	var car_pos := Game.car.global_position
	_lane_scan_at = Vector2(car_pos.x, car_pos.z)
	_lane_segs.clear()
	_lane_grid.clear()

	var near_lanes: Array[Lane] = Game.world.get_lanes(car_pos, SPAWN_RADIUS + 35.0)
	for lane: Lane in near_lanes:
		var pts := lane.points
		var n := pts.size()
		if n < 2:
			continue
		var hw := maxf(lane.width * 0.5, 1.55)
		for i in n - 1:
			var a := pts[i]
			var b := pts[i + 1]
			var dx := b.x - a.x
			var dz := b.z - a.z
			if dx * dx + dz * dz < 0.04:
				continue
			_lane_segs.append({
				"ax": a.x, "az": a.z, "ay": a.y,
				"bx": b.x, "bz": b.z, "by": b.y,
				"y": (a.y + b.y) * 0.5,
				"hw": hw,
				"speed": lane.speed,
				"left": lane.left,
				"right": lane.right,
			})
	_rebuild_grid_from_segs()

func _rebuild_grid_from_segs() -> void:
	_lane_grid.clear()
	for seg: Dictionary in _lane_segs:
		var min_x := floori((minf(float(seg.ax), float(seg.bx)) - 4.0) / GRID_CELL)
		var max_x := floori((maxf(float(seg.ax), float(seg.bx)) + 4.0) / GRID_CELL)
		var min_z := floori((minf(float(seg.az), float(seg.bz)) - 4.0) / GRID_CELL)
		var max_z := floori((maxf(float(seg.az), float(seg.bz)) + 4.0) / GRID_CELL)
		for ix in range(min_x, max_x + 1):
			for iz in range(min_z, max_z + 1):
				var key := Vector2i(ix, iz)
				if not _lane_grid.has(key):
					_lane_grid[key] = []
				_lane_grid[key].append(seg)

# ------------------------------------------------------------------ city sidewalk walkers, seated & dogs

func _prune_city(car_pos: Vector3) -> void:
	var r2 := DESPAWN_RADIUS * DESPAWN_RADIUS
	var kept_walkers: Array[Dictionary] = []
	var kept_dogs: Array[Dictionary] = []
	var walker_to_dog := {}
	for i in _dogs.size():
		walker_to_dog[int(_dogs[i].owner_idx)] = _dogs[i]

	for i in _walkers.size():
		var w: Dictionary = _walkers[i]
		var d2 := Vector2(w.pos.x - car_pos.x, w.pos.z - car_pos.z).length_squared()
		if d2 <= r2:
			var new_idx := kept_walkers.size()
			kept_walkers.append(w)
			if walker_to_dog.has(i):
				var dg: Dictionary = walker_to_dog[i]
				dg.owner_idx = new_idx
				kept_dogs.append(dg)
	_walkers = kept_walkers
	_dogs = kept_dogs

	var kept_seated: Array[Dictionary] = []
	for s: Dictionary in _seated:
		if Vector2(s.pos.x - car_pos.x, s.pos.z - car_pos.z).length_squared() <= r2:
			kept_seated.append(s)
	_seated = kept_seated

func _populate_city_citizens() -> void:
	if _lane_segs.is_empty() or Game.car == null or Game.world == null:
		return
	var need_walkers := TARGET_WALKERS - _walkers.size()
	var need_seated := TARGET_SEATED - _seated.size()
	if need_walkers <= 0 and need_seated <= 0:
		return

	var car_pos := Game.car.global_position
	var car_fwd := -Game.car.global_basis.z
	car_fwd.y = 0.0
	if car_fwd.length_squared() > 0.001:
		car_fwd = car_fwd.normalized()
	else:
		car_fwd = Vector3(0.0, 0.0, -1.0)

	var space: PhysicsDirectSpaceState3D = Game.car.get_world_3d().direct_space_state
	var has_ground_y := Game.world.has_method("ground_y")
	var coat_pal := _wardrobe_palette()
	var umb_pal := _umbrella_palette()
	var n_segs := _lane_segs.size()
	var attempts := mini(maxi(need_walkers * 7, 60), 340)

	for _k in attempts:
		if _walkers.size() >= TARGET_WALKERS and _seated.size() >= TARGET_SEATED:
			break
		var seg: Dictionary = _lane_segs[_rng.randi() % n_segs]
		# Skip fast motorways/expressways (> 26 m/s ~ 94 km/h)
		if float(seg.speed) > 26.0:
			continue

		var p0 := Vector3(float(seg.ax), float(seg.ay), float(seg.az))
		var p1 := Vector3(float(seg.bx), float(seg.by), float(seg.bz))
		var seg_vec := p1 - p0
		var seg_len := Vector2(seg_vec.x, seg_vec.z).length()
		if seg_len < 1.2:
			continue

		var mid := (p0 + p1) * 0.5
		var dist_car := Vector2(mid.x - car_pos.x, mid.z - car_pos.z).length()
		if dist_car < 9.5 or dist_car > SPAWN_RADIUS:
			continue
		# Prefer sidewalks near and ahead of the car so immediate avenues feel lively right away!
		if _walkers.size() < 20 and dist_car > 75.0 and _rng.randf() < 0.65:
			continue
		if _walkers.size() < 26 and dist_car > 24.0:
			var to_mid := Vector3(mid.x - car_pos.x, 0.0, mid.z - car_pos.z).normalized()
			if to_mid.dot(car_fwd) < -0.20 and _rng.randf() < 0.65:
				continue

		# Skip elevated bridges/ramps high above terrain
		if has_ground_y:
			var gy := float(Game.world.call("ground_y", mid.x + Game.origin_x, mid.z + Game.origin_z))
			if absf(mid.y - gy) > 2.4:
				continue

		# Choose outermost edge side (right == -1 or left == -1)
		var sides: Array[float] = []
		if int(seg.right) == -1:
			sides.append(1.0)
		if int(seg.left) == -1:
			sides.append(-1.0)
		if sides.is_empty():
			continue
		var side: float = sides[_rng.randi() % sides.size()]

		var tan_xz := Vector3(seg_vec.x, 0.0, seg_vec.z).normalized()
		var right_xz := Vector3(-tan_xz.z, 0.0, tan_xz.x)
		var outward := right_xz * side
		var hw := float(seg.hw)

		# Spawn a relaxed seated figure near the inner sidewalk / building edge
		if _seated.size() < TARGET_SEATED and _rng.randf() < 0.22:
			var s_off := hw + _rng.randf_range(1.65, 2.35)
			var s_pt := mid + outward * s_off
			s_pt.y = mid.y + 0.14
			if is_point_clear_of_lanes(s_pt, LANE_CLEARANCE + 0.15) and not _too_close_seated(s_pt, 5.0):
				var snap_y := _sample_sidewalk_y(space, s_pt, mid.y)
				if not is_nan(snap_y):
					s_pt.y = snap_y
					var face := (-outward + tan_xz * _rng.randf_range(-0.35, 0.35)).normalized()
					_seated.append({
						"pos": s_pt,
						"fwd": face,
						"tint": coat_pal[_rng.randi() % coat_pal.size()],
						"seed": _rng.randf(),
						"scale": _rng.randf_range(0.94, 1.06),
					})
			continue

		if _walkers.size() >= TARGET_WALKERS:
			continue

		# Build a clean walking strip strictly on the sidewalk (fits narrow & wide urban sidewalks!)
		var walk_off := hw + _rng.randf_range(1.05, 1.85)
		var half_span := _rng.randf_range(7.0, 13.0)
		var a := mid - tan_xz * half_span + outward * walk_off
		var b := mid + tan_xz * half_span + outward * walk_off
		var m := mid + outward * walk_off
		a.y = mid.y + 0.14
		b.y = mid.y + 0.14
		m.y = mid.y + 0.14

		if not is_point_clear_of_lanes(m, LANE_CLEARANCE):
			continue
		if not (is_point_clear_of_lanes(a, LANE_CLEARANCE) and is_point_clear_of_lanes(b, LANE_CLEARANCE)):
			half_span = 4.5
			a = mid - tan_xz * half_span + outward * walk_off
			b = mid + tan_xz * half_span + outward * walk_off
			a.y = mid.y + 0.14
			b.y = mid.y + 0.14
			if not (is_point_clear_of_lanes(a, LANE_CLEARANCE) and is_point_clear_of_lanes(b, LANE_CLEARANCE)):
				continue
		if not (is_point_clear_of_lanes(a.lerp(m, 0.5), LANE_CLEARANCE) and is_point_clear_of_lanes(m.lerp(b, 0.5), LANE_CLEARANCE)):
			continue
		if _too_close_walker(m, 3.2):
			continue

		var ym := _sample_sidewalk_y(space, m, mid.y)
		if is_nan(ym):
			continue
		var ya := _sample_sidewalk_y(space, a, p0.y)
		var yb := _sample_sidewalk_y(space, b, p1.y)
		if is_nan(ya):
			ya = ym
		if is_nan(yb):
			yb = ym
		a.y = ya
		b.y = yb

		var u0 := _rng.randf_range(0.15, 0.85)
		var dir_sign := 1.0 if _rng.randf() < 0.5 else -1.0
		var walk_speed := _rng.randf_range(1.15, 1.65)
		var pos := a.lerp(b, u0)
		var fwd := tan_xz * dir_sign
		var seed_v := _rng.randf()
		var umb_tint: Color = umb_pal[_rng.randi() % umb_pal.size()]

		var w_idx := _walkers.size()
		_walkers.append({
			"a": a,
			"b": b,
			"u": u0,
			"dir": dir_sign,
			"speed": walk_speed,
			"len": maxf(a.distance_to(b), 2.0),
			"outward": outward,
			"pos": pos,
			"fwd": fwd,
			"sidestep": Vector3.ZERO,
			"evading": false,
			"pause": 0.0,
			"tint": coat_pal[_rng.randi() % coat_pal.size()],
			"umb_tint": umb_tint,
			"has_umb": seed_v <= 0.86,
			"seed": seed_v,
			"scale": _rng.randf_range(0.93, 1.08),
		})

		# ~22% chance to spawn a cozy companion walking side-by-side (a couple!)
		if _walkers.size() < TARGET_WALKERS and _rng.randf() < 0.22:
			var a2 := a + outward * 0.66
			var b2 := b + outward * 0.66
			var m2 := (a2 + b2) * 0.5
			if is_point_clear_of_lanes(m2, LANE_CLEARANCE) and not is_nan(_sample_sidewalk_y(space, m2, mid.y)):
				var seed2 := _rng.randf()
				_walkers.append({
					"a": a2,
					"b": b2,
					"u": clampf(u0 + _rng.randf_range(-0.04, 0.04), 0.1, 0.9),
					"dir": dir_sign,
					"speed": walk_speed,
					"len": maxf(a2.distance_to(b2), 2.0),
					"outward": outward,
					"pos": a2.lerp(b2, u0),
					"fwd": fwd,
					"sidestep": Vector3.ZERO,
					"evading": false,
					"pause": 0.0,
					"tint": coat_pal[_rng.randi() % coat_pal.size()],
					"umb_tint": umb_pal[_rng.randi() % umb_pal.size()],
					"has_umb": seed2 <= 0.86,
					"seed": seed2,
					"scale": _rng.randf_range(0.92, 1.05),
				})
		# Otherwise ~24% chance to attach a charming sidewalk dog trotting alongside!
		elif _dogs.size() < TARGET_DOGS and _rng.randf() < 0.26:
			var dog_pos := pos + fwd * 0.50 + outward * 0.56
			if is_point_clear_of_lanes(dog_pos, LANE_CLEARANCE - 0.15):
				_dogs.append({
					"owner_idx": w_idx,
					"pos": dog_pos,
					"fwd": fwd,
					"side_off": outward * 0.56,
					"ahead_off": _rng.randf_range(0.35, 0.65),
					"tint": DOG_COATS[_rng.randi() % DOG_COATS.size()],
					"seed": _rng.randf(),
					"scale": _rng.randf_range(0.84, 1.12),
					"mode": 1.0,
				})

func _sample_sidewalk_y(space: PhysicsDirectSpaceState3D, pt: Vector3, road_y: float) -> float:
	if space == null:
		return road_y + 0.14
	var from := Vector3(pt.x, road_y + 2.1, pt.z)
	var to := Vector3(pt.x, road_y - 0.8, pt.z)
	var q := PhysicsRayQueryParameters3D.create(from, to, 1)
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return road_y + 0.14
	var hy: float = (hit.position as Vector3).y
	# Reject points inside building walls/roofs or steep walls
	if hy > road_y + 0.72 or (hit.normal as Vector3).y < 0.72:
		return NAN
	if hy < road_y - 0.35:
		return road_y + 0.14
	return hy

func _too_close_walker(pt: Vector3, min_d: float) -> bool:
	var md2 := min_d * min_d
	for w: Dictionary in _walkers:
		if Vector2(w.pos.x - pt.x, w.pos.z - pt.z).length_squared() < md2:
			return true
	return false

func _too_close_seated(pt: Vector3, min_d: float) -> bool:
	var md2 := min_d * min_d
	for s: Dictionary in _seated:
		if Vector2(s.pos.x - pt.x, s.pos.z - pt.z).length_squared() < md2:
			return true
	return false

func _step_walkers_and_dogs(dt: float, car_pos: Vector3, car_vel: Vector3) -> void:
	var car_ahead := car_pos + car_vel * 0.32
	for w: Dictionary in _walkers:
		if float(w.pause) > 0.0:
			w.pause = maxf(0.0, float(w.pause) - dt)
		else:
			var du := (float(w.speed) * dt) / maxf(float(w.len), 1.0)
			var u := float(w.u) + du * float(w.dir)
			if u >= 1.0:
				u = 1.0
				w.dir = -1.0
				w.pause = _rng.randf_range(0.4, 1.5)
			elif u <= 0.0:
				u = 0.0
				w.dir = 1.0
				w.pause = _rng.randf_range(0.4, 1.5)
			w.u = u

		var base_pos: Vector3 = (w.a as Vector3).lerp(w.b as Vector3, float(w.u))
		var base_fwd := ((w.b as Vector3) - (w.a as Vector3)) * float(w.dir)
		base_fwd.y = 0.0
		if base_fwd.length_squared() > 0.0001:
			base_fwd = base_fwd.normalized()
		else:
			base_fwd = Vector3(0.0, 0.0, -1.0)

		# Cozy zero-gore curb sidestep whenever car gets close!
		var d_now := Vector2(base_pos.x - car_pos.x, base_pos.z - car_pos.z).length()
		var d_ahead := Vector2(base_pos.x - car_ahead.x, base_pos.z - car_ahead.z).length()
		var d_min := minf(d_now, d_ahead)
		var cur_step: Vector3 = w.sidestep
		if d_min < SIDESTEP_TRIGGER:
			var away := Vector3(base_pos.x - car_pos.x, 0.0, base_pos.z - car_pos.z)
			if away.length_squared() < 0.01:
				away = w.outward
			else:
				away = away.normalized()
			# Prefer stepping outward away from the street so pedestrians never jump into traffic!
			var esc: Vector3 = (away + (w.outward as Vector3) * 1.15).normalized()
			var target_step := esc * SIDESTEP_DIST
			cur_step = cur_step.lerp(target_step, 1.0 - exp(-dt * 9.0))
			w.evading = true
		elif d_min > SIDESTEP_RELEASE:
			cur_step = cur_step.lerp(Vector3.ZERO, 1.0 - exp(-dt * 2.2))
			if cur_step.length_squared() < 0.002:
				cur_step = Vector3.ZERO
			w.evading = cur_step.length() > 0.35
		w.sidestep = cur_step
		w.pos = base_pos + cur_step
		w.fwd = (w.fwd as Vector3).lerp(base_fwd, 1.0 - exp(-dt * 8.0)).normalized()

	for dg: Dictionary in _dogs:
		var oidx := int(dg.owner_idx)
		if oidx < 0 or oidx >= _walkers.size():
			continue
		var owner: Dictionary = _walkers[oidx]
		var target_pos: Vector3 = (owner.pos as Vector3) + (owner.fwd as Vector3) * float(dg.ahead_off) + (dg.side_off as Vector3)
		var cur: Vector3 = dg.pos
		var next := cur.lerp(target_pos, 1.0 - exp(-dt * (9.5 if bool(owner.evading) else 5.0)))
		next.y = (owner.pos as Vector3).y
		var move_v := next - cur
		move_v.y = 0.0
		if move_v.length_squared() > 0.0001:
			dg.fwd = (dg.fwd as Vector3).lerp(move_v.normalized(), 1.0 - exp(-dt * 10.0)).normalized()
		else:
			dg.fwd = (dg.fwd as Vector3).lerp(owner.fwd as Vector3, 1.0 - exp(-dt * 4.0)).normalized()
		dg.pos = next
		dg.mode = 2.0 if bool(owner.evading) else (0.0 if float(owner.pause) > 0.05 else 1.0)

# ------------------------------------------------------------------ regional wildlife: coastal seagulls

func _populate_seagulls() -> void:
	if Game.car == null:
		return
	var car_pos := Game.car.global_position
	while _seagulls.size() < TARGET_SEAGULLS:
		var ang := _rng.randf() * TAU
		var dist := _rng.randf_range(28.0, 210.0)
		var alt := car_pos.y + _rng.randf_range(16.0, 52.0)
		var center := Vector3(car_pos.x + cos(ang) * dist, alt, car_pos.z + sin(ang) * dist)
		var radius := _rng.randf_range(18.0, 46.0)
		var theta := _rng.randf() * TAU
		var cw := 1.0 if _rng.randf() < 0.5 else -1.0
		var speed := _rng.randf_range(8.5, 13.0)
		var pos := center + Vector3(cos(theta) * radius, 0.0, sin(theta) * radius)
		_seagulls.append({
			"center": center,
			"radius": radius,
			"theta": theta,
			"cw": cw,
			"speed": speed,
			"bob_amp": _rng.randf_range(1.2, 3.2),
			"pos": pos,
			"fwd": Vector3(-sin(theta) * cw, 0.0, cos(theta) * cw).normalized(),
			"bank": cw * 0.28,
			"tint": Color(0.95, 0.96, 0.98).lerp(Color(0.84, 0.88, 0.93), _rng.randf() * 0.4),
			"seed": _rng.randf(),
			"scale": _rng.randf_range(0.88, 1.18),
		})

func _step_seagulls(dt: float, car_pos: Vector3) -> void:
	for g: Dictionary in _seagulls:
		var r: float = g.radius
		var cw: float = g.cw
		g.theta = fposmod(float(g.theta) + (float(g.speed) / maxf(r, 10.0)) * dt * cw, TAU)
		var th := float(g.theta)
		var c: Vector3 = g.center
		# Gently recycle far-behind gulls ahead of the car
		if Vector2(c.x - car_pos.x, c.z - car_pos.z).length() > 290.0:
			var ang := _rng.randf() * TAU
			var dist := _rng.randf_range(65.0, 200.0)
			c = Vector3(car_pos.x + cos(ang) * dist, car_pos.y + _rng.randf_range(18.0, 52.0), car_pos.z + sin(ang) * dist)
			g.center = c
		var bob := sin(th * 2.0 + float(g.seed) * 17.0) * float(g.bob_amp)
		g.pos = Vector3(c.x + cos(th) * r, c.y + bob, c.z + sin(th) * r)
		g.fwd = Vector3(-sin(th) * cw, cos(th * 2.0 + float(g.seed) * 17.0) * 0.08, cos(th) * cw).normalized()
		g.bank = cw * clampf(float(g.speed) / maxf(r, 10.0) * 0.95, 0.16, 0.42)

# ------------------------------------------------------------------ regional wildlife: scattering plaza pigeons

func _prune_pigeons(car_pos: Vector3) -> void:
	var kept: Array[Dictionary] = []
	for p: Dictionary in _pigeons:
		var d2 := Vector2(p.pos.x - car_pos.x, p.pos.z - car_pos.z).length_squared()
		if d2 <= 160.0 * 160.0 and float(p.flight_age) < 6.5:
			kept.append(p)
	_pigeons = kept

func _populate_pigeons() -> void:
	if _pigeons.size() >= TARGET_PIGEONS or _walkers.is_empty() or Game.car == null:
		return
	# Anchor cozy 4-5 pigeon flocks near verified sidewalk spots!
	var anchor_w: Dictionary = _walkers[_rng.randi() % _walkers.size()]
	var base: Vector3 = anchor_w.pos + (anchor_w.outward as Vector3) * 0.45
	var car_pos := Game.car.global_position
	if Vector2(base.x - car_pos.x, base.z - car_pos.z).length() < 18.0:
		return
	var flock_size := mini(5, TARGET_PIGEONS - _pigeons.size())
	for _i in flock_size:
		var ang := _rng.randf() * TAU
		var rad := _rng.randf_range(0.35, 1.45)
		var pt := base + Vector3(cos(ang) * rad, 0.0, sin(ang) * rad)
		if not is_point_clear_of_lanes(pt, LANE_CLEARANCE - 0.1):
			continue
		var hdg := _rng.randf() * TAU
		var shade := _rng.randf()
		var tint := Color(0.54, 0.58, 0.65).lerp(Color(0.68, 0.64, 0.60), shade)
		_pigeons.append({
			"home": pt,
			"pos": pt,
			"fwd": Vector3(sin(hdg), 0.0, -cos(hdg)),
			"vel": Vector3.ZERO,
			"flying": false,
			"flight_age": 0.0,
			"tint": tint,
			"seed": _rng.randf(),
			"scale": _rng.randf_range(0.34, 0.40),
		})

func _step_pigeons(dt: float, car_pos: Vector3) -> void:
	for p: Dictionary in _pigeons:
		var pos: Vector3 = p.pos
		if not bool(p.flying):
			var d := Vector2(pos.x - car_pos.x, pos.z - car_pos.z).length()
			if d < 14.0:
				p.flying = true
				var away := Vector3(pos.x - car_pos.x, 0.0, pos.z - car_pos.z)
				if away.length_squared() < 0.01:
					away = Vector3(1.0, 0.0, 0.0)
				away = away.normalized().rotated(Vector3.UP, _rng.randf_range(-0.7, 0.7))
				p.vel = away * _rng.randf_range(7.0, 10.5) + Vector3(0.0, _rng.randf_range(4.2, 6.2), 0.0)
		else:
			p.flight_age = float(p.flight_age) + dt
			var vel: Vector3 = p.vel
			# Gentle curving ascent as pigeons flutter away overhead
			vel = vel.rotated(Vector3.UP, dt * (0.55 if float(p.seed) < 0.5 else -0.55))
			vel.y = lerpf(vel.y, 1.8, dt * 1.4)
			p.vel = vel
			p.pos = pos + vel * dt
			if vel.length_squared() > 0.1:
				p.fwd = vel.normalized()

# ------------------------------------------------------------------ regional wildlife: quiet twilight deer

func _prune_deer(car_pos: Vector3) -> void:
	var kept: Array[Dictionary] = []
	for r: Dictionary in _deer:
		if Vector2(r.pos.x - car_pos.x, r.pos.z - car_pos.z).length_squared() <= 230.0 * 230.0:
			kept.append(r)
	_deer = kept

func _populate_deer() -> void:
	if _deer.size() >= TARGET_DEER or Game.world == null or Game.car == null:
		return
	if not (Game.world is RouteWorld):
		return
	var rw := Game.world as RouteWorld
	var data := rw.data
	if data == null or data.count < 20:
		return

	var space: PhysicsDirectSpaceState3D = Game.car.get_world_3d().direct_space_state
	if space == null:
		return
	var car_pos := Game.car.global_position
	var car_fwd := -Game.car.global_basis.z
	var st_now := rw.station
	var tan_now := data.tangent(st_now)
	var dir_st := 1 if car_fwd.dot(tan_now) >= 0.0 else -1

	for _attempt in 24:
		if _deer.size() >= TARGET_DEER:
			break
		# RouteWorld streams solid terrain collision within ~52 m of the car,
		# so place twilight deer 20..46 m ahead along the road where collision & headlights meet!
		var step_ahead := _rng.randi_range(7, 16) * dir_st
		var idx := clampi(st_now + step_ahead, 6, data.count - 7)
		if data.is_bridge(idx):
			continue
		var side := 1 if _rng.randf() < 0.5 else -1
		var road_pt := Vector3(data.x(idx) - Game.origin_x, data.y(idx), data.z(idx) - Game.origin_z)
		var r_vec := data.right(idx)
		r_vec.y = 0.0
		if r_vec.length_squared() < 0.01:
			continue
		r_vec = r_vec.normalized()
		var lat := data.half + data.shoulder(idx, side) + _rng.randf_range(2.8, 7.2)
		var cand := road_pt + r_vec * float(side) * lat
		if Vector2(cand.x - car_pos.x, cand.z - car_pos.z).length() < 14.0:
			continue
		if _too_close_deer(cand, 10.0):
			continue

		# Raycast onto forest slope to ground deer cleanly (standable slope only!)
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(
			Vector3(cand.x, road_pt.y + 18.0, cand.z),
			Vector3(cand.x, road_pt.y - 16.0, cand.z),
			1
		))
		if hit.is_empty():
			continue
		var hp: Vector3 = hit.position
		var hn: Vector3 = hit.normal
		if hn.y < 0.62 or absf(hp.y - road_pt.y) > 10.5 or hp.y < 0.5:
			continue

		# Spawn a peaceful pair (or single stag/doe) watching toward the road
		var group_n := mini(2 if _rng.randf() < 0.65 else 1, TARGET_DEER - _deer.size())
		for g in group_n:
			var pt := hp
			if g == 1:
				var off_v := data.tangent(idx) * _rng.randf_range(2.2, 4.2) + r_vec * float(side) * _rng.randf_range(0.5, 2.5)
				var cand2 := Vector3(hp.x + off_v.x, hp.y, hp.z + off_v.z)
				var hit2 := space.intersect_ray(PhysicsRayQueryParameters3D.create(
					Vector3(cand2.x, hp.y + 8.0, cand2.z),
					Vector3(cand2.x, hp.y - 8.0, cand2.z),
					1
				))
				if hit2.is_empty() or (hit2.normal as Vector3).y < 0.72:
					continue
				pt = hit2.position
			var to_road := Vector3(road_pt.x - pt.x, 0.0, road_pt.z - pt.z).normalized()
			var face := to_road.rotated(Vector3.UP, _rng.randf_range(-0.45, 0.45))
			_deer.append({
				"home": pt,
				"pos": pt,
				"fwd": face,
				"outward": r_vec * float(side),
				"alert": false,
				"tint": DEER_COATS[_rng.randi() % DEER_COATS.size()],
				"seed": _rng.randf(),
				"scale": _rng.randf_range(0.92, 1.12),
			})

func _too_close_deer(pt: Vector3, min_d: float) -> bool:
	var md2 := min_d * min_d
	for r: Dictionary in _deer:
		if Vector2(r.pos.x - pt.x, r.pos.z - pt.z).length_squared() < md2:
			return true
	return false

func _step_deer(dt: float, car_pos: Vector3) -> void:
	for r: Dictionary in _deer:
		var pos: Vector3 = r.pos
		var d := Vector2(pos.x - car_pos.x, pos.z - car_pos.z).length()
		r.alert = d < 62.0
		# If car leaves road and approaches closely, deer calmly steps back into the woods.
		if d < 9.5:
			var step_out: Vector3 = (r.outward as Vector3) * 3.5 * dt
			r.pos = pos + step_out
			r.fwd = (r.fwd as Vector3).lerp((r.outward as Vector3), 1.0 - exp(-dt * 4.0)).normalized()
		elif bool(r.alert):
			var to_car := Vector3(car_pos.x - pos.x, 0.0, car_pos.z - pos.z)
			if to_car.length_squared() > 0.2:
				r.fwd = (r.fwd as Vector3).lerp(to_car.normalized(), 1.0 - exp(-dt * 1.4)).normalized()

# ------------------------------------------------------------------ MultiMesh sync

func _sync_all_multimeshes() -> void:
	# 1. Walkers + Rain Umbrellas
	var n_w := _walkers.size()
	var wmm := _walkers_mm.multimesh
	if wmm.instance_count != n_w:
		wmm.instance_count = n_w
	_walkers_mm.visible = n_w > 0

	var show_umb := _umbrella_scale > 0.02 and n_w > 0
	var umb_indices: Array[int] = []
	for i in n_w:
		var w: Dictionary = _walkers[i]
		var sc := float(w.scale)
		var basis := Basis.looking_at(w.fwd as Vector3, Vector3.UP).scaled_local(Vector3(sc, sc, sc))
		wmm.set_instance_transform(i, Transform3D(basis, w.pos as Vector3))

		var mode_val := 0.0
		if bool(w.evading):
			mode_val = 4.0
		elif float(w.pause) > 0.05:
			mode_val = 0.0
		elif float(w.speed) > 1.48:
			mode_val = 3.0
		elif float(w.speed) > 1.28:
			mode_val = 2.0
		else:
			mode_val = 1.0
		var tint: Color = w.tint
		wmm.set_instance_custom_data(i, Color(tint.r, tint.g, tint.b, mode_val + float(w.seed)))
		if show_umb and bool(w.has_umb):
			umb_indices.append(i)

	var umm := _umbrellas_mm.multimesh
	var n_u := umb_indices.size()
	if umm.instance_count != n_u:
		umm.instance_count = n_u
	_umbrellas_mm.visible = n_u > 0
	for j in n_u:
		var w: Dictionary = _walkers[umb_indices[j]]
		var sc := float(w.scale) * _umbrella_scale
		var basis := Basis.looking_at(w.fwd as Vector3, Vector3.UP).scaled_local(Vector3(sc, sc, sc))
		umm.set_instance_transform(j, Transform3D(basis, w.pos as Vector3))
		var mode_val := 4.0 if bool(w.evading) else (0.0 if float(w.pause) > 0.05 else (3.0 if float(w.speed) > 1.48 else (2.0 if float(w.speed) > 1.28 else 1.0)))
		var ut: Color = w.umb_tint
		umm.set_instance_custom_data(j, Color(ut.r, ut.g, ut.b, mode_val + float(w.seed)))

	# 2. Seated citizens
	var n_s := _seated.size()
	var smm := _seated_mm.multimesh
	if smm.instance_count != n_s:
		smm.instance_count = n_s
	_seated_mm.visible = n_s > 0
	for i in n_s:
		var s: Dictionary = _seated[i]
		var sc := float(s.scale)
		var basis := Basis.looking_at(s.fwd as Vector3, Vector3.UP).scaled_local(Vector3(sc, sc, sc))
		smm.set_instance_transform(i, Transform3D(basis, s.pos as Vector3))
		var st: Color = s.tint
		smm.set_instance_custom_data(i, Color(st.r, st.g, st.b, float(s.seed)))

	# 3. Sidewalk dogs
	var n_d := _dogs.size()
	var dmm := _dogs_mm.multimesh
	if dmm.instance_count != n_d:
		dmm.instance_count = n_d
	_dogs_mm.visible = n_d > 0
	for i in n_d:
		var dg: Dictionary = _dogs[i]
		var sc := float(dg.scale)
		var basis := Basis.looking_at(dg.fwd as Vector3, Vector3.UP).scaled_local(Vector3(sc, sc, sc))
		dmm.set_instance_transform(i, Transform3D(basis, dg.pos as Vector3))
		var dtint: Color = dg.tint
		dmm.set_instance_custom_data(i, Color(dtint.r, dtint.g, dtint.b, float(dg.mode) + float(dg.seed)))

	# 4. Birds (seagulls + plaza pigeons share 1 single MultiMesh draw call!)
	var n_g := _seagulls.size()
	var n_p := _pigeons.size()
	var n_b := n_g + n_p
	var bmm := _birds_mm.multimesh
	if bmm.instance_count != n_b:
		bmm.instance_count = n_b
	_birds_mm.visible = n_b > 0
	for i in n_g:
		var g: Dictionary = _seagulls[i]
		var sc := float(g.scale)
		var basis := Basis.looking_at(g.fwd as Vector3, Vector3.UP)
		basis = basis.rotated(basis.z, float(g.bank)).scaled_local(Vector3(sc, sc, sc))
		bmm.set_instance_transform(i, Transform3D(basis, g.pos as Vector3))
		var gt: Color = g.tint
		bmm.set_instance_custom_data(i, Color(gt.r, gt.g, gt.b, float(g.seed)))
	for i in n_p:
		var p: Dictionary = _pigeons[i]
		var sc := float(p.scale)
		var basis := Basis.looking_at(p.fwd as Vector3, Vector3.UP).scaled_local(Vector3(sc, sc, sc))
		bmm.set_instance_transform(n_g + i, Transform3D(basis, p.pos as Vector3))
		var pt: Color = p.tint
		var p_mode := 1.0 if bool(p.flying) else 2.0
		bmm.set_instance_custom_data(n_g + i, Color(pt.r, pt.g, pt.b, p_mode + float(p.seed)))

	# 5. Twilight deer
	var n_r := _deer.size()
	var rmm := _deer_mm.multimesh
	if rmm.instance_count != n_r:
		rmm.instance_count = n_r
	_deer_mm.visible = n_r > 0
	for i in n_r:
		var r: Dictionary = _deer[i]
		var sc := float(r.scale)
		var basis := Basis.looking_at(r.fwd as Vector3, Vector3.UP).scaled_local(Vector3(sc, sc, sc))
		rmm.set_instance_transform(i, Transform3D(basis, r.pos as Vector3))
		var rt: Color = r.tint
		var r_mode := 1.0 if bool(r.alert) else 0.0
		rmm.set_instance_custom_data(i, Color(rt.r, rt.g, rt.b, r_mode + float(r.seed)))

# ------------------------------------------------------------------ palette & math helpers

func _wardrobe_palette() -> Array:
	match _mode:
		"london", "paris":
			return PALETTES.euro
		"tokyo", "hong_kong":
			return PALETTES.neon_east
		"miami", "miami_city", "rio", "riviera", "sydney", "cape_town":
			return PALETTES.coastal
		"alps":
			return PALETTES.alpine
		_:
			return PALETTES.metro

func _umbrella_palette() -> Array:
	match _mode:
		"tokyo", "hong_kong":
			return UMBRELLA_PALETTES.neon_east
		"london", "paris":
			return UMBRELLA_PALETTES.euro
		_:
			return UMBRELLA_PALETTES.default

static func _dist_point_seg_xz(px: float, pz: float, ax: float, az: float, bx: float, bz: float) -> float:
	var abx := bx - ax
	var abz := bz - az
	var len2 := abx * abx + abz * abz
	if len2 < 0.0001:
		return sqrt((px - ax) * (px - ax) + (pz - az) * (pz - az))
	var t := clampf(((px - ax) * abx + (pz - az) * abz) / len2, 0.0, 1.0)
	var cx := ax + abx * t
	var cz := az + abz * t
	return sqrt((px - cx) * (px - cx) + (pz - cz) * (pz - cz))
