extends "res://src/worlds/real_city/real_city.gd"
## Cape Town: Chapman's Peak Drive carved sandstone half-tunnels -> Hout Bay -> Twelve Apostles ->
## Camps Bay beachfront palms -> Clifton -> Sea Point -> Green Point Lighthouse & Cape Town Stadium ->
## Table Mountain (1,085 m monolith with drifting "Tablecloth" cloud veil & Upper Cableway Station).
## Traffic keeps left (South Africa). Golden-hour South Atlantic sunset by default.
## Places for --place=: chapmans_peak, camps_bay, clifton, hout_bay, sea_point, signal_hill, waterfront.

const LK := preload("res://src/landmarks/landmark_kit.gd")
const CT_SOLID := ["road", "sidewalk", "terrain", "concrete", "stone"]
const CT_FLAT := ["flood"]

var _haze_clock := 0.0
var _lighthouse_beam: Node3D = null

func _init() -> void:
	data_dir = "res://data/cape_town"
	ground_radius = 1400.0
	detail_radius = 460.0
	lod_radius = 2200.0
	# Default atmosphere: golden-hour South Atlantic sunset (amber-ochre sandstone vs deep cobalt ocean)!
	LK.apply_defaults(18.0, 0.15)

func _extras() -> void:
	Plants.prepare()
	# Authentic Cape Peninsula flora (verified keys in src/foliage/plants.gd)
	kit.trees = LK.validate_species(["fan_palm", "eucalyptus", "date_palm", "monterey_cypress"])
	kit.tree_height = 10.5
	# Textured stratified Table Mountain sandstone shader for baked Chapman's Peak half-tunnel overhangs & cliffside parapets!
	var stone_sh := Shader.new()
	stone_sh.code = """shader_type spatial;
#include "res://src/atmosphere/shaders/common.gdshaderinc"
varying vec3 wp;
varying vec3 wn;
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz + vec3(world_origin.x, 0.0, world_origin.y);
	wn = normalize(mat3(MODEL_MATRIX) * NORMAL);
}
void fragment() {
	vec3 n = normalize(wn);
	float strata = texture(noise_tex, vec2(wp.y / 6.0 + texture(noise_tex, wp.xz / 40.0).r * 0.25, 0.37)).g;
	vec4 macro = texture(noise_tex, wp.xz / 24.0 + wp.y * 0.05);
	vec4 fine = texture(asphalt_tex, (wp.xz + wp.xy) * 0.35);
	vec3 rust = vec3(0.30, 0.21, 0.15);
	vec3 ochre = vec3(0.46, 0.35, 0.24);
	vec3 grey = vec3(0.26, 0.24, 0.22);
	vec3 col = mix(rust, ochre, strata * 0.65 + macro.r * 0.35);
	col = mix(col, grey, smoothstep(0.65, 0.95, n.y) * 0.45);
	col *= 0.80 + 0.35 * fine.b;
	float damp = wetness * 0.55;
	ALBEDO = col * mix(1.0, 0.58, damp);
	ROUGHNESS = mix(0.92, 0.56, damp);
}"""
	var stone_mat := ShaderMaterial.new()
	stone_mat.shader = stone_sh
	stone_mat.set_shader_parameter("noise_tex", load(CityMaterials.TEXTURES + "noise.res"))
	stone_mat.set_shader_parameter("asphalt_tex", load(CityMaterials.TEXTURES + "asphalt.res"))
	kit.mats.stone = stone_mat
	kit.mats.concrete = kit._std(Color(0.42, 0.39, 0.35), 0.88)
	kit.mats.flood = kit._glow(Color(1.0, 0.72, 0.30), 3.8, 0.0)
	kit.mats.flood.set_shader_parameter("always", 0.50)
	_add_landmarks()
	_add_tablecloth()
	_add_lighthouse_beam()
	_add_horizon()

func _process(dt: float) -> void:
	super(dt)
	# Slow calm rotating volumetric beam on Green Point Lighthouse (~0.11 Hz, well below 1 Hz)
	if is_instance_valid(_lighthouse_beam):
		_lighthouse_beam.rotate_y(dt * 0.72)
	_haze_clock -= dt
	if _haze_clock <= 0.0:
		_haze_clock = 0.5
		CapeTownLandmarks.set_haze(lerpf(0.00028, 0.00054, Game.night_amount()), 1e5)

func _add_landmarks() -> void:
	var lon0 := float(meta.origin[0])
	var lat0 := float(meta.origin[1])
	var lm_mats := CapeTownLandmarks.materials()
	# Precompute Upper Cableway Station map position so Lower Station cables connect to the exact summit lip!
	var up_e := CapeTownLandmarks.entry("table_mountain_upper")
	var up_p := CapeTownLandmarks.to_map(up_e.lat, up_e.lon, lat0, lon0)
	var up_y := ground_y(up_p.x, up_p.y)

	for e: Dictionary in CapeTownLandmarks.ENTRIES:
		var p := CapeTownLandmarks.to_map(e.lat, e.lon, lat0, lon0)
		var gy := 0.0 if e.sea else ground_y(p.x, p.y)
		var t := CapeTownLandmarks.xform(e, gy, lat0, lon0)
		var drop := 4.0 if e.sea else LK.slope_drop(t, ground_y, gy, e.foot, 4.0, 5.0)
		var opts := {"drop": drop}
		if e.id == "table_mountain_lower":
			# Express Upper Station vector in Lower Station's local frame (heading 180 deg)
			var local_up := t.affine_inverse() * Vector3(up_p.x, up_y, up_p.y)
			opts["top_dx"] = local_up.x
			opts["top_dy"] = local_up.y
			opts["top_dz"] = local_up.z
		add_model(e.id, t, func(lod: int) -> Dictionary: return CapeTownLandmarks.build(e.id, lod, opts), lm_mats, CapeTownLandmarks.lod_near(e), CapeTownLandmarks.lod_mid(e))

## Subtle painterly translucent "Tablecloth" cloud veil drifting softly over Table Mountain's flat summit plateau!
func _add_tablecloth() -> void:
	var lon0 := float(meta.origin[0])
	var lat0 := float(meta.origin[1])
	# Center across Table Mountain's sheer northern/western tabletop lip so the Tablecloth spills visibly toward Camps Bay & City Bowl!
	var p := CapeTownLandmarks.to_map(-33.9610, 18.4095, lat0, lon0)
	var summit_y := maxf(ground_y(p.x, p.y), 1030.0)

	var mat := ShaderMaterial.new()
	mat.shader = load("res://src/landmarks/cape_town/shaders/tablecloth.gdshader")
	mat.set_shader_parameter("noise_tex", load(CityMaterials.TEXTURES + "noise.res"))

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Build 3 soft stacked undulating cloud drapes spanning 3.6 km x 2.3 km across the flat summit plateau,
	# curving gracefully downward 175 m along the northern & western cliff lip like the real Cape Town Tablecloth!
	var nx := 20
	var nz := 14
	var span_x := 3600.0
	var span_z := 2300.0
	for layer in 3:
		var y_off := -10.0 + layer * 26.0
		var verts: Array[Vector3] = []
		var uvs: Array[Vector2] = []
		var cols: Array[Color] = []
		for iz in nz + 1:
			var v := float(iz) / float(nz)
			var lz := (v - 0.5) * span_z
			for ix in nx + 1:
				var u := float(ix) / float(nx)
				var lx := (u - 0.5) * span_x
				# Spill smoothly down the northern (-Z) and western (-X) Table Mountain precipice!
				var north_spill := smoothstep(0.35, 0.0, v)
				var west_spill := smoothstep(0.35, 0.0, u)
				var spill := maxf(north_spill, west_spill * 0.85)
				var drape_y := y_off + (1.0 - spill) * 38.0 - spill * spill * (175.0 + layer * 20.0)
				# Gentle organic summit mound
				var dome := sin(u * PI) * sin(v * PI) * (46.0 + layer * 14.0)
				verts.append(Vector3(lx, drape_y + dome, lz))
				uvs.append(Vector2(u, v))
				# R channel modulates opacity (thicker on the flat tabletop, delicate wisps on the spilling curtain)
				var alpha_w := lerpf(1.0, 0.50, spill) * (0.95 if layer == 1 else 0.65)
				cols.append(Color(alpha_w, 1.0, 1.0, 1.0))
		for iz in nz:
			for ix in nx:
				var i00 := iz * (nx + 1) + ix
				var i10 := i00 + 1
				var i01 := i00 + (nx + 1)
				var i11 := i01 + 1
				for idx: int in [i00, i10, i11, i00, i11, i01]:
					st.set_color(cols[idx])
					st.set_uv(uvs[idx])
					st.set_normal(Vector3.UP)
					st.add_vertex(verts[idx])
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = Vector3(p.x - Game.origin_x, summit_y + 16.0, p.y - Game.origin_z)
	mi.rotation.y = deg_to_rad(14.0)
	add_child(mi)

## Rotating twin volumetric searchlight beams on Green Point Lighthouse!
func _add_lighthouse_beam() -> void:
	var lon0 := float(meta.origin[0])
	var lat0 := float(meta.origin[1])
	var e := CapeTownLandmarks.entry("green_point_light")
	var p := CapeTownLandmarks.to_map(e.lat, e.lon, lat0, lon0)
	var gy := ground_y(p.x, p.y)

	var pivot := Node3D.new()
	pivot.position = Vector3(p.x - Game.origin_x, gy + 21.8, p.y - Game.origin_z)

	var shader := Shader.new()
	shader.code = """shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
global uniform float night;
void fragment() {
	float dusk = smoothstep(0.0, 0.42, night + 0.16);
	float along = pow(clamp(1.0 - UV.y, 0.0, 1.0), 1.8);
	float edge = pow(abs(dot(normalize(NORMAL), normalize(VIEW))), 1.2);
	ALBEDO = vec3(1.0, 0.90, 0.62) * along * edge * 0.45 * dusk;
	ALPHA = 1.0;
}"""
	var mat := ShaderMaterial.new()
	mat.shader = shader

	for dir: float in [-1.0, 1.0]:
		var cone := CylinderMesh.new()
		cone.top_radius = 1.2
		cone.bottom_radius = 22.0
		cone.height = 380.0
		cone.radial_segments = 14
		cone.cap_top = false
		cone.cap_bottom = false
		var mi := MeshInstance3D.new()
		mi.mesh = cone
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.rotation_degrees = Vector3(90.0 * dir, 0.0, 0.0)
		mi.position = Vector3(0.0, -3.5, dir * 190.0)
		pivot.add_child(mi)

	add_child(pivot)
	_lighthouse_beam = pivot

## Distant lights across Table Bay (Bloubergstrand / Milnerton) and Cape Flats / Southern Suburbs inland.
## Every DistantCity carpet's 0.75 * size floor stays strictly outside Cape Town map bounds
## (x in [-5120, +4864], z in [-10496, +11008]) so no dark horizon slab intrudes over the City Bowl or coast.
func _add_horizon() -> void:
	add_child(DistantCity.many([
		["carpet",  7200, -15250, {"size": Vector2(12000, 6000),  "count": 4800, "grid": 0.20, "y": 14.0}], # Bloubergstrand / Milnerton: floor z in [-19750, -10750]
		["town",    6200, -13000, {"seed": 19, "y": 8.0}],
		["carpet", 12650,  -3500, {"size": Vector2(10000, 14000), "count": 6200, "grid": 0.25, "y": 24.0}], # Southern Suburbs / Cape Flats: floor x in [+5150, +20150]
		["town",    7500,   6800, {"seed": 29, "y": 16.0}],                                                  # Noordhoek / Fish Hoek south
	], {"water_y": 0.0, "dome": 0.45}))

## Worker thread: include baked Chapman's Peak rock-cut sandstone half-tunnel overhangs, cliffside parapets,
## amber gallery ceiling lights, and Cape Town's coastal palms, eucalyptus/pine trees & fynbos scrub!
func _build(key: String) -> void:
	if key[0] != "g":
		super(key)
		return
	var out := {}
	if not _quitting:
		var data := pack.read(key)
		out.meshes = [
			[Pack.mesh(data, CT_SOLID, kit.mats), true],
			[Pack.mesh(data, CT_FLAT, kit.mats), false],
		]
		for n: String in data:
			if n.begins_with("mm_"):
				out[n] = data[n].to_float32_array()
		_plant_cape_town(out)
	_lock.lock()
	_done.append([key, out])
	_lock.unlock()

func _plant_cape_town(out: Dictionary) -> void:
	var planted: Array[Node3D] = []
	for spec: Array in [
		["mm_tree",  ["eucalyptus", "aus_pine", "white_pine", "monterey_cypress"], 11.0, 1450.0],
		["mm_palm",  ["fan_palm", "date_palm"], 12.0, 1400.0],
		["mm_scrub", ["scrub", "scrub", "shrub"], 1.8, 720.0],
	]:
		if out.has(spec[0]):
			planted.append_array(Plants.place_mixed(spec[1], out[spec[0]], spec[2], {"view": spec[3]}))
			out.erase(spec[0])
	if not planted.is_empty():
		out.plants = planted
