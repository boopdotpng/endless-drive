class_name ParkedCars
extends RefCounted
## Unified stylized parked-car kit (6 models, painted 1986 memory aesthetic).
## Local axes: +Y up, nose at -Z, tail at +Z, wheels grounded at Y = 0.
## Pure geometry builder (thread-safe: safe to call from WorkerThreadPool).

const MODELS := ["buzz", "sedan", "hatch", "wagon", "kei_van", "coupe"]

## Tight physical bounding box (width, height, length) per model, grounded at Y = 0.
const BOX_SIZES := {
	"buzz": Vector3(1.88, 1.88, 4.64),
	"sedan": Vector3(1.76, 1.38, 4.62),
	"hatch": Vector3(1.68, 1.40, 3.92),
	"wagon": Vector3(1.78, 1.44, 4.80),
	"kei_van": Vector3(1.48, 1.84, 3.44),
	"coupe": Vector3(1.84, 1.21, 4.38),
}

enum {
	ROLE_PAINT,
	ROLE_CREAM,
	ROLE_GLASS,
	ROLE_TRIM,
	ROLE_CHROME,
	ROLE_HEADLIGHT,
	ROLE_TAILLIGHT,
	ROLE_SIGNAL,
	ROLE_WOOD,
	ROLE_TIRE,
	ROLE_RIM,
}

var _mode := "sf"
var _paint := Color.WHITE
var _v := PackedVector3Array()
var _n := PackedVector3Array()
var _c := PackedColorArray()
var _u := PackedVector2Array()
var _w := PackedVector2Array()

## Normalize model aliases ("van"/"car_van" -> "buzz", "pickup"/"car_pickup" -> "kei_van", "car_*" -> "*").
static func resolve_model(kind: String) -> String:
	if kind == "van" or kind == "car_van":
		return "buzz"
	if kind == "pickup" or kind == "car_pickup":
		return "kei_van"
	if kind.begins_with("car_"):
		kind = kind.trim_prefix("car_")
	return kind if BOX_SIZES.has(kind) else "sedan"

## Accurate collision box (width, height, length) in metres for a car model.
static func box_size(kind: String) -> Vector3:
	return BOX_SIZES[resolve_model(kind)]

## Build one parked car ArrayMesh for the given world shader mode:
## "sf" | "miami" | "vegas" | "valley" | "houses".
static func build(kind: String, mat: Material, mode: String = "sf", near: bool = true, shadow_mat: Material = null) -> ArrayMesh:
	var k := ParkedCars.new()
	k._mode = mode
	var model := resolve_model(kind)
	var bounds := k._build_model(model, near)
	var mesh := k._commit(mat)
	if shadow_mat != null:
		k._add_shadow_surface(mesh, shadow_mat, bounds.x, bounds.y)
	return mesh

## Emit a parked car directly into a RoadsideMesh (using its current m.xf transform) so it receives
## baked motel/diner neon lighting. Returns the model's tight collision box size (width, height, length).
static func emit_into_roadside(m: RoadsideMesh, kind: String, paint: Color, near: bool = true) -> Vector3:
	var k := ParkedCars.new()
	k._mode = "roadside"
	k._paint = paint
	var model := resolve_model(kind)
	k._build_model(model, near)
	var base := m.v.size()
	var count := k._v.size()
	for i in count:
		m.vert(k._v[i], k._n[i], k._c[i], k._u[i], int(k._w[i].x), k._w[i].y)
	for i in range(0, count, 3):
		m.ix.append(base + i)
		m.ix.append(base + i + 1)
		m.ix.append(base + i + 2)
	return BOX_SIZES[model]

## Append oriented BoxShape3D colliders for parked cars onto an existing StaticBody3D.
## Each entry in items is either [Transform3D, Vector3_size], [Transform3D, String_model], or [Transform3D].
static func append_colliders(body: StaticBody3D, items: Array, default_kind: String = "sedan") -> void:
	var shape_cache := {}
	var def_sz := box_size(default_kind)
	for entry in items:
		var xf: Transform3D
		var sz := def_sz
		if entry is Transform3D:
			xf = entry
		elif entry is Array and entry.size() >= 1:
			xf = entry[0]
			if entry.size() >= 2:
				if entry[1] is Vector3:
					sz = entry[1]
				elif entry[1] is String:
					sz = box_size(entry[1])
		else:
			continue
		var shape: BoxShape3D = shape_cache.get(sz)
		if shape == null:
			shape = BoxShape3D.new()
			shape.size = sz
			shape_cache[sz] = shape
		var cs := CollisionShape3D.new()
		cs.shape = shape
		cs.transform = xf * Transform3D(Basis.IDENTITY, Vector3(0.0, sz.y * 0.5, 0.0))
		body.add_child(cs)

## Toggles a parked-car StaticBody3D in/out of Jolt's physics space so distant tiles
## never bloat the broadphase or trigger physics job storms.
static func set_solid(body: StaticBody3D, active: bool) -> void:
	if not is_instance_valid(body):
		return
	body.collision_layer = 1 if active else 0
	if not body.is_inside_tree():
		return
	var rid := body.get_rid()
	if not rid.is_valid():
		return
	var w3d := body.get_world_3d()
	PhysicsServer3D.body_set_space(rid, w3d.space if (active and w3d != null) else RID())

## Create and attach one lightweight layer-1 StaticBody3D holding BoxShape3D colliders for parked cars.
static func add_colliders(parent: Node3D, items: Array, default_kind: String = "sedan") -> StaticBody3D:
	if items.is_empty():
		return null
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	body.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	append_colliders(body, items, default_kind)
	parent.add_child(body)
	return body

## Create and attach layer-1 StaticBody3D colliders directly from a MultiMesh 16-float buffer.
static func add_colliders_from_buffer(parent: Node3D, buf: PackedFloat32Array, kind: String = "sedan", stride: int = 16) -> StaticBody3D:
	var n := buf.size() / stride
	if n <= 0:
		return null
	var sz := box_size(kind)
	var items := []
	items.resize(n)
	for i in n:
		var o := i * stride
		var bx := Vector3(buf[o], buf[o + 4], buf[o + 8])
		var by := Vector3(buf[o + 1], buf[o + 5], buf[o + 9])
		var bz := Vector3(buf[o + 2], buf[o + 6], buf[o + 10])
		var pos := Vector3(buf[o + 3], buf[o + 7], buf[o + 11])
		items[i] = [Transform3D(Basis(bx, by, bz), pos), sz]
	return add_colliders(parent, items, kind)

func _build_model(model: String, near: bool) -> Vector2:
	match model:
		"buzz":
			return _build_buzz(near)
		"hatch":
			return _build_hatch(near)
		"wagon":
			return _build_wagon(near)
		"kei_van":
			return _build_kei_van(near)
		"coupe":
			return _build_coupe(near)
		_:
			return _build_sedan(near)

# ------------------------------------------------------------------ 6 models

## 1. VW ID. Buzz / Classic Two-Tone VW Microbus:
## Friendly cab-forward loaf van, iconic V-split two-tone paint, wraparound panoramic glass,
## roof luggage rails & vent, round nose medallion, wide headlights & full-width rear light bar.
func _build_buzz(near: bool) -> Vector2:
	var half_l := 2.32
	var hw := 0.94
	var belt := 1.06
	var roof_y := 1.88
	var f := -half_l
	var b := half_l
	# Lower sculpted body in vibrant instance paint (ROLE_PAINT), nose to tail.
	# Row format: [z, belt_y, half_width, sill_y]
	var rows := [
		[f, 0.94, hw * 0.88, 0.34],
		[f + 0.16, 1.02, hw * 0.98, 0.27],
		[f + 0.60, belt, hw, 0.26],
		[b - 0.55, belt, hw, 0.26],
		[b - 0.14, 1.03, hw * 0.97, 0.28],
		[b, 0.98, hw * 0.90, 0.35],
	]
	_hull(rows, ROLE_PAINT)
	# Upper vintage cream wrap band right above beltline before the glass starts.
	var upper_band := [
		[f + 0.04, 1.14, hw * 0.89, 0.94],
		[f + 0.22, 1.16, hw * 0.95, 1.01],
		[f + 0.62, 1.14, hw * 0.96, belt - 0.01],
		[b - 0.55, 1.14, hw * 0.96, belt - 0.01],
		[b - 0.14, 1.13, hw * 0.94, 1.02],
		[b - 0.02, 1.11, hw * 0.88, 0.97],
	]
	_hull(upper_band, ROLE_CREAM)
	# Iconic front V-chevron paint panel sweeping upward onto the cream nose brow.
	var nz := f + 0.01
	var v_tip := Vector3(0.0, 0.92, nz - 0.018)
	var v_lt := Vector3(-hw * 0.82, 1.13, nz + 0.025)
	var v_rt := Vector3(hw * 0.82, 1.13, nz + 0.025)
	var v_lb := Vector3(-hw * 0.84, 0.92, nz + 0.015)
	var v_rb := Vector3(hw * 0.84, 0.92, nz + 0.015)
	_tri(v_lb, v_tip, v_lt, Vector3(0, 0.18, -1).normalized(), ROLE_PAINT)
	_tri(v_tip, v_rb, v_rt, Vector3(0, 0.18, -1).normalized(), ROLE_PAINT)
	# Crisp cream center V wedge between the shoulders.
	_tri(v_lt, v_tip, v_rt, Vector3(0, 0.20, -1).normalized(), ROLE_CREAM)
	# Wraparound panoramic cabin with vintage cream pillars & roof!
	_cabin(f + 0.22, f + 0.72, b - 0.22, b - 0.08, 1.13, roof_y, hw * 0.93, hw * 0.80,
		[[0.30, 0.055], [0.64, 0.055], [0.88, 0.065]], ROLE_CREAM)
	# Gently crowned cream roof cap.
	_box(Vector3(0.0, roof_y + 0.025, 0.22), Vector3(hw * 1.48, 0.055, 3.40), ROLE_CREAM)
	if near:
		# Subtle roof luggage rails & vintage pop-up vent pod.
		for sd: float in [-1.0, 1.0]:
			_box(Vector3(sd * hw * 0.62, roof_y + 0.085, 0.35), Vector3(0.045, 0.04, 2.55), ROLE_CHROME)
			for zc: float in [-0.75, 0.35, 1.45]:
				_box(Vector3(sd * hw * 0.62, roof_y + 0.055, zc), Vector3(0.05, 0.05, 0.08), ROLE_TRIM)
		for zc: float in [-0.45, 0.75, 1.35]:
			_box(Vector3(0.0, roof_y + 0.085, zc), Vector3(hw * 1.24, 0.028, 0.045), ROLE_CHROME)
		_box(Vector3(0.0, roof_y + 0.075, -0.95), Vector3(0.62, 0.055, 0.48), ROLE_CREAM)
		# Chunky round/octagonal chrome nose medallion right in the V.
		_disc(Vector3(0.0, 0.86, f - 0.015), Vector3(0, 0, -1), 0.145, 8, ROLE_CHROME)
		_disc(Vector3(0.0, 0.86, f - 0.020), Vector3(0, 0, -1), 0.105, 8, ROLE_CREAM)
		_box(Vector3(0.0, 0.86, f - 0.024), Vector3(0.14, 0.03, 0.012), ROLE_CHROME)
		# Wide friendly front headlights + amber corner signals + lower grille intake.
		for sd: float in [-1.0, 1.0]:
			_box(Vector3(sd * (hw - 0.24), 0.86, f - 0.012), Vector3(0.32, 0.14, 0.04), ROLE_HEADLIGHT)
			_box(Vector3(sd * (hw - 0.08), 0.86, f + 0.03), Vector3(0.07, 0.12, 0.12), ROLE_SIGNAL)
		_box(Vector3(0.0, 0.54, f - 0.015), Vector3(hw * 1.10, 0.14, 0.03), ROLE_TRIM)
		# Signature full-width ID. Buzz ruby rear light bar + license plate.
		_box(Vector3(0.0, 0.90, b + 0.012), Vector3(hw * 1.72, 0.11, 0.04), ROLE_TAILLIGHT)
		_box(Vector3(0.0, 0.66, b + 0.012), Vector3(0.42, 0.14, 0.025), ROLE_CREAM)
		# Friendly body-hugging bumpers + side mirrors + waist chrome trim line.
		_bumpers(f, b, hw * 0.96, 0.36, 0.52, ROLE_CREAM)
		_mirrors(hw, 1.18, f + 0.56, ROLE_CREAM)
		for sd: float in [-1.0, 1.0]:
			_box(Vector3(sd * (hw + 0.008), belt, 0.0), Vector3(0.02, 0.035, half_l * 1.82), ROLE_CHROME)
		# Grounded wheel arches + 3D wheels with retro chrome dish hubcaps.
		_wheels(hw, 1.44, 0.33, true)
	else:
		_wheels_simple(hw, 1.44, 0.33)
	_underbody(hw * 0.84, half_l * 0.92, 0.26)
	return Vector2(hw, half_l)

## 2. Classic 1986 Boxy-Sleek Saloon (BMW E30 / Volvo 240 / Accord proportions).
func _build_sedan(near: bool) -> Vector2:
	var half_l := 2.31
	var hw := 0.88
	var belt := 0.90
	var roof_y := 1.38
	var f := -half_l
	var b := half_l
	var rows := [
		[f, 0.72, hw * 0.93, 0.30],
		[f + 0.18, 0.80, hw * 0.99, 0.24],
		[-0.96, belt - 0.02, hw, 0.23],
		[1.42, belt, hw, 0.23],
		[b - 0.14, 0.88, hw * 0.98, 0.27],
		[b, 0.82, hw * 0.93, 0.32],
	]
	_hull(rows, ROLE_PAINT)
	_cabin(-0.96, -0.34, 0.90, 1.42, belt - 0.01, roof_y, hw * 0.89, hw * 0.73,
		[[0.48, 0.04], [0.84, 0.05]], ROLE_PAINT)
	if near:
		_bumpers(f, b, hw * 0.98, 0.37, 0.51, ROLE_CHROME)
		_mirrors(hw, belt + 0.07, -0.76, ROLE_TRIM)
		# Front twin rectangular headlamps + dark slatted grille + side markers.
		for sd: float in [-1.0, 1.0]:
			_box(Vector3(sd * (hw - 0.22), 0.64, f - 0.012), Vector3(0.32, 0.13, 0.035), ROLE_HEADLIGHT)
			_box(Vector3(sd * (hw - 0.05), 0.64, f + 0.05), Vector3(0.06, 0.11, 0.12), ROLE_SIGNAL)
			_box(Vector3(sd * (hw - 0.24), 0.70, b + 0.012), Vector3(0.36, 0.15, 0.035), ROLE_TAILLIGHT)
			_box(Vector3(sd * (hw + 0.008), 0.58, 0.02), Vector3(0.018, 0.035, half_l * 1.78), ROLE_CHROME)
		_box(Vector3(0.0, 0.64, f - 0.01), Vector3(hw * 0.92, 0.13, 0.03), ROLE_TRIM)
		_box(Vector3(0.0, 0.66, b + 0.01), Vector3(0.40, 0.13, 0.025), ROLE_CREAM)
		_wheels(hw, 1.32, 0.31, false)
	else:
		_wheels_simple(hw, 1.32, 0.31)
	_underbody(hw * 0.82, half_l * 0.92, 0.23)
	return Vector2(hw, half_l)

## 3. 1986 Hot-Hatch / Compact (Golf GTI / Civic / Renault 5 silhouette).
func _build_hatch(near: bool) -> Vector2:
	var half_l := 1.96
	var hw := 0.84
	var belt := 0.89
	var roof_y := 1.40
	var f := -half_l
	var b := half_l
	var rows := [
		[f, 0.72, hw * 0.92, 0.29],
		[f + 0.14, 0.80, hw * 0.99, 0.24],
		[-0.86, belt - 0.01, hw, 0.22],
		[b - 0.26, belt + 0.02, hw, 0.24],
		[b - 0.08, 0.88, hw * 0.97, 0.28],
		[b, 0.82, hw * 0.92, 0.32],
	]
	_hull(rows, ROLE_PAINT)
	_cabin(-0.86, -0.28, 1.24, b - 0.16, belt - 0.01, roof_y, hw * 0.89, hw * 0.74,
		[[0.50, 0.045]], ROLE_PAINT)
	if near:
		# Sporty black rubber bumpers, lower rub strip & rear roof spoiler lip!
		_bumpers(f, b, hw * 0.98, 0.35, 0.50, ROLE_TRIM)
		_box(Vector3(0.0, roof_y - 0.01, 1.32), Vector3(hw * 1.42, 0.055, 0.22), ROLE_TRIM)
		_mirrors(hw, belt + 0.06, -0.68, ROLE_TRIM)
		for sd: float in [-1.0, 1.0]:
			_box(Vector3(sd * (hw - 0.20), 0.64, f - 0.012), Vector3(0.28, 0.14, 0.035), ROLE_HEADLIGHT)
			_box(Vector3(sd * (hw - 0.05), 0.64, f + 0.04), Vector3(0.06, 0.12, 0.10), ROLE_SIGNAL)
			_box(Vector3(sd * (hw - 0.21), 0.70, b + 0.012), Vector3(0.32, 0.16, 0.035), ROLE_TAILLIGHT)
			_box(Vector3(sd * (hw + 0.008), 0.54, 0.0), Vector3(0.02, 0.055, half_l * 1.72), ROLE_TRIM)
		# Classic hot-hatch slatted grille with bright red/signal accent stripe.
		_box(Vector3(0.0, 0.64, f - 0.01), Vector3(hw * 0.96, 0.14, 0.03), ROLE_TRIM)
		_box(Vector3(0.0, 0.57, f - 0.018), Vector3(hw * 1.18, 0.024, 0.018), ROLE_TAILLIGHT)
		_box(Vector3(0.0, 0.64, b + 0.01), Vector3(0.38, 0.13, 0.025), ROLE_CREAM)
		_wheels(hw, 1.18, 0.29, false)
	else:
		_wheels_simple(hw, 1.18, 0.29)
	_underbody(hw * 0.82, half_l * 0.90, 0.22)
	return Vector2(hw, half_l)

## 4. Retro Family Station Wagon with signature warm faux-wood side trim & chrome roof rack!
func _build_wagon(near: bool) -> Vector2:
	var half_l := 2.40
	var hw := 0.89
	var belt := 0.91
	var roof_y := 1.44
	var f := -half_l
	var b := half_l
	var rows := [
		[f, 0.74, hw * 0.94, 0.30],
		[f + 0.16, 0.82, hw * 0.99, 0.24],
		[-0.96, belt - 0.01, hw, 0.23],
		[b - 0.16, belt + 0.01, hw * 0.99, 0.26],
		[b, 0.85, hw * 0.94, 0.32],
	]
	_hull(rows, ROLE_PAINT)
	# Long estate greenhouse stretching back to D-pillar.
	_cabin(-0.96, -0.34, 1.92, b - 0.12, belt - 0.01, roof_y, hw * 0.89, hw * 0.75,
		[[0.34, 0.04], [0.64, 0.045], [0.88, 0.045]], ROLE_PAINT)
	if near:
		# Signature faux-wood side panels framed by thin chrome moldings!
		for sd: float in [-1.0, 1.0]:
			var wx := sd * (hw + 0.008)
			_quad(
				Vector3(wx, 0.44, -1.62), Vector3(wx, 0.44, 2.12),
				Vector3(wx, 0.76, 2.12), Vector3(wx, 0.76, -1.62),
				Vector3(sd, 0.05, 0).normalized(), ROLE_WOOD,
				Rect2(0.0, 0.0, 3.74, 0.32)
			)
			_box(Vector3(sd * (hw + 0.012), 0.77, 0.25), Vector3(0.02, 0.028, 3.78), ROLE_CHROME)
			_box(Vector3(sd * (hw + 0.012), 0.43, 0.25), Vector3(0.02, 0.028, 3.78), ROLE_CHROME)
		# Chrome roof rack rails + crossbars!
		for sd: float in [-1.0, 1.0]:
			_box(Vector3(sd * hw * 0.62, roof_y + 0.065, 0.82), Vector3(0.038, 0.032, 1.92), ROLE_CHROME)
			for zc: float in [-0.08, 0.82, 1.72]:
				_box(Vector3(sd * hw * 0.62, roof_y + 0.035, zc), Vector3(0.042, 0.045, 0.06), ROLE_TRIM)
		for zc: float in [0.18, 1.38]:
			_box(Vector3(0.0, roof_y + 0.065, zc), Vector3(hw * 1.24, 0.024, 0.038), ROLE_CHROME)
		_bumpers(f, b, hw * 0.99, 0.38, 0.53, ROLE_CHROME)
		_mirrors(hw, belt + 0.07, -0.74, ROLE_CHROME)
		for sd: float in [-1.0, 1.0]:
			_box(Vector3(sd * (hw - 0.22), 0.66, f - 0.012), Vector3(0.32, 0.14, 0.035), ROLE_HEADLIGHT)
			_box(Vector3(sd * (hw - 0.05), 0.66, f + 0.05), Vector3(0.06, 0.12, 0.12), ROLE_SIGNAL)
			# Classic vertical wagon taillights!
			_box(Vector3(sd * (hw - 0.14), 0.72, b + 0.012), Vector3(0.16, 0.28, 0.035), ROLE_TAILLIGHT)
		_box(Vector3(0.0, 0.66, f - 0.01), Vector3(hw * 0.92, 0.14, 0.03), ROLE_TRIM)
		_box(Vector3(0.0, 0.66, f - 0.022), Vector3(hw * 0.88, 0.028, 0.015), ROLE_CHROME)
		_box(Vector3(0.0, 0.66, b + 0.01), Vector3(0.42, 0.13, 0.025), ROLE_CREAM)
		_wheels(hw, 1.36, 0.32, true)
	else:
		_wheels_simple(hw, 1.36, 0.32)
	_underbody(hw * 0.84, half_l * 0.92, 0.23)
	return Vector2(hw, half_l)

## 5. Quirky Stubby Cab-Over Micro-Van (Honda Acty / Subaru Sambar / Suzuki Carry vibe!).
func _build_kei_van(near: bool) -> Vector2:
	var half_l := 1.72
	var hw := 0.74
	var belt := 1.04
	var roof_y := 1.84
	var f := -half_l
	var b := half_l
	# Flat vertical cab-over nose, short overhangs, tall friendly stance.
	var rows := [
		[f, 0.98, hw * 0.94, 0.30],
		[f + 0.10, belt, hw, 0.25],
		[b - 0.10, belt, hw, 0.25],
		[b, 0.98, hw * 0.94, 0.30],
	]
	_hull(rows, ROLE_PAINT)
	_cabin(f + 0.08, f + 0.26, b - 0.14, b - 0.04, belt - 0.01, roof_y, hw * 0.95, hw * 0.84,
		[[0.34, 0.048], [0.68, 0.048]], ROLE_PAINT)
	if near:
		# Subtle white/cream roof cap & drip rail + sliding door track recess groove on flanks.
		_box(Vector3(0.0, roof_y + 0.02, 0.05), Vector3(hw * 1.62, 0.045, half_l * 1.72), ROLE_CREAM)
		for sd: float in [-1.0, 1.0]:
			_box(Vector3(sd * (hw + 0.006), 0.72, 0.42), Vector3(0.018, 0.032, 1.15), ROLE_TRIM)
			_box(Vector3(sd * (hw + 0.008), 0.84, -0.35), Vector3(0.022, 0.04, 0.12), ROLE_TRIM)
		_bumpers(f, b, hw * 0.98, 0.32, 0.46, ROLE_TRIM)
		_mirrors(hw, belt + 0.08, f + 0.26, ROLE_TRIM)
		# Adorable headlights right under the flat cab-over brow!
		for sd: float in [-1.0, 1.0]:
			_box(Vector3(sd * (hw - 0.19), 0.74, f - 0.014), Vector3(0.22, 0.16, 0.038), ROLE_HEADLIGHT)
			_box(Vector3(sd * (hw - 0.06), 0.74, f + 0.03), Vector3(0.06, 0.13, 0.09), ROLE_SIGNAL)
			_box(Vector3(sd * (hw - 0.17), 0.62, b + 0.014), Vector3(0.22, 0.18, 0.038), ROLE_TAILLIGHT)
		_box(Vector3(0.0, 0.74, f - 0.01), Vector3(hw * 0.78, 0.12, 0.03), ROLE_TRIM)
		_box(Vector3(0.0, 0.56, b + 0.01), Vector3(0.32, 0.14, 0.025), ROLE_CREAM)
		# Tiny cute wheels tucked right under the corners!
		_wheels(hw, 1.08, 0.265, false)
	else:
		_wheels_simple(hw, 1.08, 0.265)
	_underbody(hw * 0.82, half_l * 0.90, 0.24)
	return Vector2(hw, half_l)

## 6. Low, Wide 1986 Wedge Sports Coupe / Targa with louvered fastback rear deck & wing!
func _build_coupe(near: bool) -> Vector2:
	var half_l := 2.19
	var hw := 0.92
	var belt := 0.82
	var roof_y := 1.21
	var f := -half_l
	var b := half_l
	var rows := [
		[f, 0.52, hw * 0.88, 0.22],
		[f + 0.28, 0.64, hw * 0.98, 0.19],
		[-0.78, belt - 0.02, hw, 0.19],
		[0.95, belt + 0.06, hw, 0.20],
		[b - 0.12, 0.90, hw * 0.98, 0.24],
		[b, 0.85, hw * 0.94, 0.30],
	]
	_hull(rows, ROLE_PAINT)
	# Compact low teardrop greenhouse with thick sporty B/C targa hoop.
	_cabin(-0.84, -0.02, 0.66, 1.68, belt, roof_y, hw * 0.85, hw * 0.64,
		[[0.58, 0.085]], ROLE_PAINT)
	if near:
		# Iconic 1980s louvered black fastback rear window slats!
		for i in 5:
			var t := float(i + 1) / 6.0
			var lz := lerpf(0.72, 1.62, t)
			var ly := lerpf(roof_y - 0.02, belt + 0.07, t) + 0.015
			var lw := lerpf(hw * 0.62, hw * 0.80, t) * 1.92
			_box(Vector3(0.0, ly, lz), Vector3(lw, 0.028, 0.11), ROLE_TRIM)
		# Integrated rear wing spoiler on twin struts!
		_box(Vector3(0.0, 1.06, b - 0.24), Vector3(hw * 1.82, 0.042, 0.26), ROLE_PAINT)
		for sd: float in [-1.0, 1.0]:
			_box(Vector3(sd * (hw * 0.68), 0.96, b - 0.24), Vector3(0.06, 0.18, 0.12), ROLE_TRIM)
		# Sleek black wedge bumpers + chin lip + pop-up headlight seams + amber front fogs.
		_bumpers(f, b, hw * 0.96, 0.27, 0.42, ROLE_TRIM)
		_mirrors(hw, belt + 0.07, -0.58, ROLE_PAINT)
		for sd: float in [-1.0, 1.0]:
			# Pop-up lamp pod lids on the sloping wedge nose.
			_box(Vector3(sd * (hw - 0.28), 0.62, f + 0.26), Vector3(0.32, 0.022, 0.28), ROLE_TRIM)
			_box(Vector3(sd * (hw - 0.22), 0.46, f - 0.012), Vector3(0.28, 0.08, 0.03), ROLE_SIGNAL)
			_box(Vector3(sd * (hw + 0.008), 0.50, 0.0), Vector3(0.02, 0.045, half_l * 1.72), ROLE_TRIM)
		# Full-width dark-framed 80s wedge ruby taillight bar!
		_box(Vector3(0.0, 0.72, b + 0.012), Vector3(hw * 1.76, 0.16, 0.035), ROLE_TRIM)
		_box(Vector3(0.0, 0.73, b + 0.020), Vector3(hw * 1.66, 0.10, 0.025), ROLE_TAILLIGHT)
		_box(Vector3(0.0, 0.52, b + 0.012), Vector3(0.38, 0.12, 0.025), ROLE_CREAM)
		_wheels(hw, 1.24, 0.315, false)
	else:
		_wheels_simple(hw, 1.24, 0.315)
	_underbody(hw * 0.84, half_l * 0.92, 0.19)
	return Vector2(hw, half_l)

# ------------------------------------------------------------------ shared sculpting helpers

## Sculpted beveled hull from nose-to-tail cross-sections: [z, belt_y, half_width, sill_y].
func _hull(rows: Array, role: int) -> void:
	for i in rows.size() - 1:
		var a: Array = rows[i]
		var b: Array = rows[i + 1]
		for sd: float in [-1.0, 1.0]:
			var pa := [
				Vector3(sd * a[2] * 0.93, a[3], a[0]),
				Vector3(sd * a[2], lerpf(a[3], a[1], 0.50), a[0]),
				Vector3(sd * a[2] * 0.96, a[1] - 0.03, a[0]),
				Vector3(sd * a[2] * 0.89, a[1], a[0]),
				Vector3(0.0, a[1] + 0.022, a[0]),
			]
			var pb := [
				Vector3(sd * b[2] * 0.93, b[3], b[0]),
				Vector3(sd * b[2], lerpf(b[3], b[1], 0.50), b[0]),
				Vector3(sd * b[2] * 0.96, b[1] - 0.03, b[0]),
				Vector3(sd * b[2] * 0.89, b[1], b[0]),
				Vector3(0.0, b[1] + 0.022, b[0]),
			]
			for j in 4:
				var u: Vector3 = pb[j] - pa[j]
				var v: Vector3 = pa[j + 1] - pa[j]
				var n := u.cross(v).normalized()
				if n.dot(Vector3(sd, 0.75, 0.0)) < 0.0:
					n = -n
				_quad(pa[j], pb[j], pb[j + 1], pa[j + 1], n, role)
	# Front & rear end caps.
	for e in [0, rows.size() - 1]:
		var r: Array = rows[e]
		var nz := -1.0 if e == 0 else 1.0
		_quad(
			Vector3(-r[2] * 0.93, r[3], r[0]),
			Vector3(r[2] * 0.93, r[3], r[0]),
			Vector3(r[2] * 0.93, r[1] - 0.02, r[0]),
			Vector3(-r[2] * 0.93, r[1] - 0.02, r[0]),
			Vector3(0.0, 0.0, nz), role
		)

## Raked tinted glass cabin with solid roof, corner A/D pillars, top header rail, and side B/C pillars.
func _cabin(z0: float, r0: float, r1: float, z1: float, y0: float, y1: float, wb: float, wr: float, pillars: Array, pillar_role: int) -> void:
	var a := [Vector3(-wb, y0, z0), Vector3(wb, y0, z0), Vector3(wb, y0, z1), Vector3(-wb, y0, z1)]
	var b := [Vector3(-wr, y1, r0), Vector3(wr, y1, r0), Vector3(wr, y1, r1), Vector3(-wr, y1, r1)]
	_quad(b[0], b[1], b[2], b[3], Vector3.UP, pillar_role)
	for i in 4:
		var j := (i + 1) % 4
		var n: Vector3 = (a[j] - a[i]).cross(b[i] - a[i]).normalized()
		if n.y < 0.0:
			n = -n
		_quad(a[i], a[j], b[j], b[i], n, ROLE_GLASS)
		# Crisp painted corner pillars & roof header rail offset slightly outward to avoid z-fighting.
		var w := 0.072
		var o := n * 0.008
		var e0: Vector3 = (a[j] - a[i]).normalized() * w
		var e1: Vector3 = (b[j] - b[i]).normalized() * w
		_quad(a[i] + o, a[i] + e0 + o, b[i] + e1 + o, b[i] + o, n, pillar_role)
		_quad(a[j] - e0 + o, a[j] + o, b[j] + o, b[j] - e1 + o, n, pillar_role)
		_quad(b[i] + o, b[j] + o, b[j].lerp(a[j], 0.12) + o, b[i].lerp(a[i], 0.12) + o, n, pillar_role)
		if i % 2 == 1:
			for q: Array in pillars:
				var t: float = q[0] if i == 1 else 1.0 - q[0]
				var lo: Vector3 = a[i].lerp(a[j], t)
				var hi: Vector3 = b[i].lerp(b[j], t)
				var dz := Vector3(0.0, 0.0, q[1])
				_quad(lo - dz + o, lo + dz + o, hi + dz + o, hi - dz + o, n, pillar_role)

func _bumpers(f: float, b: float, hw: float, y0: float, y1: float, role: int) -> void:
	var bh := y1 - y0
	var yc := (y0 + y1) * 0.5
	_box(Vector3(0.0, yc, f - 0.04), Vector3(hw * 2.02, bh, 0.15), role)
	_box(Vector3(0.0, yc, b + 0.04), Vector3(hw * 2.02, bh, 0.15), role)

func _mirrors(hw: float, y: float, z: float, role: int) -> void:
	for sd: float in [-1.0, 1.0]:
		_box(Vector3(sd * (hw + 0.065), y, z), Vector3(0.11, 0.085, 0.075), role)
		_box(Vector3(sd * (hw + 0.01), y - 0.02, z), Vector3(0.05, 0.035, 0.04), ROLE_TRIM)

func _underbody(hw: float, hl: float, y: float) -> void:
	_box(Vector3(0.0, y * 0.72, 0.0), Vector3(hw * 2.0, y * 0.45, hl * 2.0), ROLE_TRIM)

## 3D tires, faceted chrome/alloy rims, and recessed dark wheel-arch backing discs.
## Front wheels encode (hub_x, hub_z) in UV and UV2.x = 1.0 for SF kerb-turning!
func _wheels(hw: float, wb: float, r: float, retro_dish: bool) -> void:
	var sides := 10
	for zc: float in [-wb, wb]:
		var is_front := zc < 0.0
		for sd: float in [-1.0, 1.0]:
			var hub := Vector2(sd * (hw - 0.11), zc)
			# Dark recessed wheel-arch cavity backing right against the body flank.
			_disc(Vector3(sd * (hw + 0.003), r + 0.02, zc), Vector3(sd, 0, 0), r * 1.15, sides, ROLE_TRIM)
			var ox := sd * (hw + 0.014)
			var ix := sd * (hw - 0.21)
			var c_out := Vector3(ox, r, zc)
			for i in sides:
				var a := TAU * i / sides
				var b := TAU * (i + 1) / sides
				var ca := Vector3(0.0, sin(a), cos(a))
				var cb := Vector3(0.0, sin(b), cos(b))
				var pa := Vector3(ox, r, zc) + ca * r
				var pb := Vector3(ox, r, zc) + cb * r
				var ia := Vector3(ix, r, zc) + ca * r
				var ib := Vector3(ix, r, zc) + cb * r
				# Tire tread cylinder.
				_quad(pa, pb, ib, ia, (ca + cb).normalized(), ROLE_TIRE, Rect2(), hub, is_front)
				# Tire outer sidewall ring (r .. 0.62*r).
				var ra := c_out + ca * (r * 0.62)
				var rb := c_out + cb * (r * 0.62)
				_quad(pa, pb, rb, ra, Vector3(sd, 0, 0), ROLE_TIRE, Rect2(), hub, is_front)
				# Rim face (retro solid dish hubcap for Buzz/Wagon, alternating spokes for others).
				var rim_col := Color(0.56, 0.57, 0.59, 0.2) if (retro_dish or i % 2 == 0) else Color(0.18, 0.19, 0.21, 1.0)
				var rim_n := (Vector3(sd, 0, 0) + (ca + cb) * 0.14).normalized()
				_tri(c_out + Vector3(sd * 0.018, 0, 0), ra, rb, rim_n, ROLE_RIM, rim_col, hub, is_front)

## Lightweight wheels for far LOD (Vegas).
func _wheels_simple(hw: float, wb: float, r: float) -> void:
	for zc: float in [-wb, wb]:
		for sd: float in [-1.0, 1.0]:
			_disc(Vector3(sd * (hw + 0.01), r, zc), Vector3(sd, 0, 0), r, 6, ROLE_TIRE)

func _disc(center: Vector3, normal: Vector3, radius: float, sides: int, role: int) -> void:
	var n := normal.normalized()
	var u := n.cross(Vector3.UP if absf(n.y) < 0.9 else Vector3.RIGHT).normalized()
	var v := n.cross(u).normalized()
	for i in sides:
		var a := TAU * i / sides
		var b := TAU * (i + 1) / sides
		var p0 := center + (u * cos(a) + v * sin(a)) * radius
		var p1 := center + (u * cos(b) + v * sin(b)) * radius
		_tri(center, p0, p1, n, role)

func _box(center: Vector3, size: Vector3, role: int) -> void:
	var h := size * 0.5
	for ax in 3:
		for sg: float in [-1.0, 1.0]:
			var n := Vector3.ZERO
			n[ax] = sg
			var u := Vector3.ZERO
			u[(ax + 1) % 3] = h[(ax + 1) % 3]
			var v := Vector3.ZERO
			v[(ax + 2) % 3] = h[(ax + 2) % 3]
			var o := center + n * h[ax]
			_quad(o - u - v, o + u - v, o + u + v, o - u + v, n, role)

# ------------------------------------------------------------------ low-level geometry & shader encoding

func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, role: int, uv_rect := Rect2(0, 0, 1, 1), hub := Vector2.ZERO, is_front := false) -> void:
	var u0 := uv_rect.position
	var u1 := Vector2(uv_rect.end.x, uv_rect.position.y)
	var u2 := uv_rect.end
	var u3 := Vector2(uv_rect.position.x, uv_rect.end.y)
	_tri_uv(a, b, c, n, role, Color.WHITE, u0, u1, u2, hub, is_front)
	_tri_uv(a, c, d, n, role, Color.WHITE, u0, u2, u3, hub, is_front)

func _tri(a: Vector3, b: Vector3, c: Vector3, n: Vector3, role: int, custom_col := Color.WHITE, hub := Vector2.ZERO, is_front := false) -> void:
	_tri_uv(a, b, c, n, role, custom_col, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, hub, is_front)

func _tri_uv(a: Vector3, b: Vector3, c: Vector3, n: Vector3, role: int, custom_col: Color, ua: Vector2, ub: Vector2, uc: Vector2, hub: Vector2, is_front: bool) -> void:
	var pts := [a, b, c]
	var uvs := [ua, ub, uc]
	# Godot front faces wind clockwise when viewed from outside.
	var order := [0, 1, 2]
	if (b - a).cross(c - a).dot(n) > 0.0:
		order = [0, 2, 1]
	for idx: int in order:
		var enc := _encode(role, custom_col, uvs[idx], hub, is_front)
		_v.append(pts[idx])
		_n.append(n)
		_c.append(enc[0])
		_u.append(enc[1])
		_w.append(enc[2])

## Translate semantic part role into the target world's exact vertex-color / UV / UV2 contract.
func _encode(role: int, custom_col: Color, uv: Vector2, hub: Vector2, is_front: bool) -> Array:
	match _mode:
		"sf":
			var col := Color(1, 1, 1, 1)
			match role:
				ROLE_PAINT: col = Color(1.0, 1.0, 1.0, 1.0)
				ROLE_CREAM: col = Color(0.90, 0.87, 0.78, 1.0)
				ROLE_GLASS: col = Color(0.022, 0.028, 0.038, 0.0)
				ROLE_TRIM: col = Color(0.032, 0.033, 0.037, 1.0)
				ROLE_CHROME: col = Color(0.56, 0.57, 0.59, 0.2)
				ROLE_HEADLIGHT: col = Color(0.82, 0.80, 0.72, 0.2)
				ROLE_TAILLIGHT: col = Color(0.46, 0.025, 0.02, 0.2)
				ROLE_SIGNAL: col = Color(0.74, 0.30, 0.03, 0.2)
				ROLE_WOOD: col = Color(0.24, 0.11, 0.045, 1.0)
				ROLE_TIRE: col = Color(0.024, 0.025, 0.028, 1.0)
				ROLE_RIM: col = custom_col
			return [col, hub if is_front else Vector2.ZERO, Vector2(1.0 if is_front else 0.0, 0.0)]
		"miami":
			var col := Color(1, 1, 1, 1)
			var rm := Vector2(0.24, 0.15)
			match role:
				ROLE_PAINT: col = Color(1.0, 1.0, 1.0, 1.0); rm = Vector2(0.24, 0.15)
				ROLE_CREAM: col = Color(0.84, 0.80, 0.70, 0.0); rm = Vector2(0.24, 0.08)
				ROLE_GLASS: col = Color(0.012, 0.016, 0.022, 0.0); rm = Vector2(0.05, 0.0)
				ROLE_TRIM: col = Color(0.016, 0.016, 0.019, 0.0); rm = Vector2(0.78, 0.0)
				ROLE_CHROME: col = Color(0.62, 0.62, 0.64, 0.0); rm = Vector2(0.20, 0.90)
				ROLE_HEADLIGHT: col = Color(0.76, 0.75, 0.68, 0.0); rm = Vector2(0.08, 0.35)
				ROLE_TAILLIGHT: col = Color(0.38, 0.012, 0.012, 0.0); rm = Vector2(0.14, 0.0)
				ROLE_SIGNAL: col = Color(0.66, 0.22, 0.02, 0.0); rm = Vector2(0.18, 0.0)
				ROLE_WOOD: col = Color(0.18, 0.085, 0.032, 0.0); rm = Vector2(0.46, 0.0)
				ROLE_TIRE: col = Color(0.014, 0.014, 0.016, 0.0); rm = Vector2(0.88, 0.0)
				ROLE_RIM: col = Color(custom_col.r, custom_col.g, custom_col.b, 0.0); rm = Vector2(0.24, 0.85)
			return [col, rm, Vector2.ZERO]
		"vegas":
			var col := Color(1, 1, 1, 1)
			var kind := 0.0
			match role:
				ROLE_PAINT: col = Color(1.0, 1.0, 1.0, 1.0); kind = 2.0
				ROLE_CREAM: col = Color(0.85, 0.81, 0.72, 0.0); kind = 2.0
				ROLE_GLASS: col = Color(0.02, 0.025, 0.032, 0.0); kind = 3.0
				ROLE_TRIM: col = Color(0.024, 0.024, 0.028, 0.0); kind = 0.0
				ROLE_CHROME: col = Color(0.55, 0.56, 0.58, 0.0); kind = 3.0
				ROLE_HEADLIGHT: col = Color(0.76, 0.75, 0.68, 0.0); kind = 3.0
				ROLE_TAILLIGHT: col = Color(0.40, 0.015, 0.015, 0.0); kind = 3.0
				ROLE_SIGNAL: col = Color(0.68, 0.24, 0.02, 0.0); kind = 3.0
				ROLE_WOOD: col = Color(0.20, 0.095, 0.038, 0.0); kind = 0.0
				ROLE_TIRE: col = Color(0.02, 0.02, 0.022, 0.0); kind = 0.0
				ROLE_RIM: col = Color(custom_col.r, custom_col.g, custom_col.b, 0.0); kind = 3.0
			return [col, Vector2.ZERO, Vector2(kind, 0.0)]
		"valley":
			var col := Color.WHITE
			var part := 0.0
			match role:
				ROLE_PAINT: col = Color.WHITE; part = 1.0
				ROLE_CREAM: col = Color(0.85, 0.81, 0.72); part = 0.0
				ROLE_GLASS: col = Color(0.025, 0.032, 0.042); part = 3.0
				ROLE_TRIM: col = Color(0.028, 0.028, 0.032); part = 0.0
				ROLE_CHROME: col = Color(0.56, 0.57, 0.59); part = 8.0
				ROLE_HEADLIGHT: col = Color(0.82, 0.80, 0.72); part = 3.0
				ROLE_TAILLIGHT: col = Color(0.42, 0.02, 0.018); part = 3.0
				ROLE_SIGNAL: col = Color(0.72, 0.26, 0.02); part = 3.0
				ROLE_WOOD: col = Color(0.22, 0.105, 0.042); part = 0.0
				ROLE_TIRE: col = Color(0.024, 0.024, 0.028); part = 0.0
				ROLE_RIM: col = Color(custom_col.r, custom_col.g, custom_col.b); part = 8.0
			return [col, Vector2.ZERO, Vector2(part, 0.0)]
		"houses":
			var part := 0.0
			match role:
				ROLE_PAINT: part = 0.0
				ROLE_CREAM: part = 4.0
				ROLE_GLASS: part = 1.0
				ROLE_TRIM: part = 2.0
				ROLE_CHROME: part = 3.0
				ROLE_HEADLIGHT: part = 4.0
				ROLE_TAILLIGHT: part = 5.0
				ROLE_SIGNAL: part = 5.0
				ROLE_WOOD: part = 7.0
				ROLE_TIRE: part = 2.0
				ROLE_RIM: part = 3.0 if custom_col.r > 0.35 else 2.0
			return [Color.WHITE, uv, Vector2(part, 0.0)]
		"roadside":
			var col := _paint
			var kind := 14.0 # RoadsideMesh.CAR
			var param := 0.0
			match role:
				ROLE_PAINT: col = _paint; kind = 14.0; param = 0.0
				ROLE_CREAM: col = Color(0.94, 0.91, 0.84); kind = 14.0; param = 0.0
				ROLE_GLASS: col = Color(0.05, 0.06, 0.08); kind = 15.0; param = 0.0
				ROLE_TRIM: col = Color(0.11, 0.115, 0.125); kind = 0.0; param = 0.78
				ROLE_CHROME: col = Color(0.84, 0.86, 0.88); kind = 5.0; param = 0.0
				ROLE_HEADLIGHT: col = Color(0.92, 0.90, 0.82); kind = 5.0; param = 0.0
				ROLE_TAILLIGHT: col = Color(0.70, 0.08, 0.08); kind = 14.0; param = 0.0
				ROLE_SIGNAL: col = Color(0.84, 0.44, 0.10); kind = 14.0; param = 0.0
				ROLE_WOOD: col = Color(0.46, 0.25, 0.12); kind = 0.0; param = 0.50
				ROLE_TIRE: col = Color(0.08, 0.08, 0.09); kind = 0.0; param = 0.90
				ROLE_RIM:
					if custom_col.r > 0.35:
						col = Color(0.78, 0.80, 0.82); kind = 5.0; param = 0.0
					else:
						col = Color(0.22, 0.23, 0.25); kind = 0.0; param = 0.60
			return [col, uv, Vector2(kind, param)]
	return [Color.WHITE, uv, Vector2.ZERO]

func _commit(mat: Material) -> ArrayMesh:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = _v
	a[Mesh.ARRAY_NORMAL] = _n
	a[Mesh.ARRAY_COLOR] = _c
	a[Mesh.ARRAY_TEX_UV] = _u
	a[Mesh.ARRAY_TEX_UV2] = _w
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	mesh.surface_set_material(0, mat)
	return mesh

func _add_shadow_surface(mesh: ArrayMesh, shadow_mat: Material, hw: float, hl: float) -> void:
	var sx := hw + 0.26
	var sz := hl + 0.22
	var sv := PackedVector3Array([
		Vector3(-sx, 0.02, -sz), Vector3(sx, 0.02, -sz), Vector3(sx, 0.02, sz),
		Vector3(-sx, 0.02, -sz), Vector3(sx, 0.02, sz), Vector3(-sx, 0.02, sz),
	])
	var sn := PackedVector3Array([Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP])
	var sc := PackedColorArray([Color.BLACK, Color.BLACK, Color.BLACK, Color.BLACK, Color.BLACK, Color.BLACK])
	var su := PackedVector2Array([
		Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1),
		Vector2(-1, -1), Vector2(1, 1), Vector2(-1, 1),
	])
	var sa := []
	sa.resize(Mesh.ARRAY_MAX)
	sa[Mesh.ARRAY_VERTEX] = sv
	sa[Mesh.ARRAY_NORMAL] = sn
	sa[Mesh.ARRAY_COLOR] = sc
	sa[Mesh.ARRAY_TEX_UV] = su
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, sa)
	mesh.surface_set_material(1, shadow_mat)
