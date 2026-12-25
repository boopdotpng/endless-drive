class_name HouseKit
## Procedural houses, apartments and hotels on real footprints. See the end of this comment for a chunk recipe.
##
## Coordinates: footprints are (x, z) in metres in whatever space the caller likes (keep it within a few
## hundred metres of its origin). Winding does not matter. Everything lands in a HouseBatch.
##
## info keys, all optional:
##   year int, tag String (OSM building value), region "valley" | "miami" | "blue_ridge" | "charlotte",
##   street Vector2 unit direction from the house to its street (x, z), ground float floor height (y),
##   slope float how far the ground falls across the footprint (extends the walls down),
##   setback float metres from the front wall line to the kerb, left / right float metres to the side
##   lot lines (seen from the street), back float metres behind, tract int shared by a street block
##   (same developer palette and plans), index int position along the block, levels int, units int,
##   style String (force one of STYLES), garage bool (false when a separate garage exists),
##   pools Array[PackedVector2Array], ground_at Callable(x, z) -> y (thread-safe) for sloped yards.
## HouseSite.derive() fills most of these in from footprints and road lines.
##
## Recipe (worker):  var near := HouseBatch.new(); var far := HouseBatch.new()
##   for b in chunk: var p := HouseKit.plan(b.footprint, b.height, b.info, b.id)
##     HouseKit.emit(p, 0, near); HouseKit.lot(p, 0, near); HouseKit.emit(p, 1, far); HouseKit.lot(p, 1, far)
## Main thread: HouseKit.prepare() once before any worker starts, then add_child(near.make_nodes(0, 90)),
##   add_child(far.make_nodes(90, 450)).

const FULL := 0
const SHELL := 1
const BLOCK := 2

const SURF_SHADER := {"wall": "wall", "roof": "roof", "opening": "opening", "ground": "ground", "leaf": "leaf", "glow": "glow"}
const DIR := "res://src/houses/shaders/"
static var _mats := {}
static var _hour := -1.0
static var _game: Node

## Main thread, once, before workers use the kit. Cheap to call again.
static func prepare() -> void:
	if not _mats.is_empty():
		return
	CityMaterials.ensure_globals()
	_game = (Engine.get_main_loop() as SceneTree).root.get_node_or_null(^"Game") # By path, so tools without autoloads can load this.
	RenderingServer.global_shader_parameter_add(&"house_hour", RenderingServer.GLOBAL_VAR_TYPE_FLOAT, 21.0)
	for n: String in SURF_SHADER:
		_mats[n] = shader(SURF_SHADER[n])
	Plants.prepare()
	HouseProps.prepare()
	(Engine.get_main_loop() as SceneTree).process_frame.connect(_tick)

static func shader(file: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load(DIR + file + ".gdshader")
	m.set_shader_parameter("noise_tex", load(CityMaterials.TEXTURES + "noise.res"))
	m.set_shader_parameter("asphalt_tex", load(CityMaterials.TEXTURES + "asphalt.res"))
	return m

## Keeps the clock that decides which windows, porch lamps and sprinklers are on.
static func _tick() -> void:
	if _game and absf(_game.time_of_day - _hour) > 0.004:
		_hour = _game.time_of_day
		RenderingServer.global_shader_parameter_set(&"house_hour", _hour)

static func material(name: String) -> Material:
	return _mats[name]

## Resolve the design: style, volumes, openings, colours, garage and door places. Thread-safe.
## Empty when the footprint is degenerate; every other call accepts that.
static func plan(footprint: PackedVector2Array, height: float, info: Dictionary, seed: int) -> Dictionary:
	return HousePlan.make(footprint, height, info, seed)

## Append one planned building to a batch. Thread-safe with one batch per thread.
static func emit(p: Dictionary, lod: int, into: HouseBatch) -> void:
	HouseBuild.emit(p, lod, into)

## Append the yard of a planned building: drive, lawn, walls, planting, pool, parked cars. Thread-safe.
static func lot(p: Dictionary, lod: int, into: HouseBatch) -> void:
	HouseLot.emit(p, lod, into)

## One call for one building. Returns the batch (batch.arrays() is a Dictionary of surface arrays).
static func build(footprint: PackedVector2Array, height: float, info: Dictionary, seed: int, lod: int, into: HouseBatch = null) -> HouseBatch:
	if into == null:
		into = HouseBatch.new()
	emit(plan(footprint, height, info, seed), lod, into)
	return into

## Hand-designed houses. Ids and lot sizes are in HouseHeroes.LIST.
## Local frame: x to the right seen from the street, +z to the street, front wall near z = 0, yard included.
## The front lot line (back of the pavement) is at z = LIST[id].setback.
static func hero(id: String, lod: int, into: HouseBatch = null, xform := Transform3D.IDENTITY) -> HouseBatch:
	return HouseHeroes.build(id, lod, into, xform)

## A hero that fits the lot, or "" when none does. Use it on about every 40th suitable lot.
static func pick_hero(lot_w: float, lot_d: float, region: String, seed: int) -> String:
	return HouseHeroes.pick(lot_w, lot_d, region, seed)

## Where to put a hero: front = middle of the front lot line (x, z), street = unit direction to the street.
static func hero_xform(id: String, front: Vector2, ground: float, street: Vector2) -> Transform3D:
	var b := Basis(Vector3(street.y, 0, -street.x), Vector3.UP, Vector3(street.x, 0, street.y))
	var o: float = HouseHeroes.LIST[id].setback
	return Transform3D(b, Vector3(front.x - street.x * o, ground, front.y - street.y * o))
