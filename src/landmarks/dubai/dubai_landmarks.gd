class_name DubaiLandmarks
## Hand-modelled Dubai landmarks, true height, local frame x east / y up / z south before heading.
## list(): id, name, lat, lon, heading (degrees clockwise, apply with basis()), radius (drop generic buildings whose centre is
##   this close), osm (building ids to drop, exact), height (m to the tip).
## build(id, lod): {surface key: arrays}; thread-safe. lod 0 near, 1 mid, 2 far. mesh() wraps it, materials on the main thread.
const Kit := preload("res://src/landmarks/dubai/dubai_kit.gd")
const Mats := preload("res://src/landmarks/dubai/dubai_materials.gd")
const Khalifa := preload("res://src/landmarks/dubai/burj_khalifa.gd")
const Arab := preload("res://src/landmarks/dubai/burj_al_arab.gd")
const Towers := preload("res://src/landmarks/dubai/towers.gd")
const Marina := preload("res://src/landmarks/dubai/towers_marina.gd")
const Special := preload("res://src/landmarks/dubai/special.gd")
## Switch distances in metres: lod 0 inside [0], lod 1 inside [1], lod 2 beyond.
const LOD_AT := {
	"burj_khalifa": [1400.0, 4500.0],
	"one_zaabeel": [1000.0, 3200.0],
	"address_sky_view": [950.0, 3000.0],
	"metro_station": [260.0, 900.0],
	"": [700.0, 2500.0],
}
## id, name, lat, lon, heading, radius, height, osm ids
const DATA := [
	["burj_khalifa", "Burj Khalifa", 25.1972, 55.27415, 0.0, 75.0, 828.0, [446646206]],
	["burj_al_arab", "Burj Al Arab", 25.14129, 55.18529, 39.8, 70.0, 321.0, [12700546, 1173799867]],
	["one_zaabeel", "One Za'abeel", 25.22735, 55.29195, 0.0, 55.0, 306.0, [916056282, 916056283, 916056284]],
	["address_sky_view", "Address Sky View", 25.20145, 55.27065, 0.0, 60.0, 265.0, [723558047, 723558399, 723558400, 934420755, 934420756, 934420757, 934665040, 1041684723]],
	["emirates_office", "Emirates office tower", 25.2176, 55.2830, 0.0, 0.0, 355.0, [393391114]],
	["emirates_hotel", "Emirates hotel tower", 25.2176, 55.2830, 0.0, 0.0, 309.0, [393391115]],
	["cayan", "Cayan Tower", 25.08685, 55.14517, 40.0, 25.0, 306.4, [195527255]],
	["princess", "Princess Tower", 25.08865, 55.14677, 45.5, 25.0, 413.4, [186351092]],
	["marina_23", "23 Marina", 25.08975, 55.15071, 41.0, 25.0, 392.4, [186351097, 907717855, 1575886769]],
	["elite", "Elite Residence", 25.08952, 55.1479, 41.0, 25.0, 380.5, [186351080]],
	["marina_101", "Marina 101", 25.08906, 55.14862, 41.0, 25.0, 425.0, [195527261, 1074877791]],
	["torch", "The Torch", 25.08796, 55.14742, 40.0, 25.0, 352.0, [195527262, 1491743600]],
	["almas", "Almas Tower", 25.0689, 55.1412, 0.0, 70.0, 360.0, [1137607706, 1575886765, 1491743595]],
	["marquis", "Marquis twin towers", 25.1857, 55.25805, 0.0, 70.0, 355.0, [238284905, 1576020497, 238284907, 238284909]],
	["address", "The Address Downtown", 25.19402, 55.27889, 0.0, 45.0, 302.0, [47515674, 532836513]],
	["index", "The Index", 25.20746, 55.27772, 0.0, 60.0, 326.0, [182071958]],
	["rose", "Rose Rayhaan", 25.21167, 55.27659, 32.0, 15.0, 333.0, [64890199]],
	["gevora", "Gevora", 25.21237, 55.27714, 31.0, 15.0, 356.0, [125848289]],
	["blue_tower", "HHHR Tower", 25.22134, 55.28066, 31.0, 30.0, 317.0, [238284904]],
	["dusit", "Dusit Thani", 25.20622, 55.27296, 300.0, 28.0, 153.0, [125029561]],
	["the_tower", "The Tower", 25.21676, 55.28002, 32.0, 20.0, 243.0, [326498603]],
	["trade_centre", "World Trade Centre tower", 25.227616, 55.288793, 48.0, 28.0, 184.0, [103846997]],
	["museum", "Museum of the Future", 25.219112, 55.281829, 309.0, 65.0, 77.0, [1054289435, 1346576978]],
	["gate", "The Gate", 25.214557, 55.281157, 28.0, 50.0, 60.0, [256973497]],
	["frame", "Dubai Frame", 25.2355, 55.3003, 33.0, 60.0, 150.0, []],
	["atlantis", "Atlantis", 25.1304, 55.1172, 133.0, 220.0, 93.0, []],
	["wheel", "Ain Dubai", 25.0797, 55.1236, 137.0, 130.0, 250.0, []],
	["metro_station", "Metro station shell (instance at every station)", 25.21719, 55.27985, 302.0, 45.0, 21.0, [242814798]],
]

static func list() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for d: Array in DATA:
		out.append({"id": d[0], "name": d[1], "lat": d[2], "lon": d[3], "heading": d[4], "radius": d[5], "height": d[6], "osm": d[7]})
	return out

## Rotation for a heading.
static func basis(heading: float) -> Basis: return Basis(Vector3.UP, -deg_to_rad(heading))

static func lod_distances(id: String) -> Array: return LOD_AT.get(id, LOD_AT[""])

static func build(id: String, lod: int) -> Dictionary:
	var h := 100.0
	for d: Array in DATA:
		if d[0] == id:
			h = d[6]
	var b := Kit.new(clampi(lod, 0, 2), h)
	match id:
		"burj_khalifa": Khalifa.build(b)
		"burj_al_arab": Arab.build(b)
		_:
			for s: GDScript in [Towers, Marina, Special]:
				if s.has_id(id):
					s.build(id, b)
	return b.arrays()

static func material(key: String) -> Material: return Mats.get_material(key)

## Ready ArrayMesh from build() output. Call on the main thread (loads shaders once).
static func mesh(id: String, lod: int, arrays := {}) -> ArrayMesh:
	var a := arrays if not arrays.is_empty() else build(id, lod)
	var m := ArrayMesh.new()
	for k: String in a:
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a[k])
		m.surface_set_material(m.get_surface_count() - 1, Mats.get_material(k))
	return m

## Metro viaduct cross-section as (x across, y above the rail deck soffit), clockwise, for extruding along the line; the deck top is
## 2.6 m above y = 0. Real spans are about 30 m with single round piers of 2 m diameter; soffits stand 8 to 10 m above the road.
static func viaduct_profile() -> PackedVector2Array:
	return Kit.pts([-5.2, 3.9, -5.2, 2.5, -4.6, 1.9, -2.6, 0.5, -1.6, 0.0, 1.6, 0.0, 2.6, 0.5, 4.6, 1.9, 5.2, 2.5, 5.2, 3.9, 4.9, 3.9, 4.9, 2.6, -4.9, 2.6, -4.9, 3.9])
