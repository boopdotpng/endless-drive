extends RefCounted
## Lightweight stylized London street props (1 draw call per prop type via MultiMesh):
## - Iconic British Red K6 Telephone Boxes (warm glowing glass booths at night)
## - Classic London Red Double-Decker Routemaster Buses (warm lit upper & lower decks, cream stripe, headlights/taillights)

const PROP_SHADER := """shader_type spatial;
global uniform float night;
// COLOR.rgb albedo; COLOR.a < 0.5 marks an emissive part (glow energy scaled by (1.0 - COLOR.a * 2.0)).
void fragment() {
	vec3 c = COLOR.rgb;
	ALBEDO = c;
	ROUGHNESS = 0.42;
	METALLIC = 0.12;
	if (COLOR.a < 0.5) {
		float glow = clamp((0.5 - COLOR.a) * 14.0, 1.0, 8.0);
		EMISSION = c * glow * mix(0.25, 1.0, night);
		ROUGHNESS = 0.18;
	}
}"""

static var _mat: ShaderMaterial

static func material() -> ShaderMaterial:
	if _mat == null:
		var s := Shader.new()
		s.code = PROP_SHADER
		_mat = ShaderMaterial.new()
		_mat.shader = s
	return _mat

static func _box(st: SurfaceTool, center: Vector3, size: Vector3, c: Color) -> void:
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
			var pts := [o - u - v, o + u - v, o + u + v, o - u + v]
			var flip: bool = (pts[1] - pts[0]).cross(pts[2] - pts[0]).dot(n) > 0.0
			for tri: Array in ([ [0, 2, 1], [0, 3, 2] ] if flip else [ [0, 1, 2], [0, 2, 3] ]):
				for idx: int in tri:
					st.set_normal(n)
					st.set_color(c)
					st.add_vertex(pts[idx])

## Classic British Red K6 Telephone Box (~0.95m x 0.95m x 2.5m).
static func phone_box_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var red := Color(0.74, 0.06, 0.07, 1.0)
	var dark := Color(0.10, 0.10, 0.11, 1.0)
	var white := Color(0.92, 0.90, 0.85, 1.0)
	var booth_glow := Color(1.0, 0.80, 0.42, 0.25)   # warm glowing phone booth interior!

	# Black cast-iron base plinth
	_box(st, Vector3(0.0, 0.12, 0.0), Vector3(0.98, 0.24, 0.98), dark)
	# Red corner pillars & solid lower kick-plate
	_box(st, Vector3(0.0, 0.46, 0.0), Vector3(0.92, 0.46, 0.92), red)
	for sx: float in [-0.41, 0.41]:
		for sz: float in [-0.41, 0.41]:
			_box(st, Vector3(sx, 1.38, sz), Vector3(0.14, 1.50, 0.14), red)
	# Glowing glazed booth core (shines softly through the red mullions!)
	_box(st, Vector3(0.0, 1.38, 0.0), Vector3(0.76, 1.38, 0.76), booth_glow)
	# Horizontal red mullions
	for my: float in [1.05, 1.42, 1.78]:
		_box(st, Vector3(0.0, my, 0.0), Vector3(0.90, 0.05, 0.90), red)
	# Illuminated white "TELEPHONE" transom band
	_box(st, Vector3(0.0, 2.16, 0.0), Vector3(0.90, 0.16, 0.90), Color(1.0, 0.96, 0.86, 0.28))
	# Iconic K6 stepped & domed red cast-iron roof
	_box(st, Vector3(0.0, 2.30, 0.0), Vector3(0.96, 0.14, 0.96), red)
	_box(st, Vector3(0.0, 2.43, 0.0), Vector3(0.80, 0.14, 0.80), red)
	_box(st, Vector3(0.0, 2.52, 0.0), Vector3(0.54, 0.08, 0.54), white)
	st.index()
	var m := st.commit()
	m.surface_set_material(0, material())
	return m

## Iconic London Red Double-Decker Routemaster Bus (2.45m wide x 4.4m tall x 8.8m long, facing -Z).
static func double_decker_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var red := Color(0.78, 0.06, 0.07, 1.0)
	var cream := Color(0.92, 0.88, 0.78, 1.0)
	var dark := Color(0.11, 0.11, 0.12, 1.0)
	var chrome := Color(0.76, 0.78, 0.80, 1.0)
	var win_glow := Color(1.0, 0.84, 0.52, 0.26)     # warm glowing interior decks!
	var dest_glow := Color(1.0, 0.88, 0.58, 0.16)    # bright illuminated destination blind!
	var head_glow := Color(1.0, 0.95, 0.80, 0.05)    # headlights
	var tail_glow := Color(1.0, 0.10, 0.06, 0.08)    # tail lights

	# Dark chassis & 4 wheel blocks
	_box(st, Vector3(0.0, 0.45, 0.0), Vector3(2.30, 0.34, 8.40), dark)
	for sx: float in [-1.12, 1.12]:
		for sz: float in [-2.65, 2.45]:
			_box(st, Vector3(sx, 0.48, sz), Vector3(0.32, 0.94, 0.94), dark)

	# Lower deck red skirt + front engine bonnet (half-cab Routemaster look!)
	_box(st, Vector3(0.0, 0.95, 0.15), Vector3(2.42, 0.82, 8.30), red)
	_box(st, Vector3(-0.62, 1.05, -4.18), Vector3(1.12, 0.86, 0.65), red)
	_box(st, Vector3(-0.62, 1.02, -4.52), Vector3(0.84, 0.62, 0.08), chrome) # radiator grille

	# Lower deck glowing passenger windows
	_box(st, Vector3(0.0, 1.76, 0.10), Vector3(2.36, 0.84, 7.60), win_glow)
	# Red window pillars along lower deck
	for sz: float in [-3.4, -1.7, 0.0, 1.7, 3.4]:
		_box(st, Vector3(0.0, 1.76, sz), Vector3(2.43, 0.86, 0.24), red)

	# Classic cream mid-deck waist band!
	_box(st, Vector3(0.0, 2.34, 0.0), Vector3(2.46, 0.36, 8.68), cream)
	_box(st, Vector3(0.0, 2.66, 0.0), Vector3(2.45, 0.34, 8.66), red)

	# Upper deck glowing passenger windows
	_box(st, Vector3(0.0, 3.30, 0.0), Vector3(2.38, 0.96, 8.35), win_glow)
	for sz: float in [-3.8, -2.1, -0.4, 1.3, 3.0, 4.1]:
		_box(st, Vector3(0.0, 3.30, sz), Vector3(2.44, 0.98, 0.24), red)

	# Rounded red upper roof crown
	_box(st, Vector3(0.0, 3.96, 0.0), Vector3(2.42, 0.38, 8.64), red)
	_box(st, Vector3(0.0, 4.24, 0.0), Vector3(2.14, 0.22, 8.20), red)

	# Illuminated front destination blind ("PICCADILLY / WESTMINSTER") + headlights + tail lights!
	_box(st, Vector3(0.0, 2.48, -4.36), Vector3(1.55, 0.34, 0.08), dest_glow)
	_box(st, Vector3(-0.88, 0.98, -4.53), Vector3(0.28, 0.22, 0.08), head_glow)
	_box(st, Vector3( 0.88, 0.98, -4.33), Vector3(0.28, 0.22, 0.08), head_glow)
	_box(st, Vector3(-0.92, 0.98,  4.35), Vector3(0.26, 0.26, 0.08), tail_glow)
	_box(st, Vector3( 0.92, 0.98,  4.35), Vector3(0.26, 0.26, 0.08), tail_glow)

	st.index()
	var m := st.commit()
	m.surface_set_material(0, material())
	return m
