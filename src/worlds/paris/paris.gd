extends "res://src/worlds/real_city/real_city.gd"
## Central Paris: Champs-Élysées, Arc de Triomphe, Place de la Concorde, Eiffel Tower,
## Pont Alexandre III, Grand Palais, Louvre Glass Pyramid, Notre-Dame de Paris & Seine Quays.
## Golden twilight after light rain, warm Haussmann limestone, right-hand traffic.
## Places for --place=: champs_elysees eiffel concorde louvre seine notre_dame alexandre_iii

const LK := preload("res://src/landmarks/landmark_kit.gd")
const BRIDGE_DECK := {"pont_alexandre_iii": "alexandre_iii"}
const BEACON_SHADER := """shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
global uniform float night;
varying float u;
varying float v;
void vertex() { u = UV.x; v = UV.y; }
void fragment() {
	float radial = pow(max(1.0 - abs(u * 2.0 - 1.0), 0.0), 3.4);
	float along = pow(max(1.0 - v, 0.0), 1.8) * smoothstep(0.0, 0.06, v);
	ALBEDO = vec3(1.0, 0.93, 0.76) * radial * along * 0.28 * smoothstep(0.35, 0.85, night);
	ALPHA = 1.0;
}"""

static var goto := ""
var _eiffel_beacon: Node3D

func _init() -> void:
	data_dir = "res://data/paris"
	start_place = goto
	ground_radius = 950.0
	detail_radius = 400.0
	lod_radius = 1600.0
	LK.apply_defaults(20.0, 0.55)

func _extras() -> void:
	Plants.prepare()
	# Classic Parisian grand boulevard plane & chestnut/maple trees!
	kit.trees = LK.validate_species(["plane", "maple", "plane"])
	kit.tree_height = 10.5
	_add_landmarks()
	_add_horizon()

func _add_landmarks() -> void:
	var lat0: float = meta.origin[1]
	var lon0: float = meta.origin[0]
	var mats := ParisLandmarks.materials()
	for e: Dictionary in ParisLandmarks.ENTRIES:
		var p := ParisLandmarks.to_map(e.lat, e.lon, lat0, lon0)
		var opts := {}
		if BRIDGE_DECK.has(e.id) and meta.decks.has(BRIDGE_DECK[e.id]):
			var d: Dictionary = meta.decks[BRIDGE_DECK[e.id]]
			opts.deck = LK.bridge_deck(d, p, deg_to_rad(e.heading))
			opts.half = float(d.get("half", 11.0))
		var y := 0.0 if e.sea else ground_y(p.x, p.y)
		add_model(
			e.id,
			ParisLandmarks.xform(e, y, lat0, lon0),
			func(lod: int) -> Dictionary: return ParisLandmarks.build(e.id, lod, opts),
			mats,
			ParisLandmarks.lod_near(e),
			ParisLandmarks.lod_mid(e)
		)

	# Calm sweeping twin searchlight beams rotating atop the Eiffel Tower summit (y = 297.5m)!
	var ef := ParisLandmarks.entry("eiffel_tower")
	var ep := ParisLandmarks.to_map(ef.lat, ef.lon, lat0, lon0)
	_eiffel_beacon = _build_eiffel_beacon()
	_eiffel_beacon.position = Vector3(ep.x - Game.origin_x, ground_y(ep.x, ep.y) + 297.5, ep.y - Game.origin_z)
	add_child(_eiffel_beacon)

## Outer Paris arrondissements + La Défense skyline gleaming WNW past Arc de Triomphe!
## Every DistantCity carpet's 0.75 * size floor stays strictly outside Paris map bounds
## (x in [-3072, +3072], z in [-1536, +2048]) so no dark horizon slab intrudes above streets.
func _add_horizon() -> void:
	add_child(DistantCity.many([
		["downtown", -6400, -2950, {"height": 185.0, "scale": 0.65, "seed": 1986, "y": 18.0, "glow": 1.1}], # La Défense along Axe Historique!
		["carpet", -9000,   500, {"size": Vector2(7600, 9500),  "count": 7500, "y": 14.0, "floor": true}],   # West Paris:  floor x in [-14700, -3300]
		["carpet",  9000,   200, {"size": Vector2(7600, 9500),  "count": 7500, "y": 12.0, "floor": true}],   # East Paris:  floor x in [+3300, +14700]
		["carpet",     0, -7000, {"size": Vector2(16000, 7000), "count": 9000, "y": 18.0, "floor": true}],   # North Paris: floor z in [-12250, -1750]
		["carpet",     0,  7900, {"size": Vector2(16000, 7500), "count": 9000, "y": 14.0, "floor": true}],   # South Paris: floor z in [+2275, +13525]
		["town",    2200, -4800, {"seed": 7, "y": 24.0, "tall": 0.7}], # Montmartre ridge glow
		["downtown",   0,  4600, {"height": 150.0, "scale": 0.35, "seed": 14, "y": 15.0, "glow": 0.7}], # Montparnasse direction
	], {"water_y": 0.0, "dome": 0.65}))

func _process(dt: float) -> void:
	super(dt)
	if is_instance_valid(_eiffel_beacon):
		# Calm majestic rotation: ~16 seconds per full turn (strictly slow & atmospheric!)
		_eiffel_beacon.rotate_y(dt * 0.38)

## Dual opposing soft volumetric-look searchlight cones sweeping the night sky from the Eiffel summit.
func _build_eiffel_beacon() -> Node3D:
	var root := Node3D.new()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var L := 1650.0
	var r0 := 2.4
	var r1 := 72.0
	for dir_s: float in [-1.0, 1.0]:
		# Two crossed quads per beam so it reads cleanly from every camera angle
		for tilt: float in [0.0, PI * 0.5]:
			var u_ax := Vector3(cos(tilt), sin(tilt), 0.0)
			var a := -u_ax * r0
			var b :=  u_ax * r0
			var c := Vector3(0.0, -35.0, dir_s * L) + u_ax * r1
			var d := Vector3(0.0, -35.0, dir_s * L) - u_ax * r1
			for tri: Array in [[a, Vector2(0, 0)], [b, Vector2(1, 0)], [c, Vector2(1, 1)], [a, Vector2(0, 0)], [c, Vector2(1, 1)], [d, Vector2(0, 1)]]:
				st.set_uv(tri[1])
				st.add_vertex(tri[0])
	var sh := Shader.new()
	sh.code = BEACON_SHADER
	var mat := ShaderMaterial.new()
	mat.shader = sh
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	return root
