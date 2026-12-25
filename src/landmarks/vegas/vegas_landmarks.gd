class_name VegasLandmarks
## Hand-modelled Las Vegas: today's Strip in true shape, height and place, plus the old downtown and roadside signs.
##
## list(): id, name, lat, lon, heading (degrees clockwise, apply with basis()), radius (m; drop generic buildings whose centre is
##   this close, 0 = use the exact ids), osm (building ids the model replaces: footprints and parts), height (m), kind.
## parts(): signs and downtown fronts without a fixed OSM footprint. placements() puts one of each somewhere sensible.
## build(id, lod): {surface key: arrays}, thread-safe; lod 0 near, 1 mid, 2 far (keeps the light, no visibility end needed).
## mesh(id, lod, arrays): the ArrayMesh with materials, main thread. collision(id): triangles of the walls that reach the ground.
## Anchor: pavement level, y up, metres; walls start 1.5 m below 0. Strip sites are built in true orientation, so heading is 0.
## Parts face +z: put the street on that side. Surfaces: wall solid bulbs screen orb glow beam spill fountain water.
## "spill" (near level only) lights road, pavement and cars from each sign with no real lights; it needs the depth buffer, so
## keep it out of shadow and reflection passes. "water" is optional: skip that key where the world draws its own.
const Kit := preload("res://src/landmarks/vegas/vg_kit.gd")
const Mats := preload("res://src/landmarks/vegas/vg_materials.gd")
const Sites := preload("res://src/landmarks/vegas/vg_sites.gd")
const South := preload("res://src/landmarks/vegas/strip_south.gd")
const Mid := preload("res://src/landmarks/vegas/strip_mid.gd")
const North := preload("res://src/landmarks/vegas/strip_north.gd")
const Vintage := preload("res://src/landmarks/vegas/vintage.gd")
## Switch distances in metres: lod 0 inside [0], lod 1 inside [1], lod 2 beyond.
const LOD_AT := {"site": [650.0, 2400.0], "part": [260.0, 1100.0]}
## id: [what it is, height, module]
const STRIP := {
	"black_pyramid": ["Black glass pyramid, sky beam, reclining guardian", 107.0, "s"],
	"obelisk": ["Neon obelisk", 42.7, "s"],
	"castle": ["Castle with coloured spires", 97.0, "s"],
	"skyline": ["New York skyline cluster, statue, bridge, coaster", 161.0, "s"],
	"green_cross": ["Emerald cross-plan hotel, LED corner drum", 89.0, "s"],
	"gold_y": ["Gold three-winged hotel", 146.0, "s"],
	"gold_annex": ["Gold annex tower", 148.0, "s"],
	"half_eiffel": ["Half-scale iron tower", 164.6, "m"],
	"paris_hotel": ["Mansard-roofed X-plan hotel, arch, balloon", 128.0, "m"],
	"chevron": ["Violet-lined chevron hotel, pavement screens", 122.0, "m"],
	"lake_hotel": ["Curved hotel behind the lake, lakeside village", 155.0, "m"],
	"lake_show": ["Lake and choreographed fountains", 70.0, "m"],
	"twin_slabs": ["Twin glass slabs with pavement screens", 184.0, "m"],
	"glass_arcs": ["Glass centre: curved hotel arcs", 183.0, "m"],
	"leaning_pair": ["Glass centre: leaning yellow towers", 132.0, "m"],
	"shard_mall": ["Glass centre: folded crystal arcade", 34.0, "m"],
	"slate_tower": ["Glass centre: slate tower", 164.0, "m"],
	"triple_arc": ["Glass centre: three nested arcs", 174.0, "m"],
	"roman_palace": ["Roman resort, drum theatre, fountains, colonnade", 120.0, "n"],
	"gold_white_y": ["White and gold three-winged hotel, garden dome", 102.0, "n"],
	"coral_y": ["Coral three-winged hotel", 112.0, "n"],
	"campanile": ["Bell tower, gothic palace, lagoon and bridge", 96.0, "n"],
	"canal_y": ["Venetian-style towers", 145.0, "n"],
	"north_y": ["Tall cream three-winged tower", 196.0, "n"],
	"wheel": ["Giant observation wheel", 167.6, "n"],
	"bronze_south": ["Bronze curved tower, south", 187.0, "n"],
	"bronze_north": ["Bronze curved tower, north", 192.0, "n"],
	"gold_mirror": ["Gold mirror tower", 195.0, "n"],
	"crimson": ["Red-lit resort with tall screens", 205.0, "n"],
	"blue_arc": ["Blue glass tower at the north end", 224.0, "n"],
	"led_sphere": ["Giant LED sphere", 112.0, "n"],
	"big_top": ["Circus tent casino, rose dome", 88.0, "n"],
	"north_needle": ["Observation needle", 350.0, "n"],
	"pink_plume": ["Pink hotel with lamp fronds", 83.0, "n"],
	"black_stadium": ["Black glass stadium", 69.0, "n"],
}
## id: [height, frontage m]
const PARTS := {
	"f_nugget_rush": [27.5, 40.0], "f_prairie_star": [30.0, 34.0], "f_lucky_lantern": [21.0, 28.0], "f_silver_mule": [22.0, 30.0], "f_four_aces": [21.0, 32.0],
	"f_mint_julep": [26.0, 34.0], "f_boxcar": [28.0, 38.0], "f_comet_club": [23.0, 32.0], "f_gold_pan": [17.0, 36.0], "f_queen_of_night": [33.0, 36.0],
	"neon_figure": [23.0, 15.0], "pylon_starburst": [58.0, 23.0], "pylon_domes": [47.6, 22.0], "pylon_cascade": [52.0, 22.0], "pylon_paddle": [34.0, 21.0],
	"welcome": [10.6, 9.0], "chapel_steeple": [18.5, 20.0], "chapel_drive_in": [14.0, 26.0], "motel_arrow": [11.6, 11.0], "motel_diver": [14.0, 8.0], "motel_atomic": [16.0, 9.0],
	"parking_helix": [40.0, 28.0],
}

static func list() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for id: String in STRIP:
		var s: Dictionary = Sites.SITES[id]
		out.append({"id": id, "name": STRIP[id][0], "lat": s.at[0], "lon": s.at[1], "heading": 0.0, "radius": 0.0, "height": STRIP[id][1], "osm": s.osm, "kind": "site"})
	return out

static func parts() -> Array: return PARTS.keys()

## Everything the models replace. No other building needs to go: the rest of today's Strip stays as mapped.
static func suppressed_osm() -> PackedInt64Array:
	var o := PackedInt64Array()
	for id: String in STRIP:
		for i: int in Sites.SITES[id].osm:
			o.append(i)
	return o

static func basis(heading: float) -> Basis: return Basis(Vector3.UP, -deg_to_rad(heading))
static func lod_distances(id: String) -> Array: return LOD_AT["part" if PARTS.has(id) else "site"]

static func _run(id: String, k: Kit) -> void:
	if STRIP.has(id):
		var rings := {}
		var raw: Dictionary = Sites.SITES[id].rings
		for n: String in raw:
			rings[n] = Kit.pts(raw[n])
		({"s": South, "m": Mid, "n": North}[STRIP[id][2]] as GDScript).call(id, k, rings)
	elif id.begins_with("f_"): Vintage.fremont(k, id)
	elif id.begins_with("pylon_"): Vintage.pylon(k, id)
	elif id.begins_with("chapel_"): Vintage.chapel(k, id)
	elif id.begins_with("motel_"): Vintage.motel_sign(k, id)
	elif id == "neon_figure": Vintage.neon_figure(k)
	elif id == "welcome": Vintage.welcome(k)
	elif id == "parking_helix": Vintage.helix(k)
	else: push_error("VegasLandmarks: unknown id " + id)

static func _kit(id: String, lod: int) -> Kit:
	var k := Kit.new(clampi(lod, 0, 2), STRIP[id][1] if STRIP.has(id) else PARTS.get(id, [20.0])[0])
	_run(id, k)
	return k

static func build(id: String, lod := 0) -> Dictionary: return _kit(id, lod).arrays()

## Triangles (local space) for a ConcavePolygonShape3D. Thread-safe.
static func collision(id: String) -> PackedVector3Array: return _kit(id, 2).solids

## Suggested real lights, one per frontage: [{pos, color, energy, range}] in local space. Use one or two near the car, or none:
## the "spill" surface already lights the street.
static func lamps(id: String) -> Array[Dictionary]: return _kit(id, 2).lamps

static func triangles(arrays: Dictionary) -> int:
	var n := 0
	for s: String in arrays:
		n += arrays[s][Mesh.ARRAY_INDEX].size() / 3
	return n

## Main thread only.
static func material(key: String) -> Material: return Mats.get_material(key)

static func mesh(id: String, lod := 0, arrays := {}, skip: Array = []) -> ArrayMesh:
	var a := arrays if not arrays.is_empty() else build(id, lod)
	var m := ArrayMesh.new()
	for s: String in a:
		if s in skip:
			continue
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a[s])
		m.surface_set_material(m.get_surface_count() - 1, Mats.get_material(s))
	return m

## Spots for the parts, clear of roads and buildings: [{id, lat, lon, heading}]. The ten fronts face each other across the last
## 180 m of Fremont Street before the Boulevard, wall to wall, 28 m apart; drop downtown_osm() if you place them.
static func placements() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for p: Array in Sites.PLACES:
		out.append({"id": p[0], "lat": p[1], "lon": p[2], "heading": p[3], "kind": "part"})
	return out
static func downtown_osm() -> PackedInt64Array: return PackedInt64Array(Sites.DOWNTOWN_OSM)
