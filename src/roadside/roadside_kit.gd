class_name RoadsideKit
## Motels, diners, gas stations and stranger things, built from a seed.
##
##   var data := RoadsideKit.build("motel_l", "keys", 1234, 0)   # any thread; lod 0 near, 1 middle, 2 far
##   var node := RoadsideKit.to_node(kind, region, seed)          # all three LODs and visibility ranges
##
## build() returns {surfaces: [solid arrays, neon arrays], size: Vector2(along the road, depth), solids: Array[AABB],
## name}. Local frame: origin on the ground in the middle of the road-facing edge; +Z looks at the road, the lot
## reaches back to z = -size.y. The lot carries its own ground slab with a 2.5 m skirt, so mild slopes are fine.
## pick(region, seed) gives a kind that suits a region. Every name is invented.

const KINDS: Array[String] = ["motel_l", "motel_two", "diner_car", "diner_googie", "gas", "bait", "drive_in", "ice_cream", "laundromat", "liquor", "giant"]
const REGIONS: Array[String] = ["miami", "keys", "california", "appalachia", "desert", "city"]
const SIZES := {
	"motel_l": Vector2(50, 40), "motel_two": Vector2(48, 36), "diner_car": Vector2(34, 26), "diner_googie": Vector2(36, 28), "gas": Vector2(38, 28),
	"bait": Vector2(28, 22), "drive_in": Vector2(74, 78), "ice_cream": Vector2(24, 18), "laundromat": Vector2(26, 22), "liquor": Vector2(24, 20), "giant": Vector2(30, 24),
}
const ODDS := {
	"miami": {"motel_two": 3, "motel_l": 2, "diner_googie": 2, "gas": 2, "ice_cream": 2, "laundromat": 1, "liquor": 2, "giant": 1.5},
	"keys": {"motel_l": 3, "motel_two": 1, "bait": 3, "ice_cream": 1.5, "gas": 1.5, "liquor": 1, "giant": 2, "diner_car": 0.7},
	"california": {"motel_l": 2, "motel_two": 2, "diner_googie": 3, "gas": 2, "drive_in": 1.2, "liquor": 2, "laundromat": 1, "ice_cream": 1, "giant": 1.5},
	"appalachia": {"motel_l": 2.5, "diner_car": 2, "gas": 2.5, "bait": 1.5, "drive_in": 1.2, "ice_cream": 1.5, "giant": 1.2},
	"desert": {"motel_l": 3, "diner_googie": 1.5, "diner_car": 2, "gas": 3, "drive_in": 1.2, "giant": 2.5, "liquor": 0.6},
	"city": {"diner_car": 3, "laundromat": 2.5, "liquor": 3, "gas": 2, "motel_two": 1.5, "ice_cream": 0.5},
}
## walls, trim, roof, doors: sRGB hex. wall/roof: material kinds. neon: main, second, third.
const LOOKS := {
	"miami": {"walls": ["f4c6cf", "bfe6dc", "f7e2b8", "cfd9f2"], "trims": ["ffffff", "2fa7a0", "f08aa5"], "doors": ["2fa7a0", "f0788c", "f2b05a"], "roof": "e8e2d8", "wall": 1, "neon": ["ff2f8f", "18d2ff", "ffb03a"], "ground": "8a8f6a", "names": ["Flamingo", "Coral Court", "Seabreeze", "La Palma", "Blue Lagoon", "Sunray"]},
	"keys": {"walls": ["bfe8e0", "fbe3a6", "f6c2b0", "f3f1e6"], "trims": ["ffffff", "e9746a", "3a93b8"], "doors": ["3a93b8", "e9746a", "f3c24a"], "roof": "c9d2d2", "wall": 2, "neon": ["20e0d0", "ff5f7a", "ffd23a"], "ground": "b5a884", "names": ["Conch Cove", "Pelican", "Tarpon", "Mile Zero", "Sea Grape", "Key Lime"]},
	"california": {"walls": ["e6d2b0", "d9b48c", "e9e2cf", "c7cdb4"], "trims": ["7a4a2b", "f3ece0", "2d7f86"], "doors": ["c9502c", "2d7f86", "d99a2b"], "roof": "8c5a40", "wall": 1, "neon": ["ff4a2a", "2ad4ff", "ffc030"], "ground": "a08c66", "names": ["Sandpiper", "El Rancho", "Astro", "Golden Poppy", "Mission Bell", "Satellite"]},
	"appalachia": {"walls": ["7c5236", "8b6a4a", "6d4630", "9a7b5a"], "trims": ["efe6d2", "3e5a3a", "7c2b22"], "doors": ["3e5a3a", "7c2b22", "2f4a63"], "roof": "4a4f45", "wall": 17, "neon": ["ff5a28", "4affa0", "ffd890"], "ground": "5f6b42", "names": ["Whippoorwill", "Pine Ridge", "Laurel Gap", "Fox Hollow", "Blue Haze", "Trillium"]},
	"desert": {"walls": ["e3c39a", "f0ded0", "d99f7c", "c8d8d0"], "trims": ["2b8f8c", "b5412c", "fff3df"], "doors": ["2b8f8c", "b5412c", "e2a83a"], "roof": "b98b66", "wall": 1, "neon": ["ff3a3a", "25e0e8", "ffb428"], "ground": "b08a62", "names": ["Roadrunner", "Red Mesa", "Wagon Wheel", "Starlite", "Thunderbird Rock", "Coyote"]},
	"city": {"walls": ["8d4a3a", "6c6f76", "b0a596", "3f4a5a"], "trims": ["dcdcdc", "b32a2a", "2a2d34"], "doors": ["b32a2a", "20506a", "3a3d44"], "roof": "4b4b4e", "wall": 4, "neon": ["ff2050", "28b8ff", "b050ff"], "ground": "55585a", "names": ["Night Owl", "Metro", "Blue Moon", "Lucky Star", "Corner", "Capri"]},
}
const PETROL := ["COMET", "REDBIRD", "ZEPHYR", "BIG DIPPER"]
const CAR_COLORS := ["8a1f1c", "2c4a7a", "d8cfb8", "6e4a2c", "3f6b5a", "b9bcc0", "c9a04a", "24262a", "7f9fb0", "a8552c"]
const RANGES := [0.0, 110.0, 320.0, 1500.0]

static var _solid: ShaderMaterial
static var _neon: ShaderMaterial

static func pick(region: String, seed_v: int) -> String:
	var odds: Dictionary = ODDS.get(region, ODDS.desert)
	var sum := 0.0
	for k: String in odds:
		sum += odds[k]
	var r := _rng(seed_v, "pick").randf() * sum
	for k: String in odds:
		r -= odds[k]
		if r <= 0.0:
			return k
	return "motel_l"

static func size_of(kind: String) -> Vector2:
	return SIZES.get(kind, Vector2(30, 24))

static func build(kind: String, region: String, seed_v: int, lod := 0) -> Dictionary:
	var k := Maker.new(kind, region if LOOKS.has(region) else "desert", seed_v, lod)
	k.make()
	return {"surfaces": k.m.arrays(), "size": size_of(kind), "solids": k.m.solids, "car_solids": k.car_solids, "name": k.title}

static func materials() -> Array[Material]:
	if _solid == null:
		CityMaterials.ensure_globals()
		_solid = ShaderMaterial.new()
		_solid.shader = load("res://src/roadside/roadside.gdshader")
		_solid.set_shader_parameter("noise_tex", load("res://src/atmosphere/textures/noise.res"))
		_solid.set_shader_parameter("asphalt_tex", load("res://src/atmosphere/textures/asphalt.res"))
		_neon = ShaderMaterial.new()
		_neon.shader = load("res://src/roadside/roadside_neon.gdshader")
		_neon.set_shader_parameter("words", NeonText.words_texture())
	return [_solid, _neon]

## ArrayMesh from build(). Safe on a worker once materials() has run on the main thread.
static func to_mesh(data: Dictionary) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var mats := materials()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data.surfaces[0], [], {}, Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	mesh.surface_set_material(0, mats[0])
	if data.surfaces[1].size():
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data.surfaces[1], [], {}, Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
		mesh.surface_set_material(1, mats[1])
	return mesh

static func to_node(kind: String, region: String, seed_v: int) -> Node3D:
	var meshes: Array[ArrayMesh] = []
	for lod in 3:
		meshes.append(to_mesh(build(kind, region, seed_v, lod)))
	return assemble(meshes)

static func assemble(meshes: Array[ArrayMesh]) -> Node3D:
	var root := Node3D.new()
	for lod in 3:
		var mi := MeshInstance3D.new()
		mi.mesh = meshes[lod]
		mi.visibility_range_begin = RANGES[lod]
		mi.visibility_range_end = RANGES[lod + 1]
		mi.visibility_range_begin_margin = 6.0 if lod > 0 else 0.0
		mi.visibility_range_end_margin = 6.0
		if lod > 0:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)
	return root

static func _rng(seed_v: int, salt: String) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = hash([seed_v, salt])
	return r


class Maker:
	const M := preload("res://src/roadside/roadside_mesh.gd")
	var m: RoadsideMesh
	var kind: String
	var region: String
	var r: RandomNumberGenerator      ## Layout: same draws at every LOD.
	var d: RandomNumberGenerator      ## Small details, LOD 0 and 1 only.
	var look: Dictionary
	var size: Vector2
	var title := ""
	var wall: Color
	var trim: Color
	var door: Color
	var roof: Color
	var wk: int
	var n1: Color
	var n2: Color
	var n3: Color
	var near: bool                    ## LOD 0
	var mid: bool                     ## LOD 0 or 1
	var car_solids: Array = []        ## Oriented parked-car colliders: [Transform3D, Vector3_size], root space.

	func _init(kind_v: String, region_v: String, seed_v: int, lod: int) -> void:
		kind = kind_v
		region = region_v
		m = RoadsideMesh.new(lod)
		near = lod == 0
		mid = lod < 2
		r = RoadsideKit._rng(seed_v, kind)
		d = RoadsideKit._rng(seed_v, kind + "details")
		look = RoadsideKit.LOOKS[region]
		size = RoadsideKit.size_of(kind)
		wall = Color(look.walls[r.randi() % look.walls.size()])
		trim = Color(look.trims[r.randi() % look.trims.size()])
		door = Color(look.doors[r.randi() % look.doors.size()])
		roof = Color(look.roof)
		wk = look.wall
		var o := r.randi() % 3
		n1 = _burn(look.neon[o], 0.0)
		n2 = _burn(look.neon[(o + 1) % 3], 0.0)
		n3 = _burn(look.neon[(o + 2) % 3], 0.0)
		title = look.names[r.randi() % look.names.size()]

	## alpha 1 keeps a sign burning by day.
	func _burn(hex: String, a: float) -> Color:
		return Color(Color(hex), a)

	func day(c: Color) -> Color:
		return Color(c, 1.0)

	func make() -> void:
		call("_" + kind)

	# ------------------------------------------------------------ shared pieces

	## Slab with a skirt, verge strips, and the lot surface.
	func lot(col := Color("4a4a4c"), surface := RoadsideMesh.ASPHALT) -> void:
		var w := size.x * 0.5
		m.quad(Vector3(-w, 0, 0), Vector3(w, 0, 0), Vector3(w, 0, -size.y), Vector3(-w, 0, -size.y), surface, col, 0.0, Vector2(-w, 0))
		var g := Color(look.ground)
		var ring := [Vector2(-w, 0), Vector2(w, 0), Vector2(w, -size.y), Vector2(-w, -size.y)]
		var c := Vector2(0, -size.y * 0.5)
		for i in 4:
			var a: Vector2 = ring[i]
			var b: Vector2 = ring[(i + 1) % 4]
			var ao := a + (a - c).sign() * 2.4
			var bo := b + (b - c).sign() * 2.4
			m.quad(Vector3(ao.x, -4.5, ao.y), Vector3(bo.x, -4.5, bo.y), Vector3(b.x, 0, b.y), Vector3(a.x, 0, a.y), RoadsideMesh.GRAVEL, g, 0.0, Vector2.ZERO, false)

	## Tall lamp over the lot with a pool of light under it.
	func lot_light(p: Vector3, col := Color("ffc98a")) -> void:
		m.light(p + Vector3(0, 5.2, 0.9), col, 1.7, 5.0)
		if mid:
			m.post(p, 7.0, 0.07, RoadsideMesh.PAINT, Color("6d7074"), 6)
			m.box(p + Vector3(-0.05, 6.95, 0), p + Vector3(0.05, 7.03, 1.2), RoadsideMesh.PAINT, Color("6d7074"), 0.4)
			m.box(p + Vector3(-0.16, 6.86, 0.7), p + Vector3(0.16, 6.96, 1.4), RoadsideMesh.LAMP, col, 6.0)

	func bed(x0: float, x1: float, z0: float, z1: float, col := Color(0, 0, 0, 0)) -> void:
		var g := Color(look.ground) if col.a == 0.0 else col
		m.box(Vector3(x0, 0, z0), Vector3(x1, 0.12, z1), RoadsideMesh.GRAVEL, g, 0.0, "y")
		if near:
			for e in [[x0 - 0.12, x1 + 0.12, z0 - 0.12, z0], [x0 - 0.12, x1 + 0.12, z1, z1 + 0.12], [x0 - 0.12, x0, z0, z1], [x1, x1 + 0.12, z0, z1]]:
				m.box(Vector3(e[0], 0, e[2]), Vector3(e[1], 0.18, e[3]), RoadsideMesh.PAINT, Color("c4beb0"), 0.8, "y")

	func stripe(a: Vector3, b: Vector3, wide := 0.1) -> void:
		if not mid:
			return
		var s := (b - a).cross(Vector3.UP).normalized() * wide * 0.5
		var up := Vector3.UP * 0.012
		m.quad(a + s + up, b + s + up, b - s + up, a - s + up, RoadsideMesh.PAINT, Color("cfcabb"), 0.7, Vector2.ZERO, false)

	## Parking bays along X, noses towards -Z (or +Z), with some cars.
	func bays(x0: float, x1: float, z: float, back := -1.0, full := 0.4) -> void:
		var n := int((x1 - x0) / 2.8)
		for i in n + 1:
			stripe(Vector3(x0 + i * 2.8, 0, z), Vector3(x0 + i * 2.8, 0, z + back * 5.0))
		for i in n:
			if d.randf() < full:
				car(Vector3(x0 + (i + 0.5) * 2.8 + d.randf_range(-0.15, 0.15), 0, z + back * (2.5 + d.randf_range(-0.3, 0.3))), (PI if d.randf() < 0.75 else 0.0) + (0.0 if back > 0.0 else PI) + d.randf_range(-0.04, 0.04))

	## Stylized parked cars from the shared ParkedCars kit (buzz, sedan, hatch, wagon, kei_van, coupe).
	## Heading: 0 has the nose at -Z. Records oriented collision box for solid parking lots.
	func car(p: Vector3, yaw: float, type := -1) -> void:
		const ORDER := ["sedan", "wagon", "kei_van", "hatch", "buzz", "coupe"]
		var model: String = ParkedCars.MODELS[d.randi() % ParkedCars.MODELS.size()] if type < 0 else ORDER[posmod(type, ORDER.size())]
		var col := Color(RoadsideKit.CAR_COLORS[d.randi() % RoadsideKit.CAR_COLORS.size()])
		var car_xf := m.xf * Transform3D(Basis(Vector3.UP, yaw), p)
		car_solids.append([car_xf, ParkedCars.box_size(model)])
		if not mid:
			return
		var keep := m.xf
		m.xf = car_xf
		var sz := ParkedCars.emit_into_roadside(m, model, col, near)
		# Soft dark contact shadow pad under the parked car.
		var hw := sz.x * 0.52
		var hl := sz.z * 0.51
		m.quad(Vector3(-hw, 0.03, hl), Vector3(hw, 0.03, hl), Vector3(hw, 0.03, -hl), Vector3(-hw, 0.03, -hl), RoadsideMesh.PAINT, Color("050505"), 0.95, Vector2.ZERO, false)
		m.xf = keep

	func lamp(p: Vector3, col := Color("ffd9a0"), energy := 1.0, r0 := 0.11) -> void:
		if near:
			m.ellipsoid(p, Vector3.ONE * r0, RoadsideMesh.LAMP, col, 5.0, 6)
		m.light(p + Vector3(0, 0, 0.12), col, 0.8 * energy, 1.7)

	## Fluorescent strip under a soffit.
	func strip(p: Vector3, l: float, col := Color("e9fff4"), energy := 1.0, along_z := false) -> void:
		var h := Vector3(0.09, 0.03, l * 0.5) if along_z else Vector3(l * 0.5, 0.03, 0.09)
		m.box(p - h, p + h, RoadsideMesh.LAMP, col, 4.5 * energy, "Y")
		m.light(p - Vector3(0, 0.2, 0), col, 1.1 * energy, 2.6)

	func window(x: float, y: float, z: float, w: float, h: float, col: Color, lit: bool, frame := Color.WHITE) -> void:
		var c := Color(col, 1.0 if lit else 0.0)
		m.quad(Vector3(x, y, z + 0.03), Vector3(x + w, y, z + 0.03), Vector3(x + w, y + h, z + 0.03), Vector3(x, y + h, z + 0.03), RoadsideMesh.WINDOW, c, d.randf(), Vector2.ZERO, false)
		if lit:
			m.light(Vector3(x + w * 0.5, y + h * 0.4, z + 0.3), Color("ffb870"), 0.30, 1.1)
		if near:
			var f := 0.06
			for b in [[-f, -f, w + f, 0.0], [-f, h, w + f, h + f], [-f, 0.0, 0.0, h], [w, 0.0, w + f, h], [w * 0.5 - 0.025, 0.0, w * 0.5 + 0.025, h]]:
				m.box(Vector3(x + b[0], y + b[1], z), Vector3(x + b[2], y + b[3], z + 0.08), RoadsideMesh.PAINT, frame, 0.5, "z")
			m.box(Vector3(x - 0.1, y - 0.13, z), Vector3(x + w + 0.1, y - 0.06, z + 0.14), RoadsideMesh.PAINT, frame, 0.6, "z")

	## Row of guest rooms on z facing +Z. Same call for both floors.
	func rooms(x0: float, x1: float, y: float, z: float, base := 0) -> void:
		var n := maxi(int((x1 - x0) / 4.1), 1)
		var w := (x1 - x0) / n
		for i in n:
			var x := x0 + i * w
			var flip := i % 2 == 1
			var dx := x + (0.35 if not flip else w - 1.25)
			var wx := x + (1.65 if not flip else 0.55)
			var lit := r.randf() < 0.52
			var cloth := Color(look.trims[i % 3]).lerp(Color("f2d8a8"), 0.55)
			if m.lod == 2:
				if lit:
					window(wx, y + 0.8, z, 1.9, 1.35, cloth, true)
				continue
			m.box(Vector3(dx, y, z), Vector3(dx + 0.9, y + 2.05, z + 0.05), RoadsideMesh.DOOR, door, 0.0, "zyY")
			window(wx, y + 0.8, z, 1.9, 1.35, cloth, lit, trim if wk != 17 else Color("efe6d2"))
			if near:
				m.box(Vector3(wx + 0.4, y + 0.22, z), Vector3(wx + 1.3, y + 0.66, z + 0.32), RoadsideMesh.CHROME, Color("9a9a94"), 0.05, "z")
				m.box(Vector3(dx + 0.76, y + 0.98, z + 0.05), Vector3(dx + 0.82, y + 1.04, z + 0.11), RoadsideMesh.CHROME, Color("e8c870"), 0.0, "z")
			var lx := dx + (1.12 if not flip else -0.22)
			lamp(Vector3(lx, y + 1.95, z + 0.13), Color("ffd29a"), 1.0 if (i + base) % 7 != 3 else 0.15)

	func flat_roof(x0: float, x1: float, z0: float, z1: float, y: float, fascia := 0.42) -> void:
		m.box(Vector3(x0, y, z0), Vector3(x1, y + fascia, z1), RoadsideMesh.PAINT, trim, 0.6)
		if near and x1 - x0 > 6.0:
			for i in 2:
				var p := Vector3(d.randf_range(x0 + 1.5, x1 - 2.5), y + fascia, d.randf_range(z0 + 1.0, maxf(z1 - 3.0, z0 + 1.1)))
				m.box(p, p + Vector3(1.3, 0.8, 1.0), RoadsideMesh.CHROME, Color("8f9290"), 0.12, "y")

	## Pitched roof with the ridge along X.
	func gable(x0: float, x1: float, z0: float, z1: float, y: float, rise: float, over := 0.5) -> void:
		var zm := (z0 + z1) * 0.5
		var k: int = RoadsideMesh.SEAM if region == "keys" else RoadsideMesh.SHINGLE
		m.quad(Vector3(x0 - over, y, z1), Vector3(x1 + over, y, z1), Vector3(x1 + over, y + rise, zm), Vector3(x0 - over, y + rise, zm), k, roof)
		m.quad(Vector3(x1 + over, y, z0), Vector3(x0 - over, y, z0), Vector3(x0 - over, y + rise, zm), Vector3(x1 + over, y + rise, zm), k, roof)
		m.box(Vector3(x0 - over, y - 0.18, z1 - 0.06), Vector3(x1 + over, y + 0.03, z1 + 0.03), RoadsideMesh.PAINT, trim, 0.6)
		m.quad(Vector3(x0 - over, y - 0.02, z0), Vector3(x1 + over, y - 0.02, z0), Vector3(x1 + over, y - 0.02, z1), Vector3(x0 - over, y - 0.02, z1), RoadsideMesh.PAINT, trim * 0.9, 0.8)
		for s: float in [x0, x1]:
			var a := Vector3(s, y, z1)
			var b := Vector3(s, y, z0)
			var c := Vector3(s, y + rise, zm)
			if s == x0:
				m.quad(b, a, c, c, wk, wall, 0.0, Vector2.ZERO, false)
			else:
				m.quad(a, b, c, c, wk, wall, 0.0, Vector2.ZERO, false)

	func top(x0: float, x1: float, z0: float, z1: float, y: float) -> void:
		if region in ["appalachia", "keys"]:
			gable(x0, x1, z0, z1, y, (z1 - z0) * (0.24 if region == "appalachia" else 0.20))
		else:
			flat_roof(x0 - 0.3, x1 + 0.3, z0 - 0.2, z1, y)

	func shop_front(x0: float, x1: float, y0: float, y1: float, z: float, tone: Color, style: float, spill := 1.0) -> void:
		var w := x1 - x0
		m.quad(Vector3(x0, y0, z), Vector3(x1, y0, z), Vector3(x1, y1, z), Vector3(x0, y1, z), RoadsideMesh.SHOP, Color(tone, style), w, Vector2(0, y0), false)
		var n := maxi(int(w / 1.7), 1)
		if mid:
			for i in n + 1:
				var x := x0 + w * i / n
				m.box(Vector3(x - 0.035, y0, z), Vector3(x + 0.035, y1, z + 0.07), RoadsideMesh.CHROME, Color("c9ccd0"), 0.0, "zyY")
			m.box(Vector3(x0, y1, z), Vector3(x1, y1 + 0.08, z + 0.09), RoadsideMesh.CHROME, Color("c9ccd0"), 0.0, "z")
			m.box(Vector3(x0, y0 - 0.08, z), Vector3(x1, y0, z + 0.09), RoadsideMesh.CHROME, Color("c9ccd0"), 0.0, "z")
		for i in clampi(int(w / 2.5), 1, 6):
			m.light(Vector3(x0 + (i + 0.5) * w / clampi(int(w / 2.5), 1, 6), 1.7, z + 0.5), Color("ffdfb0") if style > 0.3 and style < 0.7 else Color("dcffe8"), 0.75 * spill, 2.6)

	func poly(points: Array) -> PackedVector2Array:
		return PackedVector2Array(points)

	func rounded(half: Vector2, rad: float, at: Vector2) -> PackedVector2Array:
		var out := PackedVector2Array()
		var n := 5 if near else 2
		for c in 4:
			var o := Vector2((half.x - rad) * (1 if c < 2 else -1), (half.y - rad) * (1 if c == 1 or c == 2 else -1))
			for i in n + 1:
				var a := -PI * 0.5 + c * PI * 0.5 + i * PI * 0.5 / n
				out.append(at + o + Vector2(cos(a), sin(a)) * rad)
		return out

	func outline(p: PackedVector2Array, z: float, inset := 0.0) -> PackedVector3Array:
		if inset > 0.0:
			var o := Geometry2D.offset_polygon(p, -inset, Geometry2D.JOIN_ROUND)
			if o.size():
				p = o[0]
		var out := PackedVector3Array()
		for q in p:
			out.append(Vector3(q.x, q.y, z))
		out.append(out[0])
		return out

	## A board with its lettering and a tube round the edge. Local XY plane, front at z = 0.
	func board(p: PackedVector2Array, back: Color, rim: Color, rim_on := 1.0) -> void:
		m.plate(p, 0.0, 0.32, back, RoadsideMesh.PAINT, 0.35)
		if mid:
			m.tube(outline(p, 0.09, 0.13), 0.022, rim, rim_on)

	## NO VACANCY, the NO its own circuit: dead, or properly lit when full.
	func vacancy(at: Vector3, em: float) -> void:
		var full := r.randf() < 0.25
		var c := day(Color("ff2a2a"))
		var w := NeonText.word("VACANCY", "sans")
		var no := NeonText.word("NO", "sans")
		var a: float = (w.size.x - 0.5) * em
		var b: float = (no.size.x - 0.5) * em
		var gap := 0.35 * em
		var x := at.x - (a + b + gap) * 0.5
		m.word("NO", "sans", em, c, Vector3(x + b * 0.5, at.y, at.z), 1.0 if full else 0.0)
		m.word("VACANCY", "sans", em, c, Vector3(x + b + gap + a * 0.5, at.y, at.z), 1.0 if r.randf() < 0.75 else 0.55)

	## Runs the callable twice, for the two sides of a sign standing across the road's edge.
	func both(p: Vector3, draw: Callable) -> void:
		var keep := m.xf
		for s: float in [1.0, -1.0]:
			m.xf = keep * Transform3D(Basis(Vector3.UP, s * PI * 0.5), p + Vector3(s * 0.16, 0, 0))
			draw.call()
		m.xf = keep

	func star(p: Vector3, rad: float, col: Color, spikes := 8) -> void:
		for i in spikes:
			var a := PI * i / spikes
			var l := rad * (1.0 if i % 2 == 0 else 0.6)
			var o := Vector3(cos(a) * l, sin(a) * l, 0)
			m.tube([p - o, p + o], 0.024, col, 1.0, 1.0, false)
		m.light(p + Vector3(0, 0, 0.3), col, 1.2, 1.6)

	## Arrow made of bulbs: sweeps over the sign and dives at the lot (local -X is towards the road's far side).
	func bulb_arrow(from: Vector3, over: Vector3, tip: Vector3, col: Color) -> void:
		var pts := PackedVector3Array()
		for i in 13:
			var t := i / 12.0
			pts.append(from.lerp(over, t).lerp(over.lerp(tip, t), t))
		var dir := (pts[12] - pts[11]).normalized()
		var side := Vector3(-dir.y, dir.x, 0)
		var body := PackedVector2Array()
		for i in 13:
			var dd := (pts[mini(i + 1, 12)] - pts[maxi(i - 1, 0)]).normalized()
			body.append(Vector2(pts[i].x - dd.y * 0.17, pts[i].y + dd.x * 0.17))
		var back := PackedVector2Array()
		for i in range(12, -1, -1):
			var dd := (pts[mini(i + 1, 12)] - pts[maxi(i - 1, 0)]).normalized()
			back.append(Vector2(pts[i].x + dd.y * 0.17, pts[i].y - dd.x * 0.17))
		var h := pts[12]
		body.append(Vector2(h.x + side.x * 0.52, h.y + side.y * 0.52))
		body.append(Vector2(h.x + dir.x * 0.85, h.y + dir.y * 0.85))
		body.append(Vector2(h.x - side.x * 0.52, h.y - side.y * 0.52))
		body.append_array(back)
		m.plate(body, from.z, 0.12, Color("c22a20"), RoadsideMesh.PAINT, 0.35)
		var up := Vector3(0, 0, 0.05)
		var row := RoadsideMesh.along(pts, 0.30)
		row.append_array([h + dir * 0.55, h + side * 0.3 + dir * 0.12, h - side * 0.3 + dir * 0.12])
		for i in row.size():
			row[i] += up
		m.bulbs(row, 0.075, col)
		for i in range(1, 12, 3):
			m.light(pts[i] + Vector3(0, 0, 0.4), col, 0.35, 1.2)

	## The tall sign at the roadside. words: [[text, style, em, colour]...] under the name.
	func pylon(p: Vector3, type_word: String, small: Array, with_vacancy := false) -> void:
		var style: String = ["script", "casual", "script", "slab"][r.randi() % 4] if region != "city" else ["script", "deco"][r.randi() % 2]
		var form := r.randi() % 3
		var name_w := (NeonText.measure(title, style) + 0.1) * 1.35
		var em := minf(1.35, 1.35 * 6.6 / name_w)
		var w: float = maxf(NeonText.measure(title, style) * em + 1.2, 3.4)
		var back := [Color("1d2a3a"), Color("3a1424"), Color("12332f"), Color("2b1d3a")][r.randi() % 4] as Color
		if r.randf() < 0.35:
			back = door.darkened(0.45)
		var y := 6.6 if form != 2 else 5.8
		var steel := Color("5a5d62")
		# Posts are shared by both faces.
		var fin := type_word.length() <= 6 and form != 1
		for z: float in ([-0.9, 0.9] if form == 1 else [0.35]):
			m.box(p + Vector3(-0.13, 0, z - 0.13), p + Vector3(0.13, y + (2.2 if form == 0 else 0.4), z + 0.13), RoadsideMesh.PAINT, steel, 0.4, "y")
		if mid:
			bed(p.x - 0.9, p.x + 0.9, p.z - 1.9, p.z + 1.9)
			for i in 5:
				shrub(p + Vector3(d.randf_range(-0.6, 0.6), 0.1, d.randf_range(-1.6, 1.6)), d.randf_range(0.25, 0.5))
		both(p, func() -> void:
			var h := 0.95 * em
			var tag := {0: poly([Vector2(-w * 0.5, y - h), Vector2(w * 0.5 - 0.5, y - h + 0.25), Vector2(w * 0.5 + 0.2, y + h + 0.35), Vector2(-w * 0.5 + 0.5, y + h)]), 1: rounded(Vector2(w * 0.5, h), h * 0.55, Vector2(0, y)), 2: rounded(Vector2(w * 0.5, h), 0.25, Vector2(0, y))}[form] as PackedVector2Array
			board(tag, back, n2)
			m.word(title, style, em, n1, Vector3(0, y + (0.1 if form == 0 else 0.0), 0.10), 1.0)
			var low := y - h
			if fin:
				var tem := minf(0.92, (low - 0.9) / type_word.length())
				var th := type_word.length() * tem + 0.35
				# Vertical letters on a fin; the lower boards sit beside it.
				var top_y := low + 0.05
				var fx := w * 0.5 - 0.75
				m.plate(poly([Vector2(fx - 0.55, top_y - th), Vector2(fx + 0.55, top_y - th - 0.25), Vector2(fx + 0.62, top_y + 0.1), Vector2(fx - 0.55, top_y)]), 0.0, 0.26, door.darkened(0.62) if form == 0 else back.lightened(0.05), RoadsideMesh.PAINT, 0.4)
				m.word(type_word, "deco", tem, day(n3), Vector3(fx, top_y - th * 0.5 - 0.02, 0.09), 1.0, true)
				low -= 0.25
			else:
				m.plate(rounded(Vector2(w * 0.42, 0.62), 0.12, Vector2(0, low - 0.68)), 0.0, 0.26, door.darkened(0.62), RoadsideMesh.PAINT, 0.4)
				var te := minf(1.0, w * 0.74 / NeonText.measure(type_word, "deco"))
				m.word(type_word, "deco", te, day(n3), Vector3(0, low - 0.68, 0.09))
				low -= 1.42
			var cx := -0.55 if fin else 0.0
			var bw := w * 0.5 - (0.75 if fin else 0.25)
			if with_vacancy:
				var ve := minf(0.5, bw * 2.0 / 7.6)
				m.plate(rounded(Vector2(bw, ve * 0.85), 0.1, Vector2(cx, low - ve * 0.9)), 0.0, 0.22, Color("101216"), RoadsideMesh.PAINT, 0.35)
				vacancy(Vector3(cx, low - ve * 0.9, 0.08), ve)
				low -= ve * 1.9
			for s: Array in small:
				var se: float = minf(s[1], bw * 1.75 / NeonText.measure(s[0], "sans"))
				m.plate(rounded(Vector2(bw * 0.92, se * 0.78), 0.08, Vector2(cx, low - se * 0.82)), 0.0, 0.2, Color("16181d"), RoadsideMesh.PAINT, 0.35)
				m.word(s[0], "sans", se, s[2], Vector3(cx, low - se * 0.82, 0.08), 1.0 if r.randf() < 0.8 else 0.55)
				low -= se * 1.72
			if form == 0:
				star(Vector3(-w * 0.5 + 0.5, y + h + 0.9, 0.0), 0.85, n3)
			if form != 1:
				var s := -signf(m.xf.basis.z.x)      ## The lot lies behind +Z on both faces.
				bulb_arrow(Vector3(-s * w * 0.35, y + h + 0.45, -0.3), Vector3(s * w * 0.62, y + h + 1.9, -0.3), Vector3(s * (w * 0.5 + 0.75), y - h * 0.6, -0.3), day(Color("ffd070"))))

	# ------------------------------------------------------------ plants

	func shrub(p: Vector3, s: float) -> void:
		var col := {"desert": Color("7d8a5c"), "california": Color("5f7a45"), "appalachia": Color("35552f")}.get(region, Color("3f7a44")) as Color
		if near:
			m.ellipsoid(p + Vector3.UP * s * 0.6, Vector3(s, s * 0.75, s), RoadsideMesh.LEAF, col, 0.0, 7)

	func plant(p: Vector3, tall := 1.0) -> void:
		match region:
			"miami", "keys", "california": palm(p, d.randf_range(6.0, 9.5) * tall)
			"appalachia": pine(p, d.randf_range(7.0, 12.0) * tall)
			"desert": cactus(p, d.randf_range(2.6, 4.6) * tall)
			_: shrub(p, 0.6)

	func palm(p: Vector3, h: float) -> void:
		var lean := Vector3(d.randf_range(-1, 1), 0, d.randf_range(-1, 1)) * 0.10 * h
		var spin := d.randf() * TAU
		if not mid:
			return
		var pts := PackedVector3Array()
		var rad := PackedVector2Array()
		for i in 5:
			var t := i / 4.0
			pts.append(p + lean * t * t + Vector3.UP * h * t)
			rad.append(Vector2.ONE * lerpf(0.20, 0.11, t))
		m.loft(pts, rad, 7 if near else 4, RoadsideMesh.SIDING, Color("8b7a62"))
		var top_p := pts[4]
		var n := 21 if near else 11
		for i in n:
			var a := spin + TAU * i / n
			var out := Vector3(cos(a), 0, sin(a))
			var rise := 1.0 - 1.35 * float(i % 4) / 3.0
			var l := 2.4 + 0.5 * (i % 2)
			var prev := top_p
			var wide := out.cross(Vector3.UP)
			var segs := 4 if near else 2
			for k in segs:
				var t := float(k + 1) / segs
				var q := top_p + out * l * t + Vector3.UP * (rise * t - 2.1 * t * t)
				var w0 := 0.27 * sin(PI * (0.18 + 0.82 * float(k) / segs))
				var w1 := 0.27 * sin(PI * (0.18 + 0.82 * t))
				for s: float in [-1.0, 1.0]:
					var e0 := prev + wide * s * w0 - Vector3.UP * w0 * 0.8
					var e1 := q + wide * s * w1 - Vector3.UP * w1 * 0.8
					var col := Color("3f6a34").lerp(Color("8a9a52"), 0.22 * (i % 4))
					m.quad(prev, q, e1, e0, RoadsideMesh.LEAF, col, 0.0, Vector2.ZERO, false)
					m.quad(q, prev, e0, e1, RoadsideMesh.LEAF, col, 0.0, Vector2.ZERO, false)
				prev = q

	func pine(p: Vector3, h: float) -> void:
		if not mid:
			return
		m.post(p, h * 0.3, 0.16, RoadsideMesh.PAINT, Color("4a3828"))
		var tiers := 6 if near else 3
		for i in tiers:
			var y := h * (0.12 + 0.88 * float(i) / tiers)
			var rad := h * 0.20 * (1.0 - float(i) / (tiers + 0.6)) + 0.2
			m.loft([p + Vector3.UP * y, p + Vector3.UP * (y + h * 1.35 / tiers)], [Vector2(rad, rad), Vector2(0.03, 0.03)], 9 if near else 5, RoadsideMesh.LEAF, Color("2c4a2f").lerp(Color("3d5f36"), float(i) / tiers))

	func cactus(p: Vector3, h: float) -> void:
		if not mid:
			return
		var col := Color("5d7a4a")
		var sides := 9 if near else 5
		m.loft([p, p + Vector3.UP * h * 0.9, p + Vector3.UP * h], [Vector2(0.22, 0.22), Vector2(0.21, 0.21), Vector2(0.05, 0.05)], sides, RoadsideMesh.LEAF, col)
		for s: float in [-1.0, 1.0]:
			var y := h * (0.40 if s < 0.0 else 0.52)
			m.loft([p + Vector3(0, y, 0), p + Vector3(s * 0.55, y + 0.05, 0), p + Vector3(s * 0.68, y + 0.3, 0), p + Vector3(s * 0.68, y + h * 0.3, 0), p + Vector3(s * 0.68, y + h * 0.34, 0)], [Vector2(0.13, 0.13), Vector2(0.14, 0.14), Vector2(0.14, 0.14), Vector2(0.14, 0.14), Vector2(0.03, 0.03)], sides, RoadsideMesh.LEAF, col)

	func string_lights(a: Vector3, b: Vector3, sag := 0.5) -> void:
		var pts := PackedVector3Array()
		var n := int(a.distance_to(b) / 0.7)
		for i in n + 1:
			var t := float(i) / n
			pts.append(a.lerp(b, t) - Vector3.UP * sag * 4.0 * t * (1.0 - t))
		m.bulbs(pts, 0.045, Color("ffdc9a"), 0.0)
		for i in 3:
			m.light(a.lerp(b, (i + 0.5) / 3.0) - Vector3.UP * sag, Color("ffcf88"), 0.45, 1.8)

	func umbrella_table(p: Vector3, a: Color, b: Color) -> void:
		if not mid:
			return
		m.post(p, 2.3, 0.025, RoadsideMesh.CHROME, Color.WHITE)
		m.disc(p + Vector3(0, 0.74, 0), Vector3.UP, 0.55, 10, RoadsideMesh.PAINT, Color("e8e4da"), 0.4)
		var n := 8
		for i in n:
			var a0 := TAU * i / n
			var a1 := TAU * (i + 1) / n
			var e0 := p + Vector3(cos(a0) * 1.25, 2.0, sin(a0) * 1.25)
			var e1 := p + Vector3(cos(a1) * 1.25, 2.0, sin(a1) * 1.25)
			var t := p + Vector3(0, 2.45, 0)
			var c := a if i % 2 else b
			m.quad(e1, e0, t, t, RoadsideMesh.PAINT, c, 0.8, Vector2.ZERO, false)
			m.quad(e0, e1, t, t, RoadsideMesh.PAINT, c * 0.8, 0.8, Vector2.ZERO, false)

	# ------------------------------------------------------------ stops

	func pool(x0: float, x1: float, z0: float, z1: float) -> void:
		var deck := Color("cfc6b4")
		m.box(Vector3(x0, 0, z0), Vector3(x1, 0.10, z1), RoadsideMesh.PAINT, deck, 0.8, "y")
		var a := Vector2(x0 + 1.8, z0 + 1.6)
		var b := Vector2(x1 - 1.8, z1 - 1.6)
		m.quad(Vector3(a.x, 0.125, b.y), Vector3(b.x, 0.125, b.y), Vector3(b.x, 0.125, a.y), Vector3(a.x, 0.125, a.y), RoadsideMesh.WATER, Color("20c8d8"), 0.0, a)
		m.light(Vector3((a.x + b.x) * 0.5, 0.5, (a.y + b.y) * 0.5), Color("30e0f0"), 1.5, 2.6)
		if not mid:
			return
		for e in [[a.x - 0.25, b.x + 0.25, a.y - 0.25, a.y], [a.x - 0.25, b.x + 0.25, b.y, b.y + 0.25], [a.x - 0.25, a.x, a.y, b.y], [b.x, b.x + 0.25, a.y, b.y]]:
			m.box(Vector3(e[0], 0.1, e[2]), Vector3(e[1], 0.17, e[3]), RoadsideMesh.PAINT, Color("f6f3ea"), 0.4, "y")
		# Low fence.
		if near:
			var c := Color("f0eee6")
			for z: float in [z0, z1]:
				m.box(Vector3(x0, 1.0, z - 0.02), Vector3(x1, 1.05, z + 0.02), RoadsideMesh.PAINT, c, 0.4)
				m.box(Vector3(x0, 0.3, z - 0.02), Vector3(x1, 0.34, z + 0.02), RoadsideMesh.PAINT, c, 0.4)
				for i in int((x1 - x0) / 0.5) + 1:
					var x := x0 + i * 0.5
					m.box(Vector3(x - 0.012, 0.1, z - 0.012), Vector3(x + 0.012, 1.02, z + 0.012), RoadsideMesh.PAINT, c, 0.4, "yY")
			for x: float in [x0, x1]:
				m.box(Vector3(x - 0.02, 1.0, z0), Vector3(x + 0.02, 1.05, z1), RoadsideMesh.PAINT, c, 0.4)
				for i in int((z1 - z0) / 0.5) + 1:
					var z := z0 + i * 0.5
					m.box(Vector3(x - 0.012, 0.1, z - 0.012), Vector3(x + 0.012, 1.02, z + 0.012), RoadsideMesh.PAINT, c, 0.4, "yY")
			for i in 4:                                    ## Loungers.
				var lx := a.x + 0.6 + i * (b.x - a.x - 1.2) / 3.0
				m.box(Vector3(lx - 0.3, 0.38, z0 + 0.15), Vector3(lx + 0.3, 0.44, z0 + 1.25), RoadsideMesh.PAINT, [n1, n2, trim][i % 3].lerp(Color.WHITE, 0.4), 0.7)
		umbrella_table(Vector3(x1 - 0.95, 0.1, z0 + 1.0), Color("f5efe2"), door)

	func _motel_l() -> void:
		lot()
		var h := 2.75
		var x0 := -23.0
		var x1 := 13.0
		var zb := -38.5
		var zf := -31.5
		# Long wing at the back, short wing down the left, office on the right corner.
		m.box(Vector3(x0, 0, zb), Vector3(x1, h, zf), wk, wall, 0.0, "yY", true)
		m.box(Vector3(x0, 0, zf), Vector3(x0 + 7.0, h, -14.0), wk, wall, 0.0, "yYz", true)
		m.box(Vector3(x0, 0.0, zf), Vector3(x1, 0.14, zf + 1.7), RoadsideMesh.PAINT, Color("b8b2a4"), 0.8, "y")
		rooms(x0 + 7.4, x1 - 0.3, 0.14, zf)
		var keep := m.xf
		m.xf = keep * Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(x0 + 7.0, 0, -14.0))
		m.box(Vector3(0, 0, 0), Vector3(17.5, 0.14, 1.7), RoadsideMesh.PAINT, Color("b8b2a4"), 0.8, "y")
		rooms(0.3, 15.6, 0.14, 0.0, 3)
		m.xf = keep
		var pitched := region in ["appalachia", "keys"]
		if pitched:
			gable(x0, x1, zb - 0.4, zf + 1.9, h + 0.05, 1.9)
			m.xf = keep * Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(x0 + 7.0, 0, -14.0))
			gable(0.0, 19.0, -7.4, 1.9, h + 0.06, 1.9)
			m.xf = keep
		else:
			flat_roof(x0 - 0.3, x1 + 0.3, zb - 0.3, zf + 1.9, h)
			flat_roof(x0 - 0.3, x0 + 8.9, zf + 1.9, -13.7, h)
		if mid:
			for i in 9:
				var x := x0 + 9.2 + i * 3.35
				if x < x1:
					m.post(Vector3(x, 0.14, zf + 1.6), h - 0.14, 0.05, RoadsideMesh.PAINT, trim)
			for i in 5:
				m.post(Vector3(x0 + 8.6, 0.14, -14.3 - i * 3.4), h - 0.14, 0.05, RoadsideMesh.PAINT, trim)
		var ey := h + (0.24 if not pitched else -0.02)
		m.tube([Vector3(x1 + 0.3, ey, zf + 1.98), Vector3(x0 + 8.98, ey, zf + 1.98), Vector3(x0 + 8.98, ey, -13.62), Vector3(x0 - 0.3, ey, -13.62)], 0.028, n2, 1.0)
		if not pitched:
			m.tube([Vector3(x1 + 0.3, ey + 0.13, zf + 1.98), Vector3(x0 + 8.98, ey + 0.13, zf + 1.98), Vector3(x0 + 8.98, ey + 0.13, -13.62), Vector3(x0 - 0.3, ey + 0.13, -13.62)], 0.028, n1, 1.0, 1.0, false)
		var te := minf(1.5, 5.6 / NeonText.measure(title, "script"))
		m.word(title, "script", te, n1, Vector3(x0 + 3.5, 1.75, -13.86))
		lot_light(Vector3(-13.6, 0, -11.0))
		lot_light(Vector3(12.0, 0, -8.5))
		office(Vector3(x1 + 0.6, 0, -24.0), 9.0, 9.0)
		pool(-3.0, 8.5, -21.5, -12.5)
		m.box(Vector3(2.2, 0.1, -21.6), Vector3(3.4, 1.15, -21.55), RoadsideMesh.PAINT, Color("14323a"), 0.4)
		m.word("POOL", "deco", 0.5, n2, Vector3(2.8, 1.45, -21.45))
		bays(-15.0, 12.0, -29.6 + 5.2, -1.0, 0.45)
		pylon(Vector3(-size.x * 0.5 + 5.0, 0, -3.6), "MOTEL", [["COLOR TV", 0.46, n2]] if r.randf() < 0.6 else [["AIR COND", 0.46, n2]], true)
		bed(-14.0, 17.0, -2.4, -0.6)
		for x: float in [-11.0, 1.0, 14.5]:
			plant(Vector3(x + d.randf_range(-1, 1), 0.1, -1.5))
		for i in 9:
			shrub(Vector3(d.randf_range(-13, 16), 0.1, -1.5), d.randf_range(0.25, 0.5))
		plant(Vector3(-24.0, 0, -9.0))
		plant(Vector3(10.5, 0, -12.0), 0.85)

	func office(p: Vector3, w: float, dep: float) -> void:
		var h := 3.3
		var stone := region in ["appalachia", "desert", "california"]
		m.box(p + Vector3(0, 0, -dep), p + Vector3(w, h, 0), RoadsideMesh.STONE if stone else wk, Color("a08a72") if stone else wall, 0.0, "yY", true)
		shop_front(p.x + 1.0, p.x + w - 2.4, 0.35, 2.6, p.z + 0.04, Color("e8c890"), 0.9 if false else 0.1, 0.9)
		m.box(p + Vector3(w - 1.9, 0, 0), p + Vector3(w - 0.9, 2.15, 0.06), RoadsideMesh.DOOR, door, 0.0, "z")
		m.box(p + Vector3(-0.6, h, -dep - 0.4), p + Vector3(w + 0.6, h + 0.42, 3.8), RoadsideMesh.PAINT, trim, 0.5)
		for x: float in [0.1, w - 0.1]:
			m.box(p + Vector3(x - 0.14, 0, 3.2), p + Vector3(x + 0.14, h, 3.5), RoadsideMesh.STONE if stone else RoadsideMesh.PAINT, Color("a08a72") if stone else trim, 0.5)
		strip(p + Vector3(w * 0.5, h - 0.03, 1.9), w * 0.6, Color("fff0d0"), 0.9)
		m.word("OFFICE", "sans", 0.62, day(n3), p + Vector3(w * 0.5, h + 0.88, 3.5))
		m.box(p + Vector3(w * 0.5 - 1.9, h + 0.42, 3.38), p + Vector3(w * 0.5 + 1.9, h + 0.52, 3.46), RoadsideMesh.PAINT, Color("5a5d62"), 0.4)
		m.word("OPEN", "sans", 0.34, day(Color("ff3030")), p + Vector3(w - 3.6, 2.1, 0.10))
		if near:
			m.box(p + Vector3(-0.0, 0, 0.1), p + Vector3(0.95, 1.9, 0.75), RoadsideMesh.PAINT, Color("e8ecee"), 0.4, "y")
			m.word("ICE", "deco", 0.34, day(n2), p + Vector3(0.48, 1.5, 0.79))
			m.light(p + Vector3(0.5, 1.3, 1.1), n2, 0.4, 0.9)

	func _motel_two() -> void:
		lot()
		var x0 := -22.0
		var x1 := 13.0
		var zb := -34.5
		var zf := -27.0
		var h := 2.8
		m.box(Vector3(x0, 0, zb), Vector3(x1, h * 2 + 0.1, zf), wk, wall, 0.0, "yY", true)
		for f in 2:
			var y := 0.12 + f * h
			m.box(Vector3(x0, y - 0.16, zf), Vector3(x1, y, zf + 1.8), RoadsideMesh.PAINT, Color("bdb7a8") if f == 0 else trim, 0.7)
			rooms(x0 + 0.3, x1 - 0.3, y, zf, f * 4)
		flat_roof(x0 - 0.4, x1 + 0.4, zb - 0.3, zf + 2.1, h * 2 + 0.1, 0.5)
		if mid:
			for i in 9:
				var x := x0 + 0.1 + i * (x1 - x0 - 0.2) / 8.0
				m.post(Vector3(x, 0.1, zf + 1.7), h * 2, 0.055, RoadsideMesh.PAINT, trim)
			var y := h + 0.12
			m.box(Vector3(x0, y + 0.98, zf + 1.70), Vector3(x1, y + 1.04, zf + 1.78), RoadsideMesh.PAINT, trim, 0.4)
			if near:
				var c := door.lerp(Color.WHITE, 0.25)
				for i in int((x1 - x0) / 0.32):
					var x := x0 + 0.16 + i * 0.32
					m.box(Vector3(x - 0.012, y, zf + 1.73), Vector3(x + 0.012, y + 0.98, zf + 1.755), RoadsideMesh.PAINT, trim, 0.4, "yY")
				for i in 8:                                ## Coloured panels in the railing.
					var x := x0 + 1.2 + i * (x1 - x0) / 8.0
					m.box(Vector3(x, y + 0.12, zf + 1.77), Vector3(x + 1.5, y + 0.9, zf + 1.80), RoadsideMesh.PAINT, c, 0.5)
			for i in 13:                                   ## Stair at the left end.
				m.box(Vector3(x0 - 1.7, i * 0.225, zf + 1.6 - i * 0.29), Vector3(x0 - 0.4, i * 0.225 + 0.07, zf + 1.95 - i * 0.29), RoadsideMesh.PAINT, Color("a8a397"), 0.7)
		var ry := h * 2 + 0.36
		m.tube([Vector3(x0 - 0.4, ry, zf + 2.17), Vector3(x1 + 0.4, ry, zf + 2.17)], 0.03, n1)
		m.tube([Vector3(x0 - 0.4, ry + 0.14, zf + 2.17), Vector3(x1 + 0.4, ry + 0.14, zf + 2.17)], 0.03, n2, 1.0, 1.0, false)
		m.tube([Vector3(x0, h + 0.04, zf + 1.87), Vector3(x1, h + 0.04, zf + 1.87)], 0.026, n2, 0.9)
		if region in ["miami", "california", "keys", "city"]:   ## A fin on the end wall with the name running down it.
			m.box(Vector3(x1 - 0.2, 0, zf + 1.0), Vector3(x1 + 0.5, h * 2 + 3.6, zf + 3.4), wk, wall.lerp(door, 0.35), 0.0, "y")
			for k in 3:
				m.tube([Vector3(x1 + 0.15 - 0.2 + k * 0.2, 0.6, zf + 3.45), Vector3(x1 + 0.15 - 0.2 + k * 0.2, h * 2 + 3.4, zf + 3.45)], 0.026, [n1, n3, n2][k], 1.0, 1.0, k == 1)
		lot_light(Vector3(0.6, 0, -12.0))
		lot_light(Vector3(-20.0, 0, -8.0))
		office(Vector3(x1 + 1.0, 0, -23.0), 9.0, 8.0)
		pool(-15.0, -1.5, -16.5, -7.0)
		m.word("POOL", "deco", 0.5, n2, Vector3(-8.0, 1.5, -6.9))
		bays(-15.0, 12.0, -24.9 + 5.0, -1.0, 0.5)
		pylon(Vector3(size.x * 0.5 - 4.5, 0, -3.8), "MOTEL", [["COLOR TV", 0.46, n2]], true)
		bed(-16.0, 12.0, -2.6, -0.7)
		for x: float in [-14.5, -5.0, 6.0]:
			plant(Vector3(x, 0.1, -1.7))
		plant(Vector3(-16.5, 0, -12.0), 0.9)
		for i in 8:
			shrub(Vector3(d.randf_range(-15, 11), 0.1, -1.6), d.randf_range(0.25, 0.5))

	func _diner_car() -> void:
		lot()
		var x0 := -9.0
		var x1 := 7.5
		var zf := -12.0
		var zb := -16.6
		m.box(Vector3(x0 - 0.2, 0, zb - 0.1), Vector3(x1 + 0.2, 0.62, zf + 0.1), RoadsideMesh.BLOCK, Color("6d6a66"), 0.0, "yY", true)
		m.solids.append(m.xf * AABB(Vector3(x0, 0, zb), Vector3(x1 - x0, 3.6, zf - zb)))
		# Railcar: fluted steel, a colour band, windows all along, barrel roof.
		var band := door
		m.box(Vector3(x0, 0.6, zb), Vector3(x1, 1.05, zf), RoadsideMesh.CHROME, Color("f0f2f4"), 0.075, "yY")
		m.box(Vector3(x0, 1.05, zb), Vector3(x1, 1.42, zf + 0.01), RoadsideMesh.CAR, band, 0.0, "yY")
		m.box(Vector3(x0, 1.42, zb), Vector3(x1, 1.62, zf), RoadsideMesh.CHROME, Color("f0f2f4"), 0.05, "yY")
		m.box(Vector3(x0, 1.62, zb), Vector3(x1, 2.62, zf - 0.06), RoadsideMesh.CHROME, Color("d8dcdf"), 0.0, "yYZ")
		shop_front(x0 + 0.5, -1.6, 1.62, 2.62, zf, Color("e8d4a8"), 0.5, 1.1)
		shop_front(0.9, x1 - 0.5, 1.62, 2.62, zf, Color("e8d4a8"), 0.5, 1.1)
		for e: Array in [[x0, x0 + 0.5], [x1 - 0.5, x1], [-1.6, 0.9]]:
			m.box(Vector3(e[0], 1.62, zf - 0.1), Vector3(e[1], 2.62, zf), RoadsideMesh.CHROME, Color("e4e8ea"), 0.0, "yYz")
		m.box(Vector3(x0, 2.62, zb), Vector3(x1, 2.9, zf + 0.03), RoadsideMesh.CHROME, Color("f0f2f4"), 0.07, "yY")
		var arc := PackedVector2Array()
		var n := 10 if near else 5
		for i in n + 1:
			var a := PI * i / n
			arc.append(Vector2((zf + zb) * 0.5 + cos(a) * (zf - zb + 0.3) * 0.5, 2.9 + sin(a) * 0.85))
		m.extrude(arc, x0 - 0.1, x1 + 0.1, RoadsideMesh.CHROME, Color("c4c9cd"))
		for s: float in [x0 - 0.1, x1 + 0.1]:
			var poly_a := PackedVector2Array()
			for q in arc:
				poly_a.append(Vector2(q.x, q.y))
			var keep := m.xf
			m.xf = keep * Transform3D(Basis(Vector3.UP, PI * 0.5 if s > 0.0 else -PI * 0.5), Vector3(s, 0, 0))
			var flat := PackedVector2Array()
			for q in poly_a:
				flat.append(Vector2(-q.x if s > 0.0 else q.x, q.y))
			m.plate(flat, 0.0, 0.05, Color("aeb4b8"), RoadsideMesh.CHROME)
			m.xf = keep
		# Vestibule.
		m.box(Vector3(-1.5, 0, zf), Vector3(0.8, 3.05, zf + 1.7), RoadsideMesh.CHROME, Color("eef0f2"), 0.09, "yz")
		m.quad(Vector3(-1.1, 0.62, zf + 1.73), Vector3(0.4, 0.62, zf + 1.73), Vector3(0.4, 2.75, zf + 1.73), Vector3(-1.1, 2.75, zf + 1.73), RoadsideMesh.SHOP, Color(Color("e8c890"), 0.5), 1.5, Vector2(0, 0.62), false)
		m.light(Vector3(-0.35, 1.8, zf + 2.4), Color("ffd8a0"), 1.0, 2.0)
		for i in 3:
			m.box(Vector3(-1.4, 0, zf + 1.7), Vector3(0.7, 0.6 - i * 0.2, zf + 2.0 + i * 0.3), RoadsideMesh.PAINT, Color("b0aca2"), 0.7, "yz")
		for y: float in [1.03, 1.44]:
			m.tube([Vector3(x0 - 0.06, y, zf + 0.07), Vector3(-1.56, y, zf + 0.07)], 0.024, n1, 1.0, 1.0, y > 1.2)
			m.tube([Vector3(0.86, y, zf + 0.07), Vector3(x1 + 0.06, y, zf + 0.07)], 0.024, n1, 1.0, 1.0, y > 1.2)
		m.tube([Vector3(x0 - 0.1, 2.86, zf + 0.22), Vector3(x1 + 0.1, 2.86, zf + 0.22)], 0.028, n2)
		# Roof letters.
		var z := zf - 0.6
		if mid:
			for i in 6:
				m.post(Vector3(-3.4 + i * 1.3, 3.4, z - 0.15), 1.5, 0.03, RoadsideMesh.PAINT, Color("55585c"), 4)
			m.box(Vector3(-4.4, 3.85, z - 0.16), Vector3(4.0, 3.92, z - 0.10), RoadsideMesh.PAINT, Color("55585c"), 0.4)
		m.word("DINER", "deco", 1.5, day(n1), Vector3(-0.2, 4.55, z))
		m.word("OPEN", "sans", 0.36, day(Color("ff3030")), Vector3(x0 + 1.6, 2.2, zf + 0.12))
		m.word("PIE", "casual", 0.55, day(n3), Vector3(x1 - 1.7, 2.15, zf + 0.12))
		lot_light(Vector3(-15.8, 0, -8.0))
		lot_light(Vector3(0.0, 0, -2.6))
		# Kitchen behind.
		m.box(Vector3(-5, 0, zb - 4.5), Vector3(5, 3.0, zb), RoadsideMesh.BLOCK, wall, 0.0, "y", true)
		if near:
			m.post(Vector3(3.0, 3.0, zb - 2.5), 1.3, 0.22, RoadsideMesh.CHROME, Color("9a9da0"))
		bays(-14.0, -3.0, -4.2 + 0.0, -1.0, 0.5)
		bays(2.0, 11.0, -4.2, -1.0, 0.6)
		pylon(Vector3(size.x * 0.5 - 3.2, 0, -3.2), "EAT", [["24 HRS", 0.5, n2]])
		plant(Vector3(-15.0, 0, -18.0))
		plant(Vector3(-14.0, 0, -22.0), 0.85)
		plant(Vector3(13.5, 0, -20.0), 0.9)

	func _diner_googie() -> void:
		lot()
		var x0 := -10.0
		var x1 := 9.0
		var zf := -12.5
		var zb := -23.0
		m.box(Vector3(x0, 0, zb), Vector3(x1, 3.2, zf - 0.02), wk, wall, 0.0, "yYZ", true)
		m.box(Vector3(x0, 0, zf - 0.3), Vector3(x1, 0.55, zf + 0.02), RoadsideMesh.STONE, Color("b09a7c"), 0.0, "yz")
		shop_front(x0 + 3.0, x1, 0.55, 3.6, zf, Color("f0c890"), 0.5, 1.4)
		m.box(Vector3(x0, 0, zf - 0.3), Vector3(x0 + 3.0, 3.6, zf + 0.35), RoadsideMesh.STONE, Color("a88c6c"), 0.0, "y")
		# Folded roof that takes off towards the road.
		var folds := 5
		var span := (x1 - x0 + 4.0) / folds
		var rim := PackedVector3Array()
		for i in folds:
			var xa := x0 - 2.0 + i * span
			var xm := xa + span * 0.5
			var xb := xa + span
			for s: Array in [[xa, 0.0, xm, 1.25], [xm, 1.25, xb, 0.0]]:
				var a := Vector3(s[0], 3.75 + s[1], zf + 3.0)
				var b := Vector3(s[2], 3.75 + s[3], zf + 3.0)
				var c := Vector3(s[2], 3.2 + s[3] * 0.4, zb - 0.6)
				var e := Vector3(s[0], 3.2 + s[1] * 0.4, zb - 0.6)
				m.quad(a, b, c, e, RoadsideMesh.PAINT, trim, 0.5)
				m.quad(e + Vector3.DOWN * 0.18, c + Vector3.DOWN * 0.18, b + Vector3.DOWN * 0.18, a + Vector3.DOWN * 0.18, RoadsideMesh.PAINT, Color("f4ead6"), 0.7)
				m.quad(a + Vector3.DOWN * 0.18, b + Vector3.DOWN * 0.18, b, a, RoadsideMesh.PAINT, door, 0.4)
				# Glass gable under each fold.
				if i > 0 or s[1] == 0.0:
					m.quad(Vector3(s[0], 3.55, zf - 0.03), Vector3(s[2], 3.55, zf - 0.03), Vector3(s[2], 3.65 + s[3] * 0.85, zf - 0.03), Vector3(s[0], 3.65 + s[1] * 0.85, zf - 0.03), RoadsideMesh.LAMP, Color("ffc27a"), 0.55, Vector2.ZERO, false)
				rim.append(a + Vector3(0, -0.09, 0.05))
			rim.append(Vector3(xb, 3.75 - 0.09, zf + 3.05))
		var clean := PackedVector3Array()
		for q in rim:
			if clean.is_empty() or clean[clean.size() - 1].distance_to(q) > 0.05:
				clean.append(q)
		m.tube(clean, 0.032, n1)
		for i in folds + 1:
			var x := x0 - 2.0 + i * span
			if mid:
				m.loft([Vector3(x * 0.96, 0, zf + 2.0), Vector3(x, 3.6, zf + 2.7)], [Vector2(0.05, 0.05), Vector2(0.09, 0.09)], 6, RoadsideMesh.PAINT, trim)
			if i < folds:
				strip(Vector3(x + span * 0.5, 4.3, zf + 1.3), 1.2, Color("ffe2b0"), 0.7)
		lot_light(Vector3(-2.0, 0, -2.4))
		# Stone pylon with the vertical EAT.
		m.box(Vector3(x0 + 0.6, 0, zf + 0.2), Vector3(x0 + 2.4, 10.6, zf + 1.3), RoadsideMesh.STONE, Color("a88c6c"), 0.0, "y")
		m.plate(rounded(Vector2(0.78, 2.45), 0.2, Vector2(x0 + 1.5, 7.9)), zf + 1.5, 0.2, door.darkened(0.6), RoadsideMesh.PAINT, 0.4)
		m.word("EAT", "slab", 1.55, day(n3), Vector3(x0 + 1.5, 7.9, zf + 1.60), 1.0, true)
		star(Vector3(x0 + 1.5, 11.5, zf + 0.75), 1.3, n2, 10)
		m.word("OPEN", "sans", 0.4, day(Color("ff3030")), Vector3(x0 + 5.0, 2.9, zf + 0.12))
		m.word("COFFEE", "deco", 0.44, day(n2), Vector3(x1 - 2.4, 2.9, zf + 0.12))
		bed(x0 + 3.0, x1, zf + 0.4, zf + 1.4)
		if near:
			for i in 12:
				agave(Vector3(d.randf_range(x0 + 3.4, x1 - 0.4), 0.1, zf + 0.9), d.randf_range(0.35, 0.6))
		bays(-13.0, 10.0, -3.8, -1.0, 0.45)
		pylon(Vector3(size.x * 0.5 - 3.4, 0, -3.4), "DINER", [["24 HRS", 0.5, n2]])
		plant(Vector3(-15.5, 0, -10.0))
		plant(Vector3(14.5, 0, -16.0), 1.1)
		plant(Vector3(13.0, 0, -20.0), 0.8)

	func agave(p: Vector3, s: float) -> void:
		for i in 9:
			var a := TAU * i / 9.0 + p.x
			var out := Vector3(cos(a), 0, sin(a))
			var w := out.cross(Vector3.UP) * s * 0.13
			var t := p + out * s * 0.8 + Vector3.UP * s * (0.6 + 0.5 * (i % 3) / 2.0)
			var c := Color("7f9f86")
			m.quad(p - w, p + w, t, t, RoadsideMesh.LEAF, c, 0.0, Vector2.ZERO, false)
			m.quad(p + w, p - w, t, t, RoadsideMesh.LEAF, c, 0.0, Vector2.ZERO, false)

	func _gas() -> void:
		lot(Color("56565a"))
		title = RoadsideKit.PETROL[r.randi() % RoadsideKit.PETROL.size()]
		var y := 4.3
		var c0 := Vector3(-13.0, y, -13.5)
		var c1 := Vector3(4.0, y + 0.75, -4.5)
		m.box(c0, c1, RoadsideMesh.PAINT, Color("f1efe8"), 0.4)
		m.box(Vector3(c0.x - 0.03, y + 0.2, c0.z - 0.03), Vector3(c1.x + 0.03, y + 0.42, c1.z + 0.03), RoadsideMesh.CAR, door, 0.0, "yY")
		for x: float in [-9.6, 0.6]:
			m.box(Vector3(x - 1.7, 0, -9.7), Vector3(x + 1.7, 0.18, -8.3), RoadsideMesh.PAINT, Color("c9c4b6"), 0.8, "y")
			m.box(Vector3(x - 0.16, 0.1, -9.16), Vector3(x + 0.16, y, -8.84), RoadsideMesh.PAINT, Color("e9e6dc"), 0.4)
			for s: float in [-1.0, 1.0]:
				_pump(Vector3(x + s * 1.05, 0.18, -9.0))
			for zz: float in [-11.6, -9.0, -6.4]:
				strip(Vector3(x, y - 0.02, zz), 3.4, Color("eefcff"), 0.85)
			strip(Vector3(x + (4.9 if x < 0.0 else 2.0), y - 0.02, -9.0), 2.0, Color("eefcff"), 1.0)
		var rim := y + 0.6
		m.tube([Vector3(c0.x, rim, c0.z - 0.08), Vector3(c0.x - 0.08, rim, c1.z + 0.08), Vector3(c1.x + 0.08, rim, c1.z + 0.08), Vector3(c1.x + 0.08, rim, c0.z)], 0.03, n1)
		var ne := minf(0.62, 5.5 / NeonText.measure(title, "deco"))
		m.word(title, "deco", ne, day(n1), Vector3(-4.5, y + 0.38 + 0.0, c1.z + 0.12))
		# Kiosk with two service bays.
		var zf := -18.5
		m.box(Vector3(-12, 0, -26.0), Vector3(9, 3.6, zf), RoadsideMesh.BLOCK if region != "appalachia" else RoadsideMesh.STONE, Color("ece6d8") if region != "appalachia" else Color("94806a"), 0.0, "yY", true)
		flat_roof(-12.3, 9.3, -26.3, zf + 1.3, 3.6, 0.5)
		shop_front(-11.4, -5.6, 0.5, 2.9, zf + 0.04, Color("e0dcc8"), 0.1)
		m.box(Vector3(-5.2, 0, zf), Vector3(-4.2, 2.2, zf + 0.06), RoadsideMesh.DOOR, door, 0.0, "z")
		for i in 2:
			var x := -3.2 + i * 6.0
			if i == 0 and r.randf() < 0.6:                 ## One bay open, light on.
				m.quad(Vector3(x, 0, zf + 0.03), Vector3(x + 4.6, 0, zf + 0.03), Vector3(x + 4.6, 3.0, zf + 0.03), Vector3(x, 3.0, zf + 0.03), RoadsideMesh.SHOP, Color(Color("9aa08e"), 0.1), 4.6, Vector2.ZERO, false)
				m.light(Vector3(x + 2.3, 1.6, zf + 0.8), Color("f0ffe0"), 0.9, 2.6)
			else:
				m.box(Vector3(x, 0, zf), Vector3(x + 4.6, 3.0, zf + 0.05), RoadsideMesh.SIDING, Color("cfd3d2"), 0.0, "z")
		m.word("GARAGE", "sans", 0.5, n2, Vector3(2.0, 3.86, zf + 1.42))
		m.word("OPEN", "sans", 0.4, day(Color("ff3030")), Vector3(-8.5, 2.45, zf + 0.14))
		m.tube([Vector3(-12.3, 4.0, zf + 1.36), Vector3(-1.4, 4.0, zf + 1.36)], 0.026, n2)
		if near:
			m.box(Vector3(-13.4, 0, zf - 1.2), Vector3(-12.45, 1.85, zf - 0.3), RoadsideMesh.CAR, Color("b3201c"), 0.0, "y")
			m.word("ICE COLD", "casual", 0.30, day(Color("ffe0c0")), Vector3(-12.92, 1.45, zf - 0.25))
			for i in 6:                                    ## Stacked tyres.
				m.loft([Vector3(9.9, 0.1 + i * 0.21, zf - 0.8), Vector3(9.9, 0.3 + i * 0.21, zf - 0.8)], [Vector2(0.34, 0.34), Vector2(0.34, 0.34)], 10, RoadsideMesh.PAINT, Color("151517"), 0.9)
		if d.randf() < 0.8:
			car(Vector3(-9.6, 0, -6.6), PI * 0.5)
		if d.randf() < 0.6:
			car(Vector3(0.4, 0, -11.4), -PI * 0.5)
		car(Vector3(11.5, 0, -21.0), 0.05, 2)
		# Price sign: a round emblem on a pole.
		var p := Vector3(size.x * 0.5 - 4.2, 0, -3.0)
		for z: float in [-0.95, 0.95]:
			m.box(p + Vector3(-0.1, 0, z - 0.1), p + Vector3(0.1, 6.6, z + 0.1), RoadsideMesh.PAINT, Color("e4e1d8"), 0.4, "y")
		bed(p.x - 0.9, p.x + 0.9, p.z - 1.7, p.z + 1.7)
		var price_parts: Array = [["89", "9"], ["94", "9"], ["1", "19"], ["1", "09"]][r.randi() % 4]
		both(p, func() -> void:
			var ring := PackedVector2Array()
			for i in (28 if near else 12):
				var a := TAU * i / (28 if near else 12)
				ring.append(Vector2(cos(a) * 1.75, 7.1 + sin(a) * 1.75))
			board(ring, door, n1)
			var te := minf(0.9, 2.9 / NeonText.measure(title, "deco"))
			m.word(title, "deco", te, day(Color("ffffff")), Vector3(0, 7.1, 0.10))
			m.plate(rounded(Vector2(1.25, 1.0), 0.1, Vector2(0, 4.1)), 0.0, 0.24, Color("14161a"), RoadsideMesh.PAINT, 0.35)
			m.word("GAS", "deco", 0.62, day(n3), Vector3(0, 4.62, 0.08))
			var em_p := 0.64
			var left_s: String = price_parts[0]
			var right_s: String = price_parts[1]
			var wl := NeonText.measure(left_s, "sans") * em_p
			var wr := NeonText.measure(right_s, "sans") * em_p
			var dot_gap := 0.22
			var x0 := -(wl + dot_gap + wr) * 0.5
			var amber := day(Color("ffb060"))
			m.word(left_s, "sans", em_p, amber, Vector3(x0 + wl * 0.5, 3.7, 0.08))
			m.word(right_s, "sans", em_p, amber, Vector3(x0 + wl + dot_gap + wr * 0.5, 3.7, 0.08))
			m.bulbs(PackedVector3Array([Vector3(x0 + wl + dot_gap * 0.5, 3.52, 0.095)]), 0.055, amber, 0.0))
		plant(Vector3(-17.0, 0, -4.0))
		plant(Vector3(16.0, 0, -16.0), 0.9)
		plant(Vector3(-16.5, 0, -20.0), 1.1)

	func _pump(p: Vector3) -> void:
		m.box(p + Vector3(-0.35, 0, -0.24), p + Vector3(0.35, 1.45, 0.24), RoadsideMesh.CAR, door, 0.0, "y")
		m.box(p + Vector3(-0.37, 1.45, -0.26), p + Vector3(0.37, 1.85, 0.26), RoadsideMesh.LAMP, Color("fff2d8"), 1.6)
		if near:
			for s: float in [-1.0, 1.0]:
				m.box(p + Vector3(-0.28, 0.85, s * 0.245 - 0.01), p + Vector3(0.28, 1.35, s * 0.245 + 0.01), RoadsideMesh.PAINT, Color("e9e6da"), 0.3)
				m.box(p + Vector3(-0.2, 1.05, s * 0.26 - 0.01), p + Vector3(0.2, 1.28, s * 0.26 + 0.01), RoadsideMesh.GLASS, Color.BLACK)
			var h := PackedVector3Array()
			for i in 7:
				var t := i / 6.0
				h.append(p + Vector3(0.38 + 0.20 * sin(PI * t), 1.35 - 1.1 * sin(PI * t) + 0.0 * t, 0.12 - 0.24 * t))
			m.loft(h, _fill(7, 0.018), 4, RoadsideMesh.PAINT, Color("101010"), 0.8)

	func _fill(n: int, rad: float) -> PackedVector2Array:
		var out := PackedVector2Array()
		for i in n:
			out.append(Vector2(rad, rad))
		return out

	func fish(p: Vector3, l: float, col: Color, belly: Color) -> void:
		var pts := PackedVector3Array()
		var rad := PackedVector2Array()
		var cols := PackedColorArray()
		var n := 12 if near else 7
		for i in n + 1:
			var t := float(i) / n
			pts.append(p + Vector3((t - 0.45) * l, sin(t * PI) * l * 0.13, 0))
			var h := l * 0.17 * pow(sin(PI * clampf(t * 0.88 + 0.05, 0.0, 1.0)), 0.75)
			rad.append(Vector2(h * 0.45, h) + Vector2(0.01, 0.02))
			cols.append(col.lerp(belly, 0.35 + 0.35 * sin(t * 9.0)))
		m.loft(pts, rad, 12 if near else 6, RoadsideMesh.CAR, col, 0.0, cols)
		var tail := pts[n]
		m.plate(poly([Vector2(tail.x - l * 0.05, tail.y - 0.03), Vector2(tail.x + l * 0.17, tail.y - l * 0.17), Vector2(tail.x + l * 0.10, tail.y), Vector2(tail.x + l * 0.17, tail.y + l * 0.19), Vector2(tail.x - l * 0.05, tail.y + 0.03)]), p.z + 0.03, 0.06, col.darkened(0.2), RoadsideMesh.CAR)
		m.plate(poly([Vector2(p.x - l * 0.18, p.y + l * 0.24), Vector2(p.x + l * 0.25, p.y + l * 0.22), Vector2(p.x + l * 0.05, p.y + l * 0.42), Vector2(p.x - l * 0.12, p.y + l * 0.38)]), p.z + 0.03, 0.06, col.darkened(0.25), RoadsideMesh.CAR)
		for s: float in [-1.0, 1.0]:
			m.ellipsoid(p + Vector3(-l * 0.36, l * 0.05, s * l * 0.035), Vector3.ONE * l * 0.022, RoadsideMesh.PAINT, Color.WHITE, 0.2, 8)

	func _bait() -> void:
		lot(Color(look.ground), RoadsideMesh.GRAVEL)
		var x0 := -7.0
		var x1 := 5.0
		var zf := -10.5
		var zb := -17.0
		var f := 0.5
		var wood := Color("8d8272") if region == "keys" else Color("7c5a3c")
		m.box(Vector3(x0 - 1.0, f - 0.14, zb), Vector3(x1 + 1.0, f, zf + 3.2), RoadsideMesh.SIDING, wood)
		for x: float in [x0 - 0.8, -1.0, x1 + 0.8]:
			for z: float in [zf + 3.0, zf - 2.0]:
				m.box(Vector3(x - 0.1, -0.3, z - 0.1), Vector3(x + 0.1, f - 0.1, z + 0.1), RoadsideMesh.PAINT, wood.darkened(0.3), 0.9)
		m.box(Vector3(x0, f, zb), Vector3(x1, 3.2, zf), RoadsideMesh.SIDING, wall, 0.0, "yY", true)
		var a := Vector3(x0 - 1.2, 2.95, zf + 3.4)
		m.quad(a, Vector3(x1 + 1.2, a.y, a.z), Vector3(x1 + 1.2, 4.3, zb - 0.4), Vector3(x0 - 1.2, 4.3, zb - 0.4), RoadsideMesh.SHEET, Color("9aa3a3"), 1.0)
		m.quad(Vector3(x0 - 1.2, 4.24, zb - 0.4), Vector3(x1 + 1.2, 4.24, zb - 0.4), Vector3(x1 + 1.2, a.y - 0.06, a.z), Vector3(x0 - 1.2, a.y - 0.06, a.z), RoadsideMesh.SIDING, wood.darkened(0.2))
		m.box(Vector3(x0 - 1.2, a.y - 0.2, a.z - 0.02), Vector3(x1 + 1.2, a.y + 0.03, a.z + 0.05), RoadsideMesh.PAINT, trim, 0.6)
		for s: float in [x0, x1]:
			m.quad(Vector3(s, 3.2, zf if s == x1 else zb), Vector3(s, 3.2, zb if s == x1 else zf), Vector3(s, 4.2 if s == x1 else 3.5, zb if s == x1 else zf), Vector3(s, 3.5 if s == x1 else 4.2, zf if s == x1 else zb), RoadsideMesh.SIDING, wall, 0.0, Vector2.ZERO, false)
		if mid:
			for i in 5:
				var x := x0 - 0.9 + i * (x1 - x0 + 1.8) / 4.0
				m.box(Vector3(x - 0.06, f, zf + 3.0), Vector3(x + 0.06, 2.95, zf + 3.12), RoadsideMesh.PAINT, wood, 0.8)
		shop_front(x0 + 0.7, x0 + 5.2, f + 0.8, f + 2.2, zf + 0.03, Color("d8c69c"), 0.1, 1.0)
		m.box(Vector3(x0 + 5.8, f, zf), Vector3(x0 + 6.8, f + 2.1, zf + 0.06), RoadsideMesh.DOOR, door, 0.0, "z")
		window(x1 - 3.4, f + 0.9, zf, 1.9, 1.1, Color("f4d8a0"), true, trim)
		m.word("OPEN", "sans", 0.34, day(Color("ff3030")), Vector3(x0 + 1.9, f + 1.95, zf + 0.1))
		m.word("ICE COLD", "casual", 0.42, day(n2), Vector3(x0 + 3.9, f + 1.15, zf + 0.1))
		m.light(Vector3(-3.0, 5.4, zf + 3.6), Color("ffe6c8"), 1.6, 2.4)
		m.light(Vector3(1.0, 5.4, zf + 3.6), Color("ffe6c8"), 1.6, 2.4)
		string_lights(Vector3(x0 - 1.0, 2.8, zf + 3.45), Vector3(-1.0, 2.8, zf + 3.45), 0.25)
		string_lights(Vector3(-1.0, 2.8, zf + 3.45), Vector3(x1 + 1.0, 2.8, zf + 3.45), 0.25)
		lamp(Vector3(x0 + 7.2, f + 2.3, zf + 0.2), Color("ffc880"), 1.6)
		# Roof sign and the catch of the century.
		m.box(Vector3(-4.6, 3.6, zf + 1.35), Vector3(2.6, 5.0, zf + 1.5), RoadsideMesh.PAINT, Color("17333c"), 0.4)
		m.word("BAIT", "slab", 1.15, day(n1), Vector3(-1.0, 4.3, zf + 1.6))
		m.tube([Vector3(-4.5, 3.7, zf + 1.56), Vector3(2.5, 3.7, zf + 1.56), Vector3(2.5, 4.9, zf + 1.56), Vector3(-4.5, 4.9, zf + 1.56), Vector3(-4.5, 3.7, zf + 1.56)], 0.022, n2)
		fish(Vector3(-1.0, 5.75, zf + 1.4), 5.2, Color("3f8f9a") if region != "appalachia" else Color("7a8a4a"), Color("f0b8a0"))
		if near:
			m.box(Vector3(x1 - 1.0, f, zf + 0.1), Vector3(x1 + 0.4, f + 1.1, zf + 0.95), RoadsideMesh.CAR, Color("e8e8e4"), 0.0, "y")
			m.word("ICE", "deco", 0.4, day(n2), Vector3(x1 - 0.3, f + 0.62, zf + 1.0))
			for i in 7:                                    ## Rods leaning on the rail.
				m.loft([Vector3(x0 - 0.4 + i * 0.22, f, zf + 0.5), Vector3(x0 - 0.5 + i * 0.24, f + 2.1, zf + 0.12)], [Vector2(0.014, 0.014), Vector2(0.004, 0.004)], 4, RoadsideMesh.PAINT, Color("d8a040"), 0.4)
		_skiff(Vector3(8.6, 0, -9.0), 0.25)
		_skiff(Vector3(9.4, 0, -15.0), -0.1)
		car(Vector3(-10.5, 0, -6.0), PI + 0.2, 2)
		pylon(Vector3(size.x * 0.5 - 3.0, 0, -2.8), "TACKLE", [["BEER", 0.55, day(n3)]])
		plant(Vector3(-11.5, 0, -15.0))
		plant(Vector3(-12.0, 0, -19.0), 0.85)
		plant(Vector3(7.5, 0, -19.5), 1.0)

	func _skiff(p: Vector3, yaw: float) -> void:
		if not mid:
			return
		var keep := m.xf
		m.xf = keep * Transform3D(Basis(Vector3.UP, yaw), p)
		var c := Color("f2f0e8") if d.randf() < 0.5 else Color("8fc8c4")
		var y := 0.95
		var sec := [[-2.6, 0.05, 0.35], [-1.8, 0.55, 0.12], [-0.4, 0.85, 0.02], [2.3, 0.85, 0.0]]
		for i in 3:
			for s: float in [-1.0, 1.0]:
				var a := Vector3(0, y - 0.45 + sec[i][2], sec[i][0])
				var b := Vector3(0, y - 0.45 + sec[i + 1][2], sec[i + 1][0])
				var a1 := Vector3(s * sec[i][1], y + 0.12, sec[i][0])
				var b1 := Vector3(s * sec[i + 1][1], y + 0.12 - 0.02 * i, sec[i + 1][0])
				if s > 0.0:
					m.quad(b, a, a1, b1, RoadsideMesh.CAR, c, 0.0, Vector2.ZERO, false)
					m.quad(a1 + Vector3.DOWN * 0.05, Vector3(0, a1.y - 0.05, a1.z), Vector3(0, b1.y - 0.05, b1.z), b1 + Vector3.DOWN * 0.05, RoadsideMesh.PAINT, Color("8c8c86"), 0.8, Vector2.ZERO, false)
				else:
					m.quad(a, b, b1, a1, RoadsideMesh.CAR, c, 0.0, Vector2.ZERO, false)
					m.quad(Vector3(0, a1.y - 0.05, a1.z), a1 + Vector3.DOWN * 0.05, b1 + Vector3.DOWN * 0.05, Vector3(0, b1.y - 0.05, b1.z), RoadsideMesh.PAINT, Color("8c8c86"), 0.8, Vector2.ZERO, false)
		m.quad(Vector3(-0.85, y + 0.08, 2.3), Vector3(0, y - 0.45, 2.3), Vector3(0.85, y + 0.08, 2.3), Vector3(0, y + 0.1, 2.3), RoadsideMesh.CAR, c, 0.0, Vector2.ZERO, false)
		m.box(Vector3(-0.16, y - 0.3, 2.3), Vector3(0.16, y + 0.55, 2.65), RoadsideMesh.CAR, Color("1c2a3c"))
		m.box(Vector3(-0.06, 0.42, -3.6), Vector3(0.06, 0.52, 2.2), RoadsideMesh.PAINT, Color("6c7075"), 0.5)
		for s: float in [-1.0, 1.0]:
			m.loft([Vector3(s * 0.85, 0.3, 0.9), Vector3(s * 1.02, 0.3, 0.9)], [Vector2(0.3, 0.3), Vector2(0.3, 0.3)], 9, RoadsideMesh.PAINT, Color("131313"), 0.9)
			m.disc(Vector3(s * 1.02, 0.3, 0.9), Vector3(s, 0, 0), 0.3, 9, RoadsideMesh.PAINT, Color("77797c"), 0.5)
		m.xf = keep

	func _drive_in() -> void:
		lot(Color("6a6256"), RoadsideMesh.GRAVEL)
		var z := -72.0
		var w := 27.0
		var h := w * 0.55
		var y := 4.2
		m.box(Vector3(-w * 0.5 - 0.7, y - 0.7, z - 0.7), Vector3(w * 0.5 + 0.7, y + h + 0.7, z), RoadsideMesh.PAINT, Color("e8e4d8"), 0.8, "", true)
		m.quad(Vector3(-w * 0.5, y, z + 0.05), Vector3(w * 0.5, y, z + 0.05), Vector3(w * 0.5, y + h, z + 0.05), Vector3(-w * 0.5, y + h, z + 0.05), RoadsideMesh.SCREEN, Color.WHITE, w, Vector2.ZERO, false)
		for i in 6:
			var x := -w * 0.45 + i * w * 0.18
			m.box(Vector3(x - 0.2, 0, z - 1.1), Vector3(x + 0.2, y + h * 0.8, z - 0.7), RoadsideMesh.PAINT, Color("6b675e"), 0.8, "y")
			if mid:
				m.quad(Vector3(x - 0.12, 0, z - 6.5), Vector3(x + 0.12, 0, z - 6.5), Vector3(x + 0.12, y + h * 0.6, z - 1.1), Vector3(x - 0.12, y + h * 0.6, z - 1.1), RoadsideMesh.PAINT, Color("6b675e"), 0.8, Vector2.ZERO, false)
		# The picture lights the first rows.
		for x: float in [-9.0, 0.0, 9.0]:
			m.light(Vector3(x, y + h * 0.5, z + 1.0), Color("a8a0d8"), 2.6, 9.0)
		for row in 4:
			var rz := -58.0 + row * 9.0
			m.box(Vector3(-32, 0, rz - 1.4), Vector3(32, 0.22, rz + 0.2), RoadsideMesh.GRAVEL, Color("7a7264"), 0.0, "y")
			for i in 11:
				var x := -30.0 + i * 6.0
				if near:
					m.post(Vector3(x, 0.2, rz - 0.8), 1.15, 0.035, RoadsideMesh.PAINT, Color("8c8f92"), 5)
					m.box(Vector3(x - 0.28, 1.2, rz - 0.9), Vector3(x + 0.28, 1.45, rz - 0.7), RoadsideMesh.PAINT, Color("9aa0a4"), 0.4)
				if i < 10 and d.randf() < 0.52 - row * 0.06:
					car(Vector3(x + 1.6 + d.randf_range(-0.2, 0.2), 0.08, rz + 1.3), d.randf_range(-0.05, 0.05))
				if i < 10 and d.randf() < 0.28:
					car(Vector3(x + 4.3 + d.randf_range(-0.2, 0.2), 0.08, rz + 1.3), d.randf_range(-0.05, 0.05))
		# Concessions and projection booth.
		m.box(Vector3(-6, 0, -22.0), Vector3(6, 3.0, -16.0), RoadsideMesh.BLOCK, wall, 0.0, "yY", true)
		flat_roof(-6.8, 6.8, -22.8, -14.6, 3.0)
		shop_front(-5.2, 5.2, 0.9, 2.6, -15.97, Color("f0d090"), 0.5, 1.1)
		m.word("SNACK BAR", "sans", 0.7, n2, Vector3(0, 3.95, -14.6))
		m.tube([Vector3(-6.8, 3.2, -14.52), Vector3(6.8, 3.2, -14.52)], 0.028, n1)
		# Marquee by the road.
		var p := Vector3(-22.0, 0, -5.0)
		for s: float in [-3.6, 3.6]:
			m.box(p + Vector3(s - 0.2, 0, -0.6), p + Vector3(s + 0.2, 8.4, -0.2), RoadsideMesh.PAINT, trim, 0.5, "y")
		var keep := m.xf
		m.xf = keep * Transform3D(Basis(Vector3.UP, 0.0), p)
		board(poly([Vector2(-5.2, 5.2), Vector2(4.6, 5.2), Vector2(5.6, 8.8), Vector2(-4.4, 8.3)]), Color("26123a"), n2)
		m.word(title, "script", minf(1.7, 8.0 / NeonText.measure(title, "script")), n1, Vector3(0.1, 7.35, 0.1))
		m.word("DRIVE-IN", "deco", 0.85, day(n3), Vector3(0.1, 5.95, 0.1))
		m.plate(rounded(Vector2(4.4, 0.95), 0.08, Vector2(0, 4.0)), 0.0, 0.3, Color("f6efdc"), RoadsideMesh.LAMP, 0.55)
		m.word("TONIGHT 8 PM", "sans", 0.62, day(Color("d02020")), Vector3(0, 4.0, 0.08), 1.0, false, 0.2)
		m.light(Vector3(0, 4.0, 1.2), Color("fff0d0"), 1.4, 2.6)
		var frame := RoadsideMesh.along([Vector3(-5.3, 5.0, 0.05), Vector3(4.7, 5.0, 0.05)], 0.4)
		m.bulbs(frame, 0.06, day(Color("ffd070")))
		star(Vector3(-4.0, 9.3, 0.0), 1.2, n3, 8)
		m.xf = keep
		# Ticket booth.
		m.box(Vector3(9.5, 0, -8.0), Vector3(11.7, 2.5, -5.8), RoadsideMesh.PAINT, wall, 0.6, "y", true)
		m.quad(Vector3(9.7, 1.0, -5.77), Vector3(11.5, 1.0, -5.77), Vector3(11.5, 2.2, -5.77), Vector3(9.7, 2.2, -5.77), RoadsideMesh.LAMP, Color("ffd090"), 0.9, Vector2.ZERO, false)
		m.box(Vector3(8.9, 2.5, -8.6), Vector3(12.3, 2.75, -5.0), RoadsideMesh.PAINT, trim, 0.5)
		m.light(Vector3(10.6, 1.7, -5.2), Color("ffcf90"), 1.0, 2.0)
		lot_light(Vector3(16.0, 0, -7.0))
		for x: float in [-34.0, 34.0]:
			for zz: float in [-14.0, -32.0, -50.0]:
				plant(Vector3(x, 0, zz + d.randf_range(-3, 3)))

	func _ice_cream() -> void:
		lot()
		var x0 := -3.4
		var x1 := 3.4
		var zf := -8.0
		m.box(Vector3(x0, 0, zf - 4.6), Vector3(x1, 3.0, zf), RoadsideMesh.BLOCK, Color("fbeef0") if region != "appalachia" else Color("f4efe0"), 0.0, "yY", true)
		for i in 9:                                          ## Candy stripes along the counter.
			var x := x0 + i * (x1 - x0) / 9.0
			m.box(Vector3(x, 0, zf), Vector3(x + (x1 - x0) / 9.0, 1.0, zf + 0.03), RoadsideMesh.PAINT, Color("f08aa5") if i % 2 else Color("fff8f0"), 0.5, "z")
		shop_front(x0 + 0.4, x1 - 0.4, 1.1, 2.5, zf + 0.03, Color("ffe0e8"), 0.5, 1.5)
		m.box(Vector3(x0, 1.0, zf), Vector3(x1, 1.07, zf + 0.5), RoadsideMesh.CHROME, Color("e8eaec"))
		m.box(Vector3(x0 - 1.2, 3.0, zf - 5.2), Vector3(x1 + 1.2, 3.35, zf + 2.2), RoadsideMesh.PAINT, Color("fff6ee"), 0.5)
		for i in 14:                                         ## Scalloped awning edge.
			var x := x0 - 1.2 + i * (x1 - x0 + 2.4) / 14.0
			m.box(Vector3(x, 2.72, zf + 2.2), Vector3(x + (x1 - x0 + 2.4) / 14.0, 3.35, zf + 2.24), RoadsideMesh.PAINT, Color("f08aa5") if i % 2 else Color("fff8f0"), 0.5, "z")
		strip(Vector3(0, 2.98, zf + 1.1), 4.5, Color("fff0e8"), 1.2)
		m.tube([Vector3(x0 - 1.2, 3.42, zf + 2.1), Vector3(x1 + 1.2, 3.42, zf + 2.1)], 0.03, n2)
		m.word("Ice Cream", "casual", 1.5, day(_burn("ff5fa8", 1.0)), Vector3(-0.9, 4.25, zf + 1.9))
		if mid:
			for x: float in [-3.0, -1.0, 1.0]:
				m.post(Vector3(x, 3.35, zf + 1.75), 0.9, 0.03, RoadsideMesh.PAINT, Color("6b6e72"), 4)
			m.box(Vector3(-3.6, 3.6, zf + 1.72), Vector3(1.9, 3.66, zf + 1.78), RoadsideMesh.PAINT, Color("6b6e72"), 0.4)
		# The cone.
		var c := Vector3(2.9, 3.35, zf - 1.6)
		m.loft([c, c + Vector3(0, 2.6, 0)], [Vector2(0.16, 0.16), Vector2(1.0, 1.0)], 16 if near else 8, RoadsideMesh.SHINGLE, Color("d79a54"))
		var pts := PackedVector3Array()
		var rad := PackedVector2Array()
		var n := 26 if near else 9
		for i in n + 1:
			var t := float(i) / n
			var wob := 0.07 * sin(t * TAU * 3.0) if near else 0.0
			pts.append(c + Vector3(0, 2.5 + 2.2 * t, 0) + Vector3(0.22 * t * t, 0, 0))
			rad.append(Vector2.ONE * maxf((1.18 * pow(1.0 - t, 0.62) + wob * (1.0 - t)), 0.03))
		m.loft(pts, rad, 18 if near else 8, RoadsideMesh.CAR, Color("fff4e2"))
		m.light(c + Vector3(-0.6, 2.8, 2.6), Color("ffe0e4"), 3.0, 2.6)
		m.light(c + Vector3(0.8, 4.4, 1.8), Color("ffe8d8"), 0.9, 1.6)
		m.word("OPEN", "sans", 0.34, day(Color("ff3030")), Vector3(x0 + 1.2, 2.2, zf + 0.12))
		for i in 3:
			umbrella_table(Vector3(-8.6 + i * 2.9 - 0.4, 0, zf + 0.5 + (i % 2) * 2.4), Color("f08aa5"), Color("fff8f0"))
		string_lights(Vector3(x0 - 1.2, 3.1, zf + 2.0), Vector3(-10.5, 3.4, zf + 3.4), 0.5)
		if mid:
			m.post(Vector3(-10.5, 0, zf + 3.4), 3.5, 0.05, RoadsideMesh.PAINT, Color("f4f0e6"))
		bays(3.0, 11.4, -6.6, 1.0, 0.7)
		plant(Vector3(-10.0, 0, -14.0))
		plant(Vector3(8.5, 0, -14.0), 0.85)

	func strip_shop(big: String, em: float, style: float, tone: Color, extras: Array) -> void:
		lot()
		var x0 := -9.0
		var x1 := 7.0
		var zf := -10.5
		m.box(Vector3(x0, 0, zf - 8.5), Vector3(x1, 3.4, zf), wk if wk != RoadsideMesh.LOG else RoadsideMesh.SIDING, wall, 0.0, "yY", true)
		m.box(Vector3(x0 - 0.2, 3.4, zf - 8.7), Vector3(x1 + 0.2, 5.0, zf + 0.2), RoadsideMesh.PAINT, door.lerp(Color("20242c"), 0.35), 0.4)
		shop_front(x0 + 0.6, x1 - 2.6, 0.5, 2.9, zf + 0.04, tone, style, 1.3)
		m.box(Vector3(x1 - 2.2, 0, zf), Vector3(x1 - 1.2, 2.3, zf + 0.07), RoadsideMesh.SHOP, Color(tone, 0.1), 1.0, "z")
		m.box(Vector3(x0 - 0.2, 3.1, zf), Vector3(x1 + 0.2, 3.4, zf + 1.9), RoadsideMesh.PAINT, trim, 0.5)
		for i in 3:
			strip(Vector3(x0 + 2.8 + i * 5.0, 3.08, zf + 1.0), 2.4, Color("f0fff8"), 0.9)
		m.word(big, "deco", em, day(n1), Vector3((x0 + x1) * 0.5, 4.2, zf + 0.30))
		for y: float in [3.52, 4.88]:
			m.tube([Vector3(x0 - 0.2, y, zf + 0.27), Vector3(x1 + 0.2, y, zf + 0.27)], 0.026, n2, 1.0, 1.0, y > 4.0)
		var x := x0 + 1.9
		for e: Array in extras:
			m.word(e[0], e[1], e[2], day(e[3]), Vector3(x + NeonText.measure(e[0], e[1]) * e[2] * 0.5 - 0.6, e[4], zf + 0.13), 1.0 if r.randf() < 0.8 else 0.55)
			x += NeonText.measure(e[0], e[1]) * e[2] + 0.75
		bays(-8.0, 7.0, -3.2, -1.0, 0.45)
		if near:                                              ## Pay phone, bin, newspaper boxes.
			m.box(Vector3(x1 - 0.75, 0, zf + 0.2), Vector3(x1 + 0.1, 2.2, zf + 0.9), RoadsideMesh.GLASS, Color.BLACK, 0.0, "y")
			m.box(Vector3(x1 - 0.8, 2.2, zf + 0.15), Vector3(x1 + 0.15, 2.45, zf + 0.95), RoadsideMesh.LAMP, Color("bfe4ff"), 1.4)
			m.light(Vector3(x1 - 0.3, 1.9, zf + 1.3), Color("bfe4ff"), 0.6, 1.1)
			for i in 2:
				m.box(Vector3(x1 - 1.9 + i * 0.0, 0, zf + 1.9 + i * 0.6), Vector3(x1 - 1.45, 1.05, zf + 2.35 + i * 0.6), RoadsideMesh.CAR, [Color("b8342a"), Color("2a58a0")][i], 0.0, "y")

	func _laundromat() -> void:
		strip_shop("LAUNDROMAT", 1.05, 0.9, Color("bfe4e0"), [["OPEN", "sans", 0.42, Color("ff3030"), 2.45], ["24 HRS", "sans", 0.42, n2, 2.45], ["COIN", "sans", 0.42, n3, 2.45]])
		plant(Vector3(-11.5, 0, -15.0))
		plant(Vector3(10.0, 0, -13.0), 0.9)

	func _liquor() -> void:
		strip_shop("LIQUOR", 1.25, 0.1, Color("e8d8b0"), [["OPEN", "sans", 0.42, Color("ff3030"), 2.45], ["ICE COLD", "casual", 0.62, n2, 2.45], ["BEER", "sans", 0.42, n3, 2.45]])
		# The big arrow over the roof, bulbs running towards the door.
		var z := -10.4
		m.box(Vector3(5.2, 0, z - 0.2), Vector3(5.5, 8.6, z + 0.1), RoadsideMesh.PAINT, Color("5a5d62"), 0.4, "y")
		var keep := m.xf
		m.xf = keep * Transform3D(Basis.IDENTITY, Vector3(0, 0, z + 0.35))
		board(rounded(Vector2(2.7, 0.95), 0.3, Vector2(3.0, 7.0)), Color("2a1030"), n3)
		m.word(title, "script", minf(1.15, 4.4 / NeonText.measure(title, "script")), n1, Vector3(3.0, 7.0, 0.1))
		bulb_arrow(Vector3(0.6, 8.3, -0.2), Vector3(7.6, 10.4, -0.2), Vector3(7.0, 5.6, -0.2), day(Color("ffd070")))
		m.xf = keep
		plant(Vector3(-10.8, 0, -16.0))

	func _giant() -> void:
		lot(Color(look.ground), RoadsideMesh.GRAVEL)
		var stand := Color("f4ead2")
		# A little stand beside the wonder.
		m.box(Vector3(5.0, 0, -15.5), Vector3(12.0, 2.8, -11.0), RoadsideMesh.SIDING, wall if wk != RoadsideMesh.LOG else stand, 0.0, "yY", true)
		var keep := m.xf
		top(5.0, 12.0, -15.7, -9.8, 2.85)
		shop_front(5.6, 10.2, 1.0, 2.4, -10.97, Color("e8c890"), 0.1, 1.2)
		m.box(Vector3(10.6, 0, -11.0), Vector3(11.5, 2.1, -10.94), RoadsideMesh.DOOR, door, 0.0, "z")
		strip(Vector3(8.5, 2.8, -10.3), 3.0, Color("ffe8c0"), 0.9)
		m.word("OPEN", "sans", 0.36, day(Color("ff3030")), Vector3(6.8, 2.1, -10.86))
		m.word("GIFTS", "deco", 0.8, day(n2), Vector3(8.5, 3.95 if region in ["appalachia", "keys"] else 3.75, -9.7))
		var c := Vector3(-3.5, 0, -11.5)
		var what: String = {"miami": ["flamingo", "orange"], "keys": ["fish", "flamingo"], "california": ["orange", "donut"], "appalachia": ["rooster", "peach"], "desert": ["dinosaur", "dinosaur"], "city": ["donut", "donut"]}[region][r.randi() % 2]
		title = "Big " + what.capitalize()
		m.box(c + Vector3(-3.0, 0, -2.4), c + Vector3(3.0, 0.45, 2.4), RoadsideMesh.STONE, Color("b0a48e"), 0.0, "y", true)
		call("_big_" + what, c + Vector3.UP * 0.45)
		for s: float in [-1.0, 1.0]:                         ## Floods at its feet.
			m.box(c + Vector3(s * 3.6 - 0.2, 0, 2.7), c + Vector3(s * 3.6 + 0.2, 0.35, 3.0), RoadsideMesh.PAINT, Color("202226"), 0.5)
			m.light(c + Vector3(s * 3.2, 1.0, 4.4), Color("ffe6c0"), 2.6, 4.0)
		m.light(c + Vector3(0, 5.5, 5.0), Color("ffd8b0"), 1.4, 4.0)
		var p := Vector3(-size.x * 0.5 + 3.0, 0, -2.6)
		m.box(p + Vector3(-0.1, 0, 0.6), p + Vector3(0.1, 4.6, 0.8), RoadsideMesh.PAINT, Color("6a5a48"), 0.7)
		m.box(p + Vector3(-0.1, 0, -0.8), p + Vector3(0.1, 4.6, -0.6), RoadsideMesh.PAINT, Color("6a5a48"), 0.7)
		both(p, func() -> void:
			board(rounded(Vector2(2.3, 1.1), 0.2, Vector2(0, 4.6)), door.darkened(0.4), n2)
			m.word("SEE THE", "sans", 0.42, day(n3), Vector3(0, 5.15, 0.1))
			m.word(title, "casual", minf(1.1, 3.6 / NeonText.measure(title, "casual")), day(n1), Vector3(0, 4.35, 0.1)))
		car(Vector3(2.0, 0, -5.0), PI * 0.5 + 0.1)
		if d.randf() < 0.6:
			car(Vector3(9.0, 0, -5.5), PI * 0.5 - 0.06, 1)
		m.xf = keep
		plant(Vector3(-12.0, 0, -17.0))
		plant(Vector3(1.5, 0, -20.0), 1.1)
		plant(Vector3(13.3, 0, -18.0), 0.9)

	func _arr(list: Array) -> PackedVector2Array:
		var o := PackedVector2Array()
		for k in list:
			o.append(Vector2(k[0], k[1]) if k is Array else Vector2(k, k))
		return o

	func _path(p: Vector3, list: Array) -> PackedVector3Array:
		var o := PackedVector3Array()
		for q: Vector2 in list:
			o.append(p + Vector3(q.x, q.y, 0))
		return o

	## Smooths a coarse spine (points and radii) for big animals.
	func _limb(p: Vector3, spine: Array, rad: Array, col: Color, sides := 14) -> void:
		var a := _path(p, spine)
		var b := _arr(rad)
		for pass_i in (2 if near else 1):
			var a2 := PackedVector3Array([a[0]])
			var b2 := PackedVector2Array([b[0]])
			for i in a.size() - 1:
				a2.append_array([a[i].lerp(a[i + 1], 0.25), a[i].lerp(a[i + 1], 0.75)])
				b2.append_array([b[i].lerp(b[i + 1], 0.25), b[i].lerp(b[i + 1], 0.75)])
			a2.append(a[a.size() - 1])
			b2.append(b[b.size() - 1])
			a = a2
			b = b2
		m.loft(a, b, sides if near else 7, RoadsideMesh.CAR, col)

	func _big_flamingo(p: Vector3) -> void:
		var pink := Color("f77fa6")
		m.post(p + Vector3(-0.2, 0, 0.15), 3.2, 0.09, RoadsideMesh.CAR, Color("e06a90"))
		m.loft([p + Vector3(0.2, 3.1, -0.15), p + Vector3(0.9, 1.9, -0.15), p + Vector3(0.1, 2.0, -0.15)], [Vector2(0.09, 0.09), Vector2(0.10, 0.10), Vector2(0.06, 0.06)], 8, RoadsideMesh.CAR, Color("e06a90"))
		_limb(p, [Vector2(-1.9, 3.5), Vector2(-1.3, 3.7), Vector2(0.1, 3.8), Vector2(1.1, 3.9), Vector2(1.7, 4.5), Vector2(1.4, 5.4), Vector2(1.0, 6.2), Vector2(1.3, 7.0), Vector2(1.9, 7.1), Vector2(2.3, 6.8)], [0.04, [0.45, 0.4], [0.85, 0.95], [0.6, 0.7], 0.26, 0.19, 0.18, 0.22, 0.27, 0.16], pink)
		m.loft([p + Vector3(2.25, 6.85, 0), p + Vector3(2.65, 6.5, 0), p + Vector3(2.6, 6.1, 0)], [Vector2(0.16, 0.16), Vector2(0.13, 0.13), Vector2(0.02, 0.02)], 9, RoadsideMesh.CAR, Color("26201f"))
		for s: float in [-1.0, 1.0]:
			m.ellipsoid(p + Vector3(-0.35, 3.95, s * 0.72), Vector3(1.25, 0.6, 0.22), RoadsideMesh.CAR, Color("ff9dbd"))
			m.ellipsoid(p + Vector3(2.0, 7.15, s * 0.21), Vector3.ONE * 0.07, RoadsideMesh.PAINT, Color.WHITE, 0.2, 8)

	func _big_fish(p: Vector3) -> void:
		m.post(p, 2.6, 0.14, RoadsideMesh.CHROME, Color.WHITE)
		fish(p + Vector3(-0.2, 3.3, 0), 7.0, Color("2f9aa0"), Color("ffd070"))

	func _big_orange(p: Vector3, col := Color("f08a1c")) -> void:
		m.ellipsoid(p + Vector3(0, 2.8, 0), Vector3(3.0, 2.85, 3.0), RoadsideMesh.STUCCO, col, 0.0, 28)
		m.post(p + Vector3(0, 5.5, 0), 0.6, 0.1, RoadsideMesh.PAINT, Color("5a4630"))
		for s: float in [-1.0, 1.0]:
			m.ellipsoid(p + Vector3(s * 0.8, 6.0, 0), Vector3(0.85, 0.12, 0.38), RoadsideMesh.LEAF, Color("3f8a3a"))
		# Serving hatch.
		m.box(p + Vector3(-1.1, 0.9, 2.0), p + Vector3(1.1, 2.3, 2.95), RoadsideMesh.PAINT, Color("fff4dc"), 0.5)
		m.quad(p + Vector3(-0.95, 1.1, 2.97), p + Vector3(0.95, 1.1, 2.97), p + Vector3(0.95, 2.1, 2.97), p + Vector3(-0.95, 2.1, 2.97), RoadsideMesh.LAMP, Color("ffcf90"), 0.5, Vector2.ZERO, false)
		m.box(p + Vector3(-1.4, 2.3, 1.9), p + Vector3(1.4, 2.4, 3.7), RoadsideMesh.PAINT, Color("3f8a3a"), 0.5)
		m.word("JUICE" if col.b < 0.2 else "CIDER", "casual", 0.8, day(n3), p + Vector3(0, 2.85, 3.5))
		m.light(p + Vector3(0, 1.6, 3.4), Color("ffd9a0"), 0.9, 1.6)

	func _big_peach(p: Vector3) -> void:
		_big_orange(p, Color("f0905c"))

	func _big_donut(p: Vector3) -> void:
		var c := p + Vector3(0, 4.3, 0)
		m.post(p + Vector3(-1.1, 0, 0), 2.6, 0.14, RoadsideMesh.CHROME, Color.WHITE)
		m.post(p + Vector3(1.1, 0, 0), 2.6, 0.14, RoadsideMesh.CHROME, Color.WHITE)
		var n := 30 if near else 12
		var dough := PackedVector3Array()
		for i in n + 1:
			var a := TAU * i / n
			dough.append(c + Vector3(cos(a), sin(a), 0) * 1.85)
		m.loft(dough, _fill(n + 1, 0.82), 14 if near else 7, RoadsideMesh.STUCCO, Color("cf8f4c"))
		var ice := PackedVector3Array()
		var rad := PackedVector2Array()
		for i in n + 1:
			var a := TAU * i / n
			ice.append(c + Vector3(cos(a) * 1.85, sin(a) * 1.85, 0.24))
			var w := 0.70 + 0.07 * sin(a * 7.0)
			rad.append(Vector2(w, w))
		m.loft(ice, rad, 14 if near else 7, RoadsideMesh.CAR, Color("f77fa6"))
		if near:
			for i in 60:
				var a := d.randf() * TAU
				var b := d.randf_range(-0.75, 0.75)
				var q := c + Vector3(cos(a), sin(a), 0) * (1.85 + sin(b) * 0.72) + Vector3(0, 0, 0.24 + cos(b) * 0.72)
				var t := Vector3(cos(a * 5.0), sin(a * 5.0), 0) * 0.12
				m.loft([q - t, q + t], [Vector2(0.035, 0.035), Vector2(0.035, 0.035)], 4, RoadsideMesh.PAINT, [Color("fff3c0"), Color("7fe0d8"), Color("ffe05a"), Color("ffffff")][i % 4], 0.4)

	func _big_rooster(p: Vector3) -> void:
		var body := Color("f3ead8")
		for s: float in [-1.0, 1.0]:
			m.loft([p + Vector3(0.1, 0, s * 0.45), p + Vector3(0, 1.7, s * 0.4)], [Vector2(0.12, 0.12), Vector2(0.22, 0.22)], 8, RoadsideMesh.CAR, Color("e8a830"))
		_limb(p, [Vector2(-1.6, 3.3), Vector2(-0.9, 2.6), Vector2(0.2, 2.4), Vector2(1.0, 3.0), Vector2(1.2, 4.0), Vector2(1.25, 4.9), Vector2(1.3, 5.3)], [0.35, [0.95, 0.95], [1.15, 1.15], [0.85, 0.9], 0.5, 0.42, 0.1], body)
		for i in 6:                                          ## Tail feathers.
			var a := 0.5 + i * 0.22
			_limb(p, [Vector2(-1.2, 3.0), Vector2(-1.9 - 0.1 * i, 4.0 + i * 0.22), Vector2(-2.7 - cos(a) * 0.7, 4.3 + i * 0.25), Vector2(-3.1 - cos(a) * 0.5, 3.3 + i * 0.32)], [[0.12, 0.3], [0.10, 0.3], [0.09, 0.22], 0.03], [Color("1f4a3a"), Color("7c2b22"), Color("20304a")][i % 3], 7)
		m.plate(poly([Vector2(p.x + 0.8, p.y + 5.1), Vector2(p.x + 1.75, p.y + 5.1), Vector2(p.x + 1.8, p.y + 5.7), Vector2(p.x + 1.5, p.y + 5.45), Vector2(p.x + 1.35, p.y + 5.95), Vector2(p.x + 1.1, p.y + 5.5), Vector2(p.x + 0.8, p.y + 5.75)]), p.z + 0.08, 0.16, Color("c22a20"), RoadsideMesh.CAR)
		m.loft([p + Vector3(1.55, 4.85, 0), p + Vector3(2.15, 4.7, 0)], [Vector2(0.18, 0.16), Vector2(0.02, 0.02)], 8, RoadsideMesh.CAR, Color("f0b030"))
		m.ellipsoid(p + Vector3(1.6, 4.4, 0), Vector3(0.12, 0.34, 0.1), RoadsideMesh.CAR, Color("c22a20"))
		for s: float in [-1.0, 1.0]:
			m.ellipsoid(p + Vector3(-0.2, 2.75, s * 1.0), Vector3(1.0, 0.65, 0.2), RoadsideMesh.CAR, Color("a8642c"))
			m.ellipsoid(p + Vector3(1.45, 5.0, s * 0.36), Vector3.ONE * 0.08, RoadsideMesh.PAINT, Color("101010"), 0.2, 8)

	func _big_dinosaur(p: Vector3) -> void:
		var green := Color("5f9a4c")
		_limb(p, [Vector2(-6.2, 1.2), Vector2(-4.4, 1.5), Vector2(-2.6, 2.5), Vector2(-0.8, 3.1), Vector2(1.0, 3.0), Vector2(2.3, 3.7), Vector2(3.2, 5.2), Vector2(3.7, 6.8), Vector2(4.3, 7.3), Vector2(5.1, 7.1)], [0.05, 0.28, [0.75, 0.8], [1.35, 1.45], [1.1, 1.25], 0.62, 0.42, 0.33, 0.42, 0.18], green, 16)
		for q: Vector3 in [Vector3(-1.7, 2.3, 0.75), Vector3(-1.5, 2.3, -0.75), Vector3(1.1, 2.2, 0.7), Vector3(1.4, 2.2, -0.7)]:
			m.loft([p + q, p + Vector3(q.x + 0.1, 1.1, q.z * 1.1), p + Vector3(q.x, 0.0, q.z * 1.15)], [Vector2(0.55, 0.55), Vector2(0.34, 0.34), Vector2(0.42, 0.42)], 11 if near else 6, RoadsideMesh.CAR, green.darkened(0.08))
		for s: float in [-1.0, 1.0]:
			m.ellipsoid(p + Vector3(4.55, 7.42, s * 0.30), Vector3.ONE * 0.12, RoadsideMesh.PAINT, Color.WHITE, 0.2, 8)
			m.ellipsoid(p + Vector3(4.6, 7.43, s * 0.38), Vector3.ONE * 0.06, RoadsideMesh.PAINT, Color("101010"), 0.2, 6)
